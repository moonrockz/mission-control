// Non-native (`wasm`) default `WorkflowLedgerGitJournal` adapter.
// Reports `AdapterUnsupported` without performing any fallback writes.

///|
/// Default workflow ledger Git journal on non-native (`wasm`) targets.
pub fn default_workflow_ledger_git_journal() -> &WorkflowLedgerGitJournal {
  UnsupportedGitJournalAdapter(target="wasm")
}
