///|
/// One execution journal, observation cache and worker per locked instance.
/// Requests get an immutable access adapter over the same shared storage.
priv struct TriggerRuntime {
  workbench : ImprovementWorkbench
  improvements : ImprovementService
  collected : Map[(@app.ProjectId, @app.LiveRunId), Int64]
  app : App
  access : HostAccess
  service : TriggerExecution
  latest : Map[
    (@app.ProjectId, @app.LiveRunId, String, String),
    @trigger_sources.Handoff,
  ]
  failures : Set[@app.ProjectId]
  cursor : Map[@app.ProjectId, Int32]
  wake : @cond_var.Cond
  mut watched : Map[(@app.ProjectId, @app.LiveRunId), @app.LiveRunSummary]
}

///|
fn TriggerRuntime::TriggerRuntime(
  app : App,
  host : TriggerHost,
) -> TriggerRuntime raise {
  let access : HostAccess = {
    host,
    caller: None,
    now: app.now,
    registered: project => {
      !app.is_demo(project) &&
      app.projects.entries().iter().any(e => e.id == project)
    },
  }
  let dir = @core.FolderPath(app.folder.path(), app.folder.platform()).child(
    "trigger-execution",
  )
  let service = TriggerExecution(
    dir~,
    workspace_roots=() => app.registered_roots.val,
    now=app.now,
    live_runs=app.live_runs,
    access~,
    decision=access,
    providers=host.providers,
    proposals?=host.proposals,
    document=(caller, request, ref_) => {
      guard host.document(caller, request, ref_) is Some(link) else {
        return None
      }
      let entry = app.projects.entry(caller.project) catch { _ => return None }
      guard entry
        .known_roots()
        .iter()
        .any(root => @core.workspace_id_of(root) == link.workspace.workspace) else {
        return None
      }
      Some(link)
    },
  )
  let improvements = ImprovementService(
    available=host.evidence_available,
    dir=@core.FolderPath(app.folder.path(), app.folder.platform()).child(
      "improvement-evidence",
    ),
    workspace_roots=() => app.registered_roots.val,
    authority=project => {
      if (access.registered)(project) {
        (host.authority)(project)
      } else {
        None
      }
    },
    now=app.now,
  )
  let drafts : DraftHost = { app, improvements, access, journal: service, }
  {
    workbench: ImprovementWorkbench(
      WorkflowTrials(improvements, service),
      host.workbench,
    ),
    collected: Map([]),
    improvements,
    app,
    access,
    service: { ..service, hosted: Some(access), drafts: Some(drafts), },
    latest: Map([]),
    failures: Set([]),
    cursor: Map([]),
    wake: Cond(),
    watched: Map([]),
  }
}

///|
priv struct HostSession {
  runtime : TriggerRuntime
  access : HostAccess
}

///|
fn TriggerRuntime::session(
  self : TriggerRuntime,
  peer : TriggerPeer,
  active~ : () -> Bool = () => true,
) -> HostSession {
  let registered = self.access.registered
  {
    runtime: self,
    access: {
      ..self.access,
      caller: (self.access.host.caller)(peer),
      registered: project => active() && registered(project),
    },
  }
}

///|
impl TriggerSession for HostSession with fn current(self, _) {
  guard self.access.caller is Some(_) else { return None }
  Some({
    ..self.runtime.service,
    access: Some(self.access),
    workbench: Some(input => {
      guard self.access.caller is Some(caller) &&
        (self.access.registered)(input.project) else {
        raise Denied
      }
      let folder = self.runtime.app.entry_of(input.project).folder()
      self.runtime.workbench.call(input, folder, caller, active=() => {
        (self.access.registered)(input.project)
      })
    }),
  })
}

///|
impl TriggerSession for HostSession with fn observations(self) {
  Some(self.runtime)
}

///|
impl TriggerCurrent for TriggerRuntime with fn observer(self) {
  self
}

///|
impl TriggerCurrent for TriggerRuntime with fn latest(self, selection) {
  self.latest.get(
    (
      selection.project,
      selection.run,
      selection.rule.text,
      selection.revision.to_string(),
    ),
  )
}

///|
fn TriggerRuntime::worktree(
  self : TriggerRuntime,
  summary : @app.LiveRunSummary,
) -> @core.FolderPath? {
  guard (self.access.host.worktree)(summary) is Some(folder) &&
    self.app.projects.project_of_folder(folder) is Some((entry, _)) &&
    entry.id == summary.project &&
    entry.known_roots().iter().any(root => root.same_folder(folder)) else {
    return None
  }
  Some(folder)
}

///|
async fn TriggerRuntime::recover_trials(
  self : TriggerRuntime,
  project : @app.ProjectId,
) -> Bool noraise {
  try {
    WorkflowTrials(self.improvements, self.service).recover(project)
    true
  } catch {
    _ => {
      if !self.failures.contains(project) {
        self.failures.insert(project)
        self.app.record_diagnostic(
          source=ServerLifecycle,
          severity=Warn,
          name="trial_recovery_interrupted",
          summary="Trial recovery stopped for a project. Check its private trigger journal.",
          ok=false,
        )
      }
      false
    }
  }
}

///|
impl TriggerObservationHost for TriggerRuntime with fn watches(self) {
  let result = []
  let watched = Map([])
  for entry in self.app.projects.entries() {
    guard !self.app.is_demo(entry.id) && self.recover_trials(entry.id) else {
      continue
    }
    guard (self.access.host.authority)(entry.id) is Some(policy) &&
      policy.project == entry.id &&
      self.app.live_runs.list_project_summaries(entry.id) is Known(summaries) else {
      continue
    }
    for summary in summaries {
      guard summary.project == entry.id &&
        self.worktree(summary) is Some(worktree) else {
        continue
      }
      watched[(entry.id, summary.run_id)] = summary
      result.push(TriggerWatch::{
        project: entry.id,
        run: summary.run_id,
        worktree,
      })
    }
  }
  self.watched = watched
  ReadOnlyArray::from_array(result)
}

///|
impl TriggerObservationHost for TriggerRuntime with fn observer(
  self,
  project,
  run,
  now,
) {
  guard self.watched.get((project, run)) is Some(summary) &&
    self.worktree(summary) is Some(_) else {
    return None
  }
  self.access.context(project, now, worker=true)
}

///|
impl TriggerObservationHost for TriggerRuntime with fn fresh(self, subscription) {
  (self.access.host.first)(subscription)
}

///|
impl TriggerObservationHost for TriggerRuntime with fn permit(
  self,
  binding,
  root,
) {
  let sub = binding.subscription
  guard self.watched.get((sub.project, sub.run)) is Some(summary) &&
    self.worktree(summary) is Some(current) &&
    current.same_folder(binding.worktree) else {
    return None
  }
  (self.access.host.permit)(binding, root)
}

///|
impl TriggerObservationHost for TriggerRuntime with fn facts(self, project, run) {
  guard (self.access.host.facts)(project, run) is Some(facts) else {
    raise ControlRefused
  }
  facts
}

///|
impl TriggerObservationHost for TriggerRuntime with fn continuity(
  self,
  binding,
  condition,
) {
  (self.access.host.continuity)(binding, condition)
}

///|
impl TriggerObservationHost for TriggerRuntime with fn report(
  self,
  binding,
  result,
) {
  (self.access.host.report)(binding, result)
}

///|
/// Only accepted occurrences can be replayed by the command path. Invalidate
/// a previous selection on loss of coverage or a new subscription generation.
fn TriggerRuntime::ports(self : TriggerRuntime) -> TriggerSourcePorts {
  let ports = self.service.authorized_sources(self)
  let active = Map([])
  {
    ..ports,
    recheck: binding => {
      let sub = binding.subscription
      guard self.watched.get((sub.project, sub.run)) is Some(summary) &&
        self.worktree(summary) is Some(folder) &&
        folder.same_folder(binding.worktree) &&
        (real_path(folder) catch { _ => return false }).same_folder(folder) else {
        return false
      }
      let root = match sub.source {
        Files(filter) => Some(filter.root)
        _ => None
      }
      self.service.may_observe(self, sub.project, sub.run, sub.recipients, root)
    },
    bindings: () => {
      let bindings = (ports.bindings)()
      let current = Map([])
      for binding in bindings {
        let sub = binding.subscription
        for r in sub.recipients {
          current[(sub.project, sub.run, r.rule, r.revision)] = sub.key
        }
      }
      for key in active.keys().collect() {
        if current.get(key) != active.get(key) {
          self.latest.remove(key)
        }
      }
      active.clear()
      for key, value in current {
        active[key] = value
      }
      bindings
    },
    accept: batch => {
      guard (ports.accept)(batch) else { return false }
      let obs = batch.observation
      for r in batch.recipients {
        self.latest[(obs.project, obs.run, r.rule, r.revision)] = batch
      }
      true
    },
    report: (binding, coverage) => {
      if !(coverage is Current(_)) {
        let s = binding.subscription
        for r in s.recipients {
          self.latest.remove((s.project, s.run, r.rule, r.revision))
        }
      }
      (ports.report)(binding, coverage)
    },
  }
}

///|
/// A single serial pump owns starts and reconciliation. A request interrupted
/// by a crash may only be reconciled, never blindly sent again. Bound each
/// pass so that one project's backlog cannot starve the other projects.
async fn TriggerRuntime::drain(
  self : TriggerRuntime,
  project : @app.ProjectId,
) -> Unit {
  for _ in 0..<32 {
    guard (self.access.registered)(project) &&
      self.service.reserve_next(project) is Some(_) else {
      break
    }
  }
  let attempts = self.service
    .history(project)
    .iter()
    .filter(a => a.status is (Reserved | Pending | Started | Uncertain))
    .collect()
  if attempts.is_empty() {
    self.cursor.remove(project)
    return
  }
  let start = self.cursor.get(project).unwrap_or(0)
  for
    offset in 0..<(if attempts.length() < 32 { attempts.length() } else { 32 }) {
    let index = (start + offset) % attempts.length()
    self.cursor[project] = index + 1
    let attempt = attempts[index]
    guard (self.access.registered)(project) else { return }
    let request = attempt.request
    guard self.watched.get((project, request.run)) is Some(summary) &&
      self.worktree(summary) is Some(path) &&
      (real_path(path) catch { _ => continue }).same_folder(path) else {
      continue
    }
    match attempt.status {
      Reserved | Pending => ignore(self.service.dispatch(project, request.id))
      Started | Uncertain => ignore(self.service.recover(project, request.id))
      _ => ()
    }
  }
}

///|
async fn TriggerRuntime::pump(self : TriggerRuntime) -> Unit {
  let seen = Set([])
  for key in self.watched.keys().collect() {
    if seen.contains(key.0) {
      continue
    }
    seen.insert(key.0)
    self.drain(key.0) catch {
      _ => {
        if !self.failures.contains(key.0) {
          self.failures.insert(key.0)
          self.app.record_diagnostic(
            source=ServerLifecycle,
            severity=Warn,
            name="trigger_worker_interrupted",
            summary="A trigger worker could not verify or record progress. Check the private instance journal.",
            ok=false,
          )
        }
        continue
      }
    }
    self.failures.remove(key.0)
  }
}
