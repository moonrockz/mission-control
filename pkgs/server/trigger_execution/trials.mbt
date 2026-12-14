///|
/// The approved window never slides on recovery. All times use the host clock.
#derive(Eq, Debug, ToJson)
pub struct TrialWindow {
  start : @app.UnixMillis
  duration_ms : Int64
  end : @app.UnixMillis
}

///|
/// Check both absolute timestamps against the duration selected by the owner.
pub fn TrialWindow::TrialWindow(
  start~ : @app.UnixMillis,
  end~ : @app.UnixMillis,
  duration_ms~ : Int64,
) -> TrialWindow raise ExecutionError {
  guard duration_ms > 0 && end.to_int64() - start.to_int64() == duration_ms else {
    raise InvalidVersion
  }
  { start, end, duration_ms, }
}

///|
#derive(FromJson)
priv struct SavedWindow {
  start : @app.UnixMillis
  duration_ms : Int64
  end : @app.UnixMillis
}

///|
pub impl @json.FromJson for TrialWindow with fn from_json(json, path) {
  let raw : SavedWindow = @json.from_json(json, path~)
  TrialWindow(start=raw.start, end=raw.end, duration_ms=raw.duration_ms) catch {
    _ => raise path.error("invalid trial interval")
  }
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum TrialLayer {
  Preset
  PolicyRoot
  Workspace
}

///|
/// Identity of the plan and its accepted inputs at the approval boundary.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TrialTerms {
  project : @app.ProjectId
  plan : @app.LiveRunId
  version : Int64
  content : @app.RevisionId
  owner : @evidence.Author
  window : TrialWindow
  sampled : @app.UnixMillis
  replaces : @app.RevisionId?
}

///|
/// Exact live and execution versions and the source of the approved rule.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Participant {
  run : @app.LiveRunId
  version : Int64
  generation : Int64
  workflow : @app.WorkflowDigest
  layer : TrialLayer
  source : String
  since : @app.UnixMillis
  active_ms : Int64
}

///|
/// The baseline counts admitted check requests. Completed checks establish coverage.
#derive(Eq, Debug)
pub(all) struct TrialPin {
  participant : Participant
  original : Rule
  temporary : Rule
  requests : ReadOnlyArray[Reference]
  completed : ReadOnlyArray[Reference]
}

///|
/// A selection is committed in full or not at all.
#derive(Eq, Debug)
pub(all) struct TrialSelection {
  terms : TrialTerms
  pins : ReadOnlyArray[TrialPin]
}

///|
/// Terminal reasons remain visible after restoration.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum TrialStop {
  Expired
  Cancelled(@evidence.Author)
  Invalidated
  Replaced(@app.RevisionId)
  Finished
}

///|
#derive(Eq, Debug)
pub(all) enum Participation {
  Active
  Restored
  Finished
  Promoted
}

///|
#derive(Eq, Debug)
pub(all) struct TrialTag {
  trial : @app.RevisionId
  participant : @app.LiveRunId
}

///|
/// An immutable view at this journal position.
#derive(Eq, Debug)
pub struct TrialState {
  id : @app.RevisionId
  selection : TrialSelection
  approved : @app.UnixMillis
  activated : @app.UnixMillis?
  stopped : (TrialStop, @app.UnixMillis)?
}

///|
/// A remedy can only close the single issue identified by its opening receipt.
#derive(Eq, Debug)
pub(all) struct CloseIssue {
  attempt : Reference
  repository : Reference
  issue : Reference
  receipt : Reference
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum RemedyStatus {
  Approved
  Declined
  Sending
  Revoked
  Unknown
  Closed(String)
}

///|
#derive(Eq, Debug)
pub struct Remedy {
  effect : CloseIssue
  owner : @evidence.Author
  status : RemedyStatus
}

///|
/// Only the application service can append these transitions to a project.
#derive(Eq, Debug)
pub(all) enum TrialEvent {
  Approve(@app.RevisionId, TrialSelection, @app.UnixMillis)
  Activate(@app.RevisionId, @app.UnixMillis)
  Stop(@app.RevisionId, TrialStop, @app.UnixMillis)
  Promote(TrialTag, Rule, @app.UnixMillis)
  Decide(CloseIssue, @evidence.Author, Bool)
  RemedyResult(Reference, RemedyStatus)
}

///|
pub fn Ledger::trials(self : Ledger) -> ReadOnlyArray[TrialState] {
  ReadOnlyArray::from_iter(self.trials.values())
}

///|
pub fn Ledger::trial(self : Ledger, id : @app.RevisionId) -> TrialState? {
  self.trials.get(id)
}

///|
pub fn Ledger::trial_for(self : Ledger, id : Reference) -> TrialTag? {
  self.tags.get(id)
}

///|
/// Journal order also distinguishes a completion in the same clock tick as a stop.
pub fn Ledger::late(self : Ledger, id : Reference) -> Bool {
  self.late.contains(id)
}

///|
pub fn Ledger::participant(
  self : Ledger,
  tag : TrialTag,
) -> (Participation, @app.UnixMillis)? {
  self.members.get((tag.trial, tag.participant))
}

///|
pub fn Ledger::participation(self : Ledger, run : @app.LiveRunId) -> TrialTag? {
  self.active.get(run)
}

///|
pub fn Ledger::remedy(self : Ledger, id : Reference) -> Remedy? {
  self.remedies.get(id)
}

///|
pub fn Ledger::effect(self : Ledger, id : Reference) -> CloseIssue? {
  guard self.tags.contains(id) &&
    self.attempt(id) is Some(a) &&
    a.status is Closed(Issue(issue, receipt)) &&
    a.request.rule.action is OpenIssue(repository, _) else {
    return None
  }
  Some({ attempt: id, repository, issue, receipt, })
}

///|
fn Ledger::trial_current(self : Ledger, id : Reference) -> Bool {
  if self.conflicts.contains(id) {
    return false
  }
  guard self.tags.get(id) is Some(tag) else { return true }
  self.participation(tag.participant) == Some(tag)
}

///|
/// Check again at the provider boundary, including after a backwards clock jump.
pub fn Ledger::within_window(
  self : Ledger,
  id : Reference,
  now : @app.UnixMillis,
) -> Bool {
  guard self.trial_current(id) else { return false }
  guard self.tags.get(id) is Some(tag) else { return true }
  guard self.trial(tag.trial) is Some(t) && t.activated is Some(at) else {
    return false
  }
  at <= now &&
  now < t.selection.terms.window.end &&
  t.stopped is None &&
  self.attempt(id) is Some(a) &&
  a.admitted <= now &&
  a.request.observation.observed <= now
}

///|
fn Ledger::inherit_tag(
  self : Ledger,
  id : Reference,
  parent : Reference,
) -> Unit {
  if self.conflicts.contains(parent) {
    self.conflicts.insert(id)
  }
  if self.tags.get(parent) is Some(tag) {
    if self.tags.get(id) is Some(existing) && existing != tag {
      self.conflicts.insert(id)
    } else {
      self.tags[id] = tag
    }
  }
}

///|
fn Ledger::tag_request(
  self : Ledger,
  id : Reference,
  run : @app.LiveRunId,
  rule : Rule,
  obs : Observation,
) -> Unit {
  if self.participation(run) is Some(tag) &&
    self.trial(tag.trial) is Some(t) &&
    t.selection.pins
    .iter()
    .any(p => p.participant.run == run && p.temporary == rule) {
    self.tags[id] = tag
    if t.activated is Some(at) &&
      (obs.observed < at || obs.observed >= t.selection.terms.window.end) {
      self.conflicts.insert(id)
    }
  }
  match obs.cause {
    Independent => ()
    FromAttempt(parent) => self.inherit_tag(id, parent)
    Write(artifact, fingerprint) =>
      for parent, prior in self.attempts {
        if prior.writes.contains({ artifact, fingerprint, }) {
          self.inherit_tag(id, parent)
        }
      }
  }
}

///|
/// Persist each elapsed deadline before reading or deciding anything else.
pub fn Ledger::expiry(self : Ledger, now : @app.UnixMillis) -> Event? {
  for id, trial in self.trials {
    let end = trial.selection.terms.window.end
    if trial.stopped is None && now >= end {
      return Some(Trial(Stop(id, Expired, end)))
    }
  }
  None
}

///|
fn Ledger::restore(
  self : Ledger,
  tag : TrialTag,
  state : Participation,
  promoted : Rule?,
  sequence : Int64,
) -> Unit raise ExecutionError {
  let run = tag.participant
  guard self.participation(run) == Some(tag) &&
    self.current(run) is Some(set) &&
    self.trial(tag.trial) is Some(t) &&
    t.selection.pins.iter().find_first(p => p.participant.run == run)
    is Some(pin) &&
    self.boundary is Some(at) else {
    raise InvalidTransition
  }
  let next = promoted.unwrap_or(pin.original)
  if state == Promoted && next != pin.temporary {
    raise InvalidTransition
  }
  guard next.id == pin.original.id && set.rules.contains(pin.temporary) else {
    raise InvalidTransition
  }
  self.active.remove(run)
  self.members[(tag.trial, run)] = (state, at)
  self.replace(
    set,
    set.rules.map(r => if r == pin.temporary { next } else { r }),
    at,
    sequence,
    restart=pin.temporary.id,
  )
  for key, attempt in self.attempts {
    if self.tags.get(key) == Some(tag) && attempt.status is (Reserved | Pending) {
      self.attempts[key] = { ..attempt, status: Closed(Obsolete), }
    }
  }
  if !self.active.values().any(v => v.trial == tag.trial) && t.stopped is None {
    self.trials[tag.trial] = { ..t, stopped: Some((Finished, at)), }
  }
}

///|
fn Ledger::stop(
  self : Ledger,
  id : @app.RevisionId,
  reason : TrialStop,
  at : @app.UnixMillis,
  sequence : Int64,
) -> Unit raise ExecutionError {
  guard self.trial(id) is Some(t) && t.stopped is None else {
    raise InvalidTransition
  }
  self.trials[id] = { ..t, stopped: Some((reason, at)), }
  self.boundary = Some(at)
  for pin in t.selection.pins {
    if self.participation(pin.participant.run) is Some(tag) && tag.trial == id {
      self.restore(tag, Restored, None, sequence)
    }
  }
}

///|
fn Ledger::apply_trial(
  self : Ledger,
  change : TrialEvent,
  sequence : Int64,
) -> Unit raise ExecutionError {
  match change {
    Approve(id, selection, at) => {
      let w = selection.terms.window
      guard !self.trials.contains(id) &&
        !selection.pins.is_empty() &&
        at < w.end &&
        selection.terms.sampled <= at else {
        raise InvalidTransition
      }
      let seen = Set([])
      for pin in selection.pins {
        let run = pin.participant.run
        guard !seen.contains(run) &&
          pin.temporary.id == pin.original.id &&
          pin.original != pin.temporary else {
          raise InvalidTransition
        }
        seen.insert(run)
      }
      self.trials[id] = {
        id,
        selection,
        approved: at,
        activated: None,
        stopped: None,
      }
      if at >= w.start {
        self.apply_trial(Activate(id, at), sequence)
      }
    }
    Activate(id, at) => {
      guard self.trial(id) is Some(t) &&
        t.activated is None &&
        t.stopped is None &&
        at >= t.approved &&
        at >= t.selection.terms.window.start &&
        at < t.selection.terms.window.end else {
        raise InvalidTransition
      }
      for pin in t.selection.pins {
        let p = pin.participant
        guard self.current(p.run) is Some(set) &&
          set.version == p.version &&
          set.generation == p.generation &&
          set.life == Active else {
          raise InvalidTransition
        }
      }
      if t.selection.terms.replaces is Some(old) {
        self.stop(old, Replaced(id), at, sequence)
      }
      self.trials[id] = { ..t, activated: Some(at), }
      for pin in t.selection.pins {
        let run = pin.participant.run
        guard self.current(run) is Some(set) &&
          !self.active.contains(run) &&
          set.rules.contains(pin.original) else {
          raise InvalidTransition
        }
        self.active[run] = { trial: id, participant: run, }
        self.members[(id, run)] = (Active, at)
        self.replace(
          set,
          set.rules.map(r => if r == pin.original { pin.temporary } else { r }),
          at,
          sequence,
        )
      }
    }
    Stop(id, reason, at) => self.stop(id, reason, at, sequence)
    Promote(tag, rule, at) => {
      guard self.trial(tag.trial) is Some(t) &&
        t.activated is Some(start) &&
        at >= start &&
        at < t.selection.terms.window.end else {
        raise InvalidTransition
      }
      self.boundary = Some(at)
      self.restore(tag, Promoted, Some(rule), sequence)
    }
    Decide(effect, owner, allow) => {
      let id = effect.attempt
      guard self.effect(id) == Some(effect) && !self.remedies.contains(id) else {
        raise InvalidTransition
      }
      self.remedies[id] = {
        effect,
        owner,
        status: if allow {
          Approved
        } else {
          Declined
        },
      }
    }
    RemedyResult(id, status) => {
      guard self.remedy(id) is Some(r) else { raise InvalidTransition }
      match (r.status, status) {
        (Approved, Sending | Revoked)
        | (Sending, Unknown | Closed(_) | Revoked)
        | (Unknown, Closed(_)) => self.remedies[id] = { ..r, status, }
        _ => raise InvalidTransition
      }
    }
  }
}
