///|
/// Parsed records have a source capable of producing the given fact.
#derive(Eq, Debug)
pub struct Observation {
  record : @evidence.Record
}

///|
/// Find the participating run, if this subject belongs to one.
pub fn run(subject : @evidence.Subject) -> @app.LiveRunId? {
  match subject {
    Run(id) => Some(id)
    Step(s) => Some(s.run)
    _ => None
  }
}

///|
/// Check provider compatibility and trial membership before admitting a record.
pub fn Observation::Observation(
  record : @evidence.Record,
) -> Observation raise @evidence.EvidenceError {
  if record.trial is Some(tag) &&
    run(record.key.subject) != Some(tag.participant) {
    raise InvalidObservation
  }
  Observation::from_journal(record)
}

///|
/// A committed automation attempt may execute on another run while
/// retaining the causal trial participant. Provider input uses Observation.
pub fn Observation::from_journal(
  record : @evidence.Record,
) -> Observation raise @evidence.EvidenceError {
  let key = record.key
  match (key.source, record.fact) {
    (RunLog, Recorded(_) | Blocked) if key.subject is Step(_) => ()
    (
      RunLog,
      Started(_)
      | Advanced(_)
      | PolicyNarrowed
      | Resolved
      | Completed
      | Cancelled,
    ) if key.subject is Run(_) => ()
    (Delivery(_), Health(_) | Budget(_) | Verdict(_)) => ()
    (Automation(_), Outcome(_) | Verdict(_) | Check(_)) => ()
    (Ci(_), Check(_) | ChecksChanged(_)) => ()
    (Person(_) | Agent(_), Reported(_)) => ()
    _ => raise InvalidObservation
  }
  if record.trial is Some(t) {
    let inherited = key.source is Automation(_) &&
      key.subject is Run(_) &&
      t.action == key.occurrence &&
      t.phase.text == "trial"
    guard (run(key.subject) == Some(t.participant) || inherited) &&
      !(key.source is (Person(_) | Agent(_) | RunLog)) else {
      raise InvalidObservation
    }
  }
  { record, }
}

///|
/// The first committed record wins. Only feedback time is assigned on receipt.
pub fn additions(
  project : @app.ProjectId,
  prior : ReadOnlyArray[Observation],
  incoming : ReadOnlyArray[Observation],
) -> ReadOnlyArray[Observation] raise @evidence.EvidenceError {
  let index = Map([])
  let fresh = []
  for observation in prior {
    let key = observation.record.key
    guard key.project == project && !index.contains(key) else {
      raise InvalidObservation
    }
    index[key] = observation.record
  }
  for observation in incoming {
    let record = observation.record
    guard record.key.project == project else { raise InvalidObservation }
    match index.get(record.key) {
      None => {
        index[record.key] = record
        fresh.push(observation)
      }
      Some(old) => {
        let compared = if record.key.source is (Person(_) | Agent(_)) {
          { ..record, at: old.at, }
        } else {
          record
        }
        guard old == compared else { raise Conflict }
      }
    }
  }
  ReadOnlyArray::from_array(fresh)
}

///|
/// Call only on the reader's visible observations. Unlinked signals are
/// still visible evidence but cannot establish another failed attempt.
pub fn failed_checks(visible : ReadOnlyArray[Observation]) -> Int32 {
  let attempts = Set([])
  for o in visible {
    if o.record.fact is Check(check) &&
      !check.passed &&
      check.attempt is Some(id) {
      attempts.insert((o.record.key.project, id))
    }
  }
  attempts.length()
}

///|
/// Source position is the run stream sequence. It survives a lost acknowledgement.
pub fn committed(
  project : @app.ProjectId,
  run : @app.LiveRunId,
  stored : @runs.StoredLiveRunEvent,
) -> Observation raise @evidence.EvidenceError {
  guard stored.sequence > 0L else { raise InvalidObservation }
  let subject : @evidence.Subject = Run(run)
  let (subject, fact) : (@evidence.Subject, @evidence.Fact) = match
    stored.event {
    RunStarted(project=p, run_id=id, stage~, ..) => {
      guard p == project && id == run else { raise InvalidObservation }
      (subject, Started(stage))
    }
    StageAdvanced(to_stage~, ..) => (subject, Advanced(to_stage))
    PolicyNarrowed(..) => (subject, PolicyNarrowed)
    StepExecutionRecorded(stage~, step~, outcome~, ..) =>
      (Step({ run, stage, step, }), Recorded(outcome))
    StepBlocked(stage~, step~, ..) => (Step({ run, stage, step, }), Blocked)
    BlockedActionResolved(..) => (subject, Resolved)
    RunCompleted(..) => (subject, Completed)
    RunCancelled(..) => (subject, Cancelled)
  }
  let occurrence = @evidence.Reference(stored.sequence.to_string())
  Observation({
    key: { project, source: RunLog, subject, occurrence, },
    at: stored.recorded_at,
    evidence: @evidence.Reference("run/\{run}/\{stored.sequence}"),
    fact,
    trial: None,
  })
}
