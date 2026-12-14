///|
/// Refuse malformed projections before they can enter the journal.
#derive(Debug, Eq)
pub(all) suberror ExecutionError {
  InvalidReference
  NegativeCooldown
  DuplicateRule(Reference)
  MissingSnapshot(@app.LiveRunId)
  InvalidVersion
  ConflictingStart
  InvalidRecipient
  InvalidTransition
  MalformedRecord
  InvalidVerdict
}

///|
/// An opaque identifier or artifact reference. Never interpret this as a path.
#derive(Eq, Hash, Debug)
pub struct Reference {
  text : String
}

///|
/// Keep digests and escaped names intact. Exclude whitespace and control codes.
pub fn Reference::Reference(text : String) -> Reference raise ExecutionError {
  guard !text.is_empty() else { raise InvalidReference }
  for ch in text {
    if ch <= ' ' || ch == '\u007f' {
      raise InvalidReference
    }
  }
  { text, }
}

///|
/// Authorization can further restrict each declared policy.
#derive(Eq, Debug)
pub(all) enum Policy {
  Automatic
  Notify
  Approval
  Prohibited
}

///|
/// Templates are data. Only registered identifiers select providers.
#derive(Eq, Debug)
pub(all) enum Action {
  RunCheck(Reference)
  EnlistAgent(Reference)
  CreateActionItem(String)
  OpenIssue(Reference, String)
  DraftImprovement(Reference)
}

///|
/// A projection of one pinned definition with its optional canonical text.
#derive(Eq, Debug)
pub struct Rule {
  id : Reference
  revision : Reference
  source : Reference
  action : Action
  cooldown_ms : Int64
  policy : Policy
  canonical : String?
}

///|
/// Keep the canonical definition opaque for the source that owns its filters.
pub fn Rule::Rule(
  id~ : Reference,
  revision~ : Reference,
  source~ : Reference,
  action~ : Action,
  cooldown_ms~ : Int64,
  policy~ : Policy,
  canonical? : String,
) -> Rule raise ExecutionError {
  guard cooldown_ms >= 0L else { raise NegativeCooldown }
  { id, revision, source, action, cooldown_ms, policy, canonical, }
}

///|
/// Only a committed start supplies a confirmed snapshot.
#derive(Eq, Debug)
pub(all) enum StartSnapshot {
  Legacy
  Missing
  Confirmed(ReadOnlyArray[Rule])
  Live(ReadOnlyArray[Rule])
}

///|
/// The only observations that can reach a terminal run are its own terminal events.
#derive(Eq, Debug)
pub(all) enum Life {
  Active
  Completed
  Cancelled
}

///|
/// The source supplies evidence for file writes without exposing file contents.
#derive(Eq, Debug)
pub(all) enum Cause {
  Independent
  FromAttempt(Reference)
  Write(Reference, Reference)
}

///|
/// Stable transition identity and safe input references, shared by all recipients.
#derive(Eq, Debug)
pub(all) struct Observation {
  observed : @app.UnixMillis
  occurrence : Reference
  inputs : ReadOnlyArray[Reference]
  event : Life
  cause : Cause
}

///|
/// A source selects subscriptions and projects the conjunction of the pinned tests.
/// Unknown facts must not become a match.
#derive(Eq, Debug, ToJson)
pub(all) enum Conditions {
  Match
  Cleared
  Unknown
}

///|
/// One independently recoverable recipient of an observation.
#derive(Eq, Debug)
pub(all) struct Recipient {
  run : @app.LiveRunId
  rule : Reference
  revision : Reference
  source : Reference
  conditions : Conditions
}

///|
/// A stable pause and feedback scope within a project.
#derive(Eq, Hash, Debug)
pub(all) struct Scope {
  workflow : Reference
  rule : Reference
}

///|
/// Store the explanation as free text and require a single question only for AskOwner.
#derive(Eq, Debug)
pub enum Verdict {
  Continue(String)
  CutScope(String)
  AskOwner(String, String)
}

///|
/// Decode the strict delivery-manager response. Reject missing and extra fields.
pub fn verdict(reply : Json) -> Verdict raise ExecutionError {
  guard reply is Object(fields) &&
    fields.get("reason") is Some(String(reason)) &&
    !reason.trim().is_empty() else {
    raise InvalidVerdict
  }
  match fields.get("verdict") {
    Some(String("continue")) if fields.length() == 2 => Continue(reason)
    Some(String("cut_scope")) if fields.length() == 2 => CutScope(reason)
    Some(String("ask_owner")) if fields.length() == 3 => {
      guard fields.get("question") is Some(String(question)) &&
        !question.trim().is_empty() else {
        raise InvalidVerdict
      }
      let clean = question.trim().to_owned()
      guard clean.has_suffix("?") &&
        clean[:clean.length() - 1].trim().length() > 0 &&
        !clean[:clean.length() - 1].contains("?") else {
        raise InvalidVerdict
      }
      AskOwner(reason, clean)
    }
    _ => raise InvalidVerdict
  }
}

///|
/// Evidence for an output known to the provider.
#derive(Eq, Debug)
pub(all) struct Write {
  artifact : Reference
  fingerprint : Reference
}

///|
/// A successful adapter result or a known failure. Lost replies stay uncertain.
#derive(Eq, Debug)
pub(all) enum Outcome {
  Check(Bool, Reference)
  Role(Reference, Verdict)
  Agent(Reference)
  Item(Reference)
  Issue(Reference, Reference)
  Draft(@app.LiveRunId)
  Failed(Reference)
  Unavailable
  Forbidden
  Obsolete
  InvalidResponse
}

///|
/// Suppressions remain visible with their original evidence.
#derive(Eq, Debug, ToJson)
pub(all) enum Suppression {
  Condition(Conditions)
  Inactive
  Replaced
  Loop
  DepthLimit
  Cooldown(@app.UnixMillis)
  Suspended
  Prohibited
}

///|
/// The reservation and the last recorded step of each attempt.
#derive(Eq, Debug)
pub(all) enum Status {
  Suppressed(Suppression)
  Reserved
  Pending
  Started
  Uncertain
  Closed(Outcome)
}

///|
/// A request that can be addressed after a restart. Retry keeps the same id.
#derive(Eq, Debug)
pub(all) struct Request {
  binding_generation : Int64
  id : Reference
  run : @app.LiveRunId
  workflow : Reference
  rule : Rule
  observation : Observation
  conditions : Conditions
}

///|
/// History is immutable. A late receipt must match the start generation.
#derive(Eq, Debug)
pub struct Attempt {
  request : Request
  status : Status
  generation : Int64
  admitted : @app.UnixMillis
  ancestors : ReadOnlyArray[Scope]
  writes : ReadOnlyArray[Write]
  decision : Reference?
  resolution : Reference?
}

///|
/// A run snapshot tracks the live version separately from the adoption number.
#derive(Eq, Debug)
pub struct Snapshot {
  live : Bool
  run : @app.LiveRunId
  workflow : Reference
  version : Int64
  life : Life
  generation : Int64
  rules : ReadOnlyArray[Rule]
  baselines : ReadOnlyArray[(Reference, Int64, @app.UnixMillis?)]
  origins : ReadOnlyArray[Origin]
}

///|
/// Read the first eligible sequence (inclusive). A start begins at 1.
/// A replacement begins after the reviewed version. Unchanged rules keep their cursor.
pub fn Snapshot::baseline(self : Snapshot, id : Reference) -> Int64? {
  for pair in self.baselines {
    if pair.0 == id {
      return Some(pair.1)
    }
  }
  None
}

///|
/// File and calendar sources begin at the adoption instant. An original rule
/// uses the start time of the run and has no adoption time.
pub fn Snapshot::adopted_at(
  self : Snapshot,
  id : Reference,
) -> @app.UnixMillis? {
  for entry in self.baselines {
    if entry.0 == id {
      return entry.2
    }
  }
  None
}

///|
/// A reviewed change targets exactly one version and one rule set.
#derive(Eq, Debug)
pub(all) struct Preview {
  before : Snapshot
  after : ReadOnlyArray[Rule]
}

///|
/// Selected runs can have different outcomes.
#derive(Eq, Debug)
pub(all) enum Adoption {
  Adopted
  Stale
  Refused
}

///|
/// Home can display this pending work without inferring decisions from prose.
#derive(Debug, Eq)
pub(all) enum Attention {
  ApprovalRequired
  CheckReceipt
  Answer(String)
  ActionItem(String)
}

///|
/// Use the request id as the stable reference for an item or owner decision.
/// A resolution leaves the original outcome in the run history.
pub fn Attempt::attention(self : Attempt) -> Attention? {
  if self.resolution is Some(_) {
    return None
  }
  match (self.status, self.request.rule.action) {
    (Pending, _) => Some(ApprovalRequired)
    (Uncertain, _) => Some(CheckReceipt)
    (Closed(Role(_, AskOwner(_, question))), _) => Some(Answer(question))
    (Closed(Role(_, CutScope(_))), _) =>
      Some(ActionItem("Review the scope of this run."))
    (Closed(Item(_)), CreateActionItem(template)) => Some(ActionItem(template))
    _ => None
  }
}

///|
/// A recovered result must identify the same kind of work as its request.
pub fn Request::accepts(self : Request, outcome : Outcome) -> Bool {
  match (self.rule.action, outcome) {
    (DraftImprovement(revision), Draft(_)) => revision == self.rule.revision
    (RunCheck(_), Check(_, _)) | (OpenIssue(_, _), Issue(_, _)) => true
    (EnlistAgent(role), Role(_, _)) => role.text == "delivery-manager"
    (EnlistAgent(role), Agent(_)) => role.text != "delivery-manager"
    (CreateActionItem(_), Item(id)) => id == self.id
    (_, Failed(_) | Unavailable | Forbidden | InvalidResponse | Obsolete) =>
      true
    _ => false
  }
}

///|
/// The journal event that first bound a set of rules. Shared subscriptions
/// keep their original membership while at least one rule remains unchanged.
#derive(Eq, Debug)
pub struct Origin {
  generation : Int64
  rules : ReadOnlyArray[Rule]
}

///|
/// Identify uninterrupted membership even when an earlier revision returns.
pub fn Snapshot::origin(self : Snapshot, id : Reference) -> Origin? {
  for i, rule in self.rules {
    if rule.id == id {
      return Some(self.origins[i])
    }
  }
  None
}
