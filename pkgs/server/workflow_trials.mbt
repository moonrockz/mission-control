///|
/// The embedding host uses the same private journal and clock as trigger dispatch.
pub struct WorkflowTrials {
  priv improvements : ImprovementService
  priv execution : TriggerExecution
  priv runs : LiveRunService
}

///|
pub fn WorkflowTrials::WorkflowTrials(
  improvements : ImprovementService,
  execution : TriggerExecution,
) -> WorkflowTrials raise ImprovementError {
  guard execution.live_runs is Some(runs) else { raise Denied }
  { improvements, execution, runs, }
}

///|
#derive(Debug)
pub(all) suberror TrialError {
  InvalidWindow
  StaleSelection
  Ineligible(@app.LiveRunId)
  Conflict(@app.LiveRunId)
}

///|
/// The change is a complete typed replacement of a single effective rule.
pub(all) struct TrialRequest {
  plan : @app.LiveRunId
  runs : ReadOnlyArray[@app.LiveRunId]
  change : @workflows.Trigger
  window : @execution.TrialWindow
  replaces : @app.RevisionId?
}

///|
/// Only an exact digest from this server-built preview can authorize a start.
pub struct TrialPreview {
  id : @app.RevisionId
  selection : @execution.TrialSelection
}

///|
fn WorkflowTrials::now(self : WorkflowTrials) -> @app.UnixMillis {
  (self.execution.locks.now)()
}

///|
fn WorkflowTrials::owner(
  self : WorkflowTrials,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  op : ImprovementOperation,
) -> ImprovementAccess raise {
  let access = self.improvements.access(project, caller~)
  guard access.actor.actor() == access.policy.owner &&
    access.policy.owner.kind == Person &&
    access.allows(op, Project) else {
    raise Denied
  }
  access
}

///|
fn ImprovementAccess::trial_scope(
  self : ImprovementAccess,
  plan : @app.LiveRunId,
  runs : ReadOnlyArray[@app.LiveRunId],
  operation : ImprovementOperation,
) -> Unit raise ImprovementError {
  guard self.allows(operation, Plan(Run(plan))) &&
    self.allows(Read, Plan(Run(plan))) &&
    runs
    .iter()
    .all(run => {
      self.allows(operation, Plan(Run(run))) &&
      self.allows(Read, Plan(Run(run)))
    }) else {
    raise Denied
  }
}

///|
fn trial_digest(value : Json) -> @app.RevisionId raise {
  @app.RevisionId(@runs.sha256_hex(@utf8.encode(value.stringify())))
}

///|
fn ImprovementAccess::read_automation(
  self : ImprovementAccess,
  run : @app.LiveRunId,
  rule : @execution.Reference,
) -> Unit raise {
  guard self.allows(
    Read,
    Source(Automation(@evidence.Reference(rule.text)), Run(run)),
  ) else {
    raise Denied
  }
}

///|
fn ImprovementAccess::read_samples(
  self : ImprovementAccess,
  view : @execution.Ledger,
  pin : @execution.TrialPin,
) -> Unit raise {
  let run = pin.participant.run
  guard self.allows(Read, Source(RunLog, Run(run))) else { raise Denied }
  self.read_automation(run, pin.original.id)
  for id in pin.requests {
    guard view.attempt(id) is Some(a) && a.request.run == run else {
      raise Denied
    }
    self.read_automation(run, a.request.rule.id)
  }
}

///|
priv struct ActivePeriod {
  start : @app.UnixMillis
  end : @app.UnixMillis
}

///|
/// Replay committed status changes, clipping blocked and terminal intervals.
fn active_periods(
  events : ReadOnlyArray[@runs.StoredLiveRunEvent],
  since : @app.UnixMillis,
  until : @app.UnixMillis,
) -> ReadOnlyArray[ActivePeriod] raise {
  let mut state = @runs.LiveRunState::initial()
  let mut cursor = since
  let periods = []
  for row in events {
    guard row.sequence == state.version() + 1 else { raise StaleSelection }
    let next = @runs.live_run_evolve(state, row.event)
    guard next.updated_at() is Some(at) &&
      !(state.updated_at() is Some(last) && at < last) else {
      raise StaleSelection
    }
    if at > until {
      break
    }
    if state.is_started() && state.status() == Active && at > cursor {
      periods.push(ActivePeriod::{ start: cursor, end: at, })
    }
    if at > cursor {
      cursor = at
    }
    state = next
  }
  if state.is_started() && state.status() == Active && until > cursor {
    periods.push(ActivePeriod::{ start: cursor, end: until, })
  }
  ReadOnlyArray::from_array(periods)
}

///|
fn active_duration(periods : ReadOnlyArray[ActivePeriod]) -> Int64 {
  let mut ms = 0L
  for period in periods {
    ms += period.end.to_int64() - period.start.to_int64()
  }
  ms
}

///|
fn check_samples(
  history : ReadOnlyArray[@execution.Attempt],
  run : @app.LiveRunId,
  periods : ReadOnlyArray[ActivePeriod],
  until : @app.UnixMillis,
  result_time : (@execution.Reference) -> @app.UnixMillis?,
) -> (ReadOnlyArray[@execution.Reference], ReadOnlyArray[@execution.Reference]) {
  let requests = []
  let completed = []
  for a in history {
    if a.request.run == run &&
      a.request.rule.action is RunCheck(_) &&
      !(a.status is Suppressed(_)) &&
      periods.iter().any(p => a.admitted >= p.start && a.admitted < p.end) {
      requests.push(a.request.id)
      if a.status is Closed(Check(_, _)) &&
        result_time(a.request.id) is Some(done) &&
        done < until {
        completed.push(a.request.id)
      }
    }
  }
  (ReadOnlyArray::from_array(requests), ReadOnlyArray::from_array(completed))
}

///|
async fn WorkflowTrials::pin(
  self : WorkflowTrials,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  change : @workflows.Trigger,
  sampled : @app.UnixMillis,
  duration : Int64,
) -> (@execution.TrialPin, ReadOnlyArray[ActivePeriod]) {
  let bound = self.runs.trigger_binding(project, run)
  let summary = bound.summary
  guard summary.status == Active &&
    summary.created_at <= sampled &&
    self.runs.load_run_cached(project, run) is Some(saved) else {
    raise Ineligible(run)
  }
  let definition = self.execution.transact(project, _ => None).view.definition(
    run,
  )
  let workflow = match definition {
    Some(source) => self.runs.promoted_definition(project, run, source)
    None =>
      self.runs.pinned(
        project,
        run,
        saved.state,
        @core.WorkflowFiles::none(),
        summary.workflow,
      )
  }
  guard workflow.triggers.iter().find_first(t => t.rule.id == change.id)
    is Some(original) &&
    (definition is Some(_) || bound.rules.contains(original.rule)) &&
    original.rule.allows_trial(change) else {
    raise Ineligible(run)
  }
  let current = self.execution.refresh_binding(bound)
  let since = @app.UnixMillis(
    Int64::max(summary.created_at.to_int64(), sampled.to_int64() - duration),
  )
  let periods = active_periods(
    self.runs.store.val.read_stream_from(project, run, 1L),
    since,
    sampled,
  )
  (
    {
      participant: {
        active_ms: active_duration(periods),
        run,
        version: summary.version,
        generation: current.generation,
        workflow: summary.workflow_digest,
        layer: match original.layer {
          Preset => Preset
          PolicyRoot => PolicyRoot
          Workspace => Workspace
        },
        source: original.source.describe(),
        since,
      },
      original: bound.execution_rule(original.rule),
      temporary: bound.execution_rule(change),
      requests: [],
      completed: [],
    },
    periods,
  )
}

///|
priv enum TrialCommand {
  Preview
  Approve(TrialPreview)
  Activate(@execution.TrialState)
}

///|
fn TrialCommand::prior(self : TrialCommand) -> @execution.TrialSelection? {
  match self {
    Preview => None
    Approve(p) => Some(p.selection)
    Activate(t) => Some(t.selection)
  }
}

///|
/// Read verified workflow archives with the live project writer held. Resolve
/// every participant before committing a single selection to the trigger log.
async fn WorkflowTrials::select_locked(
  self : WorkflowTrials,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  request : TrialRequest,
  command : TrialCommand,
) -> TrialPreview {
  let w = request.window
  let sampled = match command.prior() {
    Some(s) => s.terms.sampled
    None => self.now()
  }
  guard self.now() < w.end && sampled <= self.now() else { raise InvalidWindow }
  let before = self.owner(project, caller, Trial)
  before.trial_scope(request.plan, request.runs, Trial)
  let plan = self.improvements.plan(self.runs, project, caller, request.plan)
  let (summary, _) = self.runs.trigger_run(project, plan.run)
  guard (
      summary.stage.to_string() == "trial-decision" ||
      summary.stage.to_string() == "trial-evaluation"
    ) &&
    summary.status == Active &&
    !request.runs.is_empty() else {
    raise StaleSelection
  }
  let version = match command {
    Activate(t) => {
      let saved = t.selection.terms.version
      guard self.runs.plan_unchanged(summary, saved) else {
        raise StaleSelection
      }
      saved
    }
    _ => summary.version
  }
  let terms : @execution.TrialTerms = {
    project,
    plan: plan.run,
    version,
    content: trial_digest(
      ToJson::to_json(
        (
          plan.start,
          plan.actor,
          plan.request,
          plan.revisions,
          plan.content,
          summary.workflow_digest,
        ),
      ),
    ),
    owner: before.author(),
    window: w,
    sampled,
    replaces: request.replaces,
  }
  let seen = Set([])
  let candidates = []
  for run in request.runs {
    guard !seen.contains(run) && run != plan.run else { raise Ineligible(run) }
    seen.insert(run)
    candidates.push(
      self.pin(project, run, request.change, sampled, w.duration_ms),
    )
  }
  let mut result = None
  if request.replaces is Some(old) {
    guard self.execution.transact(project, _ => None).view.trial(old) is Some(t) &&
      t.selection.terms.plan == plan.run &&
      t.stopped is None else {
      raise StaleSelection
    }
    before.trial_scope(
      plan.run,
      t.selection.pins.map(pin => pin.participant.run),
      Trial,
    )
    for pin in t.selection.pins {
      if !seen.contains(pin.participant.run) {
        ignore(
          self.execution.refresh_binding(
            self.runs.trigger_binding(project, pin.participant.run),
          ),
        )
      }
    }
  }
  ignore(
    self.execution.transact_with_results(project, (view, result_time) => {
      let access = self.owner(project, caller, Trial)
      access.trial_scope(request.plan, request.runs, Trial)
      guard access.author() == terms.owner &&
        access.allows(Read, Plan(plan.start.subject())) else {
        raise Denied
      }
      if request.replaces is Some(old) {
        guard view.trial(old) is Some(previous) &&
          previous.stopped is None &&
          previous.selection.terms.plan == plan.run else {
          raise StaleSelection
        }
        access.trial_scope(
          plan.run,
          previous.selection.pins.map(p => p.participant.run),
          Trial,
        )
      }
      let pins = []
      for (pin, periods) in candidates {
        let p = pin.participant
        guard view.current(p.run) is Some(set) &&
          set.generation == p.generation &&
          set.version == p.version &&
          set.life == Active else {
          raise StaleSelection
        }
        for t in view.trials() {
          if t.stopped is Some(_) ||
            Some(t.id) == request.replaces ||
            (command is Activate(existing) && existing.id == t.id) {
            continue
          }
          if t.selection.pins
            .iter()
            .any(other => other.participant.run == p.run) {
            raise Conflict(p.run)
          }
        }
        if view.participation(p.run) is Some(tag) {
          guard Some(tag.trial) == request.replaces &&
            view.trial(tag.trial) is Some(t) &&
            t.selection.pins
            .iter()
            .any(other => {
              other.participant.run == p.run && other.original == pin.original
            }) else {
            raise Conflict(p.run)
          }
        } else if !set.rules.contains(pin.original) {
          raise Ineligible(p.run)
        }
        let (requests, completed) = match command.prior() {
          Some(selection) => {
            guard selection.pins
              .iter()
              .find_first(other => other.participant.run == p.run)
              is Some(old) else {
              raise StaleSelection
            }
            (old.requests, old.completed)
          }
          None =>
            check_samples(view.history(), p.run, periods, sampled, result_time)
        }
        let reviewed = { ..pin, requests, completed, }
        access.read_samples(view, reviewed)
        pins.push(reviewed)
      }
      let selection : @execution.TrialSelection = {
        terms,
        pins: ReadOnlyArray::from_array(pins),
      }
      let id = trial_digest(selection.json())
      let now = self.now()
      guard now >= sampled && now < w.end else { raise InvalidWindow }
      result = Some(TrialPreview::{ id, selection, })
      match command {
        Preview => None
        Approve(p) => {
          guard p.id == id && p.selection == selection && view.trial(id) is None else {
            raise StaleSelection
          }
          Some(Trial(Approve(id, selection, now)))
        }
        Activate(t) => {
          guard t.id == id &&
            t.selection == selection &&
            view.trial(id) == Some(t) &&
            now >= w.start else {
            raise StaleSelection
          }
          Some(Trial(Activate(id, now)))
        }
      }
    }),
  )
  guard result is Some(preview) else { raise StaleSelection }
  if command is Approve(_) {
    self.runs.record_plan_decision(project, plan.run, version, promotion=false)
  }
  preview
}

///|
async fn WorkflowTrials::select(
  self : WorkflowTrials,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  request : TrialRequest,
  command : TrialCommand,
) -> TrialPreview {
  let mut result : Result[TrialPreview, Error]? = None
  self.runs.store.val.with_project_lock(project, () => {
    result = Some(
      Ok(self.select_locked(project, caller, request, command)) catch {
        err => Err(err)
      },
    )
  })
  match result {
    Some(Ok(p)) => p
    Some(Err(err)) => raise err
    None => raise StaleSelection
  }
}

///|
/// Preview a selection without activating any changes.
pub async fn WorkflowTrials::preview(
  self : WorkflowTrials,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  request : TrialRequest,
) -> TrialPreview {
  self.select(project, caller, request, Preview)
}

///|
/// Approve exactly the reviewed selection, immediately or for a future start.
pub async fn WorkflowTrials::approve(
  self : WorkflowTrials,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  request : TrialRequest,
  preview : TrialPreview,
) -> Unit {
  ignore(self.select(project, caller, request, Approve(preview)))
}

///|
/// Cancellation shares the writer with the final provider handoff.
pub async fn WorkflowTrials::cancel(
  self : WorkflowTrials,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  id : @app.RevisionId,
) -> Unit {
  let mut failure : Error? = None
  self.runs.store.val.with_project_lock(project, () => {
    ignore(
      self.execution.transact(project, view => {
        let access = self.owner(project, caller, Trial)
        guard view.trial(id) is Some(t) else { raise Denied }
        access.trial_scope(
          t.selection.terms.plan,
          t.selection.pins.map(p => p.participant.run),
          Trial,
        )
        if t.stopped is Some(_) {
          return None
        }
        Some(Trial(Stop(id, Cancelled(access.author()), self.now())))
      }),
    ) catch {
      err => failure = Some(err)
    }
  })
  if failure is Some(err) {
    raise err
  }
}

///|
async fn WorkflowTrials::activate(
  self : WorkflowTrials,
  project : @app.ProjectId,
  t : @execution.TrialState,
) -> Unit {
  guard (self.improvements.authority)(project) is Some(policy) &&
    policy.project == project &&
    t.selection.pins[0].temporary.canonical is Some(text) else {
    raise Denied
  }
  let request : TrialRequest = {
    plan: t.selection.terms.plan,
    runs: t.selection.pins.map(p => p.participant.run),
    change: @workflows.Trigger::parse(text),
    window: t.selection.terms.window,
    replaces: t.selection.terms.replaces,
  }
  ignore(self.select(project, policy.owner_access, request, Activate(t)))
}

///|
/// Restart and periodic observation use the same guarded transition.
pub async fn WorkflowTrials::recover(
  self : WorkflowTrials,
  project : @app.ProjectId,
) -> Unit {
  // Discovery must leave a new project's private tree untouched.
  let locks = self.execution.locks
  let (_, root) = locks.verify_project_subtree(project)
  if !(locks.probe.val.path_exists)(root.child("events.jsonl").to_string()) {
    return
  }
  let prior = self.execution.transact(project, _ => None)
  for t in prior.view.trials() {
    let terms = t.selection.terms
    self.recover_plan(project, terms.plan, terms.version, promotion=false)
    if t.stopped is Some(_) ||
      t.activated is Some(_) ||
      self.now() < t.selection.terms.window.start {
      continue
    }
    self.activate(project, t) catch {
      TrialError::_ | ImprovementError::Denied | Refusal(_) =>
        ignore(
          self.execution.transact(project, view => {
            if view.trial(t.id) != Some(t) {
              return None
            }
            Some(Trial(Stop(t.id, Invalidated, self.now())))
          }),
        )
      err => raise err
    }
  }
  for batch in prior.view.promotion_batches() {
    let d = batch.decision
    if d.mode == Automatic {
      self.recover_plan(project, d.plan, d.plan_version, promotion=true)
    }
  }
}
