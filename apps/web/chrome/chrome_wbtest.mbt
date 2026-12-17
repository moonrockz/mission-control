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
    demo: false,
    registration: None,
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
    workflow_contract_version: Some(@app.workflow_contract_version),
  }
  // Most tests are about the projects, so the view starts on `Intent`, as after a
  // user selected it. The first page is Home.
  apply_msgs(base, [
    ActionChosen(SelectStripItem(Intent)),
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
    [
      ActionChosen(SelectStripItem(Intent)),
      ConnectionChanged(Connected),
      ProjectsListed([]),
    ],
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
  let collapsed_header = apply_msgs(multi_ws, [
    ActionChosen(SetProjectHeader(HeaderCollapsed)),
  ])
  [
    empty, closed, open, multi_ws, multi_ws_collapsed, empty_ws, offline, hidden,
    collapsed_header,
  ]
}

///|
test "the collapsed project header hides the title, the path and the remove control" {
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
  let collapsed = apply_msgs(expanded, [
    ActionChosen(SetProjectHeader(HeaderCollapsed)),
  ])
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let main = model => main_content(model, emit).render_to_string()
  let remove = Action::RemoveProject(p1).title()
  // Expanded: the title and the path. The header has no control that removes the
  // project.
  let expanded_main = main(expanded)
  assert_true(expanded_main.contains("mc-project-strip-path"))
  assert_false(expanded_main.contains(remove))
  assert_true(expanded_main.contains("aria-expanded=\"true\""))
  assert_false(expanded_main.contains("mc-project-strip collapsed"))
  assert_false(expanded_main.contains("mc-sr-only"))
  // Collapsed: one line. The path is gone.
  let collapsed_main = main(collapsed)
  assert_true(collapsed_main.contains("mc-project-strip collapsed"))
  assert_true(collapsed_main.contains("mc-project-strip-chips"))
  assert_false(collapsed_main.contains("mc-project-strip-path"))
  assert_false(collapsed_main.contains(remove))
  assert_true(collapsed_main.contains("aria-expanded=\"false\""))
  // The title stays for assistive technology and for the focus.
  assert_true(collapsed_main.contains("mc-sr-only"))
  for model in [expanded, collapsed] {
    let html = main(model)
    assert_true(html.contains("id=\"\{main_title_id}\""))
    assert_true(html.contains("id=\"\{project_header_control_id}\""))
    assert_true(html.contains("id=\"\{project_header_details_id}\""))
    // The top bar always has the workspace, so the header does not show it again.
    assert_false(html.contains("mc-ws-pill"))
    assert_true(
      shell_top_bar(model, emit, mac=false)
      .render_to_string()
      .contains("mc-ws-pill"),
    )
  }
  let sent = model => sent_actions(emit => main_content(model, emit) |> ignore)
  assert_true(sent(expanded).contains(Some(SetProjectHeader(HeaderCollapsed))))
  assert_false(sent(expanded).contains(Some(RemoveProject(p1))))
  assert_true(sent(collapsed).contains(Some(SetProjectHeader(HeaderExpanded))))
  assert_false(sent(collapsed).contains(Some(RemoveProject(p1))))
}

///|
test "a project with a missing folder has no control for the project header" {
  let gone = make_project(3, "/code/gone", folder=Missing)
  // The user collapsed the header of a project that has its folder.
  let model = apply_msgs(connected_model(), [
    ProjectsListed([make_project(1, "/code/research"), gone]),
    HashChanged(ProjectRoute(make_id(1))),
    ActionChosen(SetProjectHeader(HeaderCollapsed)),
    HashChanged(ProjectRoute(gone.id)),
  ])
  assert_eq(model.project_header, HeaderCollapsed)
  let html = main_content(model, @cmd.Emit(_ => @cmd.none)).render_to_string()
  assert_false(html.contains("mc-project-strip collapsed"))
  assert_false(html.contains(project_header_control_id))
  // The header tells the user what to do. The control that removes the project is in
  // the primary sidebar and in the palette.
  assert_true(html.contains(folder_not_found))
  assert_false(html.contains(Action::RemoveProject(gone).title()))
  assert_false(
    sent_actions(emit => main_content(model, emit) |> ignore)
    .iter()
    .any(action => {
      action is Some(SetProjectHeader(_)) || action is Some(RemoveProject(_))
    }),
  )
}

///|
/// What the controls of the secondary sidebar in a view do. The control of the top bar
/// gives "set" with the state. A tab gives "tab" with the panel.
fn sidebar_msgs(part : (@cmd.Emit[Msg]) -> Unit) -> Array[String] {
  let sent : Array[String] = []
  part(
    @cmd.Emit(msg => {
      match msg {
        SecondarySidebarSet(sidebar)
        | ActionChosen(ToggleSecondarySidebar(sidebar)) =>
          sent.push("set \{sidebar.stored()}")
        SecondaryPanelChosen(panel) => sent.push("tab \{panel.stored()}")
        DockSlotTabChosen(slot, role) =>
          sent.push("dock-tab \{slot.wire_name()}:\{role.wire_name()}")
        NavigationPaneSet(nav) | ActionChosen(ToggleNavigationPane(nav)) =>
          sent.push("nav \{nav.stored()}")
        CompanionPanelToggled | ActionChosen(ToggleInspectorPane(_)) =>
          sent.push("inspector toggle")
        _ => ()
      }
      @cmd.none
    }),
  )
  sent
}

///|
/// What the controls of the top bar for the dock slots do.
fn top_bar_sidebar_msgs(
  model : Model,
  has_navigation~ : Bool = false,
  has_inspector~ : Bool = false,
  has_project~ : Bool = true,
) -> Array[String] {
  sidebar_msgs(emit => {
    shell_top_bar(
      model,
      emit,
      mac=false,
      has_navigation~,
      has_inspector~,
      has_project~,
    )
    |> ignore
  })
}

///|
/// A perspective that supplies both Navigation and Inspector dock panels.
fn view_with_panel() -> PerspectiveView {
  {
    navigation: Some({
      id: "packet",
      icon: FileText,
      label: "Packet",
      title: "Reading Packet",
      count: "4",
      content: [@html.p("rows of the packet")],
    }),
    canvas: @html.p("canvas of the perspective"),
    inspector: [
      {
        id: "metadata",
        icon: Layers,
        label: "Metadata",
        title: "Specification Metadata",
        count: "",
        content: [@html.p("inspector metadata")],
      },
    ],
  }
}

///|
test "the shell collapses empty inner slots and toggles Secondary Sidebar cleanly" {
  let p2 = make_project(2, "/work/docs")
  let open = apply_msgs(connected_model(), [HashChanged(ProjectRoute(p2.id))])
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let bar = model => {
    shell_top_bar(model, emit, mac=false, has_project=true).render_to_string()
  }
  // No perspective nav/inspector and default SecondaryByPerspective: all three dock slots collapse.
  let closed = main_content(open, emit).render_to_string()
  assert_true(closed.contains("mc-shell-workbench"))
  assert_false(closed.contains("mc-secondary-sidebar"))
  assert_false(closed.contains("mc-dock-navigation"))
  assert_false(closed.contains("mc-dock-inspector"))
  assert_false(closed.contains(@state.SecondarySplitterId))
  // Top bar exposes quiet icon toggles for Navigation, Inspector, and Secondary Sidebar.
  assert_true(bar(open).contains("id=\"\{navigation_pane_control_id}\""))
  assert_true(bar(open).contains("id=\"\{inspector_pane_control_id}\""))
  assert_true(bar(open).contains("id=\"\{secondary_sidebar_control_id}\""))
  assert_true(bar(open).contains("Show secondary sidebar"))
  assert_eq(top_bar_sidebar_msgs(open), ["set shown"])

  // Opening Secondary Sidebar shows Project on the outer right after its splitter and stage.
  let shown = apply_msgs(open, [SecondarySidebarSet(SecondaryShown)])
  let panel = main_content(shown, emit).render_to_string()
  assert_true(panel.contains("mc-secondary-sidebar"))
  assert_true(panel.contains("aria-label=\"Project\""))
  assert_true(panel.contains(@state.SecondarySplitterId))
  assert_true(panel.contains("mc-side-scroll"))
  assert_true(panel.contains("/work/docs"))
  // Single panel in Secondary Sidebar renders uniform single-panel header (no redundant tab bar).
  assert_true(panel.contains("mc-dock-head single"))
  assert_false(panel.contains("mc-side-tab active"))
  guard panel.find("id=\"\{perspective_panel_id}\"") is Some(stage_at) &&
    panel.find("id=\"\{@state.SecondarySplitterId}\"") is Some(splitter_at) &&
    panel.find("mc-dock-secondary") is Some(sidebar_at) else {
    fail("the workbench must have the stage, splitter, and secondary sidebar")
  }
  assert_true(stage_at < splitter_at)
  assert_true(splitter_at < sidebar_at)
  assert_true(bar(shown).contains("Hide secondary sidebar"))
  assert_eq(top_bar_sidebar_msgs(shown), ["set hidden"])

  // Closing Secondary Sidebar hides it completely.
  let hidden = apply_msgs(shown, [SecondarySidebarSet(SecondaryHidden)])
  let hidden_html = main_content(hidden, emit).render_to_string()
  assert_false(hidden_html.contains("mc-secondary-sidebar"))
  assert_false(hidden_html.contains("mc-side-scroll"))
  assert_true(bar(hidden).contains("Show secondary sidebar"))
}

///|
test "four-slot dock renders default layout and shared-slot icon tabs cleanly" {
  let p2 = make_project(2, "/work/docs")
  let base = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p2.id)),
    SecondarySidebarSet(SecondaryShown),
  ])
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let pv = view_with_panel()

  // 1. Default 4-slot order: Navigation Pane < Nav Splitter < Stage < Inspector Splitter < Inspector < Secondary Splitter < Secondary Sidebar
  let html = main_content(base, emit, perspective_view=pv).render_to_string()
  guard html.find("mc-dock-navigation") is Some(nav_at) &&
    html.find(@state.NavigationSplitterId) is Some(nav_split) &&
    html.find(perspective_panel_id) is Some(stage_at) &&
    html.find(@state.InspectorSplitterId) is Some(insp_split) &&
    html.find("mc-dock-inspector") is Some(insp_at) &&
    html.find(@state.SecondarySplitterId) is Some(sec_split) &&
    html.find("mc-dock-secondary") is Some(sec_at) else {
    fail("default 4-slot dock missing slots or splitters")
  }
  assert_true(nav_at < nav_split)
  assert_true(nav_split < stage_at)
  assert_true(stage_at < insp_split)
  assert_true(insp_split < insp_at)
  assert_true(insp_at < sec_split)
  assert_true(sec_split < sec_at)
  assert_true(html.contains("rows of the packet"))
  assert_true(html.contains("inspector metadata"))
  assert_true(html.contains("/work/docs"))

  // 2. Assigning Inspector to Secondary collapses the empty Inspector slot and renders compact icon tabs in Secondary.
  let shared = apply_msgs(base, [PanelDockSlotChosen(InspectorRole, Secondary)])
  let shared_html = main_content(shared, emit, perspective_view=pv).render_to_string()
  assert_false(shared_html.contains("mc-dock-inspector"))
  assert_true(shared_html.contains("mc-dock-head tabbed"))
  assert_true(
    shared_html.contains("id=\"dock-tab-secondary-inspector-metadata\""),
  )
  assert_true(shared_html.contains("id=\"dock-tab-secondary-project-project\""))
  // Switching tab in Secondary activates Project content.
  let on_proj = apply_msgs(shared, [DockSlotTabChosen(Secondary, ProjectRole)])
  let on_proj_html = main_content(on_proj, emit, perspective_view=pv).render_to_string()
  assert_true(on_proj_html.contains("aria-label=\"Project\""))
  assert_true(on_proj_html.contains("/work/docs"))
}

///|
test "the top bar has no Settings control, and the secondary sidebar control is at its right" {
  let p2 = make_project(2, "/work/docs")
  let open = apply_msgs(connected_model(), [HashChanged(ProjectRoute(p2.id))])
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let bar = shell_top_bar(open, emit, mac=false, has_project=true).render_to_string()
  assert_false(bar.contains(Action::OpenSettings.title()))
  guard bar.find(@state.agent_drawer_toggle_id) is Some(agents_at) &&
    bar.find(secondary_sidebar_control_id) is Some(control_at) else {
    fail("the top bar must have the two controls")
  }
  assert_true(control_at > agents_at)
  // A view with no open project has no secondary sidebar, and no control for it.
  let none = shell_top_bar(connected_model(), emit, mac=false).render_to_string()
  assert_false(none.contains(Action::OpenSettings.title()))
  assert_false(none.contains(secondary_sidebar_control_id))
}

///|
test "main-canvas config editor renders inside the 4-slot shell and palette renders prefixes" {
  let p2 = make_project(2, "/work/docs")
  let open = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p2.id)),
    ActionChosen(OpenConfigEditor(User)),
  ])
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let html = main_content(open, emit, perspective_view=view_with_panel()).render_to_string()
  assert_true(html.contains("mc-config-editor-surface"))
  assert_true(html.contains(@state.ConfigEditorHostId))
  assert_true(html.contains("mc-config-scope-user"))
  // Surrounding dock slots remain live while editing configuration on Main Canvas.
  assert_true(html.contains("mc-dock-navigation"))
  assert_true(html.contains("mc-dock-inspector"))

  // Command palette renders styled category prefixes and clickable prefix hint chips.
  let pal_model = apply_msgs(open, [
    PaletteOpened,
    PaletteTyped("Preferences: "),
  ])
  let pal_html = palette(pal_model, emit, mac=true).render_to_string()
  assert_true(pal_html.contains("mc-palette-prefixes"))
  assert_true(pal_html.contains("mc-palette-cat"))
  assert_true(pal_html.contains("Preferences:"))
  assert_true(pal_html.contains("Open User Config (TOML)"))
  assert_true(pal_html.contains("Open Project Config (TOML)"))
}

///|
test "a project with no workspace has no secondary sidebar" {
  let p1 = make_project(1, "/code/research")
  let model = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    WorkspacesListed(p1.id, Empty),
    SecondaryPanelChosen(ProjectPanel),
  ])
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let html = main_content(model, emit, perspective_view=view_with_panel()).render_to_string()
  assert_false(html.contains("mc-shell-workbench"))
  assert_false(html.contains("mc-secondary-sidebar"))
  // The top bar then has no control for the sidebar.
  let bar = shell_top_bar(
    model,
    emit,
    mac=false,
    has_navigation=true,
    has_project=true,
  ).render_to_string()
  assert_false(bar.contains(secondary_sidebar_control_id))
}

///|
test "the project panel shows the active workspace and a missing folder" {
  let p1 = make_project(1, "/code/research")
  let w1 = make_workspace(1, "main", "/code/research", branch="main")
  let w2 = make_workspace(2, "feat", "/worktrees/feat", branch="feat/ui")
  let model = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p1.id)),
    WorkspacesListed(
      p1.id,
      Populated(@app.WorkspaceSet([w1, w2], default_id=w1.id)),
    ),
    SecondaryPanelChosen(ProjectPanel),
  ])
  let html = @html.div(project_panel_content(p1, model)).render_to_string()
  assert_true(html.contains("research"))
  assert_true(html.contains("/code/research"))
  assert_true(html.contains("Workspace"))
  assert_true(html.contains("mc-ws-pill"))
  // The revision of the workspace, in its short form.
  assert_true(html.contains("Revision"))
  assert_false(html.contains(folder_not_found))
  let gone = make_project(3, "/code/gone", folder=Missing)
  let gone_model = apply_msgs(connected_model(), [
    ProjectsListed([gone]),
    HashChanged(ProjectRoute(gone.id)),
  ])
  let gone_html = @html.div(project_panel_content(gone, gone_model)).render_to_string()
  assert_true(gone_html.contains(folder_not_found))
  // The panel has no control that removes the project.
  assert_false(gone_html.contains(Action::RemoveProject(gone).title()))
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
        hover_actions.push(Some(AddWorkspaceAction(project)))
        hover_actions.push(Some(CreateWorkspaceAction(project)))
        if !expanded && is_open {
          match model.active_workspace_value() {
            Some(ws) if ws.backend == @app.BackendId::git() => {
              hover_actions.push(Some(ForgetWorkspaceAction(project, ws)))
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
                if ws.folder == Present {
                  hover_actions.push(Some(RenameWorkspaceAction(project, ws)))
                  hover_actions.push(Some(ResetWorkspaceAction(project, ws)))
                }
                hover_actions.push(Some(ForgetWorkspaceAction(project, ws)))
                if model.can_delete(project, ws) {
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
      shell_top_bar(
        model,
        emit,
        mac=false,
        has_navigation=model.has_perspectives(),
        has_inspector=model.has_perspectives(),
        has_project=model.has_perspectives(),
      )
      |> ignore
    })
    let sidebar = match model.primary_sidebar {
      Shown => actual_wide
      Hidden => actual_sheet
    }
    let main = sent_actions(emit => main_content(model, emit) |> ignore)
    let status = sent_actions(emit => status_bar(model, emit) |> ignore)
    let strip = sent_actions(emit => strip_view(model, emit) |> ignore)
    let controls = [..strip, ..sidebar, ..top, ..main, ..status]
    let buttons = controls.filter_map(action => action)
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
          // The strip items and the switch of Delivery show the perspectives,
          // and the palette keeps an action for each one (design UI-3).
          SetPerspective(_) => true
          OpenConfigEditor(_)
          | SetKnowledgeView(_)
          | SetHomePersona(_)
          | SetHomeView(_)
          | SetProductsMode(_)
          | OpenAgentSessions
          | EnlistAgent
          | NewRulePackWithAgent(..)
          | ToggleSectionReadingTime(_)
          | ToggleVoiceNarration(_) => true
          // The keys `F8` and `Shift+F8` and the palette have the two problem
          // actions. `Refresh` of the `Problems` tab is in the drawer, which
          // these views do not open (`problems_wbtest.mbt` tests it).
          GoToNextProblem | GoToPreviousProblem | RefreshProblems => true
          // `Sign out` is in the Account menu, which these views do not open
          // (`strip_wbtest.mbt` tests it).
          SignOut => true
          _ => buttons.contains(action)
        }
      }),
    )
    assert_true(
      buttons
      .iter()
      .all(action => {
        acts.contains(action) ||
        card_hover_set.contains(action) ||
        action is ToggleAgentDrawer
      }),
    )
  }
}

///|
test "each entry of the palette uses the action list" {
  for model in views_with_controls() {
    assert_eq(sent_actions(emit => palette(model, emit, mac=false) |> ignore), [])
    let (open, _) = @state.step(model, PaletteOpened)
    let palette_actions = sent_actions(emit => {
      palette(open, emit, mac=false) |> ignore
    }).filter_map(action => action)
    assert_eq(palette_actions, actions(model).iter().to_array())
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

///|
/// A perspective whose inspector has the panels `Metadata` and `Comments`.
fn view_with_two_inspector_panels() -> PerspectiveView {
  let base = view_with_panel()
  let panels : Array[@ui.DockPanel] = base.inspector.iter().collect()
  panels.push({
    id: "comments",
    icon: Layers,
    label: "Comments",
    title: "Comments",
    count: "2",
    content: [@html.p("inspector comments")],
  })
  { ..base, inspector: ReadOnlyArray::from_array(panels), }
}

///|
/// The text of the `aside` of the dock slot `slot`, or "" when the slot is not
/// shown.
fn dock_slot_html(html : String, slot : String) -> String {
  guard html.find("data-dock-slot=\"\{slot}\"") is Some(start) else {
    return ""
  }
  let rest = html[start:].to_owned()
  match rest.find("</aside>") {
    Some(end) => rest[:end].to_owned()
    None => rest
  }
}

///|
test "the inspector slot has one tab for each panel of the inspector" {
  let p2 = make_project(2, "/work/docs")
  let base = apply_msgs(connected_model(), [HashChanged(ProjectRoute(p2.id))])
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let one = dock_slot_html(
    main_content(base, emit, perspective_view=view_with_panel()).render_to_string(),
    "inspector",
  )
  let pv = view_with_two_inspector_panels()
  let two = dock_slot_html(
    main_content(base, emit, perspective_view=pv).render_to_string(),
    "inspector",
  )
  let chosen = apply_msgs(base, [InspectorPanelChosen(Inspector, "comments")])
  let on_comments = dock_slot_html(
    main_content(chosen, emit, perspective_view=pv).render_to_string(),
    "inspector",
  )
  let gone = apply_msgs(base, [InspectorPanelChosen(Inspector, "gone")])
  let fallback = dock_slot_html(
    main_content(gone, emit, perspective_view=pv).render_to_string(),
    "inspector",
  )
  // One panel has the header of a single panel and no tabs.
  assert_true(one.contains("mc-dock-head single"))
  assert_false(one.contains("mc-side-tab"))
  // Two panels have a tab each, and the first one is shown.
  assert_true(two.contains("mc-dock-head tabbed"))
  assert_true(two.contains("id=\"dock-tab-inspector-inspector-metadata\""))
  assert_true(two.contains("id=\"dock-tab-inspector-inspector-comments\""))
  assert_true(two.contains("inspector metadata"))
  assert_false(two.contains("inspector comments"))
  assert_true(two.contains("data-panel-id=\"metadata\""))
  // The chosen panel is shown.
  assert_true(on_comments.contains("inspector comments"))
  assert_false(on_comments.contains("inspector metadata"))
  assert_true(on_comments.contains("data-panel-id=\"comments\""))
  // A chosen id that the view does not have shows the first panel.
  assert_true(fallback.contains("inspector metadata"))
}

///|
test "a slot shared with Project has a tab for each panel of the inspector" {
  let p2 = make_project(2, "/work/docs")
  let shared = apply_msgs(connected_model(), [
    HashChanged(ProjectRoute(p2.id)),
    SecondarySidebarSet(SecondaryShown),
    PanelDockSlotChosen(InspectorRole, Secondary),
  ])
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let pv = view_with_two_inspector_panels()
  let render = model => {
    dock_slot_html(
      main_content(model, emit, perspective_view=pv).render_to_string(),
      "secondary",
    )
  }
  let on_project = apply_msgs(shared, [
    DockSlotTabChosen(Secondary, ProjectRole),
  ])
  let on_comments = apply_msgs(on_project, [
    InspectorPanelChosen(Secondary, "comments"),
  ])
  let project_html = render(on_project)
  let comments_html = render(on_comments)
  assert_true(
    project_html.contains("id=\"dock-tab-secondary-inspector-metadata\""),
  )
  assert_true(
    project_html.contains("id=\"dock-tab-secondary-inspector-comments\""),
  )
  assert_true(
    project_html.contains("id=\"dock-tab-secondary-project-project\""),
  )
  assert_true(project_html.contains("/work/docs"))
  assert_false(project_html.contains("inspector comments"))
  assert_true(comments_html.contains("inspector comments"))
  assert_false(comments_html.contains("/work/docs"))
}
