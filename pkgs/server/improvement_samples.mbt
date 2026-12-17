///|
/// These subscriptions share the sampling code, never the trigger cursor.
/// A pending transition stays on disk until its own journal accepts it.
priv enum ImprovementSample {
  Health
  Budget
  PrSummary
}

///|
fn ImprovementSample::name(self : ImprovementSample) -> String {
  match self {
    Health => "health"
    Budget => "budget"
    PrSummary => "pull-request"
  }
}

///|
fn ImprovementSample::source(
  self : ImprovementSample,
) -> @evidence.Source raise {
  let id = @evidence.Reference(self.name())
  match self {
    PrSummary => Ci(id)
    Health | Budget => Delivery(id)
  }
}

///|
fn ImprovementSample::matches(
  self : ImprovementSample,
  event : @trigger_sources.Event,
) -> Bool {
  match (self, event) {
    (Health, HealthChanged(_, _))
    | (Budget, BudgetExceeded(_))
    | (PrSummary, ChecksChanged(_, _, _)) => true
    _ => false
  }
}

///|
fn TriggerRuntime::may_sample(
  self : TriggerRuntime,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  kind : ImprovementSample,
) -> Bool {
  try {
    let access = self.improvements.access(project)
    access.allows(Collect, Project) &&
    access.allows(Collect, Source(kind.source(), Run(run)))
  } catch {
    _ => false
  }
}

///|
fn TriggerRuntime::improvement_ports(
  self : TriggerRuntime,
) -> TriggerSourcePorts {
  let active = Map([])
  let ports = TriggerSourcePorts(
    bindings=() => {
      active.clear()
      let bindings = []
      for entry in self.app.projects.entries() {
        guard (self.improvements.access(entry.id) catch { _ => continue }).allows(
            Collect,
            Project,
          ) &&
          self.app.live_runs.list_project_summaries(entry.id)
          is Known(summaries) else {
          continue
        }
        for summary in summaries {
          guard summary.project == entry.id &&
            summary.binding.branch() is Some(line) &&
            self.worktree(summary) is Some(worktree) else {
            continue
          }
          for kind in [ImprovementSample::Health, Budget, PrSummary] {
            guard self.may_sample(entry.id, summary.run_id, kind) else {
              continue
            }
            let source : @trigger_sources.Source = if kind is PrSummary {
              PullRequest(line)
            } else {
              Delivery(line)
            }
            let subscription = @trigger_sources.Subscription(
              entry.id,
              summary.run_id,
              source,
              [@trigger_sources.Recipient(kind.name(), "improvement-v1")],
              summary.created_at,
              select=(_, e) => kind.matches(e),
            )
            active[subscription.key] = (summary, kind)
            bindings.push(TriggerBinding::{
              subscription,
              worktree,
              fresh: (self.access.host.first)(subscription),
            })
          }
        }
      }
      ReadOnlyArray::from_array(bindings)
    },
    accept=batch => {
      self.improvements.sample(batch.observation) catch {
        _ => return false
      }
      true
    },
    report=(_, coverage) => {
      if coverage is (Reconcile | AwaitingReceipt) {
        self.app.record_diagnostic(
          source=ServerLifecycle,
          severity=Warn,
          name="improvement_sample_pending",
          summary="A delivery sample needs recovery. Check the private journal and source checkpoint.",
          ok=false,
        )
      }
    },
  )
  {
    ..ports,
    recheck: binding => {
      let sub = binding.subscription
      guard active.get(sub.key) is Some((summary, kind)) &&
        self.may_sample(sub.project, sub.run, kind) &&
        self.worktree(summary) is Some(folder) &&
        folder.same_folder(binding.worktree) else {
        return false
      }
      (real_path(folder) catch { _ => return false }).same_folder(folder)
    },
  }
}

///|
fn TriggerRuntime::improvement_observer(
  self : TriggerRuntime,
) -> TriggerObserver raise {
  let app = self.app
  let state = @core.FolderPath(app.folder.path(), app.folder.platform()).child(
    "improvement-samples",
  )
  TriggerObserver(
    self.improvement_ports(),
    app.live_runs.store.val,
    state,
    app.machine,
    roots=() => app.registered_roots.val,
    github=app.github,
  )
}
