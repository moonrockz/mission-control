// Whitebox tests for shared shell chrome: sidebar, top bar, palette, dialogs,
// status bar, ended/stopped screens, and workspace tree disclosure.

///|
fn make_id(value : Int32) -> @app.ProjectId raise {
  let suffix = value.to_string().pad_start(8, '0')
  @app.ProjectId("urn:mc:proj:p-\{suffix}")
}

///|
fn make_ws_id(value : Int32) -> @app.WorkspaceId raise {
  let suffix = value.to_string().pad_start(8, '0')
  @app.WorkspaceId("urn:mc:ws:w-\{suffix}")
}

///|
fn make_project(
  value : Int32,
  path : String,
  folder~ : @app.FolderState = Present,
) -> @app.Project raise {
  let parts = path.split("/").map(p => p.to_owned()).to_array()
  let name = parts[parts.length() - 1]
  {
    id: make_id(value),
    path,
    name,
    parent: Some("/code"),
    title: @app.ProjectTitle(name),
    caption: None,
    backend: @app.BackendId::folder(),
    folder,
    added: @app.UnixMillis(1L),
    opened: None,
  }
}

///|
fn make_workspace(
  value : Int32,
  name : String,
  path : String,
  branch~ : String = "main",
) -> @app.Workspace raise {
  {
    id: make_ws_id(value),
    name: @app.WorkspaceName(name),
    path,
    position: OnLine(
      line=@app.LineName(branch),
      revision=@app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
}

///|
fn apply_msgs(base : Model, msgs : Array[Msg]) -> Model {
  let mut cur = base
  for msg in msgs {
    let (next, _) = @state.step(cur, msg)
    cur = next
  }
  cur
}

///|
fn connected_model(surface~ : @app.Surface = Browser) -> Model raise {
  let base = Model::Model(
    surface~,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let info : @app.AppInfo = {
    version: @contracts.Version::Version("0.5.0"),
    instance: @app.InstanceName::of_channel(Stable),
  }
  apply_msgs(base, [
    ConnectionChanged(Connected),
    InfoRead(info),
    ProjectsListed([
      make_project(1, "/code/research"),
      make_project(2, "/work/docs"),
    ]),
  ])
}

///|
fn sent_actions(part : (@cmd.Emit[Msg]) -> Unit) -> Array[Action?] {
  let sent : Array[Action?] = []
  part(
    @cmd.Emit(msg => {
      sent.push(if msg is ActionChosen(action) { Some(action) } else { None })
      @cmd.none
    }),
  )
  sent
}

///|
fn views_with_controls() -> Array[Model] raise {
  let empty = apply_msgs(
    Model::Model(
      surface=Browser,
      instance=@app.InstanceName::of_channel(Stable),
      primary_sidebar=Shown,
      window=Wide,
    ),
    [ConnectionChanged(Connected), ProjectsListed([])],
  )
  let closed = connected_model()
  let open = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(make_id(2))),
  ])
  let p1 = make_project(1, "/code/research")
  let w1 = make_workspace(1, "main", "/code/research", branch="main")
  let w2 = make_workspace(2, "feat", "/worktrees/feat", branch="feat/ui")
  let ws_set = @app.ProjectWorkspaces::Populated(
    @app.WorkspaceSet([w1, w2], default_id=w1.id),
  )
  let multi_ws = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    WorkspacesListed(p1.id, ws_set),
  ])
  let multi_ws_collapsed = apply_msgs(multi_ws, [ProjectTreeToggled(p1.id)])
  let empty_ws = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    WorkspacesListed(p1.id, Empty),
  ])
  let offline = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(make_id(2))),
    ConnectionChanged(Reconnecting),
  ])
  let hidden = apply_msgs(connected_model(), [
    ActionChosen(SetPrimarySidebar(Hidden)),
  ])
  [empty, closed, open, multi_ws, multi_ws_collapsed, empty_ws, offline, hidden]
}

///|
test "a long path keeps its last two names" {
  let rows = [
    ("/home/ada/code/alpha/research", "/home/ada/code", "/alpha/research"),
    ("C:\\Users\\ada\\beta\\research", "C:\\Users\\ada", "\\beta\\research"),
    ("\\\\server\\share\\docs\\plans", "\\\\server\\share", "\\docs\\plans"),
    ("/code/research", "", "/code/research"),
    ("C:\\research", "", "C:\\research"),
    ("C:\\code\\research", "", "C:\\code\\research"),
    ("/", "", "/"),
    ("C:\\", "", "C:\\"),
    ("research", "", "research"),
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
    (
      [Connecting, Connected, Reconnecting, Restarted, Stopped] :
      Array[ConnectionState]).map(connection_text),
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
  for
    connection in (
      [Connecting, Connected, Reconnecting] : Array[ConnectionState]) {
    assert_eq(text(connection, Browser, stable), None)
  }
}

///|
test "each button uses the action list" {
  for model in views_with_controls() {
    let acts = actions(model)
    let sidebar_items = acts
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
    let hover_actions : Array[Action?] = []
    for project in model.projects.unwrap_or([]) {
      let is_open = model.open_id() == Some(project.id)
      let loaded_set = if is_open &&
        model.workspace_load(project.id) is Some(Ready(Populated(set))) {
        Some(set)
      } else {
        None
      }
      let expanded = match loaded_set {
        Some(set) => set.length() > 1 && !model.is_project_collapsed(project.id)
        None => false
      }
      if project.backend == @app.BackendId::git() {
        hover_actions.push(Some(CreateWorkspaceAction(project)))
        if !expanded && is_open {
          match model.active_workspace_value() {
            Some(ws) if ws.backend == @app.BackendId::git() => {
              hover_actions.push(Some(RenameWorkspaceAction(project, ws)))
              hover_actions.push(Some(ResetWorkspaceAction(project, ws)))
            }
            _ => ()
          }
        }
      }
      hover_actions.push(Some(RemoveProject(project)))
      if expanded {
        match loaded_set {
          Some(set) =>
            for ws in set.workspaces() {
              if ws.backend == @app.BackendId::git() {
                hover_actions.push(Some(RenameWorkspaceAction(project, ws)))
                hover_actions.push(Some(ResetWorkspaceAction(project, ws)))
                if !model.is_default_workspace(project.id, ws.id) {
                  hover_actions.push(Some(DeleteWorkspaceAction(project, ws)))
                }
              }
            }
          None => ()
        }
      }
    }
    let sheet : Array[Action?] = [
      None,
      None,
      Some(AddProject),
      ..disclosure_slots,
      ..sidebar_items.map(action => Some(action)),
      ..hover_actions,
      Some(StopApp),
    ]
    let sidebar_controls = close_sheet => {
      sent_actions(emit => {
        sidebar_parts(model, emit, mac=false, close_sheet~) |> ignore
      })
    }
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
    let status = sent_actions(emit => status_bar(model, emit) |> ignore)
    let buttons = [..sidebar, ..top, ..main, ..status].filter_map(action =>
      action)
    let card_hover_set = hover_actions.filter_map(action => action)
    assert_true(
      acts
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
    assert_true(
      buttons
      .iter()
      .all(action => acts.contains(action) || card_hover_set.contains(action)),
    )
  }
}

///|
test "each entry of the palette uses the action list" {
  for model in views_with_controls() {
    assert_eq(sent_actions(emit => palette(model, emit, mac=false) |> ignore), [])
    let (open, _) = @state.step(model, PaletteOpened)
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
    let model = apply_msgs(connected_model(surface~), [ActionChosen(AddProject)])
    let mut buttons = 0
    add_dialog(
      model,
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
test "toggling an open multi-workspace project collapses and expands project_rows" {
  let p1 = make_project(1, "/code/research")
  let w1 = make_workspace(1, "main", "/code/research", branch="main")
  let w2 = make_workspace(2, "feat", "/worktrees/feat", branch="feat/ui")
  let expanded = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    WorkspacesListed(
      p1.id,
      Populated(@app.WorkspaceSet([w1, w2], default_id=w1.id)),
    ),
  ])
  let expanded_rows = project_rows(expanded, _ => @cmd.none, toggle=_ => {
    @cmd.none
  })
  assert_true(expanded_rows.contains(Action::OpenWorkspace(p1, w2).id().key()))
  let collapsed = apply_msgs(expanded, [ProjectTreeToggled(p1.id)])
  let collapsed_rows = project_rows(collapsed, _ => @cmd.none, toggle=_ => {
    @cmd.none
  })
  assert_false(
    collapsed_rows.contains(Action::OpenWorkspace(p1, w2).id().key()),
  )
}

///|
test "mobile sheet disclosure emits ProjectTreeToggled without closing the sheet" {
  let p1 = make_project(1, "/code/research")
  let w1 = make_workspace(1, "main", "/code/research", branch="main")
  let w2 = make_workspace(2, "feat", "/worktrees/feat", branch="feat/ui")
  let model = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    WorkspacesListed(
      p1.id,
      Populated(@app.WorkspaceSet([w1, w2], default_id=w1.id)),
    ),
  ])
  let toggles : Array[@app.ProjectId] = []
  let closed = Ref(false)
  let close_cmd = @cmd.custom_cmd(_ => closed.val = true)
  sidebar_parts(
    model,
    @cmd.Emit(msg => {
      if msg is ProjectTreeToggled(pid) {
        toggles.push(pid)
      }
      @cmd.none
    }),
    mac=false,
    close_sheet=Some(close_cmd),
  )
  |> ignore
  assert_eq(toggles, [p1.id])
  assert_false(closed.val)
}

///|
test "brand header button opens Appearance settings and empty workspace offers AddProject" {
  let model = connected_model()
  let mut opened_appearance = false
  sidebar_parts(
    model,
    @cmd.Emit(msg => {
      if msg is OpenSettingsTab(Appearance) {
        opened_appearance = true
      }
      @cmd.none
    }),
    mac=false,
    close_sheet=None,
  )
  |> ignore
  assert_true(opened_appearance)

  let p1 = make_project(1, "/code/research")
  let empty_ws = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    WorkspacesListed(p1.id, Empty),
  ])
  let main_actions = sent_actions(emit => main_content(empty_ws, emit) |> ignore)
  assert_true(main_actions.contains(Some(AddProject)))
  assert_true(main_actions.contains(Some(RemoveProject(p1))))
}

///|
test "live_available_mounts counts only Available resolved mounts and returns None when unloaded" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:payments-00000001")
  let origin = @app.ConfigOrigin("/code/payments/mission-control.toml")
  assert_eq(live_available_mounts(Idle), None)
  assert_eq(live_available_mounts(Loading), None)
  assert_eq(live_available_mounts(Failed("boom")), None)
  let payload : @app.WorkspaceSources = {
    workspace: ws_id,
    sources: [
      InTree({
        id: @app.SourceId("urn:mc:src:openspec-11111111"),
        name: @app.SourceName("openspec"),
        adapter: @app.AdapterId::openspec(),
        role: Intent,
        location: Subpath(@app.TreePath("openspec")),
        path: "/code/payments/openspec",
        access: ReadWrite,
        status: Available,
      }),
      Mounted(
        Resolved({
          id: @app.SourceId("urn:mc:src:org-kb-22222222"),
          name: @app.SourceName("org-kb"),
          kind: @app.MountKind::folder(),
          role: KnowledgeBase,
          target: "/org/pci-kb",
          resolved_path: "/org/pci-kb",
          access: ReadOnly,
          trust: UserMount,
          origin,
          status: Available,
        }),
      ),
      Mounted(
        Resolved({
          id: @app.SourceId("urn:mc:src:missing-kb-33333333"),
          name: @app.SourceName("missing-kb"),
          kind: @app.MountKind::folder(),
          role: KnowledgeBase,
          target: "/org/missing",
          resolved_path: "/org/missing",
          access: ReadOnly,
          trust: UserMount,
          origin,
          status: Missing,
        }),
      ),
    ],
    problems: [],
  }
  assert_eq(live_available_mounts(Ready(payload)), Some(1))
}
