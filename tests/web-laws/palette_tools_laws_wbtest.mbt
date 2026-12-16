// Domain laws for Command Palette linkage to canonical `ToolSpec` metadata (PAL-1).

///|
test "law (PAL-1): all 9 server-backed palette actions resolve in @app.tool_registry and require a live server connection" {
  let project : @app.Project = {
    id: make_project_id(1U),
    title: try! @app.ProjectTitle("Demo"),
    caption: None,
    name: "demo",
    demo: false,
    registration: None,
    parent: None,
    backend: @app.BackendId::git(),
    path: "/tmp/demo",
    folder: Present,
    added: try! @app.UnixMillis(1000L),
    opened: None,
  }
  let workspace : @app.Workspace = {
    id: make_workspace_id(1U),
    name: try! @app.WorkspaceName("peer"),
    backend: @app.BackendId::git(),
    path: "/tmp/demo-peer",
    folder: Present,
    position: OnLine(
      line=try! @app.LineName("feat/peer"),
      revision=try! @app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    opened: None,
  }
  let server_backed : Array[(@state.Action, String)] = [
    (AddProject, "add_project"),
    (RemoveProject(project), "remove_project"),
    (CreateWorkspaceAction(project), "create_workspace"),
    (RenameWorkspaceAction(project, workspace), "rename_workspace"),
    (ResetWorkspaceAction(project, workspace), "reset_workspace"),
    (DeleteWorkspaceAction(project, workspace), "delete_workspace"),
    (RefreshProblems, "list_workspace_problems"),
    (OpenConfigEditor(User), "list_config_files"),
    (OpenConfigEditor(Global), "list_config_files"),
    (OpenConfigEditor(Project), "list_config_files"),
    (OpenConfigEditor(LocalOverride), "list_config_files"),
    (StopApp, "stop_app"),
  ]
  let disconnected = @state.Model(
    surface=Browser,
    instance=try! @app.InstanceName("stable"),
    primary_sidebar=Shown,
    window=Wide,
  )
  for pair in server_backed {
    let (action, expected_id) = pair
    assert_eq(action.tool_id(), Some(expected_id))
    assert_true(
      @app.find_tool_spec(expected_id) is Some(_),
      msg="missing ToolSpec for \{expected_id}",
    )
    assert_false(
      action.enabled(disconnected),
      msg="server-backed action \{expected_id} must be disabled when disconnected",
    )
  }

  let ui_local : Array[@state.Action] = [
    OpenProject(project),
    OpenWorkspace(project, workspace),
    SetPerspective(Knowledge),
    NavigateBack,
    NavigateForward,
    OpenSettings,
    ToggleDiagnostics(true),
    ToggleProblems(true),
    ToggleSectionReadingTime(Shown),
    ToggleVoiceNarration(Enabled),
    GoToNextProblem,
    GoToPreviousProblem,
    SetPrimarySidebar(Shown),
    ToggleNavigationPane(NavigationShown),
    ToggleInspectorPane(CompanionShown),
    ToggleSecondarySidebar(SecondaryShown),
    SetProjectHeader(HeaderExpanded),
  ]
  for action in ui_local {
    assert_eq(action.tool_id(), None)
  }

  // Every action returned by `@state.actions(model)` with a `tool_id()` resolves
  // in `@app.tool_registry` and is disabled while disconnected.
  for action in @state.actions(disconnected) {
    if action.tool_id() is Some(tid) {
      assert_true(
        @app.find_tool_spec(tid) is Some(_),
        msg="palette action tool_id \{tid} missing from tool_registry",
      )
      assert_false(
        action.enabled(disconnected),
        msg="palette action \{tid} must be disabled when disconnected",
      )
    }
  }
}
