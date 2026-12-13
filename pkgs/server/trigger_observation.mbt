///|
/// A run selected by the trusted host. Resolve the worktree from the bound
/// branch, never from an event or a path supplied by a trigger.
pub(all) struct TriggerWatch {
  project : @app.ProjectId
  run : @app.LiveRunId
  worktree : @core.FolderPath
}

///|
/// Observation and disclosure are separate rights. This host can provide
/// comparison facts and an authorized root, but never file contents.
pub(open) trait TriggerObservationHost {
  async fn watches(Self) -> ReadOnlyArray[TriggerWatch]
  fn observer(Self, @app.ProjectId, @app.LiveRunId, @app.UnixMillis) -> @trigger_auth.Context?
  fn fresh(Self, @trigger_sources.Subscription) -> Bool
  async fn permit(Self, TriggerBinding, @trigger_sources.Root) -> @core.FolderPath?
  async fn facts(Self, @app.ProjectId, @app.LiveRunId) -> @trigger_plan.Facts
  async fn continuity(Self, TriggerBinding, @workflows.TriggerCondition) -> @trigger_sources.Evidence
  fn report(Self, TriggerBinding, TriggerCoverage) -> Unit
}

///|
fn TriggerExecution::may_observe(
  self : TriggerExecution,
  host : &TriggerObservationHost,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  recipients : ReadOnlyArray[@trigger_sources.Recipient],
  folder : @trigger_sources.Root?,
) -> Bool {
  let now = (self.locks.now)()
  guard host.observer(project, run, now) is Some(access) &&
    access.project == project &&
    access.now == now else {
    return false
  }
  try {
    guard access.decide(Observe, Run(run)).allowed() else { return false }
    for recipient in recipients {
      guard access
        .decide(Observe, Trigger(@execution.Reference(recipient.rule)))
        .allowed() else {
        return false
      }
    }
    if folder is Some(root) {
      let name = match root {
        Worktree => "worktree"
        External(name) => "external/" + name
      }
      guard access.decide(Observe, Folder(@execution.Reference(name))).allowed() else {
        return false
      }
    }
    true
  } catch {
    _ => false
  }
}

///|
/// Derive subscriptions from committed runs. Recheck the observer at the
/// scan boundary and on delivery of pending work after a restart.
pub fn TriggerExecution::authorized_sources(
  self : TriggerExecution,
  host : &TriggerObservationHost,
  zones~ : ReadOnlyArray[@trigger_sources.Zone] = [],
) -> TriggerSourcePorts {
  TriggerSourcePorts(
    bindings=() => {
      let bindings = []
      for watch in host.watches() {
        let project = watch.project
        let run = watch.run
        if !self.may_observe(host, project, run, [], None) {
          continue
        }
        let live = self.sync_live_run(project, run) catch { _ => continue }
        for subscription in live.plan(zones~).subscriptions {
          let folder = match subscription.source {
            Files(filter) => Some(filter.root)
            _ => None
          }
          let binding : TriggerBinding = {
            subscription,
            worktree: watch.worktree,
            fresh: host.fresh(subscription),
          }
          if self.may_observe(
              host,
              project,
              run,
              subscription.recipients,
              folder,
            ) {
            bindings.push(binding)
          } else {
            host.report(binding, Reconcile)
          }
        }
      }
      ReadOnlyArray::from_array(bindings)
    },
    permit=(binding, root) => {
      let s = binding.subscription
      if !self.may_observe(host, s.project, s.run, s.recipients, Some(root)) {
        return None
      }
      host.permit(binding, root)
    },
    accept=batch => {
      let obs = batch.observation
      let folder = match obs.event {
        FileChanged(root, _) => Some(root)
        _ => None
      }
      guard self.may_observe(
        host,
        obs.project,
        obs.run,
        batch.recipients,
        folder,
      ) else {
        return false
      }
      let facts = host.facts(obs.project, obs.run)
      guard self.may_observe(
        host,
        obs.project,
        obs.run,
        batch.recipients,
        folder,
      ) else {
        return false
      }
      ignore(
        self.accept_trigger(
          batch,
          health?=facts.health,
          checks?=facts.checks,
          artifacts=facts.artifacts,
        ),
      )
      true
    },
    evidence=binding => {
      let s = binding.subscription
      guard self.may_observe(host, s.project, s.run, s.recipients, None) else {
        return Unknown
      }
      let live = self.sync_live_run(s.project, s.run)
      guard live.targets
        .iter()
        .find_first(t => t.active && s.recipients.contains(t.recipient))
        is Some(target) &&
        target.rule.source is TimeElapsed(_, condition) else {
        return Unknown
      }
      host.continuity(binding, condition)
    },
    report=(binding, result) => host.report(binding, result),
  )
}
