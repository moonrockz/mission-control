// Open-closed `WorkflowLedgerGitJournal` adapter port for explicit workflow
// ledger publication (`add-workflow-ledger` Group 3, PUB-1).
//
// Native hosts bind `NativeEventingGitJournal` backed by `moonrockz/eventing-git`.
// Unsupported targets (`wasm`, or an explicitly injected unavailable adapter in
// tests) report `AdapterUnsupported` without touching Git, JSONL, factory
// ledger, or live run stores.

///|
/// Typed failure raised by `WorkflowLedgerGitJournal` operations.
#derive(Eq, Debug)
pub(all) suberror JournalAdapterError {
  AdapterUnsupported(target~ : String, reason~ : String)
  JournalInvalidBranch(branch~ : String)
  JournalInvalidAttempts(value~ : Int32)
  JournalCommandFailed(command~ : String, code~ : Int32)
  JournalInvalidObject(detail~ : String)
  JournalLocalContention
  JournalHistoryReplaced
  JournalLimitExceeded(detail~ : String)
  JournalIdentityConflict(key~ : String)
  JournalChangedPrefix(stream~ : String)
  JournalDiverged
  JournalInvalidRecord(detail~ : String)
}

///|
/// Human-readable message for a `JournalAdapterError`.
pub fn JournalAdapterError::message(self : JournalAdapterError) -> String {
  match self {
    AdapterUnsupported(target~, reason~) =>
      "Workflow ledger Git journal adapter is unavailable on target '\{target}': \{reason}"
    JournalInvalidBranch(branch~) =>
      "Invalid workflow ledger journal branch '\{branch}'."
    JournalInvalidAttempts(value~) =>
      "Invalid sync attempts count \{value}; must be between 1 and 16."
    JournalCommandFailed(command~, code~) =>
      "Git journal command '\{command}' failed with exit code \{code}."
    JournalInvalidObject(detail~) =>
      "Git journal object verification failed: \{detail}."
    JournalLocalContention =>
      "Concurrent local journal ref update could not be committed after retries."
    JournalHistoryReplaced =>
      "Remote workflow ledger branch history was replaced non-fast-forward; refusing to overwrite verified local history."
    JournalLimitExceeded(detail~) =>
      "Workflow ledger journal capacity limit exceeded: \{detail}."
    JournalIdentityConflict(key~) =>
      "Export identity conflict for '\{key}': an existing batch or event ID has different contents."
    JournalChangedPrefix(stream~) =>
      "Published stream '\{stream}' changed before local proposal could be appended."
    JournalDiverged =>
      "Published workflow ledger stream diverged from previously observed prefix."
    JournalInvalidRecord(detail~) =>
      "Malformed workflow ledger journal record: \{detail}."
  }
}

///|
/// Maps a `JournalAdapterError` to the wire refusal code.
pub fn journal_error_to_wire_code(
  err : JournalAdapterError,
) -> @app.WireLedgerRefusalCode {
  match err {
    AdapterUnsupported(..) => AdapterUnavailable
    JournalInvalidBranch(..) | JournalInvalidAttempts(..) => InvalidInput
    JournalHistoryReplaced => HistoryReplaced
    JournalLimitExceeded(..) => JournalLimitExceeded
    JournalIdentityConflict(..) | JournalChangedPrefix(..) | JournalDiverged =>
      PublicationConflict
    JournalCommandFailed(..)
    | JournalInvalidObject(..)
    | JournalLocalContention
    | JournalInvalidRecord(..) => StorageFailure
  }
}

///|
/// Maps a pure `@journal.JournalError` into a wire refusal code and message.
pub fn journal_core_error_to_wire(
  err : @journal.JournalError,
) -> (@app.WireLedgerRefusalCode, String) {
  match err {
    EmptyBatch => (InvalidInput, "cannot build an empty publication batch")
    LimitExceeded(detail) =>
      (
        JournalLimitExceeded,
        "workflow ledger journal limit exceeded: \{detail}",
      )
    InvalidRecord(detail) =>
      (StorageFailure, "malformed workflow ledger journal record: \{detail}")
    IdentityConflict(key) =>
      (
        PublicationConflict,
        "export identity conflict for '\{key}': an existing batch or event ID has different contents",
      )
    ChangedPrefix(stream) =>
      (
        PublicationConflict,
        "published stream '\{stream.as_string()}' changed before proposal could be applied",
      )
    Diverged =>
      (
        PublicationConflict,
        "published workflow ledger stream diverged from previously observed prefix",
      )
  }
}

///|
/// Verified snapshot of the published Git journal revision.
pub struct JournalRevisionSnapshot {
  commit_id : String?
  history : @journal.History
  archive_count : Int32
  archive_bytes : Int32
  largest_archive_bytes : Int32
  archive_ids : ReadOnlyArray[String]
}

///|
/// Local receipt returned by `WorkflowLedgerGitJournal::append`.
pub(all) enum JournalAppendReceipt {
  Queued(@journal.Batch)
  Published(@journal.Entry)
}

///|
/// Outcome of `WorkflowLedgerGitJournal::sync`.
pub(all) enum JournalSyncOutcome {
  Confirmed
  Deferred
  Conflicted(ReadOnlyArray[@journal.Conflict])
}

///|
/// Snapshot returned by `WorkflowLedgerGitJournal::sync`.
pub struct JournalSyncSnapshot {
  revision : JournalRevisionSnapshot
  pending : ReadOnlyArray[@journal.Batch]
  outcome : JournalSyncOutcome
}

///|
/// Open async adapter trait for workflow ledger publication to an isolated Git
/// orphan branch (`PUB-1`).
pub(open) trait WorkflowLedgerGitJournal {
  fn adapter_available(Self) -> Result[Unit, String]
  async fn published(
    Self,
    repo_dir~ : @core.FolderPath,
    branch~ : @workflow_ledger.JournalBranchName,
  ) -> JournalRevisionSnapshot raise JournalAdapterError
  async fn pending(
    Self,
    repo_dir~ : @core.FolderPath,
    branch~ : @workflow_ledger.JournalBranchName,
  ) -> ReadOnlyArray[@journal.Batch] raise JournalAdapterError
  async fn append(
    Self,
    repo_dir~ : @core.FolderPath,
    branch~ : @workflow_ledger.JournalBranchName,
    batch~ : @journal.Batch,
  ) -> JournalAppendReceipt raise JournalAdapterError
  async fn sync(
    Self,
    repo_dir~ : @core.FolderPath,
    branch~ : @workflow_ledger.JournalBranchName,
    attempts~ : Int32,
    replay~ : (@journal.Batch, ReadOnlyArray[@journal.Entry]) -> @journal.Decision,
  ) -> JournalSyncSnapshot raise JournalAdapterError
}

///|
/// Non-writing adapter used on unsupported targets (such as `wasm`) or when
/// explicitly injected in tests to verify fail-closed behavior with zero
/// fallback writes.
pub struct UnsupportedGitJournalAdapter {
  priv target : String
  priv reason : String
}

///|
/// Constructs an `UnsupportedGitJournalAdapter` for `target`.
pub fn UnsupportedGitJournalAdapter::UnsupportedGitJournalAdapter(
  target~ : String,
  reason~ : String = "Git journal publication requires the native host adapter; no fallback writes were performed.",
) -> UnsupportedGitJournalAdapter {
  { target, reason, }
}

///|
pub impl WorkflowLedgerGitJournal for UnsupportedGitJournalAdapter with fn adapter_available(
  self,
) {
  Err(
    "Git journal adapter is unavailable on target '\{self.target}': \{self.reason}",
  )
}

///|
pub impl WorkflowLedgerGitJournal for UnsupportedGitJournalAdapter with fn published(
  self,
  repo_dir~,
  branch~,
) {
  ignore(repo_dir)
  ignore(branch)
  raise AdapterUnsupported(target=self.target, reason=self.reason)
}

///|
pub impl WorkflowLedgerGitJournal for UnsupportedGitJournalAdapter with fn pending(
  self,
  repo_dir~,
  branch~,
) {
  ignore(repo_dir)
  ignore(branch)
  raise AdapterUnsupported(target=self.target, reason=self.reason)
}

///|
pub impl WorkflowLedgerGitJournal for UnsupportedGitJournalAdapter with fn append(
  self,
  repo_dir~,
  branch~,
  batch~,
) {
  ignore(repo_dir)
  ignore(branch)
  ignore(batch)
  raise AdapterUnsupported(target=self.target, reason=self.reason)
}

///|
pub impl WorkflowLedgerGitJournal for UnsupportedGitJournalAdapter with fn sync(
  self,
  repo_dir~,
  branch~,
  attempts~,
  replay~,
) {
  ignore(repo_dir)
  ignore(branch)
  ignore(attempts)
  ignore(replay)
  raise AdapterUnsupported(target=self.target, reason=self.reason)
}
