// Pure four-target worker routing, priority queueing, and operation identity
// (SUP-2, P2-4). Performs no I/O.

///|
/// Closed set of directory-walk limit fields in `WorkerSearchLimits`.
#derive(Eq, Debug)
pub(all) enum SearchLimitField {
  Levels
  Folders
  Files
}

///|
/// Raised when constructing a worker configuration or identity domain value
/// with an invalid input.
#derive(Eq, Debug)
pub(all) suberror WorkerConfigError {
  InvalidRestartCount(Int32)
  InvalidPoolSize(Int32)
  InvalidFrameByteLimit(Int32)
  EmptyBackoffSchedule
  InvalidWorkerGeneration(Int64)
  InvalidProtocolVersion(Int32)
  InvalidCallId(Int64)
  InvalidSearchLimit(field~ : SearchLimitField, value~ : Int32)
  InvalidMaxBundleFiles(Int32)
}

///|
/// Validated positive limit on Markdown files loaded per workspace bundle (`>= 1`).
#derive(Eq, Hash, Compare, Debug)
pub struct MaxBundleFiles {
  priv value : Int32
}

///|
/// Constructs a validated `MaxBundleFiles` (`>= 1`).
pub fn MaxBundleFiles::MaxBundleFiles(
  value : Int32,
) -> MaxBundleFiles raise WorkerConfigError {
  if value < 1 {
    raise InvalidMaxBundleFiles(value)
  }
  { value, }
}

///|
/// Returns the numeric maximum bundle file count.
pub fn MaxBundleFiles::to_int(self : MaxBundleFiles) -> Int32 {
  self.value
}

///|
/// Maximum worker pool size allowed by configuration.
pub let max_pool_size : Int32 = 64

///|
/// Validated worker pool size (`1..=64`, default `1`).
#derive(Eq, Hash, Compare, Debug)
pub struct PoolSize {
  priv value : Int32
}

///|
/// Constructs a validated `PoolSize` in `1..=64`.
pub fn PoolSize::PoolSize(value : Int32) -> PoolSize raise WorkerConfigError {
  if value < 1 || value > max_pool_size {
    raise InvalidPoolSize(value)
  }
  { value, }
}

///|
/// Default pool size of one worker.
pub fn PoolSize::default() -> PoolSize {
  { value: 1, }
}

///|
/// Returns the numeric pool size.
pub fn PoolSize::to_int(self : PoolSize) -> Int32 {
  self.value
}

///|
/// Positive monotonic identifier for one worker call (`>= 1`).
#derive(Eq, Hash, Compare, Debug)
pub struct CallId {
  priv value : Int64
}

///|
/// Constructs a validated `CallId` (`>= 1`).
pub fn CallId::CallId(value : Int64) -> CallId raise WorkerConfigError {
  if value < 1L {
    raise InvalidCallId(value)
  }
  { value, }
}

///|
/// First valid call identifier (`1`).
pub fn CallId::first() -> CallId {
  { value: 1L, }
}

///|
/// Returns the next call identifier in sequence.
pub fn CallId::next(self : CallId) -> CallId {
  { value: self.value + 1L, }
}

///|
/// Returns the numeric call identifier.
pub fn CallId::to_int64(self : CallId) -> Int64 {
  self.value
}

///|
/// Dispatch priority tier for queued worker calls (SUP-2, P2-4).
#derive(Eq, Debug)
pub(all) enum CallPriority {
  /// Interactive UI reads (`read_resource_view`, `read_scorecard(Document)`,
  /// `list_products`, `preview_product_draft`) dequeue ahead of queued batch
  /// calls.
  Interactive
  /// Workspace-wide analysis calls (`intent`, `dictionary`, `sdlc`,
  /// workspace/item scorecards, `list_workspace_problems`, `read_rule_plan`,
  /// `knowledge`).
  Batch
}

///|
/// The ten workspace-scaling RPC operations dispatched across the
/// `AnalysisExecutor` boundary (BND-1, P1-1).
#derive(Eq, Hash, Debug)
pub(all) enum WorkerOp {
  ListWorkspaceIntent
  ListWorkspaceDictionary
  EvaluateWorkspaceSdlc
  ReadScorecard
  ReadResourceView
  ReadRulePlan
  ListWorkspaceKnowledge
  ListProducts
  PreviewProductDraft
  ListWorkspaceProblems
}

///|
/// Wire name of a `WorkerOp`.
pub fn WorkerOp::wire_name(self : WorkerOp) -> String {
  match self {
    ListWorkspaceIntent => "list_workspace_intent"
    ListWorkspaceDictionary => "list_workspace_dictionary"
    EvaluateWorkspaceSdlc => "evaluate_workspace_sdlc"
    ReadScorecard => "read_scorecard"
    ReadResourceView => "read_resource_view"
    ReadRulePlan => "read_rule_plan"
    ListWorkspaceKnowledge => "list_workspace_knowledge"
    ListProducts => "list_products"
    PreviewProductDraft => "preview_product_draft"
    ListWorkspaceProblems => "list_workspace_problems"
  }
}

///|
/// Parses a `WorkerOp` from its wire name.
pub fn WorkerOp::parse(name : String) -> WorkerOp? {
  match name {
    "list_workspace_intent" => Some(ListWorkspaceIntent)
    "list_workspace_dictionary" => Some(ListWorkspaceDictionary)
    "evaluate_workspace_sdlc" => Some(EvaluateWorkspaceSdlc)
    "read_scorecard" => Some(ReadScorecard)
    "read_resource_view" => Some(ReadResourceView)
    "read_rule_plan" => Some(ReadRulePlan)
    "list_workspace_knowledge" => Some(ListWorkspaceKnowledge)
    "list_products" => Some(ListProducts)
    "preview_product_draft" => Some(PreviewProductDraft)
    "list_workspace_problems" => Some(ListWorkspaceProblems)
    _ => None
  }
}

///|
/// Computes the dispatch priority for a `WorkerOp`. `read_resource_view`,
/// `list_products`, `preview_product_draft`, and single-document
/// `read_scorecard` calls get `Interactive` priority; all other operations
/// get `Batch` priority.
pub fn priority_for_op(
  op : WorkerOp,
  is_document_scorecard~ : Bool = false,
) -> CallPriority {
  match op {
    ReadResourceView | ListProducts | PreviewProductDraft => Interactive
    ReadScorecard if is_document_scorecard => Interactive
    _ => Batch
  }
}

///|
/// Computes the FNV-1a 64-bit hash of UTF-8 bytes of a string.
pub fn fnv1a_64_string(input : String) -> UInt64 {
  let bytes = @utf8.encode(input)
  let mut hash : UInt64 = 0xcbf29ce484222325UL
  let prime : UInt64 = 0x100000001b3UL
  for b in bytes {
    hash = hash ^ b.to_uint64()
    hash = hash * prime
  }
  hash
}

///|
/// Deterministically maps a typed workspace identifier to a worker slot index
/// in `0..<pool_size.to_int()` (SUP-2).
pub fn slot_for_workspace(
  workspace_id : @app.WorkspaceId,
  pool_size : PoolSize,
) -> Int32 {
  let n = pool_size.to_int()
  if n <= 1 {
    0
  } else {
    (fnv1a_64_string(Show::to_string(workspace_id)) % n.to_uint64()).to_int()
  }
}

///|
/// One queued worker call with its dispatch priority.
#derive(Eq, Debug)
pub(all) struct QueuedCall {
  call_id : CallId
  priority : CallPriority
}

///|
/// Immutable two-tier priority queue: `Interactive` calls dequeue FIFO ahead
/// of `Batch` calls, which dequeue FIFO among themselves (SUP-2, P2-4).
#derive(Eq, Debug)
pub struct PriorityCallQueue {
  priv interactive : ReadOnlyArray[CallId]
  priv batch : ReadOnlyArray[CallId]
}

///|
/// Creates an empty `PriorityCallQueue`.
pub fn PriorityCallQueue::empty() -> PriorityCallQueue {
  { interactive: [], batch: [], }
}

///|
/// True when no calls are waiting in either tier.
pub fn PriorityCallQueue::is_empty(self : PriorityCallQueue) -> Bool {
  self.interactive.is_empty() && self.batch.is_empty()
}

///|
/// Total number of queued calls across both tiers.
pub fn PriorityCallQueue::length(self : PriorityCallQueue) -> Int32 {
  self.interactive.length() + self.batch.length()
}

///|
/// Returns a new queue with `call_id` appended to its priority tier.
pub fn PriorityCallQueue::enqueue(
  self : PriorityCallQueue,
  call_id : CallId,
  priority : CallPriority,
) -> PriorityCallQueue {
  match priority {
    Interactive => {
      let next = self.interactive.iter().collect()
      next.push(call_id)
      { ..self, interactive: ReadOnlyArray::from_array(next), }
    }
    Batch => {
      let next = self.batch.iter().collect()
      next.push(call_id)
      { ..self, batch: ReadOnlyArray::from_array(next), }
    }
  }
}

///|
/// Dequeues the highest-priority waiting call, returning `(Some(call), rest)`
/// or `(None, self)` when empty.
pub fn PriorityCallQueue::dequeue(
  self : PriorityCallQueue,
) -> (QueuedCall?, PriorityCallQueue) {
  if !self.interactive.is_empty() {
    let head = self.interactive[0]
    let tail = self.interactive[1:].iter().collect()
    (
      Some({ call_id: head, priority: Interactive, }),
      { ..self, interactive: ReadOnlyArray::from_array(tail), },
    )
  } else if !self.batch.is_empty() {
    let head = self.batch[0]
    let tail = self.batch[1:].iter().collect()
    (
      Some({ call_id: head, priority: Batch, }),
      { ..self, batch: ReadOnlyArray::from_array(tail), },
    )
  } else {
    (None, self)
  }
}

///|
/// Removes a queued call by identifier from either tier (queue-only cancel).
/// Returns `(true, updated_queue)` when removed, or `(false, self)` when absent.
pub fn PriorityCallQueue::remove(
  self : PriorityCallQueue,
  call_id : CallId,
) -> (Bool, PriorityCallQueue) {
  let mut found = false
  let next_interactive : Array[CallId] = []
  for id in self.interactive {
    if id == call_id {
      found = true
    } else {
      next_interactive.push(id)
    }
  }
  let next_batch : Array[CallId] = []
  for id in self.batch {
    if id == call_id {
      found = true
    } else {
      next_batch.push(id)
    }
  }
  if found {
    (
      true,
      {
        interactive: ReadOnlyArray::from_array(next_interactive),
        batch: ReadOnlyArray::from_array(next_batch),
      },
    )
  } else {
    (false, self)
  }
}

///|
/// Drains all queued calls in dispatch order (`Interactive` then `Batch`) and
/// returns them with an empty queue.
pub fn PriorityCallQueue::drain_all(
  self : PriorityCallQueue,
) -> (ReadOnlyArray[QueuedCall], PriorityCallQueue) {
  let out : Array[QueuedCall] = []
  for id in self.interactive {
    out.push({ call_id: id, priority: Interactive, })
  }
  for id in self.batch {
    out.push({ call_id: id, priority: Batch, })
  }
  (ReadOnlyArray::from_array(out), PriorityCallQueue::empty())
}

///|
pub extend SearchLimitField with Eq::{not_equal, equal}

///|
pub extend SearchLimitField with @debug.Debug::{to_repr}

///|
pub extend MaxBundleFiles with Eq::{not_equal, equal}

///|
pub extend MaxBundleFiles with Compare::{compare}

///|
pub extend MaxBundleFiles with Hash::{hash, hash_combine}

///|
pub extend MaxBundleFiles with @debug.Debug::{to_repr}

///|
pub extend WorkerConfigError with Eq::{not_equal, equal}

///|
pub extend WorkerConfigError with @debug.Debug::{to_repr}

///|
pub extend PoolSize with Eq::{not_equal, equal}

///|
pub extend PoolSize with Compare::{compare}

///|
pub extend PoolSize with Hash::{hash, hash_combine}

///|
pub extend PoolSize with @debug.Debug::{to_repr}

///|
pub extend CallId with Eq::{not_equal, equal}

///|
pub extend CallId with Compare::{compare}

///|
pub extend CallId with Hash::{hash, hash_combine}

///|
pub extend CallId with @debug.Debug::{to_repr}

///|
pub extend CallPriority with Eq::{not_equal, equal}

///|
pub extend CallPriority with @debug.Debug::{to_repr}

///|
pub extend WorkerOp with Eq::{not_equal, equal}

///|
pub extend WorkerOp with Hash::{hash, hash_combine}

///|
pub extend WorkerOp with @debug.Debug::{to_repr}

///|
pub extend QueuedCall with Eq::{not_equal, equal}

///|
pub extend QueuedCall with @debug.Debug::{to_repr}

///|
pub extend PriorityCallQueue with Eq::{not_equal, equal}

///|
pub extend PriorityCallQueue with @debug.Debug::{to_repr}
