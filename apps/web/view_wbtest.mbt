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
  open.send(HashChanged(Some(id(2))))
  let offline = connected_view()
  offline.send(HashChanged(Some(id(2))))
  offline.send(ConnectionChanged(Reconnecting))
  let hidden = connected_view()
  hidden.send(ActionChosen(SetPrimarySidebar(Hidden)))
  [empty, closed, open, offline, hidden].map(view => view.model)
}

///|
test "each button uses the action list" {
  for model in views_with_controls() {
    let actions = actions(model)
    let projects = actions.iter().filter(action => action.group() == Projects)
    let sheet : Array[Action?] = [
      // This button opens the palette, and it is the only one with no action.
      None,
      Some(AddProject),
      ..projects.map(action => Some(action)),
      Some(StopApp),
    ]
    let sidebar_controls = close_sheet => {
      sent_actions(emit => {
        sidebar_parts(model, emit, mac=false, close_sheet~) |> ignore
      })
    }
    // The sheet has its own button that closes it.
    assert_eq(sidebar_controls(Some(@cmd.none)), sheet)
    assert_eq(
      sidebar_controls(None),
      [Some(SetPrimarySidebar(Hidden)), ..sheet],
    )
    let top = sent_actions(emit => {
      shell_top_bar(model, emit, mac=false) |> ignore
    })
    let sidebar = match model.primary_sidebar {
      Shown => sidebar_controls(None)
      Hidden => sheet
    }
    let main = sent_actions(emit => main_content(model, emit) |> ignore)
    // Each action has a button, and each button has an action of the list.
    let buttons = [..sidebar, ..top, ..main].filter_map(action => action)
    assert_true(actions.iter().all(action => buttons.contains(action)))
    assert_true(buttons.iter().all(action => actions.contains(action)))
  }
}

///|
test "perspectives and full-page settings render across all tabs without failing" {
  let view = connected_view()
  view.send(HashChanged(Some(id(1))))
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
