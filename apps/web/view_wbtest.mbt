///|
test "a long path keeps its last two names" {
  let rows = [
    ("/home/ada/code/alpha/research", "/home/ada/code", "/alpha/research"),
    ("C:\\Users\\ada\\beta\\research", "C:\\Users\\ada", "\\beta\\research"),
    ("\\\\server\\share\\docs\\plans", "\\\\server\\share", "\\docs\\plans"),
    // A short path is complete in one part.
    ("/code/research", "", "/code/research"),
    ("C:\\research", "", "C:\\research"),
    ("C:\\code\\research", "", "C:\\code\\research"),
    ("/", "", "/"),
    ("C:\\", "", "C:\\"),
    ("research", "", "research"),
    // On Linux a name can have a backslash.
    ("/home/ada/a\\b/research", "/home/ada", "/a\\b/research"),
  ]
  for row in rows {
    let (path, head, tail) = row
    assert_eq(PathParts::of_path(path), { head, tail, })
  }
}

///|
test "the status bar has a text for each state of the connection" {
  assert_eq(
    [Connecting, Connected, Reconnecting, Restarted, Stopped].map(
      connection_text,
    ),
    [
      "Connecting…", "Connected", "Reconnecting…", "Not connected", "Not connected",
    ],
  )
}

///|
test "the status bar names the kind of the view" {
  assert_eq([@app.Surface::Browser, Desktop].map(surface_text), [
    "Browser", "Desktop",
  ])
}

///|
test "a view that ended says how to open Mission Control again" {
  let stable = @app.InstanceName("stable")
  let other = @app.InstanceName("review-42")
  let text = fn(connection, surface, instance) {
    EndText::of_view(connection, surface, instance).map(text => {
      text.before + text.command + text.after
    })
  }
  assert_eq(
    text(Restarted, Browser, stable),
    Some("Mission Control restarted. Run mission-control web to open it again."),
  )
  assert_eq(
    text(Restarted, Desktop, stable),
    Some(
      "Mission Control restarted. Run mission-control desktop to open it again.",
    ),
  )
  // A view that never connected has the instance from its page.
  assert_eq(
    text(Restarted, Browser, other),
    Some(
      "Mission Control restarted. Run mission-control web --instance review-42 to open it again.",
    ),
  )
  assert_eq(
    text(Stopped, Desktop, other),
    Some("Run mission-control desktop --instance review-42 to start it again."),
  )
  let stopped = EndText::of_view(Stopped, Browser, stable).unwrap()
  assert_eq(stopped.title, "Mission Control stopped.")
  assert_eq(
    stopped.before + stopped.command + stopped.after,
    "Run mission-control web to start it again.",
  )
  for connection in [Connecting, Connected, Reconnecting] {
    assert_eq(text(connection, Browser, stable), None)
  }
}

///|
/// The actions that the controls in a part of the page send, in the order of the
/// controls. A control that sends a different message gives `None`.
fn sent_actions(part : (@cmd.Emit[Msg]) -> Unit) -> Array[Action?] {
  let sent : Array[Action?] = []
  // The view makes the command of a control when it makes the control.
  part(
    @cmd.Emit(msg => {
      sent.push(if msg is ActionChosen(action) { Some(action) } else { None })
      @cmd.none
    }),
  )
  sent
}

///|
/// The views with each group of controls: no project, no open project, an open project,
/// an open project with no connection, and a hidden primary sidebar.
fn views_with_controls() -> Array[Model] raise {
  let empty = TestView()
  empty.send(ConnectionChanged(Connected))
  empty.send(ProjectsListed([]))
  let closed = connected_view()
  let open = connected_view()
  open.send(HashChanged(ProjectRoute(id(2))))
  let multi_ws = connected_view()
  let p1 = project(1, "/code/research")
  multi_ws.send(HashChanged(ProjectRoute(p1.id)))
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  let w2 = sample_workspace(2, "feat", "/worktrees/feat", branch="feat/ui")
  multi_ws.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([w1, w2], default_id=w1.id),
    ),
  )
  let empty_ws = connected_view()
  empty_ws.send(HashChanged(ProjectRoute(p1.id)))
  empty_ws.reply("list_workspaces", @app.ProjectWorkspaces::Empty)
  let offline = connected_view()
  offline.send(HashChanged(ProjectRoute(id(2))))
  offline.send(ConnectionChanged(Reconnecting))
  let hidden = connected_view()
  hidden.send(ActionChosen(SetPrimarySidebar(Hidden)))
  [empty, closed, open, multi_ws, empty_ws, offline, hidden].map(view => {
    view.model
  })
}

///|
test "each button uses the action list" {
  for model in views_with_controls() {
    let actions = actions(model)
    let sidebar_items = actions
      .iter()
      .filter(action => {
        match action {
          OpenProject(project) => !model.is_open_multi_workspace(project.id)
          OpenWorkspace(project, _) => !model.is_project_collapsed(project.id)
          _ => false
        }
      })
    let disclosure_slots : Array[Action?] = match model.open_project() {
      Some(project) if model.is_open_multi_workspace(project.id) => [None]
      _ => []
    }
    let sheet : Array[Action?] = [
      // This button opens the palette, and it is the only command with no action.
      None,
      Some(AddProject),
      ..disclosure_slots,
      ..sidebar_items.map(action => Some(action)),
      Some(StopApp),
    ]
    let sidebar_controls = close_sheet => {
      sent_actions(emit => {
        sidebar_parts(model, emit, mac=false, close_sheet~) |> ignore
      })
    }
    // The sheet has its own button that closes it.
    let actual_sheet = sidebar_controls(Some(@cmd.none))
    assert_eq(actual_sheet.length(), sheet.length())
    assert_true(sheet.iter().all(a => actual_sheet.contains(a)))
    let actual_wide = sidebar_controls(None)
    assert_eq(actual_wide.length(), sheet.length() + 1)
    assert_true(actual_wide.contains(Some(SetPrimarySidebar(Hidden))))
    let top = sent_actions(emit => {
      shell_top_bar(model, emit, mac=false) |> ignore
    })
    let sidebar = match model.primary_sidebar {
      Shown => actual_wide
      Hidden => actual_sheet
    }
    let main = sent_actions(emit => main_content(model, emit) |> ignore)
    // Each visible button has an action in the list, and every non-disclosure action
    // (or open multi-workspace project row, which toggles disclosure) is represented.
    let buttons = [..sidebar, ..top, ..main].filter_map(action => action)
    assert_true(
      actions
      .iter()
      .all(action => {
        match action {
          OpenProject(project) if model.is_open_multi_workspace(project.id) =>
            true
          OpenWorkspace(project, _) if model.is_project_collapsed(project.id) =>
            true
          _ => buttons.contains(action)
        }
      }),
    )
    assert_true(buttons.iter().all(action => actions.contains(action)))
  }
}

///|
test "perspectives and full-page settings render across all tabs without failing" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  for perspective in [Perspective::Plan, Build, Review] {
    view.send(ActionChosen(SetPerspective(perspective)))
    main_content(view.model, @cmd.Emit(_ => @cmd.none)) |> ignore
  }
  for pv in [PlanView::Board, StateMachine, Bpmn] {
    view.send(ActionChosen(SetPerspective(Plan)))
    view.send(PlanViewChosen(pv))
    main_content(view.model, @cmd.Emit(_ => @cmd.none)) |> ignore
  }
  for
    tab in [
      SettingsTab::Workflow,
      Studio,
      Adapters,
      Scorecards,
      Mounts,
      Appearance,
      Perspectives,
    ] {
    settings_overlay(view.model, tab, @cmd.Emit(_ => @cmd.none)) |> ignore
  }
}

///|
test "each entry of the palette uses the action list" {
  for model in views_with_controls() {
    assert_eq(sent_actions(emit => palette(model, emit, mac=false) |> ignore), [])
    let (open, _) = step(model, PaletteOpened)
    assert_eq(
      sent_actions(emit => palette(open, emit, mac=false) |> ignore),
      actions(model).iter().map(action => Some(action)).to_array(),
    )
  }
}

///|
test "only a desktop window has a button for the folder dialog of the system" {
  let rows : Array[(@app.Surface, Int32)] = [(Browser, 0), (Desktop, 1)]
  for row in rows {
    let (surface, expected) = row
    let view = connected_view(surface~)
    view.send(ActionChosen(AddProject))
    let mut buttons = 0
    add_dialog(
      view.model,
      @cmd.Emit(msg => {
        if msg is BrowseChosen {
          buttons += 1
        }
        @cmd.none
      }),
    )
    |> ignore
    assert_eq(buttons, expected)
  }
}

///|
test "workspace primary label leads with branch or detached ref and falls back to name" {
  let ws_main = sample_workspace(
    1,
    "mission-control",
    "/code/mc",
    branch="main",
  )
  let ws_wt = sample_workspace(
    2,
    "t3-6e30a9f7",
    "/wt/t3-6e30a9f7",
    branch="t3/verify-main-pr63",
  )
  let ws_detached : @app.Workspace = {
    ..ws_main,
    name: @app.WorkspaceName("check-desktop"),
    position: Detached(
      revision=@app.RevisionId("50fa9add9db46112dd5f7b9f70de3e088e94beb8"),
    ),
  }
  let ws_unborn : @app.Workspace = {
    ..ws_main,
    position: Unborn(line=@app.LineName("main")),
  }
  let ws_plain : @app.Workspace = {
    ..ws_main,
    name: @app.WorkspaceName("notes"),
    position: Unversioned,
  }
  assert_eq(workspace_primary_label(ws_main), "main")
  assert_eq(workspace_primary_label(ws_wt), "t3/verify-main-pr63")
  assert_eq(workspace_primary_label(ws_detached), "detached · 50fa9add")
  assert_eq(workspace_primary_label(ws_unborn), "main (unborn)")
  assert_eq(workspace_primary_label(ws_plain), "notes")
}

///|
test "mobile sheet disclosure emits ProjectTreeToggled without closing the sheet" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  let w2 = sample_workspace(2, "feat", "/worktrees/feat", branch="feat/ui")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([w1, w2], default_id=w1.id),
    ),
  )
  let closed = Ref(false)
  let close_cmd = @cmd.custom_cmd(_ => closed.val = true)
  let toggles : Array[@app.ProjectId] = []
  let rows = project_rows(
    view.model,
    action => @cmd.batch([close_cmd, @cmd.Emit(_ => @cmd.none)(action)]),
    toggle=id => {
      toggles.push(id)
      @cmd.none
    },
  )
  assert_true(rows.contains(OpenProject(p1).id().key()))
  assert_eq(toggles, [p1.id])
  assert_false(closed.val)
}

///|
test "empty workspace view includes AddProject alongside RemoveProject" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("list_workspaces", @app.ProjectWorkspaces::Empty)
  let main_actions = sent_actions(emit => {
    main_content(view.model, emit) |> ignore
  })
  assert_true(main_actions.contains(Some(AddProject)))
  assert_true(main_actions.contains(Some(RemoveProject(p1))))
}

///|
test "perspective tablist keyboard movement wraps cleanly and maps deterministic IDs" {
  assert_eq(Perspective::Plan.move_tab("ArrowRight"), Some(Build))
  assert_eq(Perspective::Build.move_tab("ArrowRight"), Some(Review))
  assert_eq(Perspective::Review.move_tab("ArrowRight"), Some(Plan))
  assert_eq(Perspective::Plan.move_tab("ArrowLeft"), Some(Review))
  assert_eq(Perspective::Review.move_tab("ArrowLeft"), Some(Build))
  assert_eq(Perspective::Build.move_tab("Home"), Some(Plan))
  assert_eq(Perspective::Plan.move_tab("End"), Some(Review))
  assert_eq(Perspective::Plan.move_tab("Enter"), None)
  assert_eq(Perspective::Plan.tab_id(), "mc-tab-plan")
  assert_eq(Perspective::Build.tab_id(), "mc-tab-build")
  assert_eq(Perspective::Review.tab_id(), "mc-tab-review")
  assert_eq(
    workflow_item_trigger_id(Plan, Board, ChgMask),
    "mc-item-plan-board-chg-mask",
  )
  assert_eq(
    workflow_item_trigger_id(Plan, Bpmn, IntBmad),
    "mc-item-plan-bpmn-int-bmad",
  )
  assert_eq(
    workflow_item_trigger_id(Build, Board, ChgRefund),
    "mc-item-build-chg-refund",
  )
}
