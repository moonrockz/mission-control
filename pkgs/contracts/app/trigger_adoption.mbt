///|
/// Review one qualified rule on one selected run. Each confirmation is
/// independent, so a stale run cannot roll back a peer's successful change.
#derive(Eq, Debug, ToJson)
pub(all) struct TriggerAdoption {
  previous : String
  definition : String
  obsolete : ReadOnlyArray[ActionItemId]
  in_flight : ReadOnlyArray[ActionItemId]
  permitted : Bool
  issued : UnixMillis
  review : RevisionId
}

///|
pub impl @json.FromJson for TriggerAdoption with fn from_json(json, path) {
  let obsolete : Array[ActionItemId] = required_field(json, path, "obsolete")
  let in_flight : Array[ActionItemId] = required_field(json, path, "in_flight")
  {
    previous: required_field(json, path, "previous"),
    definition: required_field(json, path, "definition"),
    obsolete: ReadOnlyArray::from_array(obsolete),
    in_flight: ReadOnlyArray::from_array(in_flight),
    permitted: required_field(json, path, "permitted"),
    issued: required_field(json, path, "issued"),
    review: required_field(json, path, "review"),
  }
}

///|
pub let preview_adoption : @proton_contract.Command[
  TriggerSelection,
  TriggerAdoption,
] = @proton_contract.command("preview_adoption")
