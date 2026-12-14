///|
/// A single append commits one transition. Evaluation uses the saved clock and
/// the preceding events only. A change to these semantics needs a new schema.
#derive(Debug, Eq)
pub(all) enum Event {
  Promotion(PromotionEvent)
  Trial(TrialEvent)
  Recorded(@app.UnixMillis, Event)
  Bound(@app.LiveRunId, Reference, Int64, ReadOnlyArray[Rule])
  BoundLive(@app.LiveRunId, Reference, Int64, ReadOnlyArray[Rule])
  Advanced(@app.LiveRunId, Int64, Life)
  Changed(
    @app.LiveRunId,
    Adoption,
    ReadOnlyArray[Rule],
    Reference,
    @app.UnixMillis,
  )
  Controlled(Scope, Bool, Reference)
  Received(Observation, ReadOnlyArray[Recipient])
  Evaluated(Reference, @app.UnixMillis)
  Assessed(Evidence)
  Saving(SaveIntent)
  Saved(@app.RevisionId)
  Commanded(Receipt, ControlEffect)
  GrantChanged(GrantChange)
  ConsentChanged(ConsentRecord)
  Decided(Reference, Decision)
  Lost(Reference)
  Finished(Reference, Outcome, ReadOnlyArray[Write])
  RetrySafe(Reference, Reference)
  Responded(Reference, Reference, @app.TriggerAnswer)
  Resolved(Reference, Reference)
}

///|
/// Current evidence from the decision port. Only Allow starts work.
#derive(Debug, Eq)
pub(all) enum Decision {
  Allow(Reference)
  Wait(Reference)
  Deny(Reference)
  Unavailable
  Obsolete
}

///|
/// Indexes are private and rebuilt by replay. No caller can mutate a prior view.
pub struct Ledger {
  priv batches : Map[@app.RevisionId, PromotionBatch]
  priv proofs : Map[@app.RevisionId, MergeReceipt]
  priv transitions : Map[(@app.RevisionId, @app.LiveRunId), Transition]
  priv definitions : Map[@app.LiveRunId, PromotionSource]
  priv trials : Map[@app.RevisionId, TrialState]
  priv active : Map[@app.LiveRunId, TrialTag]
  priv members : Map[
    (@app.RevisionId, @app.LiveRunId),
    (Participation, @app.UnixMillis),
  ]
  priv mut boundary : @app.UnixMillis?
  priv tags : Map[Reference, TrialTag]
  priv remedies : Map[Reference, Remedy]
  priv conflicts : Set[Reference]
  priv late : Set[Reference]
  priv answers : Map[Reference, @app.TriggerAnswer]
  priv saves : Map[@app.RevisionId, (SaveIntent, Bool)]
  priv receipts : Map[@app.RevisionId, Receipt]
  priv grants : Map[@app.RevisionId, Grant?]
  priv audit_log : Array[AuditStep]
  priv grant_log : Array[GrantChange]
  priv consents : Map[Reference, ConsentRecord]
  priv runs : Map[@app.LiveRunId, Snapshot]
  priv starts : Map[@app.LiveRunId, (Reference, ReadOnlyArray[Rule])]
  priv stops : Map[Scope, Bool]
  priv keys : Map[(@app.LiveRunId, Reference, Reference, Reference), Reference]
  priv work : Map[Reference, Request]
  priv attempts : Map[Reference, Attempt]
}

///|
/// Return each bound run once in original journal order.
pub fn Ledger::snapshots(self : Ledger) -> ReadOnlyArray[Snapshot] {
  ReadOnlyArray::from_array(self.runs.values().collect())
}

///|
/// Find the current set, including adoptions, without reading any pack.
pub fn Ledger::current(self : Ledger, run : @app.LiveRunId) -> Snapshot? {
  self.runs.get(run)
}

///|
/// Get the latest disposition of every evaluated recipient in admission order.
pub fn Ledger::history(self : Ledger) -> ReadOnlyArray[Attempt] {
  ReadOnlyArray::from_array(self.attempts.values().collect())
}

///|
/// Look up a durable request.
pub fn Ledger::attempt(self : Ledger, id : Reference) -> Attempt? {
  self.attempts.get(id)
}

///|
/// Check the stable workflow and rule scope across all runs and revisions.
pub fn Ledger::paused(self : Ledger, scope : Scope) -> Bool {
  self.stops.get(scope) == Some(true)
}

///|
/// Include durable handoffs even before reservation. A request for an
/// older binding is already obsolete and cannot be affected again.
pub fn Ledger::awaiting_reservation(
  self : Ledger,
  run : @app.LiveRunId,
  id : Reference,
) -> ReadOnlyArray[Reference] {
  ReadOnlyArray::from_array(
    self.work
    .values()
    .filter(r => r.run == run && r.rule.id == id && self.relevant(r))
    .map(r => r.id)
    .collect(),
  )
}

///|
/// Find work that still needs evaluation, including work recovered after restart.
pub fn Ledger::next(self : Ledger) -> Request? {
  self.work.values().next()
}

///|
fn distinct(rules : ReadOnlyArray[Rule]) -> Unit raise ExecutionError {
  let seen = Map([])
  for rule in rules {
    if seen.contains(rule.id) {
      raise DuplicateRule(rule.id)
    }
    seen[rule.id] = ()
  }
}

///|
/// A replay of a confirmed start must not undo a later adoption.
pub fn Ledger::bind(
  self : Ledger,
  run : @app.LiveRunId,
  workflow : Reference,
  version : Int64,
  snapshot : StartSnapshot,
) -> Event? raise ExecutionError {
  guard version > 0L else { raise InvalidVersion }
  let rules : ReadOnlyArray[Rule] = match snapshot {
    Missing => raise MissingSnapshot(run)
    Legacy => []
    Confirmed(rules) | Live(rules) => rules
  }
  distinct(rules)
  match self.starts.get(run) {
    None if snapshot is Live(_) =>
      Some(BoundLive(run, workflow, version, rules))
    None => Some(Bound(run, workflow, version, rules))
    Some(old) if old == (workflow, rules) &&
      self.current(run) is Some(current) &&
      current.live == (snapshot is Live(_)) => None
    Some(_) => raise ConflictingStart
  }
}

///|
/// Refuse stale previews independently. Compare both the live and rule versions.
pub fn Ledger::adoption(
  self : Ledger,
  preview : Preview,
  candidate : ReadOnlyArray[Rule],
  permitted : Bool,
) -> Adoption raise ExecutionError {
  distinct(candidate)
  if !permitted || self.participation(preview.before.run) is Some(_) {
    return Refused
  }
  if self.current(preview.before.run) != Some(preview.before) ||
    preview.before.life != Active ||
    preview.after != candidate {
    return Stale
  }
  Adopted
}

///|
fn Snapshot::lookup(
  self : Snapshot,
  id : Reference,
  revision : Reference,
) -> Rule? {
  for rule in self.rules {
    if rule.id == id && rule.revision == revision {
      return Some(rule)
    }
  }
  None
}

///|
/// Return the original request on explicit evaluation or duplicate delivery.
pub fn Ledger::lookup(
  self : Ledger,
  r : Recipient,
  occurrence : Reference,
) -> Reference? {
  self.keys.get((r.run, r.rule, r.revision, occurrence))
}

///|
/// Check all recipients before acknowledging the shared source checkpoint.
pub fn Ledger::handoff(
  self : Ledger,
  obs : Observation,
  recipients : ReadOnlyArray[Recipient],
) -> Event? raise ExecutionError {
  let fresh = []
  let seen = Map([])
  for r in recipients {
    let key = (r.run, r.rule, r.revision, obs.occurrence)
    if self.keys.contains(key) || seen.contains(key) {
      continue
    }
    guard self.current(r.run) is Some(set) &&
      set.lookup(r.rule, r.revision) is Some(rule) &&
      rule.source == r.source else {
      raise InvalidRecipient
    }
    seen[key] = ()
    fresh.push(r)
  }
  if fresh.is_empty() {
    None
  } else {
    Some(Received(obs, ReadOnlyArray::from_array(fresh)))
  }
}

///|
/// Scope is stable even when a rule changes revision.
pub fn Request::scope(self : Request) -> Scope {
  { workflow: self.workflow, rule: self.rule.id, }
}

///|
/// Recheck the pinned definition and the lifecycle before starting work.
pub fn Ledger::relevant(self : Ledger, req : Request) -> Bool {
  guard self.trial_current(req.id) else { return false }
  guard self.current(req.run) is Some(set) else { return false }
  set.origin(req.rule.id) is Some(origin) &&
  origin.generation == req.binding_generation &&
  set.life == req.observation.event &&
  set.lookup(req.rule.id, req.rule.revision) == Some(req.rule)
}

///|
fn Ledger::ancestors(self : Ledger, cause : Cause) -> ReadOnlyArray[Scope]? {
  let mut parent : Attempt? = None
  match cause {
    Independent => return Some([])
    FromAttempt(id) => parent = self.attempt(id)
    Write(artifact, fingerprint) =>
      for prior in self.attempts.values() {
        if prior.writes.contains({ artifact, fingerprint, }) {
          parent = Some(prior)
        }
      }
  }
  guard parent is Some(prior) else { return None }
  let chain = prior.ancestors[:].to_owned()
  chain.push(prior.request.scope())
  Some(ReadOnlyArray::from_array(chain))
}

///|
fn Ledger::evaluate(
  self : Ledger,
  req : Request,
  at : @app.UnixMillis,
  chain : ReadOnlyArray[Scope]?,
) -> Status raise ExecutionError {
  guard self.trial_current(req.id) else { return Suppressed(Replaced) }
  guard self.current(req.run) is Some(set) &&
    set.origin(req.rule.id) is Some(origin) &&
    origin.generation == req.binding_generation &&
    set.lookup(req.rule.id, req.rule.revision) == Some(req.rule) else {
    return Suppressed(Replaced)
  }
  if set.life != req.observation.event {
    return Suppressed(Inactive)
  }
  if req.conditions != Match {
    return Suppressed(Condition(req.conditions))
  }
  if req.rule.policy == Prohibited {
    return Suppressed(Prohibited)
  }
  if chain is Some(ancestors) {
    if ancestors.contains(req.scope()) {
      return Suppressed(Loop)
    }
    if ancestors.length() >= 8 {
      return Suppressed(DepthLimit)
    }
  } else if req.observation.cause is FromAttempt(_) {
    return Suppressed(Suspended)
  }
  let mut unknown = 0
  for prior in self.attempts.values() {
    if prior.request.scope() != req.scope() {
      continue
    }
    if chain is None &&
      prior.ancestors.is_empty() &&
      prior.request.observation.cause is Write(_, _) {
      if prior.status is Suppressed(Suspended) {
        return Suppressed(Suspended)
      }
      if at.to_int64() - prior.admitted.to_int64() < 60000L {
        unknown += 1
      }
    }
    if prior.request.run != req.run ||
      prior.status is Suppressed(_) ||
      self.tags.get(prior.request.id) != self.tags.get(req.id) {
      continue
    }
    let last = prior.request.observation.observed.to_int64()
    let end = if req.rule.cooldown_ms > 9223372036854775807L - last {
      9223372036854775807L
    } else {
      last + req.rule.cooldown_ms
    }
    if req.rule.cooldown_ms > 0 && req.observation.observed.to_int64() < end {
      let next = @app.UnixMillis(end) catch { _ => raise InvalidVersion }
      return Suppressed(Cooldown(next))
    }
  }
  if unknown >= 3 {
    return Suppressed(Suspended)
  }
  if req.rule.policy == Approval {
    Pending
  } else {
    Reserved
  }
}

///|
fn Ledger::invalidate(self : Ledger, set : Snapshot) -> Unit {
  self.runs[set.run] = set
  for id, attempt in self.attempts {
    if attempt.request.run == set.run &&
      attempt.status is (Reserved | Pending) &&
      !self.relevant(attempt.request) {
      self.attempts[id] = { ..attempt, status: Closed(Obsolete), }
    }
  }
}

///|
fn Ledger::require_attempt(
  self : Ledger,
  id : Reference,
) -> Attempt raise ExecutionError {
  guard self.attempt(id) is Some(attempt) else { raise InvalidTransition }
  attempt
}

///|
fn Ledger::apply(
  self : Ledger,
  event : Event,
  sequence : Int64,
) -> Unit raise ExecutionError {
  match event {
    Recorded(at, change) => {
      guard change is Advanced(_, _, Completed | Cancelled) else {
        raise InvalidTransition
      }
      self.boundary = Some(at)
      self.apply(change, sequence)
      self.boundary = None
    }
    Trial(change) => self.apply_trial(change, sequence)
    Promotion(change) => self.apply_promotion(change, sequence)
    Bound(run, workflow, version, rules)
    | BoundLive(run, workflow, version, rules) => {
      guard self.bind(run, workflow, version, Confirmed(rules)) is Some(_) else {
        raise ConflictingStart
      }
      self.starts[run] = (workflow, rules)
      self.runs[run] = {
        live: event is BoundLive(_, _, _, _),
        run,
        workflow,
        version,
        rules,
        life: Active,
        generation: sequence,
        baselines: rules.map(r => (r.id, 1L, None)),
        origins: rules.map(_ => Origin::{ generation: sequence, rules, }),
      }
    }
    Advanced(run, version, life) => {
      guard self.current(run) is Some(set) &&
        version > set.version &&
        set.life == Active else {
        raise InvalidVersion
      }
      if life != Active && self.participation(run) is Some(tag) {
        self.restore(tag, Finished, None, sequence)
      }
      guard self.current(run) is Some(current) else { raise InvalidTransition }
      self.invalidate({ ..current, version, life, })
    }
    Changed(run, Adopted, rules, _, at) => {
      guard self.participation(run) is None else { raise InvalidTransition }
      guard self.current(run) is Some(set) && set.life == Active else {
        raise InvalidTransition
      }
      self.replace(set, rules, at, sequence)
    }
    Changed(_, _, _, _, _) => ()
    Controlled(scope, pause, _) => self.stops[scope] = pause
    Received(obs, recipients) =>
      for index, r in recipients {
        guard self.current(r.run) is Some(set) &&
          set.lookup(r.rule, r.revision) is Some(rule) &&
          rule.source == r.source &&
          self.lookup(r, obs.occurrence) is None else {
          raise InvalidRecipient
        }
        let id = Reference("trigger-\{sequence}-\{index}")
        self.tag_request(id, r.run, rule, obs)
        self.keys[(r.run, r.rule, r.revision, obs.occurrence)] = id
        guard set.origin(rule.id) is Some(origin) else {
          raise InvalidRecipient
        }
        self.work[id] = {
          binding_generation: origin.generation,
          id,
          workflow: set.workflow,
          run: r.run,
          rule,
          observation: obs,
          conditions: r.conditions,
        }
      }
    Evaluated(id, at) => {
      guard self.work.get(id) is Some(request) else { raise InvalidTransition }
      let chain = self.ancestors(request.observation.cause)
      let status = self.evaluate(request, at, chain)
      self.attempts[id] = {
        request,
        status,
        generation: 0L,
        admitted: at,
        ancestors: chain.unwrap_or([]),
        writes: [],
        decision: None,
        resolution: None,
      }
      self.work.remove(id)
    }
    Assessed(record) => self.apply_evidence(record, sequence)
    Saving(intent) => {
      guard !self.receipts.contains(intent.key) &&
        !self.saves.contains(intent.key) else {
        raise InvalidTransition
      }
      self.saves[intent.key] = (intent, false)
    }
    Saved(key) => {
      guard self.saves.get(key) is Some((intent, false)) else {
        raise InvalidTransition
      }
      self.saves[key] = (intent, true)
    }
    Commanded(receipt, effect) => {
      guard !self.receipts.contains(receipt.key) &&
        !self.saves.contains(receipt.key) else {
        raise InvalidTransition
      }
      self.apply(effect.event(), sequence)
      self.receipts[receipt.key] = receipt
    }
    GrantChanged(change) => self.change_grant(change)
    ConsentChanged(record) => self.record_consent(record, sequence)
    Decided(id, decision) => {
      if decision is (Allow(_) | Wait(_)) && self.consents.contains(id) {
        raise InvalidTransition
      }
      self.apply_decision(id, decision, sequence)
    }
    Lost(id) => {
      let prev = self.require_attempt(id)
      guard prev.status == Started else { raise InvalidTransition }
      self.attempts[id] = { ..prev, status: Uncertain, }
    }
    Finished(id, outcome, writes) => {
      let prev = self.require_attempt(id)
      if self.tags.contains(id) && !self.trial_current(id) {
        self.late.insert(id)
      }
      guard prev.status is (Started | Uncertain) &&
        prev.request.accepts(outcome) else {
        raise InvalidTransition
      }
      self.attempts[id] = { ..prev, status: Closed(outcome), writes, }
      if !writes.is_empty() {
        self.attribute_writes(id, writes)
      }
    }
    RetrySafe(id, _) => {
      let prev = self.require_attempt(id)
      guard prev.status == Uncertain else { raise InvalidTransition }
      let status : Status = if self.relevant(prev.request) {
        Reserved
      } else {
        Closed(Obsolete)
      }
      // A verified retry needs a new decision. Preserve the spent review
      // in the ordered log, but retire it from the current request.
      self.consents.remove(id)
      self.attempts[id] = { ..prev, status, decision: None, }
    }
    Responded(id, resolution, answer) => {
      self.apply(Resolved(id, resolution), sequence)
      self.answers[id] = answer
    }
    Resolved(id, resolution) => {
      let prev = self.require_attempt(id)
      guard prev.resolution is None &&
        prev.status is Closed(Item(_) | Role(_, AskOwner(_, _) | CutScope(_))) else {
        raise InvalidTransition
      }
      self.attempts[id] = { ..prev, resolution: Some(resolution), }
    }
  }
}

///|
/// Rebuild all indexes from the ordered project stream. Reject invalid transitions.
pub fn replay(events : ArrayView[Event]) -> Ledger raise ExecutionError {
  let view : Ledger = {
    batches: Map([]),
    proofs: Map([]),
    transitions: Map([]),
    definitions: Map([]),
    trials: Map([]),
    active: Map([]),
    members: Map([]),
    boundary: None,
    tags: Map([]),
    remedies: Map([]),
    conflicts: Set([]),
    late: Set([]),
    answers: Map([]),
    saves: Map([]),
    receipts: Map([]),
    grants: Map([]),
    audit_log: [],
    grant_log: [],
    consents: Map([]),
    runs: Map([]),
    starts: Map([]),
    stops: Map([]),
    keys: Map([]),
    work: Map([]),
    attempts: Map([]),
  }
  for index, event in events {
    view.apply(event, index.to_int64() + 1L)
  }
  view
}

///|
/// A provider may still be reporting the write seen by a file source.
pub fn Ledger::awaiting_writer(self : Ledger, request : Request) -> Bool {
  request.observation.cause is Write(_, _) &&
  self.attempts
  .values()
  .any(a => {
    (
      a.status is Started ||
      (a.status is Uncertain && self.tags.contains(a.request.id))
    ) &&
    a.request.rule.action is (RunCheck(_) | EnlistAgent(_)) &&
    a.request.id != request.id
  })
}

///|
/// The receipt can follow the file observation. Reconstruct the causal chain
/// of queued work at that point, before any subsequent start decision.
fn Ledger::attribute_writes(
  self : Ledger,
  parent : Reference,
  writes : ReadOnlyArray[Write],
) -> Unit {
  for id, req in self.work {
    if req.observation.cause is Write(artifact, fingerprint) &&
      writes.contains({ artifact, fingerprint, }) {
      self.inherit_tag(id, parent)
    }
  }
  for id, attempt in self.attempts {
    guard attempt.status is (Reserved | Pending) &&
      attempt.request.observation.cause is Write(artifact, fingerprint) &&
      writes.contains({ artifact, fingerprint, }) &&
      self.ancestors(attempt.request.observation.cause) is Some(chain) else {
      continue
    }
    self.inherit_tag(id, parent)
    let status = if !self.trial_current(id) {
      Suppressed(Replaced)
    } else if chain.contains(attempt.request.scope()) {
      Suppressed(Loop)
    } else if chain.length() >= 8 {
      Suppressed(DepthLimit)
    } else {
      attempt.status
    }
    self.attempts[id] = { ..attempt, status, ancestors: chain, }
  }
}

///|
fn Ledger::apply_decision(
  self : Ledger,
  id : Reference,
  decision : Decision,
  sequence : Int64,
) -> Unit raise ExecutionError {
  let prev = self.require_attempt(id)
  guard prev.status is (Reserved | Pending) else { raise InvalidTransition }
  let (status, evidence) : (Status, Reference?) = match decision {
    Allow(evidence_id) => {
      guard self.relevant(prev.request) && !self.paused(prev.request.scope()) else {
        raise InvalidTransition
      }
      (Started, Some(evidence_id))
    }
    Wait(evidence_id) => (Pending, Some(evidence_id))
    Deny(evidence_id) => (Closed(Forbidden), Some(evidence_id))
    Unavailable => (Closed(Unavailable), None)
    Obsolete => (Closed(Obsolete), None)
  }
  self.attempts[id] = {
    ..prev,
    status,
    decision: evidence,
    generation: if status == Started {
      sequence
    } else {
      prev.generation
    },
  }
}

///|
fn Ledger::replace(
  self : Ledger,
  set : Snapshot,
  rules : ReadOnlyArray[Rule],
  at : @app.UnixMillis,
  sequence : Int64,
  restart? : Reference,
) -> Unit raise ExecutionError {
  distinct(rules)
  let baselines = rules.map(r => {
    if Some(r.id) != restart &&
      set.lookup(r.id, r.revision) == Some(r) &&
      set.baseline(r.id) is Some(base) {
      (r.id, base, set.adopted_at(r.id))
    } else {
      guard set.version < 9223372036854775807L else { raise InvalidVersion }
      (r.id, set.version + 1L, Some(at))
    }
  })
  let introduced = rules
    .iter()
    .filter(r => {
      Some(r.id) == restart || set.lookup(r.id, r.revision) != Some(r)
    })
    .collect()
  let origin : Origin = {
    generation: sequence,
    rules: ReadOnlyArray::from_array(introduced),
  }
  let origins = rules.map(r => {
    if Some(r.id) != restart &&
      set.lookup(r.id, r.revision) == Some(r) &&
      set.origin(r.id) is Some(prior) {
      prior
    } else {
      origin
    }
  })
  self.invalidate({ ..set, rules, generation: sequence, baselines, origins, })
}
