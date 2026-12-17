///|
/// Non-native (`wasm`) stub adapter for `mission-control-tools factory --storage journal`
/// and `factory migrate` (Wave 5, Task `6.1`).
///
/// Refuses every journal operation with typed `AdapterUnavailable` and zero
/// filesystem or Git mutations.

///|
fn factory_journal_adapter_available() -> Bool {
  false
}

///|
let wasm_journal_unavailable_detail : String = "factory --storage journal and factory migrate require a native mission-control-tools binary; wasm builds cannot run eventing-git"

///|
#warnings("-unused_async")
async fn factory_journal_effective_history(
  _repo_root : String,
  _branch_name : JournalBranchName,
) -> @journal.History raise FactoryJournalError {
  raise AdapterUnavailable(detail=wasm_journal_unavailable_detail)
}

///|
#warnings("-unused_async")
async fn factory_journal_append_stream_events(
  _repo_root : String,
  _branch_name : JournalBranchName,
  _stream_events : Map[String, Array[(@eventing.EventId, Bytes)]],
  _batch_id_prefix : String,
  expected_change_versions~ : Map[String, Int64] = Map([]),
) -> (Int32, Int32) raise FactoryJournalError {
  ignore(expected_change_versions)
  raise AdapterUnavailable(detail=wasm_journal_unavailable_detail)
}

///|
#warnings("-unused_async")
async fn factory_journal_sync(
  _repo_root : String,
  _branch_name : JournalBranchName,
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
