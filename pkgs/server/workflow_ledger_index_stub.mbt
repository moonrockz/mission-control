// Wasm target stub for the workflow ledger report index: uses the pure
// four-target portable report folds directly with zero SQLite dependency and
// zero fallback disk writes (`add-workflow-ledger` IDX-1).

///|
/// Returns the default `WorkflowLedgerReportIndex` for `wasm` targets
/// (`PortableWorkflowLedgerReportIndex`).
pub fn default_workflow_ledger_report_index(
  ledger_dir~ : @core.FolderPath,
  workspace_roots~ : () -> ReadOnlyArray[@core.FolderPath] = () => [],
) -> &WorkflowLedgerReportIndex {
  let _ = ledger_dir
  let _ = workspace_roots
  PortableWorkflowLedgerReportIndex() as &WorkflowLedgerReportIndex
}
