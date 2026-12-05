///|
/// Wire request to `create_workspace` for adding a Git worktree.
#derive(Eq, Debug, ToJson)
pub(all) struct CreateWorkspace {
  project : ProjectId
  path : String
  branch : String
  start_point : String?
}

///|
pub impl @json.FromJson for CreateWorkspace with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    path: required_field(json, path, "path"),
    branch: required_field(json, path, "branch"),
    start_point: optional_field(json, path, "start_point"),
  }
}

///|
/// Wire request to `rename_workspace` for renaming the active Git branch.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RenameWorkspace {
  workspace : WorkspaceRef
  new_branch : String
}

///|
/// Wire request to `reset_workspace` for resetting a Git worktree.
#derive(Eq, Debug, ToJson)
pub(all) struct ResetWorkspace {
  workspace : WorkspaceRef
  target : String?
  hard : Bool
}

///|
pub impl @json.FromJson for ResetWorkspace with fn from_json(json, path) {
  {
    workspace: required_field(json, path, "workspace"),
    target: optional_field(json, path, "target"),
    hard: required_field(json, path, "hard"),
  }
}

///|
/// Wire request to `delete_workspace` for removing a non-default Git worktree.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DeleteWorkspace {
  workspace : WorkspaceRef
  force : Bool
}

///|
/// Wire reply returned by workspace lifecycle mutation commands
/// (`create_workspace`, `rename_workspace`, `reset_workspace`, `delete_workspace`).
#derive(Eq, Debug, ToJson)
pub(all) struct WorkspaceMutation {
  project : ProjectId
  workspace : WorkspaceId?
  action : String
  detail : String
  workspaces : ProjectWorkspaces
}

///|
pub impl @json.FromJson for WorkspaceMutation with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    action: required_field(json, path, "action"),
    detail: required_field(json, path, "detail"),
    workspaces: required_field(json, path, "workspaces"),
  }
}

///|
pub extend CreateWorkspace with Eq::{not_equal, equal}

///|
pub extend CreateWorkspace with @debug.Debug::{to_repr}

///|
pub extend CreateWorkspace with ToJson::{to_json}

///|
pub extend CreateWorkspace with @json.FromJson::{from_json}

///|
pub extend RenameWorkspace with Eq::{not_equal, equal}

///|
pub extend RenameWorkspace with @debug.Debug::{to_repr}

///|
pub extend RenameWorkspace with ToJson::{to_json}

///|
pub extend RenameWorkspace with @json.FromJson::{from_json}

///|
pub extend ResetWorkspace with Eq::{not_equal, equal}

///|
pub extend ResetWorkspace with @debug.Debug::{to_repr}

///|
pub extend ResetWorkspace with ToJson::{to_json}

///|
pub extend ResetWorkspace with @json.FromJson::{from_json}

///|
pub extend DeleteWorkspace with Eq::{not_equal, equal}

///|
pub extend DeleteWorkspace with @debug.Debug::{to_repr}

///|
pub extend DeleteWorkspace with ToJson::{to_json}

///|
pub extend DeleteWorkspace with @json.FromJson::{from_json}

///|
pub extend WorkspaceMutation with Eq::{not_equal, equal}

///|
pub extend WorkspaceMutation with @debug.Debug::{to_repr}

///|
pub extend WorkspaceMutation with ToJson::{to_json}

///|
pub extend WorkspaceMutation with @json.FromJson::{from_json}
