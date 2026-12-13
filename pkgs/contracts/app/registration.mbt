///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum ChoiceSource {
  Saved
  Discover
}

///|
#derive(Eq, Debug)
pub(all) enum TrackedRuns {
  Empty
  Available(RunsReport)
  Unavailable(String)
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ReadWorkspaceChoices {
  project : ProjectId
  source : ChoiceSource
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WorkspaceChoice {
  path : String
  opened : UnixMillis?
  branch : String?
  primary : Bool
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct LocalBranch {
  name : String
  tip : String
}

///|
#derive(Eq, Debug, ToJson)
pub(all) struct WorkspaceChoices {
  revision : String
  pending : Bool
  paths : ReadOnlyArray[WorkspaceChoice]
  branches : ReadOnlyArray[LocalBranch]
  primary : WorkspaceId?
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct BindWorkspace {
  project : ProjectId
  path : String
  branch : String?
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct BindExistingBranch {
  project : ProjectId
  path : String
  branch : String
  tip : String
}

///|
#derive(Eq, Debug, ToJson)
pub(all) struct ConfirmWorkspaces {
  project : ProjectId
  revision : String
  paths : ReadOnlyArray[String]
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ForgetWorkspace {
  workspace : WorkspaceRef
  revision : String
}

///|
pub impl @json.FromJson for WorkspaceChoices with fn from_json(json, path) {
  {
    revision: required_field(json, path, "revision"),
    pending: required_field(json, path, "pending"),
    paths: ReadOnlyArray::from_array(required_field(json, path, "paths")),
    branches: ReadOnlyArray::from_array(required_field(json, path, "branches")),
    primary: optional_field(json, path, "primary"),
  }
}

///|
pub impl @json.FromJson for ConfirmWorkspaces with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    revision: required_field(json, path, "revision"),
    paths: ReadOnlyArray::from_array(required_field(json, path, "paths")),
  }
}

///|
pub impl ToJson for TrackedRuns with fn to_json(self) {
  match self {
    Empty => Json::string("Empty")
    Available(report) => ProjectRuns::Available(report).to_json()
    Unavailable(reason) => ProjectRuns::Unavailable(reason).to_json()
  }
}

///|
pub impl @json.FromJson for TrackedRuns with fn from_json(json, path) {
  if json is String("Empty") {
    return Empty
  }
  let runs : ProjectRuns = @json.from_json(json, path~)
  match runs {
    Available(r) => Available(r)
    Unavailable(reason) => Unavailable(reason)
  }
}

///|
pub extend ChoiceSource with ToJson::{to_json}

///|
pub extend ChoiceSource with Eq::{equal, not_equal}

///|
pub extend ChoiceSource with @debug.Debug::{to_repr}

///|
pub extend TrackedRuns with ToJson::{to_json}

///|
pub extend TrackedRuns with Eq::{equal, not_equal}

///|
pub extend TrackedRuns with @debug.Debug::{to_repr}

///|
pub extend ReadWorkspaceChoices with ToJson::{to_json}

///|
pub extend ReadWorkspaceChoices with Eq::{equal, not_equal}

///|
pub extend ReadWorkspaceChoices with @debug.Debug::{to_repr}

///|
pub extend WorkspaceChoice with ToJson::{to_json}

///|
pub extend WorkspaceChoice with Eq::{equal, not_equal}

///|
pub extend WorkspaceChoice with @debug.Debug::{to_repr}

///|
pub extend LocalBranch with ToJson::{to_json}

///|
pub extend LocalBranch with Eq::{equal, not_equal}

///|
pub extend LocalBranch with @debug.Debug::{to_repr}

///|
pub extend WorkspaceChoices with ToJson::{to_json}

///|
pub extend WorkspaceChoices with Eq::{equal, not_equal}

///|
pub extend WorkspaceChoices with @debug.Debug::{to_repr}

///|
pub extend BindWorkspace with ToJson::{to_json}

///|
pub extend BindWorkspace with Eq::{equal, not_equal}

///|
pub extend BindWorkspace with @debug.Debug::{to_repr}

///|
pub extend BindExistingBranch with ToJson::{to_json}

///|
pub extend BindExistingBranch with Eq::{equal, not_equal}

///|
pub extend BindExistingBranch with @debug.Debug::{to_repr}

///|
pub extend ConfirmWorkspaces with ToJson::{to_json}

///|
pub extend ConfirmWorkspaces with Eq::{equal, not_equal}

///|
pub extend ConfirmWorkspaces with @debug.Debug::{to_repr}

///|
pub extend ForgetWorkspace with ToJson::{to_json}

///|
pub extend ForgetWorkspace with Eq::{equal, not_equal}

///|
pub extend ForgetWorkspace with @debug.Debug::{to_repr}

///|
#derive(Eq, Debug, ToJson)
pub(all) struct RegistrationInfo {
  revision : String
  pending : Bool
  linked : ReadOnlyArray[WorkspaceId]
}

///|
pub impl @json.FromJson for RegistrationInfo with fn from_json(json, path) {
  {
    revision: required_field(json, path, "revision"),
    pending: required_field(json, path, "pending"),
    linked: ReadOnlyArray::from_array(required_field(json, path, "linked")),
  }
}
