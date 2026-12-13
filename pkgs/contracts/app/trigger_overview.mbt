///|
/// Only the server grants access. These flags describe what this caller
/// could do when the list was read. A confirmation always checks again.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerPermissions {
  edit : Bool
  evaluate : Bool
  history : Bool
  adopt : Bool
  pause : Bool
  can_resume : Bool
  delegate : Bool
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum ObservationState {
  Unconfirmed
  Watching
  Interrupted
  AwaitingReceipt
  Reconcile
  Inactive
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerOverview {
  event : String
  policy : String
  effective : String?
  permissions : TriggerPermissions
  observation : ObservationState
  checked : UnixMillis?
  due : UnixMillis?
  latest : String?
}

///|
/// Opaque evidence, never a provider payload, prompt, file path or identity.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerDecisionEvidence {
  at : UnixMillis
  actor : RevisionId?
  grantor : RevisionId?
  policy : RevisionId?
  target : RevisionId?
  operation : String
  outcome : String
  reason : String
}

///|
/// A host-authorized reading packet destination, never a provider URL.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerDocument {
  workspace : WorkspaceRef
  item : String
  path_digest : RevisionId
  step : Int32
  role : WireArtifactRole
}

///|
/// Identify the same workspace-relative packet path even when two documents
/// share a role. Reordering a packet must never redirect a historical link.
pub fn TriggerDocument::digest_path(path : String) -> RevisionId raise {
  RevisionId(@crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(path))))
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerDocumentLink {
  reference : RevisionId
  document : TriggerDocument
}

///|
#derive(Eq, Debug, ToJson)
pub(all) struct TriggerAudit {
  documents : ReadOnlyArray[TriggerDocumentLink]
  observed : UnixMillis
  event : String
  inputs : ReadOnlyArray[RevisionId]
  outputs : ReadOnlyArray[RevisionId]
  decisions : ReadOnlyArray[TriggerDecisionEvidence]
}

///|
pub impl @json.FromJson for TriggerAudit with fn from_json(json, path) {
  let documents : Array[TriggerDocumentLink]? = optional_field(
    json, path, "documents",
  )
  let inputs : Array[RevisionId] = required_field(json, path, "inputs")
  let outputs : Array[RevisionId] = required_field(json, path, "outputs")
  let decisions : Array[TriggerDecisionEvidence] = required_field(
    json, path, "decisions",
  )
  {
    documents: ReadOnlyArray::from_array(documents.unwrap_or([])),
    observed: required_field(json, path, "observed"),
    event: required_field(json, path, "event"),
    inputs: ReadOnlyArray::from_array(inputs),
    outputs: ReadOnlyArray::from_array(outputs),
    decisions: ReadOnlyArray::from_array(decisions),
  }
}
