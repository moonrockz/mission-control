///|
/// Minimum allowed frame byte limit (1 KiB).
pub let min_frame_byte_limit : Int32 = 1_024

///|
/// Default maximum frame byte limit (16 MiB, P3-5).
pub let default_frame_byte_limit : Int32 = 16_777_216

///|
/// Maximum allowed frame byte limit (64 MiB).
pub let max_frame_byte_limit : Int32 = 67_108_864

///|
/// Validated frame byte size limit for worker pipe IPC (`1 KiB..=64 MiB`,
/// default `16 MiB`).
#derive(Eq, Hash, Compare, Debug)
pub struct FrameByteLimit {
  priv value : Int32
}

///|
/// Constructs a validated `FrameByteLimit` in `1_024..=67_108_864`.
pub fn FrameByteLimit::FrameByteLimit(
  value : Int32,
) -> FrameByteLimit raise WorkerConfigError {
  if value < min_frame_byte_limit || value > max_frame_byte_limit {
    raise InvalidFrameByteLimit(value)
  }
  { value, }
}

///|
/// Default frame byte limit (16 MiB).
pub fn FrameByteLimit::default() -> FrameByteLimit {
  { value: default_frame_byte_limit, }
}

///|
/// Returns the byte limit as an integer.
pub fn FrameByteLimit::to_int(self : FrameByteLimit) -> Int32 {
  self.value
}

///|
/// Non-negative per-workspace mutation generation counter incremented by hub
/// workspace mutations (CACHE-2, P3-2).
#derive(Eq, Hash, Compare, Debug)
pub struct WorkerGeneration {
  priv value : Int64
}

///|
/// Constructs a validated `WorkerGeneration` (`>= 0`).
pub fn WorkerGeneration::WorkerGeneration(
  value : Int64,
) -> WorkerGeneration raise WorkerConfigError {
  if value < 0L {
    raise InvalidWorkerGeneration(value)
  }
  { value, }
}

///|
/// Initial generation (`0`).
pub fn WorkerGeneration::zero() -> WorkerGeneration {
  { value: 0L, }
}

///|
/// Returns the next generation in sequence.
pub fn WorkerGeneration::next(self : WorkerGeneration) -> WorkerGeneration {
  { value: self.value + 1L, }
}

///|
/// Returns the numeric generation.
pub fn WorkerGeneration::to_int64(self : WorkerGeneration) -> Int64 {
  self.value
}

///|
/// Positive worker pipe protocol version (`>= 1`).
#derive(Eq, Hash, Compare, Debug)
pub struct ProtocolVersion {
  priv value : Int32
}

///|
/// Constructs a validated `ProtocolVersion` (`>= 1`).
pub fn ProtocolVersion::ProtocolVersion(
  value : Int32,
) -> ProtocolVersion raise WorkerConfigError {
  if value < 1 {
    raise InvalidProtocolVersion(value)
  }
  { value, }
}

///|
/// Version 2 carries the planned index text with the product preview.
/// Reject workers that still send the preview alone, even on the same build tag.
pub fn ProtocolVersion::current() -> ProtocolVersion {
  { value: 2, }
}

///|
/// Returns the numeric protocol version.
pub fn ProtocolVersion::to_int(self : ProtocolVersion) -> Int32 {
  self.value
}

///|
/// Environment variable inheritance policy for spawned analysis workers.
#derive(Eq, Debug)
pub(all) enum WorkerEnvPolicy {
  /// Inherit the full parent process environment.
  InheritAll
  /// Pass only the named environment variables from the parent environment.
  Allowlist(ReadOnlyArray[String])
}

///|
/// Pure specification for one supervised child analysis worker slot (SUP-1).
#derive(Eq, Debug)
pub struct WorkerSpec {
  priv policy : @workers.WorkerSpec
  priv frame_byte_limit : FrameByteLimit
  priv env_policy : WorkerEnvPolicy
}

///|
/// Constructs a `WorkerSpec` with explicit typed limits and policies.
pub fn WorkerSpec::WorkerSpec(
  restart_policy~ : RestartPolicy = Transient,
  restart_budget~ : RestartBudget = RestartBudget::default(),
  call_timeout? : @lander_core.TimeLimit,
  idle_timeout? : @lander_core.TimeLimit,
  stop_grace? : @lander_core.TimeLimit,
  frame_byte_limit~ : FrameByteLimit = FrameByteLimit::default(),
  env_policy~ : WorkerEnvPolicy = InheritAll,
) -> WorkerSpec {
  {
    policy: @workers.WorkerSpec(
      restart_policy~,
      restart_budget~,
      call_timeout?,
      idle_timeout?,
      stop_grace?,
    ),
    frame_byte_limit,
    env_policy,
  }
}

///|
/// The scheduling and lifetime policy, without transport configuration.
pub fn WorkerSpec::policy(self : WorkerSpec) -> @workers.WorkerSpec {
  self.policy
}

///|
/// Default worker specification (Transient, 60 s call timeout, 300 s idle
/// timeout, 2 s stop grace, 16 MiB frame limit, inherit environment).
pub fn WorkerSpec::default() -> WorkerSpec {
  WorkerSpec()
}

///|
/// Restart policy applied when the worker crashes or times out.
pub fn WorkerSpec::restart_policy(self : WorkerSpec) -> RestartPolicy {
  self.policy.restart_policy()
}

///|
/// Sliding-window restart budget and backoff schedule.
pub fn WorkerSpec::restart_budget(self : WorkerSpec) -> RestartBudget {
  self.policy.restart_budget()
}

///|
/// Maximum duration allowed for one in-flight worker call.
pub fn WorkerSpec::call_timeout(self : WorkerSpec) -> @lander_core.TimeLimit {
  self.policy.call_timeout()
}

///|
/// Idle duration after which a quiet `Ready` worker is retired.
pub fn WorkerSpec::idle_timeout(self : WorkerSpec) -> @lander_core.TimeLimit {
  self.policy.idle_timeout()
}

///|
/// Grace period allowed for a worker to exit after stdin closes.
pub fn WorkerSpec::stop_grace(self : WorkerSpec) -> @lander_core.TimeLimit {
  self.policy.stop_grace()
}

///|
/// Maximum allowed wire frame payload size in bytes.
pub fn WorkerSpec::frame_byte_limit(self : WorkerSpec) -> FrameByteLimit {
  self.frame_byte_limit
}

///|
/// Environment variable inheritance policy for spawned worker processes.
pub fn WorkerSpec::env_policy(self : WorkerSpec) -> WorkerEnvPolicy {
  self.env_policy
}

///|
pub extend FrameByteLimit with Eq::{not_equal, equal}

///|
pub extend FrameByteLimit with Compare::{compare}

///|
pub extend FrameByteLimit with Hash::{hash, hash_combine}

///|
pub extend FrameByteLimit with @debug.Debug::{to_repr}

///|
pub extend WorkerGeneration with Eq::{not_equal, equal}

///|
pub extend WorkerGeneration with Compare::{compare}

///|
pub extend WorkerGeneration with Hash::{hash, hash_combine}

///|
pub extend WorkerGeneration with @debug.Debug::{to_repr}

///|
pub extend ProtocolVersion with Eq::{not_equal, equal}

///|
pub extend ProtocolVersion with Compare::{compare}

///|
pub extend ProtocolVersion with Hash::{hash, hash_combine}

///|
pub extend ProtocolVersion with @debug.Debug::{to_repr}

///|
pub extend WorkerEnvPolicy with Eq::{not_equal, equal}

///|
pub extend WorkerEnvPolicy with @debug.Debug::{to_repr}

///|
pub extend WorkerSpec with Eq::{not_equal, equal}

///|
pub extend WorkerSpec with @debug.Debug::{to_repr}
