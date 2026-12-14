///|
/// The sample and write paths have separate contracts. No read accepts a
/// caller identity, a new observation or an instruction to change a run.
#derive(Eq, Debug)
pub(all) enum TriggerQuery {
  List
  Show(TriggerKey)
  History(TriggerKey?)
  Approvals
  Actions
  Action(ActionItemId)
}

///|
pub impl ToJson for TriggerQuery with fn to_json(self) {
  match self {
    List => Json::string("List")
    Show(key) => union_variant("Show", ToJson::to_json(key))
    History(key) =>
      union_variant(
        "History",
        key.map(k => ToJson::to_json(k)).unwrap_or(Json::null()),
      )
    Approvals => Json::string("Approvals")
    Actions => Json::string("Actions")
    Action(id) => union_variant("Action", id.to_json())
  }
}

///|
pub impl @json.FromJson for TriggerQuery with fn from_json(json, path) {
  match json {
    String("List") => return List
    String("Approvals") => return Approvals
    String("Actions") => return Actions
    _ => ()
  }
  match expect_union_object(json, path) {
    ("Show", value) => Show(@json.from_json(value, path~))
    ("History", Null) => History(None)
    ("History", value) => History(Some(@json.from_json(value, path~)))
    ("Action", value) => Action(@json.from_json(value, path~))
    _ => raise path.error("invalid trigger query")
  }
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerRead {
  project : ProjectId
  run : LiveRunId?
  query : TriggerQuery
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerDefinition {
  overview : TriggerOverview?
  workflow : WireWorkflowName
  paused : Bool
  definition : String?
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerActivity {
  request : ActionItemId
  at : UnixMillis
  audit : TriggerAudit?
  status : String
  reason : String?
  answer : TriggerAnswer?
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerApproval {
  request : ActionItemId
  review : RevisionId
  expires : UnixMillis
  operation : TriggerKey
  destination : RevisionId
  worker : RevisionId
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerItem {
  request : ActionItemId
  question : Bool
  text : String
}

///|
#derive(Eq, Debug)
pub(all) enum TriggerDetail {
  Definition(TriggerDefinition)
  Activity(TriggerActivity)
  Adoption(TriggerAdoption)
  Evaluation(TriggerEvaluation)
  Approval(TriggerApproval)
  Action(TriggerItem)
}

///|
pub impl ToJson for TriggerDetail with fn to_json(self) {
  match self {
    Definition(d) => union_variant("Definition", ToJson::to_json(d))
    Adoption(a) => union_variant("Adoption", ToJson::to_json(a))
    Evaluation(a) => union_variant("Evaluation", ToJson::to_json(a))
    Activity(a) => union_variant("Activity", ToJson::to_json(a))
    Approval(a) => union_variant("Approval", ToJson::to_json(a))
    Action(a) => union_variant("Action", ToJson::to_json(a))
  }
}

///|
pub impl @json.FromJson for TriggerDetail with fn from_json(json, path) {
  match expect_union_object(json, path) {
    ("Definition", value) => Definition(@json.from_json(value, path~))
    ("Adoption", value) => Adoption(@json.from_json(value, path~))
    ("Evaluation", value) => Evaluation(@json.from_json(value, path~))
    ("Activity", value) => Activity(@json.from_json(value, path~))
    ("Approval", value) => Approval(@json.from_json(value, path~))
    ("Action", value) => Action(@json.from_json(value, path~))
    _ => raise path.error("invalid trigger detail")
  }
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerEntry {
  project : ProjectId
  run : LiveRunId
  rule : TriggerKey
  revision : WorkflowDigest
  detail : TriggerDetail
}

///|
#derive(Eq, Debug)
pub(all) struct TriggerReport {
  entries : ReadOnlyArray[TriggerEntry]
}

///|
pub impl ToJson for TriggerReport with fn to_json(self) {
  { "schema_version": 1, "entries": ToJson::to_json(self.entries) }
}

///|
pub impl @json.FromJson for TriggerReport with fn from_json(json, path) {
  guard json is { "schema_version": 1, "entries": Array(_), .. } else {
    raise path.error("unsupported trigger report")
  }
  let entries : Array[TriggerEntry] = required_field(json, path, "entries")
  { entries: ReadOnlyArray::from_array(entries), }
}

///|
pub let read_triggers : @proton_contract.Command[TriggerRead, TriggerReport] = @proton_contract.command(
  "read_triggers",
)
