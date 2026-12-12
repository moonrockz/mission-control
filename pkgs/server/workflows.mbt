// Server command handlers for the four shared workflow contract commands:
// `list_workflows`, `show_workflow`, `validate_workflows`, and
// `inspect_effective_workflow` (design WIRE-1).

///|
/// Resolves the workspace root and reads its `WorkflowFiles` once per request,
/// returning `Err(reason)` when the workspace or folder is unavailable.
async fn App::read_workflow_files_for(
  self : App,
  target : @app.WorkspaceRef,
) -> Result[@core.WorkflowFiles, String] noraise {
  let ws_root = self.resolve_workspace_root(target) catch {
    Refusal(reason) => return Err(reason)
  }
  match self.machine.real_path(ws_root) {
    Resolved(_) => ()
    Missing =>
      return Err("Workspace folder is missing: \{ws_root.to_string()}.")
    TimedOut =>
      return Err(
        "Timed out resolving workspace folder: \{ws_root.to_string()}.",
      )
    Failed(reason) => return Err("Cannot access workspace folder: \{reason}.")
  }
  let workflow_paths = CommentsPaths(ws_root) catch {
    Refusal(reason) => return Err(reason)
  }
  Ok(read_workspace_workflow_files(workflow_paths, Listings(workflow_paths)))
}

///|
/// Lists all available workflow packs (built-in, policy root, and workspace)
/// for one peer workspace.
async fn App::list_workflows(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceWorkflows noraise {
  match self.read_workflow_files_for(target) {
    Ok(files) => @core.list_workspace_workflows(target.workspace, files)
    Err(reason) => Unavailable(workspace=target.workspace, reason~)
  }
}

///|
/// Shows the detailed structure of one workflow pack by name.
async fn App::show_workflow(
  self : App,
  request : @app.ShowWorkflowRequest,
) -> @app.WorkflowDetailReply noraise {
  match self.read_workflow_files_for(request.workspace) {
    Ok(files) =>
      @core.show_workspace_workflow(
        request.workspace.workspace,
        request.name,
        files,
      )
    Err(reason) => Unavailable(workspace=request.workspace.workspace, reason~)
  }
}

///|
/// Validates all workflow packs, nested references, cycles, caps, merge
/// problems, and embedded pack tests for one peer workspace.
async fn App::validate_workflows(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkflowValidationReply noraise {
  match self.read_workflow_files_for(target) {
    Ok(files) => @core.validate_workspace_workflows(target.workspace, files)
    Err(reason) => Unavailable(workspace=target.workspace, reason~)
  }
}

///|
/// Inspects the effective merged workflow for one peer workspace.
async fn App::inspect_effective_workflow(
  self : App,
  request : @app.InspectWorkflowRequest,
) -> @app.EffectiveWorkflowReply noraise {
  match self.read_workflow_files_for(request.workspace) {
    Ok(files) =>
      @core.inspect_workspace_effective_workflow(
        request.workspace.workspace,
        request.preset,
        files,
      )
    Err(reason) => Unavailable(workspace=request.workspace.workspace, reason~)
  }
}
