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
  InvalidFrameByteLimit(Int32)
  InvalidWorkerGeneration(Int64)
  InvalidProtocolVersion(Int32)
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
/// Shared scheduling types used by the analysis protocol.
pub using @workers {
  type PoolSize,
  type Slot,
  type Membership,
  type CallId,
  type CallPriority,
  type QueuedCall,
  type PriorityCallQueue,
  type RestartCount,
  type RestartPolicy,
  type RestartBudget,
  type WorkerSupervisor,
  type SupervisorState,
  type SupervisorAction,
  type SupervisorEvent,
  type WorkerTime,
  max_pool_size,
}

///|
/// The workspace-scaling operations dispatched across the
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
  ResolveEffortKinds
  ListMilestoneDocuments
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
    ResolveEffortKinds => "resolve_effort_kinds"
    ListMilestoneDocuments => "list_milestone_documents"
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
    "resolve_effort_kinds" => Some(ResolveEffortKinds)
    "list_milestone_documents" => Some(ListMilestoneDocuments)
    _ => None
  }
}

///|
/// Computes the dispatch priority for a `WorkerOp`. `read_resource_view`,
/// `list_products`, `preview_product_draft`, `resolve_effort_kinds`,
/// `list_milestone_documents`, and single-document `read_scorecard` calls get `Interactive` priority; all other
/// operations get `Batch` priority.
pub fn priority_for_op(
  op : WorkerOp,
  is_document_scorecard~ : Bool = false,
) -> CallPriority {
  match op {
    ReadResourceView
    | ListProducts
    | PreviewProductDraft
    | ResolveEffortKinds
    | ListMilestoneDocuments => Interactive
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
  pool_size.slot(workspace_hash(workspace_id)).to_int()
}

///|
/// Use the same byte representation in the pool and in routing diagnostics.
pub fn workspace_hash(workspace_id : @app.WorkspaceId) -> UInt64 {
  fnv1a_64_string(Show::to_string(workspace_id))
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
pub extend WorkerOp with Eq::{not_equal, equal}

///|
pub extend WorkerOp with Hash::{hash, hash_combine}

///|
pub extend WorkerOp with @debug.Debug::{to_repr}
