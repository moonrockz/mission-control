///|
/// One period of check requests per active hour. No completed check means no rate.
#derive(Eq)
pub struct TrialSample {
  since : @app.UnixMillis
  until : @app.UnixMillis
  requests : ReadOnlyArray[@execution.Reference]
  completed : ReadOnlyArray[@execution.Reference]
  active_ms : Int64
  per_hour : Double?
}

///|
fn trial_sample(
  since : @app.UnixMillis,
  until : @app.UnixMillis,
  active_ms : Int64,
  requests : ReadOnlyArray[@execution.Reference],
  completed : ReadOnlyArray[@execution.Reference],
) -> TrialSample {
  let per_hour = if completed.is_empty() || active_ms == 0 {
    None
  } else {
    Some(requests.length().to_double() * 3600000.0 / active_ms.to_double())
  }
  { since, until, requests, completed, active_ms, per_hour, }
}

///|
/// A participant keeps its own closing boundary when it finishes early.
#derive(Eq)
pub struct TrialComparison {
  run : @app.LiveRunId
  participation : @execution.Participation?
  baseline : TrialSample
  observed : TrialSample?
}

///|
/// An issue without a decision is a request for human attention.
#derive(Eq)
pub struct TrialResult {
  attempt : @execution.Reference
  participant : @app.LiveRunId
  status : @execution.Status
  late : Bool
  effect : @execution.CloseIssue?
  remedy : @execution.Remedy?
}

///|
#derive(Eq)
pub struct TrialReport {
  trial : @execution.TrialState
  comparisons : ReadOnlyArray[TrialComparison]
  results : ReadOnlyArray[TrialResult]
}

///|
async fn WorkflowTrials::refresh_participants(
  self : WorkflowTrials,
  project : @app.ProjectId,
  t : @execution.TrialState,
) -> Unit {
  if t.activated is None || t.stopped is Some(_) {
    return
  }
  for pin in t.selection.pins {
    ignore(
      self.execution.live_transaction(project, pin.participant.run, (_, _) => {
        None
      }),
    )
  }
}

///|
/// A projection of the same durable requests that passed through dispatch.
pub async fn WorkflowTrials::report(
  self : WorkflowTrials,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  id : @app.RevisionId,
) -> TrialReport {
  self.report_at(project, caller, id, self.now())
}

///|
async fn WorkflowTrials::report_at(
  self : WorkflowTrials,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  id : @app.RevisionId,
  now : @app.UnixMillis,
) -> TrialReport {
  let before = self.improvements.access(project, caller~)
  guard before.allows(Read, Project) else { raise Denied }
  guard self.execution.transact(project, _ => None).view.trial(id)
    is Some(saved) else {
    raise Denied
  }
  let runs = saved.selection.pins.map(pin => pin.participant.run)
  before.trial_scope(saved.selection.terms.plan, runs, Read)
  self.refresh_participants(project, saved)
  let streams = Map([])
  for run in runs {
    guard before.allows(Read, Source(RunLog, Run(run))) else { raise Denied }
    streams[run] = self.runs.store.val.read_stream_from(project, run, 1L)
  }
  let journal = self.execution.transact(project, _ => None)
  let view = journal.view
  let access = self.improvements.access(project, caller~)
  guard access.allows(Read, Project) else { raise Denied }
  access.trial_scope(saved.selection.terms.plan, runs, Read)
  guard access.author() == before.author() && view.trial(id) is Some(t) else {
    raise Denied
  }
  let history = view.history()
  let comparisons = t.selection.pins.map(pin => {
    let run = pin.participant.run
    access.read_samples(view, pin)
    let baseline = trial_sample(
      pin.participant.since,
      t.selection.terms.sampled,
      pin.participant.active_ms,
      pin.requests,
      pin.completed,
    )
    let state = view.participant({ trial: id, participant: run, })
    let observed = match (state, t.activated) {
      (Some((life, at)), Some(start)) => {
        let until = if life == Active { now } else { at }
        let periods = active_periods(streams[run], start, until)
        let (requests, completed) = check_samples(history, run, periods)
        for key in requests {
          guard view.attempt(key) is Some(a) else { raise Denied }
          access.read_automation(run, a.request.rule.id)
        }
        Some(
          trial_sample(
            start,
            until,
            active_duration(periods),
            requests,
            completed.filter(key => {
              !view.late(key) &&
              journal.result_times.get(key) is Some(done) &&
              done < until
            }),
          ),
        )
      }
      _ => None
    }
    TrialComparison::{
      run,
      participation: state.map(x => x.0),
      baseline,
      observed,
    }
  })
  { trial: t, comparisons, results: access.trial_results(view, id), }
}

///|
fn ImprovementAccess::trial_results(
  access : ImprovementAccess,
  view : @execution.Ledger,
  id : @app.RevisionId,
) -> ReadOnlyArray[TrialResult] raise {
  let history = view.history()
  let results = []
  for a in history {
    let key = a.request.id
    guard view.trial_for(key) is Some(tag) && tag.trial == id else { continue }
    guard access.allows(Read, Plan(Run(a.request.run))) else { raise Denied }
    access.read_automation(a.request.run, a.request.rule.id)
    results.push(TrialResult::{
      attempt: key,
      participant: tag.participant,
      status: a.status,
      late: view.late(key),
      effect: view.effect(key),
      remedy: view.remedy(key),
    })
  }
  ReadOnlyArray::from_array(results)
}
