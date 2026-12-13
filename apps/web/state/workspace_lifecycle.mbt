// Pure workspace lifecycle modal dialog state machine and primary sidebar hover
// detail popover state (workspace-lifecycle-ui: UI-1, UI-2, UI-3).

///|
/// Phase of a workspace lifecycle modal dialog (`WsEditing`, `WsSubmitting(request_id)`,
/// or `WsRefused`). Carrying the monotonic `request_id` ensures stale replies from
/// a cancelled submission never close or overwrite a subsequently opened dialog.
#derive(Eq, Debug)
pub(all) enum WorkspaceDialogPhase {
  WsEditing
  WsSubmitting(Int64)
  WsRefused(String)
}

///|
pub extend WorkspaceDialogPhase with Eq::{equal, not_equal}

///|
pub extend WorkspaceDialogPhase with @debug.Debug::{to_repr}

///|
/// Discriminated union of the four Git worktree lifecycle modal dialogs.
#derive(Eq, Debug)
pub(all) enum WorkspaceDialogKind {
  Register(
    @app.Project,
    @app.WorkspaceChoices,
    String,
    @app.LocalBranch?,
    String?,
  )
  ReviewSaved(@app.Project, @app.WorkspaceChoices, ReadOnlyArray[String])
  Forget(@app.Project, @app.Workspace, String)
  ReadingChoices(@app.Project, @app.Workspace?, Int64)
  CreateWorktree(
    project~ : @app.Project,
    path~ : String,
    branch~ : String,
    start_point~ : String,
  )
  RenameBranch(
    project~ : @app.Project,
    workspace~ : @app.Workspace,
    new_branch~ : String,
  )
  ResetWorktree(
    project~ : @app.Project,
    workspace~ : @app.Workspace,
    target~ : String,
    hard~ : Bool,
  )
  DeleteWorktree(
    project~ : @app.Project,
    workspace~ : @app.Workspace,
    force~ : Bool,
  )
}

///|
pub extend WorkspaceDialogKind with Eq::{equal, not_equal}

///|
pub extend WorkspaceDialogKind with @debug.Debug::{to_repr}

///|
/// Pure state of the active workspace lifecycle modal dialog.
#derive(Eq, Debug)
pub struct WorkspaceDialogState {
  kind : WorkspaceDialogKind
  phase : WorkspaceDialogPhase
}

///|
pub extend WorkspaceDialogState with Eq::{equal, not_equal}

///|
pub extend WorkspaceDialogState with @debug.Debug::{to_repr}

///|
/// Returns the current Git branch name of a workspace when checked out on a branch.
pub fn workspace_branch_name(workspace : @app.Workspace) -> String {
  match workspace.position {
    OnLine(line~, ..) | Unborn(line~) => line.to_string()
    Detached(..) | Unversioned => ""
  }
}

///|
/// Opens a `CreateWorktree` dialog with clean default fields.
pub fn WorkspaceDialogState::create(
  project : @app.Project,
) -> WorkspaceDialogState {
  {
    kind: CreateWorktree(project~, path="", branch="", start_point=""),
    phase: WsEditing,
  }
}

///|
/// Opens a `RenameBranch` dialog pre-filled with the workspace's active branch.
pub fn WorkspaceDialogState::rename(
  project : @app.Project,
  workspace : @app.Workspace,
) -> WorkspaceDialogState {
  {
    kind: RenameBranch(
      project~,
      workspace~,
      new_branch=workspace_branch_name(workspace),
    ),
    phase: WsEditing,
  }
}

///|
/// Opens a `ResetWorktree` dialog with `hard` explicitly defaulting to `false`.
pub fn WorkspaceDialogState::reset(
  project : @app.Project,
  workspace : @app.Workspace,
) -> WorkspaceDialogState {
  {
    kind: ResetWorktree(project~, workspace~, target="", hard=false),
    phase: WsEditing,
  }
}

///|
/// Opens a `DeleteWorktree` dialog with `force` explicitly defaulting to `false`.
pub fn WorkspaceDialogState::delete(
  project : @app.Project,
  workspace : @app.Workspace,
) -> WorkspaceDialogState {
  { kind: DeleteWorktree(project~, workspace~, force=false), phase: WsEditing, }
}

///|
/// Updates the target folder path in `CreateWorktree`, ignoring edits while submitting.
pub fn WorkspaceDialogState::with_path(
  self : WorkspaceDialogState,
  path : String,
) -> WorkspaceDialogState {
  guard !(self.phase is WsSubmitting(_)) else { self }
  match self.kind {
    Register(p, c, _, b, _) =>
      { kind: Register(p, c, path, b, None), phase: WsEditing, }
    CreateWorktree(project~, branch~, start_point~, ..) =>
      {
        kind: CreateWorktree(project~, path~, branch~, start_point~),
        phase: WsEditing,
      }
    _ => self
  }
}

///|
/// Updates the branch name in `CreateWorktree`, ignoring edits while submitting.
pub fn WorkspaceDialogState::with_branch(
  self : WorkspaceDialogState,
  branch : String,
) -> WorkspaceDialogState {
  guard !(self.phase is WsSubmitting(_)) else { self }
  match self.kind {
    CreateWorktree(project~, path~, start_point~, ..) =>
      {
        kind: CreateWorktree(project~, path~, branch~, start_point~),
        phase: WsEditing,
      }
    _ => self
  }
}

///|
/// Updates the optional start point in `CreateWorktree`, ignoring edits while submitting.
pub fn WorkspaceDialogState::with_start_point(
  self : WorkspaceDialogState,
  start_point : String,
) -> WorkspaceDialogState {
  guard !(self.phase is WsSubmitting(_)) else { self }
  match self.kind {
    CreateWorktree(project~, path~, branch~, ..) =>
      {
        kind: CreateWorktree(project~, path~, branch~, start_point~),
        phase: WsEditing,
      }
    _ => self
  }
}

///|
/// Updates the new branch name in `RenameBranch`, ignoring edits while submitting.
pub fn WorkspaceDialogState::with_new_branch(
  self : WorkspaceDialogState,
  new_branch : String,
) -> WorkspaceDialogState {
  guard !(self.phase is WsSubmitting(_)) else { self }
  match self.kind {
    RenameBranch(project~, workspace~, ..) =>
      {
        kind: RenameBranch(project~, workspace~, new_branch~),
        phase: WsEditing,
      }
    _ => self
  }
}

///|
/// Updates the optional target ref in `ResetWorktree`, ignoring edits while submitting.
pub fn WorkspaceDialogState::with_target(
  self : WorkspaceDialogState,
  target : String,
) -> WorkspaceDialogState {
  guard !(self.phase is WsSubmitting(_)) else { self }
  match self.kind {
    ResetWorktree(project~, workspace~, hard~, ..) =>
      {
        kind: ResetWorktree(project~, workspace~, target~, hard~),
        phase: WsEditing,
      }
    _ => self
  }
}

///|
/// Toggles the `hard` reset opt-in flag in `ResetWorktree`, ignoring edits while submitting.
pub fn WorkspaceDialogState::with_hard(
  self : WorkspaceDialogState,
  hard : Bool,
) -> WorkspaceDialogState {
  guard !(self.phase is WsSubmitting(_)) else { self }
  match self.kind {
    ResetWorktree(project~, workspace~, target~, ..) =>
      {
        kind: ResetWorktree(project~, workspace~, target~, hard~),
        phase: WsEditing,
      }
    _ => self
  }
}

///|
/// Toggles the `force` delete opt-in flag in `DeleteWorktree`, ignoring edits while submitting.
pub fn WorkspaceDialogState::with_force(
  self : WorkspaceDialogState,
  force : Bool,
) -> WorkspaceDialogState {
  guard !(self.phase is WsSubmitting(_)) else { self }
  match self.kind {
    DeleteWorktree(project~, workspace~, ..) =>
      { kind: DeleteWorktree(project~, workspace~, force~), phase: WsEditing, }
    _ => self
  }
}

///|
/// Transitions the dialog to `WsSubmitting(request_id)`.
pub fn WorkspaceDialogState::submitting(
  self : WorkspaceDialogState,
  request_id~ : Int64 = 0L,
) -> WorkspaceDialogState {
  { ..self, phase: WsSubmitting(request_id), }
}

///|
/// Transitions the dialog to `WsRefused(message)` while preserving every user draft field.
pub fn WorkspaceDialogState::refused(
  self : WorkspaceDialogState,
  message : String,
) -> WorkspaceDialogState {
  { ..self, phase: WsRefused(message), }
}

///|
/// Validates the current draft and constructs the typed `ServerCall` to send,
/// or returns a plain-English refusal message if required inputs are missing.
pub fn WorkspaceDialogState::build_call(
  self : WorkspaceDialogState,
  request_id~ : Int64 = 0L,
) -> Result[ServerCall, String] {
  match self.kind {
    Register(p, _, path, branch, expected) => {
      guard !path.trim().is_empty() else {
        return Err("Choose a checkout or enter an absolute path.")
      }
      match branch {
        None =>
          Ok(
            BindCheckout(request_id, { project: p.id, path, branch: expected, }),
          )
        Some(b) =>
          Ok(
            BindBranch(request_id, {
              project: p.id,
              path,
              branch: b.name,
              tip: b.tip,
            }),
          )
      }
    }
    ReviewSaved(p, choices, paths) =>
      Ok(
        ConfirmSaved(request_id, {
          project: p.id,
          revision: choices.revision,
          paths,
        }),
      )
    Forget(p, w, revision) =>
      Ok(
        ForgetCheckout(request_id, {
          workspace: { project: p.id, workspace: w.id, },
          revision,
        }),
      )
    ReadingChoices(_, _, _) => Err("Wait for the workspace list.")
    CreateWorktree(project~, path~, branch~, start_point~) => {
      let clean_path = path.trim().to_owned()
      guard !clean_path.is_empty() else {
        return Err("Enter a folder path for the new worktree.")
      }
      let clean_branch = branch.trim().to_owned()
      guard !clean_branch.is_empty() else {
        return Err("Enter a branch name for the new worktree.")
      }
      let clean_start = start_point.trim().to_owned()
      let start_opt : String? = if clean_start.is_empty() {
        None
      } else {
        Some(clean_start)
      }
      Ok(
        CreateWorkspace(request_id, {
          project: project.id,
          path: clean_path,
          branch: clean_branch,
          start_point: start_opt,
        }),
      )
    }
    RenameBranch(project~, workspace~, new_branch~) => {
      let clean_branch = new_branch.trim().to_owned()
      guard !clean_branch.is_empty() else {
        return Err("Enter a new branch name.")
      }
      Ok(
        RenameWorkspace(request_id, {
          workspace: { project: project.id, workspace: workspace.id, },
          new_branch: clean_branch,
        }),
      )
    }
    ResetWorktree(project~, workspace~, target~, hard~) => {
      let clean_target = target.trim().to_owned()
      let target_opt : String? = if clean_target.is_empty() {
        None
      } else {
        Some(clean_target)
      }
      Ok(
        ResetWorkspace(request_id, {
          workspace: { project: project.id, workspace: workspace.id, },
          target: target_opt,
          hard,
        }),
      )
    }
    DeleteWorktree(project~, workspace~, force~) =>
      Ok(
        DeleteWorkspace(request_id, {
          workspace: { project: project.id, workspace: workspace.id, },
          force,
        }),
      )
  }
}

///|
/// Identifies which sidebar or Reading Packet card is currently hovered or
/// focused for the floating detail popover.
#derive(Eq, Debug)
pub(all) enum SidebarHoverTarget {
  HoveredProject(@app.ProjectId)
  HoveredWorkspace(@app.ProjectId, @app.WorkspaceId)
  HoveredPacketDoc(Int32)
  HoveredCurrentSpec(Int32)
}

///|
pub extend SidebarHoverTarget with Eq::{equal, not_equal}

///|
pub extend SidebarHoverTarget with @debug.Debug::{to_repr}

///|
/// Viewport-anchored position and identity of the primary sidebar hover detail popover.
#derive(Eq, Debug)
pub(all) struct SidebarHoverPopover {
  target : SidebarHoverTarget
  top_px : Int32
  left_px : Int32
}

///|
pub extend SidebarHoverPopover with Eq::{equal, not_equal}

///|
pub extend SidebarHoverPopover with @debug.Debug::{to_repr}

///|
/// DOM element ID of the primary input inside the workspace lifecycle modal dialog.
pub let workspace_dialog_primary_input_id : String = "ws-lifecycle-primary-input"

///|
fn Model::edit_membership(
  self : Model,
  edit : (WorkspaceDialogKind) -> WorkspaceDialogKind,
) -> (Model, Array[Effect]) {
  guard self.dialog is WorkspaceLifecycleDialog(state) &&
    !(state.phase is WsSubmitting(_)) else {
    return (self, [])
  }
  (
    {
      ..self,
      dialog: WorkspaceLifecycleDialog({
        kind: edit(state.kind),
        phase: WsEditing,
      }),
    },
    [],
  )
}

///|
fn Model::read_choices(
  self : Model,
  p : @app.Project,
  target : @app.Workspace?,
  source : @app.ChoiceSource,
) -> (Model, Array[Effect]) {
  let id = self.next_mutation_id
  let dialog = Dialog::WorkspaceLifecycleDialog({
    kind: ReadingChoices(p, target, id),
    phase: WsEditing,
  })
  let (next, calls) = if self.dialog
    is WorkspaceLifecycleDialog({ kind: Register(_, _, _, _, _), .. }) {
    ({ ..self, dialog, }, [])
  } else {
    self.open_dialog(dialog)
  }
  calls.push(Call(ReadChoices(id, { project: p.id, source, })))
  ({ ..next, next_mutation_id: id + 1L, }, calls)
}

///|
fn manual_registration(p : @app.Project) -> WorkspaceDialogState {
  let choices : @app.WorkspaceChoices = {
    revision: "",
    pending: false,
    paths: [],
    branches: [],
    primary: None,
  }
  { kind: Register(p, choices, "", None, None), phase: WsEditing, }
}
