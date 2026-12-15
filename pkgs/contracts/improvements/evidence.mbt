///|
/// Invalid evidence, incompatible replay or a missing inclusive sequence range.
#derive(Eq, Debug)
pub(all) suberror EvidenceError {
  InvalidReference
  EmptyFeedback
  InvalidObservation
  Conflict
  MissingRange(Int64, Int64)
}

///|
/// An opaque source identifier, never a path or a command.
#derive(Eq, Hash, Debug)
pub struct Reference {
  text : String
}

///|
/// Accept a nonblank opaque reference without control characters.
pub fn Reference::Reference(text : String) -> Reference raise EvidenceError {
  guard !text.trim().is_empty() else { raise InvalidReference }
  for c in text {
    guard c >= ' ' && c != '\u007f' else { raise InvalidReference }
  }
  { text, }
}

///|
/// Encode Reference for the evidence journal.
pub impl ToJson for Reference with fn to_json(self) {
  Json::string(self.text)
}

///|
/// Decode Reference and reject malformed values.
pub impl @json.FromJson for Reference with fn from_json(json, path) {
  let value : String = @json.from_json(json, path~)
  Reference(value) catch {
    _ => raise path.error("invalid evidence reference")
  }
}

///|
/// Issuer and subject of the verified person who contributed feedback.
#derive(Eq, Hash, Debug, ToJson, FromJson)
pub(all) struct Author {
  issuer : Reference
  subject : Reference
}

///|
/// A step in a specific run and stage.
#derive(Eq, Hash, Debug, ToJson, FromJson)
pub(all) struct Step {
  run : @app.LiveRunId
  stage : @app.WireStageId
  step : @app.WireStepId
}

///|
/// The scope of the reported work, including feedback without a run.
#derive(Eq, Debug, Hash)
pub(all) enum Subject {
  Run(@app.LiveRunId)
  Step(Step)
  Product(@app.RunProductRef)
  Work(@app.WorkItemRef)
}

///|
/// Encode Subject for the evidence journal.
pub impl ToJson for Subject with fn to_json(self) {
  match self {
    Run(x) => { "Run": ToJson::to_json(x) }
    Step(x) => { "Step": ToJson::to_json(x) }
    Product(x) => { "Product": ToJson::to_json(x) }
    Work(x) => { "Work": ToJson::to_json(x) }
  }
}

///|
/// Decode Subject and reject malformed values.
pub impl @json.FromJson for Subject with fn from_json(json, path) {
  match json {
    Object(m) if m.length() == 1 && m.get("Run") is Some(x) =>
      Run(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Step") is Some(x) =>
      Step(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Product") is Some(x) =>
      Product(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Work") is Some(x) =>
      Work(@json.from_json(x, path~))
    _ => raise path.error("invalid Subject")
  }
}

///|
/// The adapter or verified author that owns the occurrence identifier.
#derive(Eq, Debug, Hash)
pub(all) enum Source {
  RunLog
  Delivery(Reference)
  Automation(Reference)
  Ci(Reference)
  Person(Author)
}

///|
/// Encode Source for the evidence journal.
pub impl ToJson for Source with fn to_json(self) {
  match self {
    RunLog => "RunLog"
    Delivery(x) => { "Delivery": ToJson::to_json(x) }
    Automation(x) => { "Automation": ToJson::to_json(x) }
    Ci(x) => { "Ci": ToJson::to_json(x) }
    Person(x) => { "Person": ToJson::to_json(x) }
  }
}

///|
/// Decode Source and reject malformed values.
pub impl @json.FromJson for Source with fn from_json(json, path) {
  match json {
    String("RunLog") => RunLog
    Object(m) if m.length() == 1 && m.get("Delivery") is Some(x) =>
      Delivery(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Automation") is Some(x) =>
      Automation(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Ci") is Some(x) =>
      Ci(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Person") is Some(x) =>
      Person(@json.from_json(x, path~))
    _ => raise path.error("invalid Source")
  }
}

///|
/// The external attempt, independent of which adapter reported it.
#derive(Eq, Hash, Debug, ToJson, FromJson)
pub(all) struct Attempt {
  provider : Reference
  repository : Reference
  check : Reference
  attempt : Reference
}

///|
/// One observed check result. Absent identity excludes it from attempt counts.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Check {
  attempt : Attempt?
  passed : Bool
}

///|
/// The trial context captured by a provider when work starts.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Attribution {
  trial : Reference
  participant : @app.LiveRunId
  phase : Reference
  action : Reference
}

///|
/// Text and protected references submitted by a person.
#derive(Eq, Debug, ToJson)
pub struct Feedback {
  text : String
  supporting : ReadOnlyArray[Reference]
}

///|
/// Reject blank feedback before storing it or attributing it to a person.
pub fn Feedback::Feedback(
  text : String,
  supporting~ : ReadOnlyArray[Reference] = [],
) -> Feedback raise EvidenceError {
  guard !text.trim().is_empty() else { raise EmptyFeedback }
  { text, supporting, }
}

///|
/// The budget that a delivery crossed.
#derive(Eq, Debug)
pub(all) enum BudgetKind {
  Commits
  RequirementLines
}

///|
/// Encode BudgetKind for the evidence journal.
pub impl ToJson for BudgetKind with fn to_json(self) {
  match self {
    Commits => "Commits"
    RequirementLines => "RequirementLines"
  }
}

///|
/// Decode BudgetKind and reject malformed values.
pub impl @json.FromJson for BudgetKind with fn from_json(json, path) {
  match json {
    String("Commits") => Commits
    String("RequirementLines") => RequirementLines
    _ => raise path.error("invalid BudgetKind")
  }
}

///|
/// The decision only. The cited session retains the reasoning.
#derive(Eq, Debug)
pub(all) enum ReviewVerdict {
  Continue
  CutScope
  AskOwner
}

///|
/// Encode ReviewVerdict for the evidence journal.
pub impl ToJson for ReviewVerdict with fn to_json(self) {
  match self {
    Continue => "Continue"
    CutScope => "CutScope"
    AskOwner => "AskOwner"
  }
}

///|
/// Decode ReviewVerdict and reject malformed values.
pub impl @json.FromJson for ReviewVerdict with fn from_json(json, path) {
  match json {
    String("Continue") => Continue
    String("CutScope") => CutScope
    String("AskOwner") => AskOwner
    _ => raise path.error("invalid ReviewVerdict")
  }
}

///|
/// Aggregate pull request state, independent of individual attempts.
#derive(Eq, Debug)
pub(all) enum CheckState {
  Pending
  Passed
  Failed
  Cancelled
  Skipped
}

///|
/// Encode CheckState for the evidence journal.
pub impl ToJson for CheckState with fn to_json(self) {
  match self {
    Pending => "Pending"
    Passed => "Passed"
    Failed => "Failed"
    Cancelled => "Cancelled"
    Skipped => "Skipped"
  }
}

///|
/// Decode CheckState and reject malformed values.
pub impl @json.FromJson for CheckState with fn from_json(json, path) {
  match json {
    String("Pending") => Pending
    String("Passed") => Passed
    String("Failed") => Failed
    String("Cancelled") => Cancelled
    String("Skipped") => Skipped
    _ => raise path.error("invalid CheckState")
  }
}

///|
/// Outcome of an action without a check or a role verdict.
#derive(Eq, Debug)
pub(all) enum ActionResult {
  Agent
  Item
  Issue
  Draft
  Failed
  Unavailable
  Forbidden
  Obsolete
  InvalidResponse
}

///|
/// Encode ActionResult for the evidence journal.
pub impl ToJson for ActionResult with fn to_json(self) {
  match self {
    Agent => "Agent"
    Item => "Item"
    Issue => "Issue"
    Draft => "Draft"
    Failed => "Failed"
    Unavailable => "Unavailable"
    Forbidden => "Forbidden"
    Obsolete => "Obsolete"
    InvalidResponse => "InvalidResponse"
  }
}

///|
/// Decode ActionResult and reject malformed values.
pub impl @json.FromJson for ActionResult with fn from_json(json, path) {
  match json {
    String("Agent") => Agent
    String("Item") => Item
    String("Issue") => Issue
    String("Draft") => Draft
    String("Failed") => Failed
    String("Unavailable") => Unavailable
    String("Forbidden") => Forbidden
    String("Obsolete") => Obsolete
    String("InvalidResponse") => InvalidResponse
    _ => raise path.error("invalid ActionResult")
  }
}

///|
/// One recorded result with no embedded log content.
#derive(Eq, Debug)
pub(all) enum Fact {
  Started(@app.WireStageId)
  Advanced(@app.WireStageId)
  PolicyNarrowed
  Recorded(@app.StepExecutionOutcome)
  Blocked
  Resolved
  Completed
  Cancelled
  Health(@app.RunHealth)
  Budget(BudgetKind)
  Verdict(ReviewVerdict)
  Check(Check)
  ChecksChanged(CheckState)
  Outcome(ActionResult)
  Reported(Feedback)
}

///|
/// Encode Fact for the evidence journal.
pub impl ToJson for Fact with fn to_json(self) {
  match self {
    Started(x) => { "Started": ToJson::to_json(x) }
    Advanced(x) => { "Advanced": ToJson::to_json(x) }
    PolicyNarrowed => "PolicyNarrowed"
    Recorded(x) => { "Recorded": ToJson::to_json(x) }
    Blocked => "Blocked"
    Resolved => "Resolved"
    Completed => "Completed"
    Cancelled => "Cancelled"
    Health(x) => { "Health": ToJson::to_json(x) }
    Budget(x) => { "Budget": ToJson::to_json(x) }
    Verdict(x) => { "Verdict": ToJson::to_json(x) }
    Check(x) => { "Check": ToJson::to_json(x) }
    ChecksChanged(x) => { "ChecksChanged": ToJson::to_json(x) }
    Outcome(x) => { "Outcome": ToJson::to_json(x) }
    Reported(x) => { "Reported": ToJson::to_json(x) }
  }
}

///|
/// Decode Fact and reject malformed values.
pub impl @json.FromJson for Fact with fn from_json(json, path) {
  match json {
    Object(m) if m.length() == 1 && m.get("Started") is Some(x) =>
      Started(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Advanced") is Some(x) =>
      Advanced(@json.from_json(x, path~))
    String("PolicyNarrowed") => PolicyNarrowed
    Object(m) if m.length() == 1 && m.get("Recorded") is Some(x) =>
      Recorded(@json.from_json(x, path~))
    String("Blocked") => Blocked
    String("Resolved") => Resolved
    String("Completed") => Completed
    String("Cancelled") => Cancelled
    Object(m) if m.length() == 1 && m.get("Health") is Some(x) =>
      Health(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Budget") is Some(x) =>
      Budget(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Verdict") is Some(x) =>
      Verdict(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Check") is Some(x) =>
      Check(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("ChecksChanged") is Some(x) =>
      ChecksChanged(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Outcome") is Some(x) =>
      Outcome(@json.from_json(x, path~))
    Object(m) if m.length() == 1 && m.get("Reported") is Some(x) =>
      Reported(@json.from_json(x, path~))
    _ => raise path.error("invalid Fact")
  }
}

///|
/// Stable identity for replay within the project, source and subject.
#derive(Eq, Hash, Debug, ToJson, FromJson)
pub(all) struct Key {
  project : @app.ProjectId
  source : Source
  subject : Subject
  occurrence : Reference
}

///|
/// Decode Feedback and reject malformed values.
pub impl @json.FromJson for Feedback with fn from_json(json, path) {
  guard json is { "text": t, "supporting": s, .. } else {
    raise path.error("invalid feedback")
  }
  let text : String = @json.from_json(t, path~)
  let refs : Array[Reference] = @json.from_json(s, path~)
  Feedback(text, supporting=ReadOnlyArray::from_array(refs)) catch {
    _ => raise path.error("invalid feedback")
  }
}

///|
/// Wire record. Parse it with Observation before use, including during replay.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Record {
  key : Key
  at : @app.UnixMillis
  evidence : Reference
  fact : Fact
  trial : Attribution?
}
