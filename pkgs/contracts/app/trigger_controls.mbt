///|
/// An exact, qualified name. It is never a file path or a provider command.
#derive(Eq, Hash, Debug)
pub struct TriggerKey {
  text : String
}

///|
#derive(Debug)
pub suberror TriggerKeyError {
  InvalidTriggerKey
}

///|
pub fn TriggerKey::TriggerKey(
  text : String,
) -> TriggerKey raise TriggerKeyError {
  guard !text.is_empty() else { raise InvalidTriggerKey }
  for ch in text {
    if ch <= ' ' || ch == '\u007f' {
      raise InvalidTriggerKey
    }
  }
  { text, }
}

///|
pub impl ToJson for TriggerKey with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for TriggerKey with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  TriggerKey(text) catch {
    _ => raise path.error("expected a trigger key")
  }
}

///|
/// Clients supply the reviewed revision and intent. The authenticated
/// principal and the worker's effective permissions come from the host.
#derive(Eq, Debug)
pub(all) enum TriggerControl {
  Adopt(RevisionId, UnixMillis)
  Pause
  Resume
  Grant(UnixMillis)
  Revoke(RevisionId)
  Approve(ActionItemId, RevisionId)
  Reject(ActionItemId, RevisionId)
  Respond(ActionItemId, TriggerAnswer)
}

///|
pub impl ToJson for TriggerControl with fn to_json(self) {
  match self {
    Adopt(review, issued) =>
      union_variant("Adopt", [review.to_json(), issued.to_json()])
    Pause => Json::string("Pause")
    Resume => Json::string("Resume")
    Grant(until) => union_variant("Grant", until.to_json())
    Revoke(grant) => union_variant("Revoke", grant.to_json())
    Approve(id, review) =>
      union_variant("Approve", [id.to_json(), review.to_json()])
    Respond(id, answer) =>
      union_variant("Respond", [id.to_json(), ToJson::to_json(answer)])
    Reject(id, review) =>
      union_variant("Reject", [id.to_json(), review.to_json()])
  }
}

///|
pub impl @json.FromJson for TriggerControl with fn from_json(json, path) {
  match json {
    String("Pause") => return Pause
    String("Resume") => return Resume
    _ => ()
  }
  match expect_union_object(json, path) {
    ("Adopt", [review, issued]) =>
      Adopt(@json.from_json(review, path~), @json.from_json(issued, path~))
    ("Grant", value) => Grant(@json.from_json(value, path~))
    ("Revoke", value) => Revoke(@json.from_json(value, path~))
    ("Approve", [id, review]) =>
      Approve(@json.from_json(id, path~), @json.from_json(review, path~))
    ("Respond", [id, answer]) =>
      Respond(@json.from_json(id, path~), @json.from_json(answer, path~))
    ("Reject", [id, review]) =>
      Reject(@json.from_json(id, path~), @json.from_json(review, path~))
    _ => raise path.error("invalid trigger control")
  }
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerMutation {
  project : ProjectId
  run : LiveRunId
  rule : TriggerKey
  revision : WorkflowDigest
  mutation : RevisionId
  control : TriggerControl
}

///|
/// Grant operations return the grant reference. Other changes return their
/// stable receipt reference. A retry returns the original timestamp.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerReceipt {
  reference : RevisionId
  at : UnixMillis
}

///|
pub let control_trigger : @proton_contract.Command[
  TriggerMutation,
  TriggerReceipt,
] = @proton_contract.command("control_trigger")
