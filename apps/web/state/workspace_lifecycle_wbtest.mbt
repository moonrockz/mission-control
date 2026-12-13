// Whitebox tests for workspace lifecycle dialog state machine, palette guards,
// mutation reconciliation, and sidebar hover detail popover transitions.

///|
fn git_project(number : Int32, path : String) -> @app.Project raise {
  let base = project(number, path)
  { ..base, backend: @app.BackendId::git(), }
}

///|
fn git_ws(
  number : Int32,
  name : String,
  path : String,
  branch : String,
) -> @app.Workspace raise {
  let line = @app.LineName(branch)
  let rev = @app.RevisionId("0123456789abcdef0123456789abcdef01234567")
  {
    id: ws_id(number),
    name: @app.WorkspaceName(name),
    backend: @app.BackendId::git(),
    path,
    folder: Present,
    position: OnLine(line~, revision=rev),
    opened: None,
  }
}

///|
test "workspace lifecycle actions appear for Git projects, respect default delete guard, and stay hidden for plain folders" {
  let folder_proj = project(1, "/code/plain")
  let git_proj = git_project(2, "/code/payments")
  let main_ws = git_ws(1, "payments", "/code/payments", "main")
  let feat_ws = git_ws(2, "payments-feat", "/code/payments-feat", "feat/ui")
  let set = @app.WorkspaceSet([main_ws, feat_ws], default_id=main_ws.id).with_registration(
    Some({ revision: "1", pending: false, linked: [feat_ws.id], }),
  )

  let view = TestView()
  view.send(ConnectionChanged(Connected))
  view.send(ProjectsListed([folder_proj, git_proj]))

  // Plain folder project lists no workspace lifecycle actions.
  view.send(ActionChosen(OpenProject(folder_proj)))
  view.reply("list_workspaces", @app.ProjectWorkspaces::Empty)
  let folder_titles = actions(view.model).map(Action::title)
  assert_false(folder_titles.contains("Create worktree workspace…"))
  assert_false(folder_titles.contains("Rename workspace branch…"))
  assert_false(folder_titles.contains("Reset workspace…"))
  assert_false(folder_titles.contains("Delete workspace…"))

  // Open Git project on default workspace: Create, Rename, Reset appear; Delete does NOT.
  view.send(ActionChosen(OpenProject(git_proj)))
  view.reply("list_workspaces", @app.ProjectWorkspaces::Populated(set))
  let main_titles = actions(view.model).map(Action::title)
  assert_true(main_titles.contains("Create worktree workspace…"))
  assert_true(main_titles.contains("Rename workspace branch…"))
  assert_true(main_titles.contains("Reset workspace…"))
  assert_true(main_titles.contains("Delete workspace…"))
  assert_true(DeleteWorkspaceAction(git_proj, feat_ws).enabled(view.model))
  assert_true(main_titles.contains("Add workspace…"))
  assert_true(main_titles.contains("Forget workspace…"))
  assert_false(DeleteWorkspaceAction(git_proj, main_ws).enabled(view.model))

  // An open checkout is protected even before the server confirms the new default.
  view.send(ActionChosen(OpenWorkspace(git_proj, feat_ws)))
  let feat_titles = actions(view.model).map(Action::title)
  assert_false(feat_titles.contains("Delete workspace…"))
  assert_false(DeleteWorkspaceAction(git_proj, feat_ws).enabled(view.model))
}

///|
test "CreateWorktree preserves draft inputs on server refusal and opens new workspace on success" {
  let git_proj = git_project(2, "/code/payments")
  let main_ws = git_ws(1, "payments", "/code/payments", "main")
  let new_ws = git_ws(2, "payments-ui", "/code/payments-ui", "feat/ui")
  let initial_set = @app.WorkspaceSet([main_ws], default_id=main_ws.id)
  let after_set = @app.WorkspaceSet([main_ws, new_ws], default_id=main_ws.id)

  let view = TestView()
  view.send(ConnectionChanged(Connected))
  view.send(ProjectsListed([git_proj]))
  view.send(ActionChosen(OpenProject(git_proj)))
  view.reply("list_workspaces", @app.ProjectWorkspaces::Populated(initial_set))
  ignore(view.take_page())

  view.send(ActionChosen(CreateWorkspaceAction(git_proj)))
  assert_true(
    view.model.dialog
    is WorkspaceLifecycleDialog({ kind: CreateWorktree(..), phase: WsEditing, }),
  )

  // Submitting with empty fields refuses client-side without calling server.
  view.send(WorkspaceDialogSubmitted)
  assert_true(
    view.model.dialog is WorkspaceLifecycleDialog({ phase: WsRefused(_), .. }),
  )

  // Fill fields and submit.
  view.send(WorkspaceDialogPathTyped("/code/payments-ui"))
  view.send(WorkspaceDialogBranchTyped("feat/ui"))
  view.send(WorkspaceDialogStartPointTyped("main"))
  view.send(WorkspaceDialogSubmitted)
  assert_true(
    view.model.dialog
    is WorkspaceLifecycleDialog({ phase: WsSubmitting(_), .. }),
  )
  assert_true(view.waiting().contains("app:create_workspace"))

  // Server refusal keeps dialog open and preserves all typed inputs.
  view.refuse("create_workspace", "Branch feat/ui already exists.")
  assert_eq(
    view.model.dialog,
    WorkspaceLifecycleDialog({
      kind: CreateWorktree(
        project=git_proj,
        path="/code/payments-ui",
        branch="feat/ui",
        start_point="main",
      ),
      phase: WsRefused("Branch feat/ui already exists."),
    }),
  )

  // Fix branch and succeed -> dialog closes and active workspace switches to new_ws.
  view.send(WorkspaceDialogBranchTyped("feat/ui-2"))
  view.send(WorkspaceDialogSubmitted)
  let mutation : @app.WorkspaceMutation = {
    project: git_proj.id,
    workspace: Some(new_ws.id),
    action: "create",
    detail: "Created worktree payments-ui",
    workspaces: @app.ProjectWorkspaces::Populated(after_set),
  }
  view.reply("create_workspace", mutation)
  assert_eq(view.model.dialog, NoDialog)
  assert_eq(view.model.active_workspace_id(), Some(new_ws.id))
}

///|
test "ResetWorktree defaults hard=false, preserves state on dirty refusal, and DeleteWorktree falls back to default" {
  let git_proj = git_project(2, "/code/payments")
  let main_ws = git_ws(1, "payments", "/code/payments", "main")
  let feat_ws = git_ws(2, "payments-feat", "/code/payments-feat", "feat/ui")
  let two_set = @app.WorkspaceSet([main_ws, feat_ws], default_id=main_ws.id).with_registration(
    Some({ revision: "1", pending: false, linked: [feat_ws.id], }),
  )
  let one_set = @app.WorkspaceSet([main_ws], default_id=main_ws.id)

  let view = TestView()
  view.send(ConnectionChanged(Connected))
  view.send(ProjectsListed([git_proj]))
  view.send(ActionChosen(OpenProject(git_proj)))
  view.reply("list_workspaces", @app.ProjectWorkspaces::Populated(two_set))
  view.send(ActionChosen(OpenWorkspace(git_proj, feat_ws)))

  // Open Reset dialog: hard defaults to false.
  view.send(ActionChosen(ResetWorkspaceAction(git_proj, feat_ws)))
  assert_eq(
    view.model.dialog,
    WorkspaceLifecycleDialog({
      kind: ResetWorktree(
        project=git_proj,
        workspace=feat_ws,
        target="",
        hard=false,
      ),
      phase: WsEditing,
    }),
  )
  view.send(WorkspaceDialogSubmitted)
  view.refuse("reset_workspace", "Worktree has uncommitted changes.")
  assert_true(
    view.model.dialog
    is WorkspaceLifecycleDialog(
      {
        kind: ResetWorktree(hard=false, ..),
        phase: WsRefused("Worktree has uncommitted changes."),
      },
    ),
  )
  // User checks hard reset and resubmits.
  view.send(WorkspaceDialogHardToggled(true))
  view.send(WorkspaceDialogSubmitted)
  view.reply("reset_workspace", @app.WorkspaceMutation::{
    project: git_proj.id,
    workspace: Some(feat_ws.id),
    action: "reset",
    detail: "Reset worktree payments-feat",
    workspaces: @app.ProjectWorkspaces::Populated(two_set),
  })
  assert_eq(view.model.dialog, NoDialog)

  // Delete the inactive worktree from its own card.
  view.send(ActionChosen(OpenWorkspace(git_proj, main_ws)))
  view.send(ActionChosen(DeleteWorkspaceAction(git_proj, feat_ws)))
  assert_true(
    view.model.dialog
    is WorkspaceLifecycleDialog(
      { kind: DeleteWorktree(force=false, ..), phase: WsEditing, },
    ),
  )
  view.send(WorkspaceDialogSubmitted)
  view.reply("delete_workspace", @app.WorkspaceMutation::{
    project: git_proj.id,
    workspace: Some(feat_ws.id),
    action: "delete",
    detail: "Deleted worktree payments-feat",
    workspaces: @app.ProjectWorkspaces::Populated(one_set),
  })
  assert_eq(view.model.dialog, NoDialog)
  assert_eq(view.model.active_workspace_id(), Some(main_ws.id))
}

///|
test "sidebar hover popover tracks hovered target and clears on Escape or dialog open" {
  let git_proj = git_project(2, "/code/payments")
  let view = TestView()
  view.send(ConnectionChanged(Connected))
  view.send(ProjectsListed([git_proj]))
  let pop : SidebarHoverPopover = {
    target: HoveredProject(git_proj.id),
    top_px: 120,
    left_px: 280,
  }
  view.send(SidebarHoverShown(pop))
  assert_eq(view.model.sidebar_hover, Some(pop))
  assert_true(
    view.model.shortcut_msg(DismissOverlay) is Some(SidebarHoverCleared),
  )
  view.send(SidebarHoverCleared)
  assert_eq(view.model.sidebar_hover, None)

  // Opening a modal dialog automatically clears the hover popover.
  view.send(SidebarHoverShown(pop))
  view.send(ActionChosen(AddProject))
  assert_eq(view.model.sidebar_hover, None)
}

///|
test "stale workspace mutation reply or refusal does not close or corrupt a newly opened dialog" {
  let git_proj = git_project(2, "/code/payments")
  let main_ws = git_ws(1, "payments", "/code/payments", "main")
  let peer_ws = git_ws(2, "payments-peer", "/code/payments-peer", "feat/peer")
  let ws_set = try! @app.WorkspaceSet([main_ws, peer_ws], default_id=main_ws.id)
  let view = TestView()
  view.send(ConnectionChanged(Connected))
  view.send(ProjectsListed([git_proj]))
  view.send(HashChanged(ProjectRoute(git_proj.id)))
  view.reply("open_project", git_proj)
  view.reply("list_workspaces", @app.ProjectWorkspaces::Populated(ws_set))

  // Submit a CreateWorktree dialog, cancel it while in flight, then open a RenameBranch dialog.
  view.send(ActionChosen(CreateWorkspaceAction(git_proj)))
  view.send(WorkspaceDialogPathTyped("/code/payments-slow"))
  view.send(WorkspaceDialogBranchTyped("feat/slow"))
  view.send(WorkspaceDialogSubmitted)
  assert_true(view.waiting().contains("app:create_workspace"))
  view.send(DialogClosed(WorkspaceLifecycleElement))
  view.send(ActionChosen(RenameWorkspaceAction(git_proj, peer_ws)))
  let expected_rename = view.model.dialog
  assert_true(
    expected_rename
    is WorkspaceLifecycleDialog({ kind: RenameBranch(..), phase: WsEditing, }),
  )

  // Stale failure from the cancelled create_workspace must NOT corrupt the open Rename dialog.
  view.refuse("create_workspace", "Slow create failed")
  assert_eq(view.model.dialog, expected_rename)
  assert_eq(view.model.notice, Some("Slow create failed"))

  // Submit another create, cancel it, open Reset dialog; stale success reconciles workspaces without closing Reset.
  view.send(DialogClosed(WorkspaceLifecycleElement))
  view.send(ActionChosen(CreateWorkspaceAction(git_proj)))
  view.send(WorkspaceDialogPathTyped("/code/payments-slow2"))
  view.send(WorkspaceDialogBranchTyped("feat/slow2"))
  view.send(WorkspaceDialogSubmitted)
  view.send(DialogClosed(WorkspaceLifecycleElement))
  view.send(ActionChosen(ResetWorkspaceAction(git_proj, peer_ws)))
  let expected_reset = view.model.dialog
  view.reply("create_workspace", @app.WorkspaceMutation::{
    project: git_proj.id,
    workspace: Some(peer_ws.id),
    action: "create",
    detail: "Created slow2",
    workspaces: @app.ProjectWorkspaces::Populated(ws_set),
  })
  assert_eq(view.model.dialog, expected_reset)
}
