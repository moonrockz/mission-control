// Wire DTOs and RPC command for inspecting consolidated out-of-band state
// store configuration, stream namespaces, and reserved governance capacity
// quotas (`STORE-1`, `STORE-2`).

///|
/// Immutable wire summary of `eventing-git` limits and reserved governance
/// quotas for `__mission-control__`.
#derive(Eq, Debug)
pub(all) struct WireStateStoreCapacityLimits {
  max_files : Int32
  max_blob_bytes : Int32
  max_total_bytes : Int32
  governance_reserved_files : Int32
  governance_reserved_bytes : Int32
  non_governance_max_files : Int32
  non_governance_max_bytes : Int32
  warning_percent : Int32
}

///|
pub impl ToJson for WireStateStoreCapacityLimits with fn to_json(self) {
  Json::object({
    "max_files": @json.to_json(self.max_files),
    "max_blob_bytes": @json.to_json(self.max_blob_bytes),
    "max_total_bytes": @json.to_json(self.max_total_bytes),
    "governance_reserved_files": @json.to_json(self.governance_reserved_files),
    "governance_reserved_bytes": @json.to_json(self.governance_reserved_bytes),
    "non_governance_max_files": @json.to_json(self.non_governance_max_files),
    "non_governance_max_bytes": @json.to_json(self.non_governance_max_bytes),
    "warning_percent": @json.to_json(self.warning_percent),
  })
}

///|
pub impl @json.FromJson for WireStateStoreCapacityLimits with fn from_json(
  json,
  path,
) {
  {
    max_files: required_field(json, path, "max_files"),
    max_blob_bytes: required_field(json, path, "max_blob_bytes"),
    max_total_bytes: required_field(json, path, "max_total_bytes"),
    governance_reserved_files: required_field(
      json, path, "governance_reserved_files",
    ),
    governance_reserved_bytes: required_field(
      json, path, "governance_reserved_bytes",
    ),
    non_governance_max_files: required_field(
      json, path, "non_governance_max_files",
    ),
    non_governance_max_bytes: required_field(
      json, path, "non_governance_max_bytes",
    ),
    warning_percent: required_field(json, path, "warning_percent"),
  }
}

///|
/// Read-only consolidated state store status for one workspace.
#derive(Eq, Debug)
pub(all) struct WireStateStoreStatus {
  workspace : WorkspaceRef
  enabled : Bool
  branch : WireJournalBranchName?
  namespaces : ReadOnlyArray[String]
  limits : WireStateStoreCapacityLimits
  problems : ReadOnlyArray[String]
}

///|
pub impl ToJson for WireStateStoreStatus with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("workspace", self.workspace.to_json()),
    ("enabled", Json::boolean(self.enabled)),
    (
      "namespaces",
      Json::array(self.namespaces.iter().map(Json::string).collect()),
    ),
    ("limits", self.limits.to_json()),
    ("problems", Json::array(self.problems.iter().map(Json::string).collect())),
  ])
  if self.branch is Some(b) {
    obj["branch"] = b.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireStateStoreStatus with fn from_json(json, path) {
  let namespaces : Array[String] = required_field(json, path, "namespaces")
  let problems : Array[String] = required_field(json, path, "problems")
  {
    workspace: required_field(json, path, "workspace"),
    enabled: required_field(json, path, "enabled"),
    branch: optional_field(json, path, "branch"),
    namespaces: ReadOnlyArray::from_array(namespaces),
    limits: required_field(json, path, "limits"),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Inspects consolidated `[state_store]` configuration, namespaces, capacity
/// quotas, and configuration conflict diagnostics for one workspace without
/// mutating Git refs or files.
pub let state_store_status : @proton_contract.Command[
  WorkspaceRef,
  WireStateStoreStatus,
] = @proton_contract.command("state_store_status")

///|
pub extend WireStateStoreCapacityLimits with Eq::{equal, not_equal}

///|
pub extend WireStateStoreCapacityLimits with @debug.Debug::{to_repr}

///|
pub extend WireStateStoreCapacityLimits with ToJson::{to_json}

///|
pub extend WireStateStoreCapacityLimits with @json.FromJson::{from_json}

///|
pub extend WireStateStoreStatus with Eq::{equal, not_equal}

///|
pub extend WireStateStoreStatus with @debug.Debug::{to_repr}

///|
pub extend WireStateStoreStatus with ToJson::{to_json}

///|
pub extend WireStateStoreStatus with @json.FromJson::{from_json}
