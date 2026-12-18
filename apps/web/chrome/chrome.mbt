// The screen: the primary sidebar, the open project, the dialogs, and the status
// bar. The theme follows the selected color scheme and appearance override.

///|
/// A path in two parts, for a place that is too small for it. The view shortens `head`
/// first, because the last names tell two projects apart.
// Only the tests compare the parts and write them as text.
#warnings("-unused_value")
#derive(Eq, Debug)
priv struct PathParts {
  head : String
  tail : String
}

///|
/// Splits a path before its last two names. A path with less than four parts is
/// complete in `tail`.
fn PathParts::of_path(path : String) -> PathParts {
  // Only a path of Windows starts with no `/`, and there `\` separates the names.
  let separator = if path.has_prefix("/") { "/" } else { "\\" }
  let names = path.split(separator).map(name => name.to_owned()).to_array()
  guard names.length() >= 4 else { { head: "", tail: path, } }
  let first = names.length() - 2
  {
    head: names[:first].join(separator),
    tail: separator + names[first:].join(separator),
  }
}

///|
/// The text of the status bar for the connection.
fn connection_text(connection : ConnectionState) -> String {
  match connection {
    Connecting => "Connecting…"
    Connected => "Connected"
    Reconnecting => "Reconnecting…"
    // The main area says what happened.
    Restarted | Stopped => "Not connected"
  }
}

///|
/// The text of the status bar for the kind of the view.
fn surface_text(surface : @app.Surface) -> String {
  match surface {
    Browser => "Browser"
    Desktop => "Desktop"
  }
}

///|
/// What a view says after it ended. The view shows `command` as code.
priv struct EndText {
  title : String
  before : String
  command : String
  after : String
}

///|
/// The text of a view that ended, or `None` for a view that is in use.
fn EndText::of_view(
  connection : ConnectionState,
  surface : @app.Surface,
  instance : @app.InstanceName,
) -> EndText? {
  let command = surface.open_command(instance)
  match connection {
    Restarted =>
      Some({
        title: "Session ended",
        before: "Mission Control restarted. Run ",
        command,
        after: " to open it again.",
      })
    Stopped =>
      Some({
        title: "Mission Control stopped.",
        before: "Run ",
        command,
        after: " to start it again.",
      })
    Connecting | Connected | Reconnecting => None
  }
}

///|
/// Renders the full Mission Control shell screen, accepting pluggable callbacks
/// for the active perspective controls/view, full-page Settings overlay, and
/// diagram lightbox overlay so chrome stays decoupled from perspective packages.
pub fn screen(
  scope : @rui.SidebarScope,
  model : Model,
  emit : @cmd.Emit[Msg],
  mac~ : Bool,
  perspective_toggle~ : @html.Html,
  perspective_view~ : (@app.Project) -> PerspectiveView,
  people_view~ : @html.Html = @html.nothing,
  home_view~ : @html.Html = @html.nothing,
  agents_view~ : @html.Html = @html.nothing,
  products_view~ : @html.Html = @html.nothing,
  planning_view~ : @html.Html = @html.nothing,
  settings_view~ : (SettingsTab) -> @html.Html,
  sessions~ : ((Msg) -> @cmd.Cmd) -> @html.Html = _ => @html.nothing,
  agents_drawer~ : @html.Html = @html.nothing,
  diagram_overlay~ : @html.Html,
) -> @html.Html {
  let body = match
    EndText::of_view(model.connection, model.surface, model.instance) {
    Some(text) => end_view(text, emit)
    None => {
      let settings_open = model.settings is Open(_)
      let show_drawer = model.focus_mode is Work(Workspace)
      let agents_sheet_open = show_drawer &&
        model.agents.open &&
        model.window is Small
      let workspace_attrs = if settings_open || agents_sheet_open {
        @html.Attrs::build().aria_hidden("true").attribute("inert", "")
      } else {
        @html.Attrs::build()
      }
      let drawer_node : @html.Html = if !show_drawer {
        @html.nothing
      } else if settings_open {
        @html.div(
          style=["display:contents"],
          attrs=@html.Attrs::build().aria_hidden("true").attribute("inert", ""),
          agents_drawer,
        )
      } else {
        agents_drawer
      }
      // The strip stays usable over the Settings overlay, and it is inert with the
      // sheet of the agents.
      let strip_attrs = if agents_sheet_open {
        @html.Attrs::build().aria_hidden("true").attribute("inert", "")
      } else {
        @html.Attrs::build()
      }
      let strip = @html.div(
        style=["display:contents"],
        attrs=strip_attrs,
        strip_view(model, emit),
      )
      @html.fragment([
        if model.strip is Home {
          @html.div(
            class="mc-home-toolbar",
            attrs=workspace_attrs,
            shell_top_bar(model, emit, mac~),
          )
        } else {
          @html.nothing
        },
        @html.div(style=["display:flex;flex:1;min-width:0;min-height:0"], [
          strip,
          @html.div(
            style=[
              "position:relative;display:flex;flex:1;min-width:0;min-height:0",
            ],
            [
              @html.div(
                style=["display:flex;flex:1;min-width:0;min-height:0"],
                class="mc-work-area",
                attrs=workspace_attrs,
                [
                  match (model.strip, model.primary_sidebar) {
                    (Home, _) | (_, Hidden) => @html.nothing
                    (Delivery, _) if model.delivery_planning() => @html.nothing
                    (_, Shown) =>
                      @html.fragment([
                        project_sidebar(
                          scope,
                          model,
                          emit,
                          mac~,
                          sessions~,
                          mobile=false,
                        ),
                        sidebar_splitter_view(model.sidebar_width, emit),
                      ])
                  },
                  if model.strip is Home || model.delivery_planning() {
                    @html.nothing
                  } else {
                    project_sidebar(
                      scope,
                      model,
                      emit,
                      mac~,
                      sessions~,
                      mobile=true,
                    )
                  },
                  main_area(
                    scope,
                    model,
                    emit,
                    mac~,
                    perspective_toggle~,
                    perspective_view~,
                    people_view~,
                    home_view~,
                    products_view~,
                    planning_view~,
                    agents_view~,
                  ),
                ],
              ),
              drawer_node,
              match model.settings {
                Open(tab) => settings_view(tab)
                Closed => @html.nothing
              },
            ],
          ),
        ]),
      ])
    }
  }
  let diag_maximized = model.focus_mode is Work(Workspace) &&
    model.diagnostics.open &&
    model.diagnostics.is_maximized()
  let stage_body = if diag_maximized {
    @html.div(
      class="mc-shell-body",
      attrs=@html.Attrs::build().aria_hidden("true").attribute("inert", ""),
      body,
    )
  } else {
    @html.div(class="mc-shell-body", body)
  }
  @html.div(
    class="mc-shell-root",
    style=[
      "--rui-sidebar-width:\{model.sidebar_width.pixels()}px",
      "--mc-nav-width:\{model.navigation_pane_width.pixels()}px",
      "--mc-inspector-width:\{model.inspector_width.pixels()}px",
      "--mc-secondary-width:\{model.secondary_sidebar_width.pixels()}px",
      "--mc-diag-h:\{model.diagnostics.height().pixels()}px",
    ],
    attrs=@html.Attrs::build()
      .data_set("focus", model.focus_mode.name())
      .data_set("document", model.reader_key())
      .data_set("scheme", model.color_scheme.stored())
      .data_set("contrast", model.contrast.stored())
      .data_set("appearance", model.appearance.stored())
      .data_set("word-wrap", model.word_wrap.stored()),
    [
      @html.div(class="mc-shell-stage", [
        stage_body,
        diagnostics_drawer(model, emit),
      ]),
      status_bar(model, emit),
      // A dialog must be in the page before a command opens it.
      add_dialog(model, emit),
      feedback_dialog(model, emit),
      workspace_lifecycle_dialog(model, emit),
      stop_dialog(model, emit),
      sign_out_dialog(model, emit),
      reconnect_dialog(model, emit),
      sidebar_hover_popover_view(model),
      diagram_overlay,
      palette(model, emit, mac~),
    ],
  )
}

///|
/// The primary sidebar. `mobile` is the sheet with the same content, which a button opens
/// on a small screen.
fn project_sidebar(
  scope : @rui.SidebarScope,
  model : Model,
  emit : @cmd.Emit[Msg],
  mac~ : Bool,
  mobile~ : Bool,
  sessions~ : ((Msg) -> @cmd.Cmd) -> @html.Html,
) -> @html.Html {
  let close_sheet = if mobile {
    Some(@rui.sidebar_close_mobile(scope))
  } else {
    None
  }
  @rui.sidebar(
    scope,
    collapsible=SidebarFixed,
    mobile~,
    aria_label=if mobile {
      ListColumn::of_model(model).sheet_label()
    } else {
      "Primary sidebar"
    },
    sidebar_parts(model, emit, mac~, close_sheet~, sessions~),
  )
}

///|
/// The parts of the primary sidebar. `close_sheet` is there only in the sheet.
fn sidebar_parts(
  model : Model,
  emit : @cmd.Emit[Msg],
  mac~ : Bool,
  close_sheet~ : @cmd.Cmd?,
  sessions~ : ((Msg) -> @cmd.Cmd) -> @html.Html = _ => @html.nothing,
) -> Array[@html.Html] {
  // The sheet closes before the message, because a dialog opens over the page.
  let leave = (msg : Msg) => {
    match close_sheet {
      Some(close) => @cmd.batch([close, emit(msg)])
      None => emit(msg)
    }
  }
  let act = (action : Action) => {
    // The sheet stays for an action that does nothing.
    if action.enabled(model) {
      leave(ActionChosen(action))
    } else {
      emit(ActionChosen(action))
    }
  }
  [
    @rui.sidebar_header(
      style=[
        "flex-direction:row;align-items:center;gap:0.375rem;padding:0.75rem 1rem",
      ],
      [
        brand_header_button(model, on_click=leave(OpenSettingsTab(Appearance))),
        match close_sheet {
          Some(close) =>
            @rui.button(
              variant=Ghost,
              size=IconSm,
              attrs=@html.Attrs::build().aria_label(
                ListColumn::of_model(model).sheet_close_label(),
              ),
              on_click=close,
              @assets.decorative_icon(Close),
            )
          None => primary_sidebar_button(Hidden, emit, mac~)
        },
      ],
    ),
    @html.div(
      style=["flex:none;padding:0 0.75rem 0.25rem"],
      palette_button(leave(PaletteOpened), mac~),
    ),
    @rui.sidebar_content(
      list_column_content(
        model,
        emit,
        leave~,
        act~,
        sheet=close_sheet is Some(_),
        sessions~,
      ),
    ),
    @rui.sidebar_footer(
      @rui.button(
        variant=Ghost,
        size=Sm,
        attrs=action_attrs(StopApp, model),
        style=["justify-content:flex-start"],
        on_click=act(StopApp),
        [@assets.decorative_icon(Power), @html.text(Action::StopApp.title())],
      ),
    ),
  ]
}

///|
/// The control that gives the primary sidebar this state.
fn primary_sidebar_button(
  state : PrimarySidebar,
  emit : @cmd.Emit[Msg],
  mac~ : Bool,
) -> @html.Html {
  let action = Action::SetPrimarySidebar(state)
  @rui.button(
    variant=Ghost,
    size=IconSm,
    id=state.other().control_id(),
    title="\{action.title()} (\{Shortcut::ChangePrimarySidebar.text(mac~)})",
    attrs=@html.Attrs::build()
      .aria_label(action.title())
      .aria_keyshortcuts(Shortcut::ChangePrimarySidebar.aria(mac~)),
    on_click=emit(ActionChosen(action)),
    // A panel with a left part.
    @assets.decorative_icon(SidebarToggle),
  )
}

///|
/// The control that opens the command palette.
fn palette_button(on_click : @cmd.Cmd, mac~ : Bool) -> @html.Html {
  @rui.button(
    variant=Outline,
    style=[
      "width:100%;justify-content:flex-start;font-weight:400;--rui-button-base-fg:var(--rui-muted-foreground)",
    ],
    attrs=@html.Attrs::build()
      .aria_haspopup("dialog")
      .aria_label("Find…")
      .aria_keyshortcuts(Shortcut::OpenPalette.aria(mac~)),
    on_click~,
    [
      @assets.decorative_icon(Search),
      @html.span(class="mc-find-label", "Find…"),
      shortcut_hint(OpenPalette, mac~),
    ],
  )
}

///|
/// The rows of the projects, with the keys of their actions. When an open project has
/// more than one peer workspace and is not collapsed, nested minimal workspace cards
/// expand directly below it.
fn project_rows(
  model : Model,
  act : (Action) -> @cmd.Cmd,
  toggle~ : (@app.ProjectId) -> @cmd.Cmd,
) -> Map[String, @html.Html] {
  let rows : Map[String, @html.Html] = Map([])
  let active_ws = model.active_workspace_value()
  let active_ws_id = active_ws.map(ws => ws.id)
  for project in model.projects.unwrap_or([]) {
    let open = Action::OpenProject(project)
    let is_open = model.open_id() == Some(project.id)
    let loaded_set = if is_open &&
      model.workspace_load(project.id) is Some(Ready(Populated(set))) {
      Some(set)
    } else {
      None
    }
    let has_multi = match loaded_set {
      Some(set) => set.length() > 1
      None => false
    }
    let expanded = has_multi && !model.is_project_collapsed(project.id)
    let active_for_project = if is_open {
      match active_ws {
        Some(ws) => Some(ws)
        None =>
          match loaded_set {
            Some(set) => Some(set.default_workspace())
            None => None
          }
      }
    } else {
      None
    }
    let ws_count = match loaded_set {
      Some(set) if set.length() > 1 => Some(set.length())
      _ => None
    }
    let (project_grade, project_summary) = if is_open &&
      model.has_perspectives() {
      match active_for_project {
        Some(active) => live_sidebar_telemetry(model, active)
        None => (None, None)
      }
    } else {
      (None, None)
    }
    let active_live_mounts = active_for_project.bind(ws => {
      live_available_mounts(model.sources_load(ws.id))
    })
    rows[open.id().key()] = project_row(
      project,
      is_open~,
      has_multi~,
      expanded~,
      workspace_count=ws_count,
      active_workspace=active_for_project,
      grade=if expanded { None } else { project_grade },
      summary=if expanded { None } else { project_summary },
      live_mounts=if expanded { None } else { active_live_mounts },
      hover_actions=project_card_hover_actions(
        project, active_for_project, expanded, model, act,
      ),
      on_click=if has_multi { toggle(project.id) } else { act(open) },
    )
    if expanded {
      match loaded_set {
        Some(set) =>
          for ws in set.workspaces() {
            let ws_action = Action::OpenWorkspace(project, ws)
            let is_active = active_ws_id == Some(ws.id)
            let (ws_grade, ws_summary) = live_sidebar_telemetry(model, ws)
            rows[ws_action.id().key()] = workspace_row(
              project,
              ws,
              is_active~,
              grade=ws_grade,
              summary=ws_summary,
              live_mounts=live_available_mounts(model.sources_load(ws.id)),
              hover_actions=workspace_card_hover_actions(
                project, ws, model, act,
              ),
              on_click=act(ws_action),
            )
          }
        None => ()
      }
    }
  }
  rows
}

///|
/// Counts live available configured mounts when `sources` has loaded, or `None`
/// while unloaded (never substituting fake preview mount counts on sibling cards).
fn live_available_mounts(sources : SourcesLoad) -> Int32? {
  match sources {
    Ready(ws_sources) => {
      let mut count = 0
      for src in ws_sources.sources {
        if src is Mounted(Resolved(m)) && m.status == Available {
          count += 1
        }
      }
      Some(count)
    }
    Idle | Loading | Failed(_) => None
  }
}

///|
fn parse_live_grade(grade : @app.WireGrade) -> Grade {
  match grade {
    A => A
    B => B
    C => C
    D => D
    F => F
  }
}

///|
/// Computes live sidebar grade and summary strictly from a workspace's own
/// loaded `IntentLoad` and `SdlcLoad`, never substituting `MockupWorkspace`
/// data onto real workspaces.
fn live_sidebar_telemetry(
  model : Model,
  workspace : @app.Workspace,
) -> (Grade?, WorkspaceSummary?) {
  let intent_opt : @app.WorkspaceIntent? = match
    model.intent_load(workspace.id) {
    Ready(intent) => Some(intent)
    Idle | Loading | Failed(_) => None
  }
  let sdlc_opt : @app.WorkspaceSdlc? = match model.sdlc_load(workspace.id) {
    Ready(sdlc) => Some(sdlc)
    Idle | Loading | Failed(_) => None
  }
  let live_grade : Grade? = match sdlc_opt {
    Some(sdlc) if !sdlc.evaluations.is_empty() =>
      match sdlc.rollup_outcome {
        Scored(grade~, ..) => Some(parse_live_grade(grade))
        Unscored => None
      }
    _ => None
  }
  let summary : WorkspaceSummary? = match intent_opt {
    Some(intent) => {
      let active_count = intent.items.length()
      let title = match intent.items.get(0) {
        Some(first) => first.slug
        None =>
          if !intent.specs.is_empty() {
            let n = intent.specs.length()
            let noun = if n == 1 { "spec" } else { "specs" }
            "\{n} \{noun} · no active changes"
          } else {
            "No active changes"
          }
      }
      let open_warnings = match sdlc_opt {
        Some(sdlc) => {
          let mut w = 0
          for ev in sdlc.evaluations {
            for doc in ev.documents {
              for f in doc.findings {
                if f.severity is Warning || f.severity is Error {
                  w += 1
                }
              }
            }
            for g in ev.gates {
              if !g.passed {
                w += 1
              }
            }
          }
          w
        }
        None => 0
      }
      Some({
        active_item_title: title,
        in_flight: active_count,
        open_warnings,
        mounted_sources: 0,
      })
    }
    None => {
      let folder_name = workspace.name.to_string()
      if folder_name != workspace_primary_label(workspace) {
        Some({
          active_item_title: folder_name,
          in_flight: 0,
          open_warnings: 0,
          mounted_sources: 0,
        })
      } else {
        None
      }
    }
  }
  (live_grade, summary)
}

///|
/// Compact Row 3 telemetry strip shared by 3-row sidebar workspace and project cards.
fn workspace_metrics_row(
  summary : WorkspaceSummary,
  live_mounts~ : Int32? = None,
  indent~ : String = "0",
) -> @html.Html {
  let metrics : Array[@html.Html] = []
  if summary.in_flight > 0 {
    metrics.push(
      @html.span(
        class="mc-ws-meta",
        title="\{summary.in_flight} active OpenSpec changes",
        [
          @assets.decorative_icon(Layers, size=Xs),
          @html.text("\{summary.in_flight} active"),
        ],
      ),
    )
  }
  if summary.open_warnings > 0 {
    metrics.push(
      @html.span(
        class="mc-ws-meta warn",
        title="\{summary.open_warnings} open scorecard or gate findings",
        [
          @assets.decorative_icon(Warning, size=Xs),
          @html.text("\{summary.open_warnings} warn"),
        ],
      ),
    )
  }
  match live_mounts {
    Some(count) if count > 0 => {
      let label = if count == 1 { "1 mount" } else { "\{count} mounts" }
      metrics.push(
        @html.span(
          class="mc-ws-meta",
          title="\{count} available mounted sources",
          [@assets.decorative_icon(Link, size=Xs), @html.text(label)],
        ),
      )
    }
    _ => ()
  }
  if metrics.is_empty() {
    @html.nothing
  } else {
    @html.span(
      class="mc-ws-row-metrics",
      style=[
        "display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap;min-width:0;padding-inline-start:\{indent}",
      ],
      metrics,
    )
  }
}

///|
/// A 3-row minimal card for one peer workspace inside the sidebar tree rail:
/// Row 1: branch/position + grade + active dot
/// Row 2: active workflow item context
/// Row 3: compact preview telemetry strip
fn workspace_row(
  project : @app.Project,
  workspace : @app.Workspace,
  is_active~ : Bool,
  grade~ : Grade?,
  summary~ : WorkspaceSummary?,
  live_mounts~ : Int32? = None,
  hover_actions~ : @html.Html = @html.nothing,
  on_click~ : @cmd.Cmd,
) -> @html.Html {
  let attrs = @html.Attrs::build()
  if is_active {
    attrs.aria_current("true") |> ignore
  }
  let pos_class = if is_active {
    "mc-tree-glyph mc-glyph-brand"
  } else {
    match workspace.position {
      OnLine(..) | Unborn(..) => "mc-tree-glyph mc-glyph-branch"
      Detached(..) => "mc-tree-glyph mc-glyph-warn"
      Unversioned => "mc-tree-glyph"
    }
  }
  let grade_badge = match (workspace.folder, grade) {
    (Present, Some(g)) =>
      @html.span(
        class=grade_class(g),
        style=["font-size:0.625rem;padding:0.0625rem 0.35rem;min-width:1.35rem"],
        title="Workspace grade: \{g.label()}",
        g.label(),
      )
    _ => @html.nothing
  }
  let trailing = match workspace.folder {
    Missing =>
      @html.span(
        class="mc-tree-glyph mc-glyph-danger",
        title=folder_not_found,
        @assets.decorative_icon(Warning, size=Sm),
      )
    Present =>
      @html.span(
        style=["display:inline-flex;align-items:center;gap:0.35rem;flex:none"],
        [
          if is_active {
            @html.span(
              class="mc-ws-dot",
              title="Active workspace",
              @html.nothing,
            )
          } else {
            @html.nothing
          },
          grade_badge,
        ],
      )
  }
  let primary_label = workspace_primary_label(workspace)
  let context_row = match workspace.folder {
    Missing =>
      @html.span(
        class="mc-warning",
        style=["font-size:0.6875rem;line-height:1rem;font-weight:450"],
        folder_not_found,
      )
    Present =>
      match summary {
        Some(s) =>
          @html.span(
            class="mc-cut mc-ws-row-context",
            style=[
              "font-size:0.6875rem;line-height:1rem;color:var(--rui-muted-foreground)",
            ],
            s.active_item_title,
          )
        None => @html.nothing
      }
  }
  let metrics_row = match (workspace.folder, summary) {
    (Present, Some(s)) => workspace_metrics_row(s, live_mounts~)
    _ => @html.nothing
  }
  let ws_weight = if is_active { "600" } else { "500" }
  @rui.sidebar_menu_item(
    class="mc-ws-rail",
    @html.div(
      class="mc-card-wrap",
      attrs=@html.Attrs::build()
        .data_set("hover-kind", "workspace")
        .data_set("project-id", project.id.to_string())
        .data_set("workspace-id", workspace.id.to_string()),
      [
        @rui.sidebar_menu_button(
          is_active~,
          class="mc-ws-card",
          title="\{workspace.name} — \{workspace.path}",
          attrs~,
          on_click~,
          style=[
            "flex-direction:column;align-items:stretch;justify-content:center;gap:0.2rem;height:auto;padding:0.45rem 0.55rem",
          ],
          @html.span(
            style=["display:flex;flex-direction:column;gap:0.2rem;min-width:0"],
            [
              @html.span(
                style=["display:flex;align-items:center;gap:0.4rem;min-width:0"],
                [
                  @html.span(
                    class=pos_class,
                    @assets.position_icon(workspace.position, size=Md),
                  ),
                  @html.span(
                    class="mc-cut",
                    style=[
                      "flex:1 1 auto;font-size:0.78125rem;line-height:1.125rem;font-weight:\{ws_weight}",
                    ],
                    primary_label,
                  ),
                  trailing,
                ],
              ),
              context_row,
              metrics_row,
            ],
          ),
        ),
        hover_actions,
      ],
    ),
  )
}

///|
/// A 3-row minimal card (when open and collapsed or single-workspace) or
/// expandable tree header for one project in the sidebar.
fn project_row(
  project : @app.Project,
  is_open~ : Bool,
  has_multi~ : Bool,
  expanded~ : Bool,
  workspace_count~ : Int32?,
  active_workspace~ : @app.Workspace?,
  grade~ : Grade?,
  summary~ : WorkspaceSummary?,
  live_mounts~ : Int32? = None,
  hover_actions~ : @html.Html = @html.nothing,
  on_click~ : @cmd.Cmd,
) -> @html.Html {
  let attrs = @html.Attrs::build()
  if is_open {
    attrs.aria_current("true") |> ignore
  }
  if has_multi {
    attrs.aria_expanded(if expanded { "true" } else { "false" }) |> ignore
  }
  let card_class = if expanded {
    "mc-tree-card mc-tree-group"
  } else if is_open {
    "mc-row mc-tree-card mc-tree-active"
  } else {
    "mc-row mc-tree-card"
  }
  let backend_glyph_class = if is_open {
    "mc-tree-glyph mc-glyph-brand"
  } else {
    "mc-tree-glyph"
  }
  let chevron = if has_multi {
    @html.span(
      class="mc-tree-glyph",
      @assets.decorative_icon(
        if expanded {
          ChevronDown
        } else {
          ChevronRight
        },
        size=Sm,
      ),
    )
  } else {
    @html.nothing
  }
  let grade_badge = match (project.folder, grade) {
    (Present, Some(g)) =>
      @html.span(
        class=grade_class(g),
        style=["font-size:0.625rem;padding:0.0625rem 0.35rem;min-width:1.35rem"],
        title="Workspace grade: \{g.label()}",
        g.label(),
      )
    _ => @html.nothing
  }
  let trailing = match (workspace_count, project.folder) {
    (_, Missing) =>
      @html.span(
        class="mc-tree-glyph mc-glyph-danger",
        title=folder_not_found,
        @assets.decorative_icon(Warning, size=Md),
      )
    (Some(count), Present) =>
      @html.span(
        style=["display:inline-flex;align-items:center;gap:0.35rem;flex:none"],
        [
          @html.span(
            class="mc-tree-count",
            title="\{count} workspaces",
            count.to_string(),
          ),
          grade_badge,
        ],
      )
    (None, Present) =>
      if is_open {
        @html.span(
          style=["display:inline-flex;align-items:center;gap:0.35rem;flex:none"],
          [
            @html.span(class="mc-ws-dot", title="Open project", @html.nothing),
            grade_badge,
          ],
        )
      } else {
        @html.nothing
      }
  }
  let sub_indent = if has_multi { "2.2rem" } else { "1.3rem" }
  let subtitle : @html.Html = match project.folder {
    Missing =>
      @html.span(
        class="mc-warning",
        style=[
          "font-size:0.6875rem;line-height:1rem;font-weight:450;padding-inline-start:\{sub_indent}",
        ],
        folder_not_found,
      )
    Present =>
      match active_workspace {
        Some(ws) if !expanded && !(ws.position is Unversioned) => {
          let pos_class = match ws.position {
            OnLine(..) | Unborn(..) => "mc-tree-glyph mc-glyph-branch"
            Detached(..) => "mc-tree-glyph mc-glyph-warn"
            Unversioned => "mc-tree-glyph"
          }
          @html.span(
            style=[
              "display:flex;align-items:center;gap:0.35rem;min-width:0;padding-inline-start:\{sub_indent};font-size:0.6875rem;line-height:1rem;color:var(--rui-muted-foreground)",
            ],
            [
              @html.span(
                class=pos_class,
                @assets.position_icon(ws.position, size=Xs),
              ),
              @html.span(
                class="mc-cut",
                style=["font-family:var(--mc-mono)"],
                workspace_primary_label(ws),
              ),
            ],
          )
        }
        _ =>
          match (summary, project.caption) {
            (Some(s), _) if !expanded =>
              @html.span(
                class="mc-cut mc-ws-row-context",
                style=[
                  "font-size:0.6875rem;line-height:1rem;color:var(--rui-muted-foreground);padding-inline-start:\{sub_indent}",
                ],
                s.active_item_title,
              )
            (_, Some(caption)) =>
              @html.span(
                class="mc-cut",
                style=[
                  "font-size:0.6875rem;line-height:1rem;color:var(--rui-muted-foreground);padding-inline-start:\{sub_indent}",
                ],
                caption.to_string(),
              )
            (_, None) => @html.nothing
          }
      }
  }
  let metrics_row = match (project.folder, summary) {
    (Present, Some(s)) if !expanded =>
      workspace_metrics_row(s, live_mounts~, indent=sub_indent)
    _ => @html.nothing
  }
  let proj_weight = if is_open { "600" } else { "500" }
  @rui.sidebar_menu_item(
    @html.div(
      class="mc-card-wrap",
      attrs=@html.Attrs::build()
        .data_set("hover-kind", "project")
        .data_set("project-id", project.id.to_string()),
      [
        @rui.sidebar_menu_button(
          is_active=is_open && !expanded,
          class=card_class,
          title=project.path,
          attrs~,
          on_click~,
          style=[
            "flex-direction:column;align-items:stretch;justify-content:center;gap:0.2rem;height:auto;padding:0.45rem 0.55rem",
          ],
          @html.span(
            style=["display:flex;flex-direction:column;gap:0.2rem;min-width:0"],
            [
              @html.span(
                style=["display:flex;align-items:center;gap:0.4rem;min-width:0"],
                [
                  chevron,
                  @html.span(
                    class=backend_glyph_class,
                    @assets.project_backend_icon(project.backend, size=Lg),
                  ),
                  @html.span(
                    class="mc-cut",
                    style=[
                      "flex:1 1 auto;font-size:0.8125rem;line-height:1.15rem;font-weight:\{proj_weight}",
                    ],
                    project.title.to_string(),
                  ),
                  match project.parent {
                    Some(parent) =>
                      @html.span(
                        class="mc-cut",
                        style=[
                          "flex:0 3 auto;font-size:0.75rem;color:var(--rui-muted-foreground)",
                        ],
                        parent,
                      )
                    None => @html.nothing
                  },
                  trailing,
                ],
              ),
              subtitle,
              metrics_row,
            ],
          ),
        ),
        hover_actions,
      ],
    ),
  )
}

///|
/// The display title of a project over its optional caption and path, for a list.
fn project_lines(project : @app.Project) -> @html.Html {
  @html.span(
    style=["display:flex;flex-direction:column;gap:0.125rem;min-width:0"],
    [
      @html.span(style=["display:flex;gap:0.5rem;min-width:0"], [
        @html.span(
          class="mc-cut",
          style=["flex:0 1 auto;font-weight:500"],
          project.title.to_string(),
        ),
        match project.parent {
          Some(parent) =>
            @html.span(
              class="mc-cut",
              style=["flex:0 4 auto;color:var(--rui-muted-foreground)"],
              parent,
            )
          None => @html.nothing
        },
      ]),
      match project.caption {
        Some(caption) =>
          @html.span(
            class="mc-cut",
            style=[
              "font-size:0.75rem;line-height:1.125rem;color:var(--rui-muted-foreground)",
            ],
            caption.to_string(),
          )
        None => @html.nothing
      },
      short_path(project.path),
      match project.folder {
        Missing =>
          @html.span(
            class="mc-warning",
            style=["font-size:0.75rem;line-height:1.125rem;font-weight:400"],
            folder_not_found,
          )
        Present => @html.nothing
      },
    ],
  )
}

///|
let folder_not_found : String = "Folder not found"

///|
/// A path in one line. A long path loses characters before its last two names.
fn short_path(path : String) -> @html.Html {
  let { head, tail, } = PathParts::of_path(path)
  @html.span(class="mc-path", [
    @html.span(class="mc-cut", head),
    @html.span(class="mc-cut", tail),
  ])
}

///|
fn main_area(
  scope : @rui.SidebarScope,
  model : Model,
  emit : @cmd.Emit[Msg],
  mac~ : Bool,
  perspective_toggle~ : @html.Html,
  perspective_view~ : (@app.Project) -> PerspectiveView,
  people_view~ : @html.Html = @html.nothing,
  home_view~ : @html.Html,
  agents_view~ : @html.Html = @html.nothing,
  products_view~ : @html.Html,
  planning_view~ : @html.Html,
) -> @html.Html {
  // The top bar and the workbench use the same view of the open perspective.
  let view = match model.open_project() {
    Some(_) if model.delivery_planning() =>
      PerspectiveView::of_canvas(@html.nothing)
    Some(project) => perspective_view(project)
    None => PerspectiveView::of_canvas(@html.nothing)
  }
  @html.main_(class="mc-shell-main", [
    if model.strip is Home || model.delivery_planning() {
      @html.nothing
    } else {
      @html.div(
        class="mc-top",
        style=[
          "align-items:center;gap:0.5rem;padding:0.5rem 0.75rem;border-bottom:1px solid var(--rui-border)",
        ],
        [
          @rui.sidebar_trigger(
            scope,
            mobile=true,
            aria_label=ListColumn::of_model(model).sheet_trigger_label(),
            @assets.decorative_icon(Menu),
          ),
          brand_header_button(model, on_click=emit(OpenSettingsTab(Appearance))),
        ],
      )
    },
    if model.strip is Home {
      @html.nothing
    } else {
      shell_top_bar(
        model,
        emit,
        mac~,
        has_navigation=view.navigation is Some(_),
        has_inspector=!view.inspector.is_empty(),
        has_project=model.open_project() is Some(_),
      )
    },
    if model.improvements.saved {
      @html.div(
        class="mc-feedback-saved",
        attrs=@html.Attrs::build().role("status"),
        [
          @html.text("Feedback saved in Processes → Improvements."),
          @rui.button(
            variant=Ghost,
            size=IconSm,
            attrs=@html.Attrs::build().aria_label("Dismiss confirmation"),
            on_click=emit(Improvements(DismissSaved)),
            @assets.decorative_icon(Close),
          ),
        ],
      )
    } else {
      @html.nothing
    },
    match (model.settings, model.notice) {
      (Closed, Some(text)) => notice(text, emit)
      _ => @html.nothing
    },
    if model.delivery_planning() && model.main_surface is PerspectiveSurface {
      delivery_planning_view(model, emit, planning_view)
    } else {
      main_content(
        model,
        emit,
        perspective_toggle~,
        perspective_view=view,
        people_view~,
        home_view~,
        products_view~,
        agents_view~,
      )
    },
  ])
}

///|
/// A failure that has no other place.
fn notice(text : String, emit : @cmd.Emit[Msg]) -> @html.Html {
  @html.div(
    style=[
      "display:flex;align-items:flex-start;gap:0.5rem;margin:1rem 1.5rem 0;padding:0.5rem 0.5rem 0.5rem 0.75rem;border:1px solid var(--rui-destructive-border);border-radius:var(--rui-radius);background:var(--rui-destructive-subtle);font-size:0.875rem;line-height:1.25rem",
    ],
    attrs=@html.Attrs::build().role("alert"),
    [
      @html.span(
        style=[
          "flex:1;min-width:0;padding-block:0.25rem;overflow-wrap:anywhere",
        ],
        text,
      ),
      @rui.button(
        variant=Ghost,
        size=IconSm,
        attrs=@html.Attrs::build().aria_label("Close the message"),
        on_click=emit(NoticeDismissed),
        @assets.decorative_icon(Close),
      ),
    ],
  )
}

///|
fn main_content(
  model : Model,
  emit : @cmd.Emit[Msg],
  perspective_toggle~ : @html.Html = @html.nothing,
  perspective_view~ : PerspectiveView = PerspectiveView::of_canvas(
    @html.nothing,
  ),
  people_view~ : @html.Html = @html.nothing,
  home_view~ : @html.Html = @html.nothing,
  agents_view~ : @html.Html = @html.nothing,
  products_view~ : @html.Html = @html.nothing,
) -> @html.Html {
  // A strip item with a view of its own shows it, also with an open project.
  // Products keeps Linked Data available before a project is selected.
  if model.strip.perspective(model.delivery_view) is None &&
    !(model.main_surface is ConfigEditorSurface(_)) {
    match model.strip {
      Home => return home_view
      People => return people_view
      Process => return process_view(model, emit, perspective_view.canvas)
      Agents => return agents_view
      Products =>
        return if model.open_project() is None {
          @html.div(class="mc-config-db", [
            products_view,
            @html.p("Select a project to browse its Product catalog."),
          ])
        } else {
          products_view
        }
      Intent | Delivery | Knowledge => ()
    }
  }
  match (model.open_project(), model.projects) {
    (Some(project), _) => {
      let view = shell_project_view(
        project,
        model,
        emit,
        perspective_toggle~,
        perspective_view~,
      )
      // The numbers of a run with no workspace show above the view of Delivery,
      // and `< Back · <ID> in focus` shows when navigated from a focused Today work item.
      let stack : Array[@html.Html] = []
      if model.return_to_today_work is Some(work_id) &&
        !(model.strip is Home) &&
        !(model.strip is Products) {
        stack.push(
          @html.div(class="mc-focus-return-bar", [
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(ReturnToFocusedTodayWork),
              "< Back · \{work_id} in focus",
            ),
          ]),
        )
      }
      match run_numbers(model) {
        Some(numbers) => stack.push(numbers)
        None => ()
      }
      if stack.is_empty() {
        view
      } else {
        stack.push(view)
        @html.div(class="mc-run-stack", stack)
      }
    }
    (None, _) if model.main_surface is ConfigEditorSurface(_) =>
      config_editor_canvas(model, emit)
    (None, None) =>
      message_view(
        if model.connection is Connected {
          "Reading the projects…"
        } else {
          connection_text(model.connection)
        },
        "",
        @html.nothing,
      )
    (None, Some(projects)) =>
      if projects.is_empty() {
        message_view(
          "Add a project to start",
          "A project is a folder on this computer.",
          @rui.button(
            attrs=action_attrs(AddProject, model),
            on_click=emit(ActionChosen(AddProject)),
            [
              @assets.decorative_icon(Plus),
              @html.text(Action::AddProject.title()),
            ],
          ),
        )
      } else if model.open_id() is Some(_) {
        message_view(
          "This project is not in the list", "Select a different project from the list.",
          @html.nothing,
        )
      } else if model.strip is Delivery {
        delivery_run_picker(model, emit)
      } else {
        message_view("Select a project", "", @html.nothing)
      }
  }
}

///|
/// A message in the center of the main area, with one action.
fn message_view(
  title : String,
  text : String,
  action : @html.Html,
) -> @html.Html {
  @html.div(
    style=[
      "display:flex;flex:1;flex-direction:column;align-items:center;justify-content:center;gap:0.5rem;padding:2rem 1.5rem;text-align:center",
    ],
    [
      main_title(title),
      if text.is_empty() {
        @html.nothing
      } else {
        @html.p(style=[text_style, "max-width:26rem"], text)
      },
      @html.div(style=["margin-top:0.5rem"], action),
    ],
  )
}

///|
/// The title of the main area. It gets the focus when the control that had it is gone.
fn main_title(text : String) -> @html.Html {
  @html.h1(
    id=main_title_id,
    style=[title_style],
    attrs=@html.Attrs::build().tabindex(-1),
    text,
  )
}

///|
/// The only thing of a view that ended.
fn end_view(text : EndText, emit : @cmd.Emit[Msg]) -> @html.Html {
  @html.main_(
    style=["display:flex;flex:1;min-height:0;overflow:auto"],
    @html.div(
      style=[
        "display:flex;flex-direction:column;align-items:center;gap:0.75rem;margin:auto;padding:2rem 1.5rem;text-align:center",
      ],
      attrs=@html.Attrs::build().role("alert"),
      [
        main_title(text.title),
        @html.p(style=[text_style, "max-width:30rem"], [
          @html.text(text.before),
          @html.code(
            style=[
              "padding:0.125rem 0.375rem;border-radius:0.25rem;background:var(--rui-muted);color:var(--rui-foreground);font-family:var(--mc-mono);font-size:0.8125rem;white-space:nowrap",
            ],
            text.command,
          ),
          @html.text(text.after),
        ]),
        @rui.button(
          variant=Outline,
          size=Sm,
          on_click=emit(ReconnectOpened),
          "Enter access code",
        ),
      ],
    ),
  )
}

///|
fn status_bar(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let state = match model.connection {
    Connected => "good"
    Connecting | Reconnecting => "wait"
    Restarted | Stopped => "end"
  }
  let instance = match model.other_instance() {
    Some(name) =>
      @html.span(
        class="mc-cut",
        style=["font-weight:600;color:var(--rui-foreground)"],
        title="The name of this instance",
        name,
      )
    None => @html.nothing
  }
  let version = match model.info {
    Some(info) => @html.span(info.version.to_string())
    None => @html.nothing
  }
  let status_indicator = match model.connection {
    Connected =>
      @html.span(
        style=["display:flex;align-items:center;gap:0.5rem"],
        attrs=@html.Attrs::build().role("status").aria_live("polite"),
        [
          @html.span(
            class="mc-dot",
            attrs=@html.Attrs::build()
              .aria_hidden("true")
              .data_set("state", state),
            @html.nothing,
          ),
          @html.span(connection_text(model.connection)),
        ],
      )
    Connecting | Reconnecting | Restarted | Stopped =>
      @html.span(
        style=["display:flex;align-items:center"],
        attrs=@html.Attrs::build().role("status").aria_live("polite"),
        [
          @html.button(
            type_="button",
            class="mc-status-trigger",
            title="Click to enter an access code or token to reconnect",
            on_click=emit(ReconnectOpened),
            [
              @html.span(
                class="mc-dot",
                attrs=@html.Attrs::build()
                  .aria_hidden("true")
                  .data_set("state", state),
                @html.nothing,
              ),
              @html.span(
                class="mc-status-trigger-text",
                connection_text(model.connection),
              ),
            ],
          ),
        ],
      )
  }
  @html.footer(
    class="mc-status-footer",
    style=[
      "display:flex;flex:none;align-items:center;gap:1rem;min-width:0;height:1.75rem;padding-inline:0.75rem;border-top:1px solid var(--rui-border);background:var(--rui-sidebar);color:var(--rui-muted-foreground);font-size:0.75rem;white-space:nowrap",
    ],
    [
      status_indicator,
      instance,
      problems_status_trigger(model, emit),
      diagnostics_status_trigger(model, emit),
      @html.span(style=["flex:1"], @html.nothing),
      @html.span(surface_text(model.surface)),
      version,
    ],
  )
}

///|
/// The content is in the page only while the dialog is open. Then a new dialog has a
/// new input, and no text of the last one.
fn add_dialog(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  @rui.dialog(
    id=DialogElement::AddElement.id(),
    // A click outside must not lose the text.
    closedby="closerequest",
    on_close=@cmd.Emit(_ => emit(DialogClosed(AddElement))),
    attrs=@html.Attrs::build().aria_labelledby("add-title"),
    style=["width:min(calc(100% - 2rem),30rem)"],
    match model.dialog {
      AddDialog(path~, state~) => add_form(path, state, model, emit)
      _ => @html.nothing
    },
  )
}

///|
fn add_form(
  path : String,
  state : AddState,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let (note_id, note) = match state {
    Refused(text) =>
      (
        "add-path-error",
        @rui.field_error(
          id="add-path-error",
          style=["overflow-wrap:anywhere"],
          text,
        ),
      )
    Typing | Browsing | Sending =>
      (
        "add-path-help",
        @rui.field_description(
          id="add-path-help",
          "Type the complete path of a folder on this computer.",
        ),
      )
  }
  let possible = Action::AddProject.enabled(model)
  let refused = state is Refused(_)
  // The path does not change while the folder dialog is open or the server has it.
  let busy = state is (Browsing | Sending)
  // A browser cannot give the path of a folder to a page.
  let browse = match model.surface {
    Desktop =>
      @rui.button(
        variant=Outline,
        attrs=enabled_attrs(!busy),
        on_click=emit(BrowseChosen),
        "Browse…",
      )
    Browser => @html.nothing
  }
  @html.form(on_submit=emit(AddSubmitted), [
    @rui.dialog_header(@rui.dialog_title(id="add-title", "Add a project")),
    @rui.field(invalid=refused, [
      @rui.field_label(for_=add_path_id, "Folder path"),
      @html.div(style=["display:flex;gap:0.5rem"], [
        @rui.input(
          id=add_path_id,
          value=path,
          read_only=busy,
          required=true,
          invalid=refused,
          autofocus=true,
          auto_complete="off",
          on_input=@cmd.Emit(text => emit(PathTyped(text))),
          attrs=@html.Attrs::build()
            .aria_describedby(note_id)
            .spellcheck(false)
            .autocapitalize("off"),
          style=["flex:1;min-width:0;font-family:var(--mc-mono)"],
        ),
        browse,
      ]),
      note,
    ]),
    @rui.dialog_footer([
      @rui.button(variant=Outline, on_click=emit(CloseDialog), "Cancel"),
      @rui.button(
        type_="submit",
        attrs=enabled_attrs(possible && !busy),
        // The dialog is over the status bar, so the button has the state.
        if !possible {
          connection_text(model.connection)
        } else if state is Sending {
          "Adding…"
        } else {
          "Add project"
        },
      ),
    ]),
  ])
}

///|
/// The attributes of the button for an action.
fn action_attrs(action : Action, model : Model) -> @html.Attrs {
  enabled_attrs(action.enabled(model))
}

///|
fn stop_dialog(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let content = if model.dialog is ConfirmStop {
    @html.fragment([
      @rui.alert_dialog_header([
        @rui.alert_dialog_title(id="stop-title", "Stop Mission Control?"),
        @rui.alert_dialog_description(
          id="stop-text",
          "This stops Mission Control for each browser page and desktop window. Your projects stay in the list.",
        ),
      ]),
      @rui.alert_dialog_footer([
        @rui.button(
          variant=Outline,
          autofocus=true,
          on_click=emit(CloseDialog),
          "Cancel",
        ),
        @rui.button(
          variant=Destructive,
          attrs=action_attrs(StopApp, model),
          on_click=emit(StopConfirmed),
          "Stop Mission Control",
        ),
      ]),
    ])
  } else {
    @html.nothing
  }
  @rui.alert_dialog(
    id=DialogElement::StopElement.id(),
    on_close=@cmd.Emit(_ => emit(DialogClosed(StopElement))),
    attrs=@html.Attrs::build()
      .aria_labelledby("stop-title")
      .aria_describedby("stop-text"),
    content,
  )
}

///|
/// The question before a sign-out. It always names the loss of text that is not
/// saved, because another tab can have some.
fn sign_out_dialog(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let (title, effect) = match model.surface {
    Browser =>
      (
        "Sign out of this browser?",
        "All tabs of \{model.instance.to_string()} in this browser sign out, and text that you did not save is lost. Other browsers, the desktop app and the command line stay signed in.",
      )
    Desktop =>
      (
        "Sign out of this window?", "Text that you did not save in this window is lost. Browsers and the command line stay signed in.",
      )
  }
  let content = if model.dialog is ConfirmSignOut(state) {
    let ending = state is Ending
    @html.fragment([
      @rui.alert_dialog_header([
        @rui.alert_dialog_title(id="sign-out-title", title),
        @rui.alert_dialog_description(id="sign-out-text", effect),
      ]),
      match state {
        NotEnded(text) => @rui.field_error(id="sign-out-error", text)
        Asking | Ending => @html.nothing
      },
      @rui.alert_dialog_footer([
        @rui.button(
          variant=Outline,
          autofocus=true,
          attrs=enabled_attrs(!ending),
          on_click=emit(CloseDialog),
          "Cancel",
        ),
        @rui.button(
          attrs=enabled_attrs(!ending),
          on_click=emit(SignOutConfirmed),
          if ending {
            "Signing out…"
          } else {
            "Sign out"
          },
        ),
      ]),
    ])
  } else {
    @html.nothing
  }
  @rui.alert_dialog(
    id=DialogElement::SignOutElement.id(),
    on_close=@cmd.Emit(_ => emit(DialogClosed(SignOutElement))),
    attrs=@html.Attrs::build()
      .aria_labelledby("sign-out-title")
      .aria_describedby("sign-out-text"),
    content,
  )
}
