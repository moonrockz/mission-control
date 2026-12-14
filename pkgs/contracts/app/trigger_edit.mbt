///|
/// A draft never contains a replacement pack or a path outside the selected
/// workspace. The server resolves the file against the selected layer.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerDraft {
  workspace : WorkspaceRef
  workflow : WireWorkflowName
  file : String
  policy_root : Bool
  create : Bool
  definition : String
}

///|
/// The text diff is limited to the selected declaration. Canonical values
/// let both clients compare individual fields with the effective rule.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerDiff {
  draft : TriggerDraft
  rule : TriggerKey
  previous : String
  effective : String
  revision : WorkflowDigest
  line : Int32
  removed : String
  inserted : String
  permitted : Bool
  issued : UnixMillis
  review : RevisionId
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerSave {
  draft : TriggerDraft
  issued : UnixMillis
  review : RevisionId
  mutation : RevisionId
}

///|
pub let preview_trigger_edit : @proton_contract.Command[
  TriggerDraft,
  TriggerDiff,
] = @proton_contract.command("preview_trigger_edit")

///|
pub let save_trigger_edit : @proton_contract.Command[
  TriggerSave,
  TriggerReceipt,
] = @proton_contract.command("save_trigger_edit")
