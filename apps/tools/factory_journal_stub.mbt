///|
/// Non-native (`wasm`) stub adapter for `mission-control-tools factory --storage journal`
/// and `factory migrate` (Wave 5, Task `6.1`).
///
/// Refuses every journal operation with typed `AdapterUnavailable` and zero
/// filesystem or Git mutations.

///|
let wasm_journal_unavailable_detail : String = "factory --storage journal and factory migrate require a native mission-control-tools binary; wasm builds cannot run eventing-git"

///|
#warnings("-unused_async")
async fn factory_journal_effective_history(
  _repo_root : String,
  _branch_name : @factory.BranchName,
) -> @journal.History raise FactoryJournalError {
  raise AdapterUnavailable(detail=wasm_journal_unavailable_detail)
}

///|
#warnings("-unused_async")
async fn factory_journal_append_stream_events(
  _repo_root : String,
  _branch_name : @factory.BranchName,
  _stream_events : Map[String, Array[(@eventing.EventId, Bytes)]],
  _batch_id_prefix : String,
) -> (Int32, Int32) raise FactoryJournalError {
  raise AdapterUnavailable(detail=wasm_journal_unavailable_detail)
}

///|
#warnings("-unused_async")
async fn factory_journal_sync(
  _repo_root : String,
  _branch_name : @factory.BranchName,
  _remote : @factory.BranchName,
) -> JournalSyncSummary raise FactoryJournalError {
  raise AdapterUnavailable(detail=wasm_journal_unavailable_detail)
}

///|
#warnings("-unused_async")
async fn factory_journal_has_origin_remote(
  _repo_root : String,
  _clean_env : Map[String, String],
) -> Bool noraise {
  false
}
