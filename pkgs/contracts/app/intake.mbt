///|
/// Display fields returned by the provider. No issue body or comments.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct IssueSnapshot {
  url : String
  node_id : String
  title : String
  state : String
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct IntakeView {
  id : WorkItemRef?
  issue : IssueSnapshot
  observed_at : UnixMillis
  promotion : PromotionView?
  delivery : DeliveryView?
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PromotionView {
  discovery : WireDiscoveryId
  path : String
  digest : String
  preview : String?
  complete : Bool
  current_revision : Int32?
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DeliveryView {
  revision : Int32
  slug : String
  stream : String
  published : Bool
  outcome : String
  verification : String
  merge : String?
  checks : Array[CheckResult]
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct CheckResult {
  name : String
  result : String
  revision : String?
  evidence : String?
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PromoteItem {
  item : WorkItemRef
  bundle : String
  slug : String
  title : WireDiscoveryTitle?
  producer : WireProducerRef
  rationale : WireRationale
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PublishItem {
  item : WorkItemRef
  revision : WireRevisionNumber
  slug : String
  capability : String
  checks : Array[String]
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum IntakeQuery {
  Inspect(String)
  Show(WorkItemRef)
  List
  Preview(PromoteItem)
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum IntakeChange {
  Track(String, String)
  Promote(PromoteItem, String)
  Materialize(PublishItem)
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct QueryIntake {
  target : WorkspaceRef
  query : IntakeQuery
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ChangeIntake {
  target : WorkspaceRef
  change : IntakeChange
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum IntakeReply {
  Items(Array[IntakeView])
  Refused(String)
}

///|
pub let query_intake : @proton_contract.Command[QueryIntake, IntakeReply] = @proton_contract.command(
  "query_intake",
)

///|
pub let change_intake : @proton_contract.Command[ChangeIntake, IntakeReply] = @proton_contract.command(
  "change_intake",
)

///|
pub extend IssueSnapshot with ToJson::{to_json}

///|
pub extend IssueSnapshot with @json.FromJson::{from_json}

///|
pub extend IssueSnapshot with Eq::{equal, not_equal}

///|
pub extend IssueSnapshot with @debug.Debug::{to_repr}

///|
pub extend IntakeView with ToJson::{to_json}

///|
pub extend IntakeView with @json.FromJson::{from_json}

///|
pub extend IntakeView with Eq::{equal, not_equal}

///|
pub extend IntakeView with @debug.Debug::{to_repr}

///|
pub extend PromotionView with ToJson::{to_json}

///|
pub extend PromotionView with @json.FromJson::{from_json}

///|
pub extend PromotionView with Eq::{equal, not_equal}

///|
pub extend PromotionView with @debug.Debug::{to_repr}

///|
pub extend DeliveryView with ToJson::{to_json}

///|
pub extend DeliveryView with @json.FromJson::{from_json}

///|
pub extend DeliveryView with Eq::{equal, not_equal}

///|
pub extend DeliveryView with @debug.Debug::{to_repr}

///|
pub extend CheckResult with ToJson::{to_json}

///|
pub extend CheckResult with @json.FromJson::{from_json}

///|
pub extend CheckResult with Eq::{equal, not_equal}

///|
pub extend CheckResult with @debug.Debug::{to_repr}

///|
pub extend PromoteItem with ToJson::{to_json}

///|
pub extend PromoteItem with @json.FromJson::{from_json}

///|
pub extend PromoteItem with Eq::{equal, not_equal}

///|
pub extend PromoteItem with @debug.Debug::{to_repr}

///|
pub extend PublishItem with ToJson::{to_json}

///|
pub extend PublishItem with @json.FromJson::{from_json}

///|
pub extend PublishItem with Eq::{equal, not_equal}

///|
pub extend PublishItem with @debug.Debug::{to_repr}

///|
pub extend IntakeQuery with ToJson::{to_json}

///|
pub extend IntakeQuery with @json.FromJson::{from_json}

///|
pub extend IntakeQuery with Eq::{equal, not_equal}

///|
pub extend IntakeQuery with @debug.Debug::{to_repr}

///|
pub extend IntakeChange with ToJson::{to_json}

///|
pub extend IntakeChange with @json.FromJson::{from_json}

///|
pub extend IntakeChange with Eq::{equal, not_equal}

///|
pub extend IntakeChange with @debug.Debug::{to_repr}

///|
pub extend QueryIntake with ToJson::{to_json}

///|
pub extend QueryIntake with @json.FromJson::{from_json}

///|
pub extend QueryIntake with Eq::{equal, not_equal}

///|
pub extend QueryIntake with @debug.Debug::{to_repr}

///|
pub extend ChangeIntake with ToJson::{to_json}

///|
pub extend ChangeIntake with @json.FromJson::{from_json}

///|
pub extend ChangeIntake with Eq::{equal, not_equal}

///|
pub extend ChangeIntake with @debug.Debug::{to_repr}

///|
pub extend IntakeReply with ToJson::{to_json}

///|
pub extend IntakeReply with @json.FromJson::{from_json}

///|
pub extend IntakeReply with Eq::{equal, not_equal}

///|
pub extend IntakeReply with @debug.Debug::{to_repr}
