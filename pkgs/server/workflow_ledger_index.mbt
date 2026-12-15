// Open `WorkflowLedgerReportIndex` trait, error taxonomy, and pure 4-target
// `PortableWorkflowLedgerReportIndex` fallback (`add-workflow-ledger` IDX-1).
//
// Reads never publish, never mutate Git references, and never write to the
// factory ledger or live run store. On `native`, `SqliteWorkflowLedgerReportIndex`
// materializes derived read-model rows in an application-owned SQLite database
// strictly outside any Git repository. On `wasm` (and anywhere SQLite is absent),
// `PortableWorkflowLedgerReportIndex` folds directly from the authoritative
// event sources with zero fallback writes.

///|
/// Typed failure raised by `WorkflowLedgerReportIndex` operations.
#derive(Eq, Debug)
pub(all) suberror WorkflowLedgerReportIndexError {
  ReportIndexInsideGitRepository(index_path~ : String, git_root~ : String)
  ReportIndexPathEscapesRoot(index_path~ : String, expected_root~ : String)
  ReportIndexAdapterUnavailable(reason~ : String)
  ReportIndexCorrupt(reason~ : String)
  ReportIndexVerificationFailed(reason~ : String)
  ReportIndexInterrupted(reason~ : String)
  ReportIndexIoError(operation~ : String, reason~ : String)
}

///|
/// Human-readable message for a `WorkflowLedgerReportIndexError`.
pub fn WorkflowLedgerReportIndexError::message(
  self : WorkflowLedgerReportIndexError,
) -> String {
  match self {
    ReportIndexInsideGitRepository(index_path~, git_root~) =>
      "StoreInsideGitRepository: workflow ledger report index path '\{index_path}' resolves inside Git repository or workspace root '\{git_root}'"
    ReportIndexPathEscapesRoot(index_path~, expected_root~) =>
      "StorePathEscapesRoot: workflow ledger report index path '\{index_path}' resolves outside canonical workflow ledger root '\{expected_root}'"
    ReportIndexAdapterUnavailable(reason~) =>
      "ReportIndexAdapterUnavailable: \{reason}"
    ReportIndexCorrupt(reason~) =>
      "Corrupt workflow ledger report index: \{reason}"
    ReportIndexVerificationFailed(reason~) =>
      "ReportIndexVerificationFailed: staged SQLite rebuild did not match portable folds (\{reason}); previous index preserved"
    ReportIndexInterrupted(reason~) => "ReportIndexInterrupted: \{reason}"
    ReportIndexIoError(operation~, reason~) =>
      "Workflow ledger report index I/O failure during \{operation}: \{reason}"
  }
}

///|
/// Unfiltered materialized reports and index metadata returned by
/// `WorkflowLedgerReportIndex::load_or_refresh` for one `(project, scope)`.
#derive(Eq, Debug)
pub(all) struct IndexedReportsSnapshot {
  handoffs : @app.WireHandoffReportView
  progress : @app.WireProgressReportView
  outcomes : @app.WireOutcomeReportView
  history : @app.WireHistoryReportView
  index_status : @app.WireReportIndexStatusView
  reused_cache : Bool
}

///|
/// Open async report index trait (`add-workflow-ledger` IDX-1).
pub(open) trait WorkflowLedgerReportIndex {
  fn backend(Self) -> @app.WireReportIndexBackend
  async fn load_or_refresh(
    Self,
    @workflow_ledger.ReportSourceBundle,
    verified_at~ : @app.UnixMillis,
  ) -> IndexedReportsSnapshot raise WorkflowLedgerReportIndexError
  async fn rebuild(
    Self,
    @workflow_ledger.ReportSourceBundle,
    verified_at~ : @app.UnixMillis,
  ) -> @app.WireReportIndexStatusView raise WorkflowLedgerReportIndexError
  async fn close(Self) -> Unit
}

///|
/// Pure portable report fold implementation used on `wasm` and whenever no
/// local SQLite index is configured. Performs zero disk writes and explicitly
/// refuses `rebuild` with `ReportIndexAdapterUnavailable`.
pub struct PortableWorkflowLedgerReportIndex {}

///|
/// Creates a `PortableWorkflowLedgerReportIndex` backed purely by four-target
/// portable folds with zero disk writes.
pub fn PortableWorkflowLedgerReportIndex::PortableWorkflowLedgerReportIndex() -> PortableWorkflowLedgerReportIndex {
  PortableWorkflowLedgerReportIndex::{ }
}

///|
pub impl WorkflowLedgerReportIndex for PortableWorkflowLedgerReportIndex with fn backend(
  _self,
) {
  PortableFold
}

///|
pub impl WorkflowLedgerReportIndex for PortableWorkflowLedgerReportIndex with fn load_or_refresh(
  _self,
  bundle,
  verified_at~,
) {
  let materialized = @workflow_ledger.materialize_report_index_bundle(
    bundle,
    index_backend=PortableFold,
    verified_at~,
  ) catch {
    err =>
      raise ReportIndexCorrupt(
        reason="portable report wire encoding failed: \{err.message()}",
      )
  }
  let status : @app.WireReportIndexStatusView = {
    project: materialized.project,
    scope: materialized.scope,
    index_backend: PortableFold,
    projection_schema_version: @workflow_ledger.workflow_ledger_report_schema_version,
    rebuilt: false,
    processed_fact_count: materialized.identities.length(),
    indexed_entity_count: materialized.entities.length(),
    indexed_link_count: materialized.links.length(),
    elapsed_ms: 0L,
    freshness: materialized.handoffs.freshness,
  }
  {
    handoffs: materialized.handoffs,
    progress: materialized.progress,
    outcomes: materialized.outcomes,
    history: materialized.history,
    index_status: status,
    reused_cache: false,
  }
}

///|
pub impl WorkflowLedgerReportIndex for PortableWorkflowLedgerReportIndex with fn rebuild(
  _self,
  _bundle,
  verified_at~,
) {
  let _ = verified_at
  raise ReportIndexAdapterUnavailable(
    reason="Native SQLite workflow ledger report index is unavailable on this target; portable fold reports remain queryable directly without a local cache.",
  )
}

///|
pub impl WorkflowLedgerReportIndex for PortableWorkflowLedgerReportIndex with fn close(
  _self,
) {
  ()
}
