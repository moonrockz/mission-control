///|
/// Only the simulation contract can carry a sample. A live evaluation
/// identifies a pinned rule and leaves event selection to the server.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerSelection {
  project : ProjectId
  run : LiveRunId
  rule : TriggerKey
  revision : WorkflowDigest
}

///|
#derive(Eq, Debug)
pub(all) enum TriggerExample {
  Started
  Blocked
  Completed
  Cancelled
  Stage(WireStageId)
  Step(WireStepId)
  Health(RunHealth, RunHealth)
  CommitBudget
  LineBudget
  Added(TriggerKey, String)
  Modified(TriggerKey, String)
  Deleted(TriggerKey, String)
  Renamed(TriggerKey, String, String)
}

///|
pub impl ToJson for TriggerExample with fn to_json(self) {
  match self {
    Started => Json::string("Started")
    Blocked => Json::string("Blocked")
    Completed => Json::string("Completed")
    Cancelled => Json::string("Cancelled")
    Stage(stage) => union_variant("Stage", stage.to_json())
    Step(step) => union_variant("Step", step.to_json())
    Health(before, after) =>
      union_variant("Health", [before.to_json(), after.to_json()])
    CommitBudget => Json::string("CommitBudget")
    LineBudget => Json::string("LineBudget")
    Added(root, path) => union_variant("Added", ToJson::to_json((root, path)))
    Modified(root, path) =>
      union_variant("Modified", ToJson::to_json((root, path)))
    Deleted(root, path) =>
      union_variant("Deleted", ToJson::to_json((root, path)))
    Renamed(root, before, after) =>
      union_variant("Renamed", ToJson::to_json((root, before, after)))
  }
}

///|
pub impl @json.FromJson for TriggerExample with fn from_json(json, path) {
  match json {
    String("Started") => return Started
    String("Blocked") => return Blocked
    String("Completed") => return Completed
    String("Cancelled") => return Cancelled
    String("CommitBudget") => return CommitBudget
    String("LineBudget") => return LineBudget
    _ => ()
  }
  match expect_union_object(json, path) {
    ("Stage", id) => Stage(@json.from_json(id, path~))
    ("Step", id) => Step(@json.from_json(id, path~))
    ("Health", [before, after]) =>
      Health(@json.from_json(before, path~), @json.from_json(after, path~))
    ("Added", [root, String(name)]) => Added(@json.from_json(root, path~), name)
    ("Modified", [root, String(name)]) =>
      Modified(@json.from_json(root, path~), name)
    ("Deleted", [root, String(name)]) =>
      Deleted(@json.from_json(root, path~), name)
    ("Renamed", [root, String(before), String(after)]) =>
      Renamed(@json.from_json(root, path~), before, after)
    _ => raise path.error("invalid trigger example")
  }
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerSample {
  stage : WireStageId
  step : WireStepId?
  health : RunHealth?
  event : TriggerExample
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TriggerSimulation {
  selection : TriggerSelection
  sample : TriggerSample?
}

///|
#derive(Eq, Debug)
pub(all) struct TriggerEvaluation {
  matches : Bool
  conditions : String
  operation : TriggerKey
  policy : String
  rights : ReadOnlyArray[TriggerKey]
  missing : ReadOnlyArray[TriggerKey]
  paused : Bool
  request : ActionItemId?
}

///|
pub impl ToJson for TriggerEvaluation with fn to_json(self) {
  {
    "matches": self.matches,
    "conditions": self.conditions,
    "operation": ToJson::to_json(self.operation),
    "policy": self.policy,
    "rights": ToJson::to_json(self.rights),
    "missing": ToJson::to_json(self.missing),
    "paused": self.paused,
    "request": self.request.map(id => id.to_json()).unwrap_or(Json::null()),
  }
}

///|
pub impl @json.FromJson for TriggerEvaluation with fn from_json(json, path) {
  guard json is { "request": _, .. } else {
    raise path.error("missing request")
  }
  let conditions : String = required_field(json, path, "conditions")
  let policy : String = required_field(json, path, "policy")
  guard ["match", "cleared", "unknown"].contains(conditions) else {
    raise path.error("invalid conditions")
  }
  guard [
    "automatic", "notify", "approval_required", "preauthorized", "denied", "prohibited",
    "unavailable",
  ].contains(policy) else {
    raise path.error("invalid policy")
  }
  let rights : Array[TriggerKey] = required_field(json, path, "rights")
  let missing : Array[TriggerKey] = required_field(json, path, "missing")
  {
    matches: required_field(json, path, "matches"),
    conditions,
    operation: required_field(json, path, "operation"),
    policy,
    rights: ReadOnlyArray::from_array(rights),
    missing: ReadOnlyArray::from_array(missing),
    paused: required_field(json, path, "paused"),
    request: optional_field(json, path, "request"),
  }
}

///|
pub let simulate_trigger : @proton_contract.Command[
  TriggerSimulation,
  TriggerEvaluation,
] = @proton_contract.command("simulate_trigger")

///|
pub let evaluate_trigger : @proton_contract.Command[
  TriggerSelection,
  TriggerEvaluation,
] = @proton_contract.command("evaluate_trigger")
