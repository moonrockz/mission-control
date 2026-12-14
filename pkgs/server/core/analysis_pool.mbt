///|
/// The process budget and queue limits for all ten analysis operations.
/// The host supplies its ceiling after accounting for CPU and memory.
pub struct AnalysisPoolPolicy {
  sizing : @workers.PoolSizing
  limits : @workers.QueueLimits
  interactive_wait : @lander_core.TimeLimit
}

///|
/// Request elastic analysis, with a minimum of one lazy slot. All configured
/// maxima and host budgets are already checked against the framework limit.
pub fn AnalysisPoolPolicy::AnalysisPoolPolicy(
  maximum~ : PoolSize = try! PoolSize(2),
  host_budget? : PoolSize,
  threshold~ : @lander_core.TimeLimit = try! @lander_core.TimeLimit::millis(100),
  cooldown~ : @lander_core.TimeLimit = try! @lander_core.TimeLimit::seconds(5),
  idle~ : @lander_core.TimeLimit = try! @lander_core.TimeLimit::seconds(60),
  limits~ : @workers.QueueLimits = try! @workers.QueueLimits(
    pending=64,
    waiters=8,
  ),
  interactive_wait~ : @lander_core.TimeLimit = try! @lander_core.TimeLimit::millis(
    250,
  ),
) -> AnalysisPoolPolicy {
  let ceiling = match host_budget {
    Some(cap) if cap.to_int() < maximum.to_int() => cap
    _ => maximum
  }
  let elastic = try! @workers.ElasticPolicy(
    minimum=PoolSize::default(),
    maximum=ceiling,
    threshold~,
    cooldown~,
    idle~,
  )
  { sizing: Elastic(elastic), limits, interactive_wait, }
}

///|
/// Start with one lazy session and allow a second for independent demand.
/// Use an explicit fixed size to retain modulo placement.
pub fn AnalysisPoolPolicy::default() -> AnalysisPoolPolicy {
  AnalysisPoolPolicy()
}

///|
/// The explicit fixed-size option changes placement and capacity only.
pub fn AnalysisPoolPolicy::with_fixed_size(
  self : AnalysisPoolPolicy,
  size : PoolSize,
) -> AnalysisPoolPolicy {
  { ..self, sizing: Fixed(size), }
}

///|
/// Last owner that received a workspace and the generation it needs to
/// refresh. A change of owner invalidates even a previously warm cache.
#derive(Eq, Debug)
pub struct WorkspaceRefresh {
  generation : WorkerGeneration
  pending : Bool
  priv owner : @workers.Slot?
  // A late reply from A must stay stale even after A -> B -> A.
  priv placement : Int64
}

///|
/// An unseen workspace has no worker cache.
pub fn WorkspaceRefresh::initial() -> WorkspaceRefresh {
  {
    generation: WorkerGeneration::zero(),
    pending: false,
    owner: None,
    placement: 0L,
  }
}

///|
/// Record a new edit. Never let an older acknowledgement clear it.
pub fn WorkspaceRefresh::edited(self : WorkspaceRefresh) -> WorkspaceRefresh {
  { ..self, generation: self.generation.next(), pending: true, }
}

///|
/// Called only after the pool has acquired exclusive use of the workspace.
pub fn WorkspaceRefresh::dispatch(
  self : WorkspaceRefresh,
  slot : @workers.Slot,
) -> WorkspaceRefresh {
  let changed = self.owner is Some(previous) && previous != slot
  {
    ..self,
    owner: Some(slot),
    pending: self.pending || changed,
    placement: if changed {
      self.placement + 1L
    } else {
      self.placement
    },
  }
}

///|
/// Only a successful analysis of this exact refresh can consume it.
pub fn WorkspaceRefresh::acknowledge(
  self : WorkspaceRefresh,
  completed : WorkspaceRefresh,
) -> WorkspaceRefresh {
  if self == completed {
    { ..self, pending: false, }
  } else {
    self
  }
}
