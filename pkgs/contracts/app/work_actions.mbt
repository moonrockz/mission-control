///|
/// One completed failure. All provider integers are exact decimal strings.
/// Only a preview has a confirmation reference.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ActionSnapshot {
  url : String
  repository_id : String
  run_id : String
  attempt : String
  workflow_id : String
  name : String
  head_sha : String
  status : String
  conclusion : String
  confirmation : String?
}

///|
/// Mixed work includes Actions. Older RPCs retain their original source sets.
pub let query_mixed_work : @proton_contract.Command[QueryIntake, WorkReply] = @proton_contract.command(
  "query_mixed_work",
)

///|
/// Save, promote or publish a work item from any supported source.
pub let change_mixed_work : @proton_contract.Command[ChangeIntake, WorkReply] = @proton_contract.command(
  "change_mixed_work",
)
