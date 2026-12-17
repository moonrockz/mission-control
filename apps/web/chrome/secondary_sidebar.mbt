// Four-slot icon-first workbench dock renderer (`Navigation Pane`, `Inspector`,
// and `Secondary Sidebar` beside the outer-left `Primary Sidebar`) plus the
// quiet top-bar dock toggles and shell-level `Project` panel.

///|
/// Builds the shell-level `Project` `DockPanel` descriptor.
fn project_dock_panel(project : @app.Project, model : Model) -> DockPanel {
  {
    id: "project",
    icon: Folder,
    label: "Project",
    title: "Project",
    count: "",
    content: project_panel_content(project, model),
  }
}

///|
/// Collects the concrete `(DockPanelRole, DockPanel)` entries assigned to `slot`
/// using `model.panel_docks`: one entry for each panel of the inspector.
fn panels_for_slot(
  slot : @app.DockSlot,
  model : Model,
  navigation : DockPanel?,
  inspector : ReadOnlyArray[DockPanel],
  project : DockPanel?,
) -> Array[(DockPanelRole, DockPanel)] {
  let assigned = assign_dock_roles(
    model.panel_docks,
    has_navigation=navigation is Some(_),
    has_inspector=!inspector.is_empty(),
    has_project=project is Some(_),
  )
  let out : Array[(DockPanelRole, DockPanel)] = []
  for role in assigned.for_slot(slot) {
    match role {
      NavigationRole =>
        if navigation is Some(p) {
          out.push((NavigationRole, p))
        }
      InspectorRole =>
        for p in inspector {
          out.push((InspectorRole, p))
        }
      ProjectRole => if project is Some(p) { out.push((ProjectRole, p)) }
    }
  }
  out
}

///|
fn dock_slot_collapse_cmd(
  slot : @app.DockSlot,
  emit : @cmd.Emit[Msg],
) -> @cmd.Cmd {
  match slot {
    Navigation => emit(ActionChosen(ToggleNavigationPane(NavigationHidden)))
    Inspector => emit(ActionChosen(ToggleInspectorPane(CompanionHidden)))
    Secondary => emit(ActionChosen(ToggleSecondarySidebar(SecondaryHidden)))
  }
}

///|
fn dock_slot_collapse_btn(
  slot : @app.DockSlot,
  title : String,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let glyph : @assets.Icon = match slot {
    Navigation => PanelLeftClose
    Inspector | Secondary => PanelRightClose
  }
  let attrs = @html.Attrs::build().aria_label("Hide \{title}")
  @html.button(
    class="mc-pane-toggle-btn",
    type_="button",
    title="Hide \{title}",
    attrs=match slot {
      Inspector => attrs.id(inspector_pane_control_id + "-close")
      Secondary => attrs.id(secondary_sidebar_control_id + "-close")
      Navigation => attrs
    },
    on_click=dock_slot_collapse_cmd(slot, emit),
    @assets.decorative_icon(glyph, size=Sm),
  )
}

///|
fn single_panel_header(
  slot : @app.DockSlot,
  active_panel : DockPanel,
  title : String,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @html.div(class="mc-dock-head single", [
    @html.div(class="mc-dock-head-label", title=active_panel.title, [
      @assets.decorative_icon(active_panel.icon, size=Sm),
      @html.span(class="mc-dock-title mc-cut", active_panel.label),
      if active_panel.count.is_empty() {
        @html.nothing
      } else {
        @html.span(class="mc-pane-count", active_panel.count)
      },
    ]),
    dock_slot_collapse_btn(slot, title, emit),
  ])
}

///|
/// Uniform icon-first dock header:
/// - 1 panel in slot -> `[Icon] short label [count]` + quiet collapse control.
/// - 2+ panels in slot -> compact icon tabs + quiet collapse control.
fn dock_slot_header(
  slot : @app.DockSlot,
  panels : Array[(DockPanelRole, DockPanel)],
  active_role : DockPanelRole,
  active_panel : DockPanel,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  if panels.length() == 1 {
    single_panel_header(slot, active_panel, slot.label(), emit)
  } else {
    let tab_nodes : Array[(String, @html.Html)] = panels.map(entry => {
      let (role, panel) = entry
      let is_active = role == active_role && panel.id == active_panel.id
      let tab_btn = @html.button(
        id=role.tab_id(slot, panel.id),
        class=if is_active { "mc-side-tab active" } else { "mc-side-tab" },
        type_="button",
        title=panel.title,
        attrs=@html.Attrs::build()
          .aria_label(panel.title)
          .aria_pressed(is_active.to_string()),
        on_click=if is_active {
          @cmd.none
        } else if role is InspectorRole {
          emit(InspectorPanelChosen(slot, panel.id))
        } else {
          emit(DockSlotTabChosen(slot, role))
        },
        [
          @assets.decorative_icon(panel.icon, size=Sm),
          @html.span(class="mc-cut", panel.label),
          if panel.count.is_empty() {
            @html.nothing
          } else {
            @html.span(class="mc-pane-count", panel.count)
          },
        ],
      )
      ("\{role.wire_name()}-\{panel.id}", tab_btn)
    })
    @html.div(class="mc-dock-head tabbed", [
      @html.div(
        class="mc-side-tabs",
        attrs=@html.Attrs::build()
          .role("group")
          .aria_label("\{slot.label()} panels"),
        Map(tab_nodes),
      ),
      dock_slot_collapse_btn(slot, slot.label(), emit),
    ])
  }
}

///|
fn dock_slot_splitter(
  slot : @app.DockSlot,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  match slot {
    Navigation =>
      @ui.vertical_splitter(
        id=@state.NavigationSplitterId,
        extra_class="mc-dock-splitter mc-nav-splitter",
        pane_side="before",
        title="Drag to resize Navigation Pane · Double-click to reset",
        aria_label="Resize Navigation Pane",
        min_px=min_navigation_width,
        max_px=max_navigation_width,
        now_px=model.navigation_pane_width.pixels(),
        on_keydown=event => {
          match
            navigation_splitter_key(
              key=event.key(),
              shift=event.shift_key(),
              model.navigation_pane_width,
            ) {
            Some(msg) => emit(msg)
            None => @cmd.none
          }
        },
      )
    Inspector =>
      @ui.vertical_splitter(
        id=@state.InspectorSplitterId,
        extra_class="mc-dock-splitter mc-inspector-splitter",
        pane_side="after",
        title="Drag to resize Inspector · Double-click to reset",
        aria_label="Resize Inspector",
        min_px=min_inspector_width,
        max_px=max_inspector_width,
        now_px=model.inspector_width.pixels(),
        on_keydown=event => {
          match
            inspector_splitter_key(
              key=event.key(),
              shift=event.shift_key(),
              model.inspector_width,
            ) {
            Some(msg) => emit(msg)
            None => @cmd.none
          }
        },
      )
    Secondary =>
      @ui.vertical_splitter(
        id=@state.SecondarySplitterId,
        extra_class="mc-dock-splitter mc-secondary-splitter",
        pane_side="after",
        title="Drag to resize Secondary Sidebar · Double-click to reset",
        aria_label="Resize Secondary Sidebar",
        min_px=min_secondary_width,
        max_px=max_secondary_width,
        now_px=model.secondary_sidebar_width.pixels(),
        on_keydown=event => {
          match
            secondary_splitter_key(
              key=event.key(),
              shift=event.shift_key(),
              model.secondary_sidebar_width,
              placement=RightSecondary,
            ) {
            Some(msg) => emit(msg)
            None => @cmd.none
          }
        },
      )
  }
}

///|
/// Appends one configurable dock slot (`Navigation`, `Inspector`, or `Secondary`)
/// and its drag splitter directly into the workbench's keyed child list.
/// Emits nothing (`0px`) whenever zero panels are assigned or the slot is closed.
fn append_dock_slot(
  out : Array[(String, @html.Html)],
  slot : @app.DockSlot,
  panels : Array[(DockPanelRole, DockPanel)],
  model : Model,
  emit : @cmd.Emit[Msg],
) -> Unit {
  let roles = ReadOnlyArray::from_array(panels.map(p => p.0))
  guard slot_is_visible(
    slot,
    roles,
    navigation_pane=model.navigation_pane,
    inspector_pane=model.companion_panel,
    secondary_sidebar=model.secondary_sidebar,
  ) else {
    return
  }
  guard resolve_slot_role(roles, model.slot_active_role(slot))
    is Some(active_role) else {
    return
  }
  let role_panels = ReadOnlyArray::from_array(
    panels.iter().filter(p => p.0 == active_role).map(p => p.1).collect(),
  )
  let selected = match active_role {
    InspectorRole => model.selected_inspector_panel(role_panels)
    _ => role_panels.get(0)
  }
  guard selected is Some(active_panel) else { return }
  append_visible_dock(
    out,
    slot,
    active_panel,
    dock_slot_header(slot, panels, active_role, active_panel, emit),
    model,
    emit,
  )
}

///|
/// Both fixed and configurable slots use the same frame and splitter.
fn append_visible_dock(
  out : Array[(String, @html.Html)],
  slot : @app.DockSlot,
  active_panel : DockPanel,
  header : @html.Html,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> Unit {
  let slot_class = match slot {
    Navigation => "mc-dock-slot mc-dock-navigation"
    Inspector => "mc-dock-slot mc-dock-inspector"
    Secondary => "mc-dock-slot mc-dock-secondary mc-secondary-sidebar"
  }
  let aside = @html.aside(
    class=slot_class,
    attrs=@html.Attrs::build()
      .aria_label(active_panel.title)
      .data_set("dock-slot", slot.wire_name())
      .data_set("panel-id", active_panel.id),
    [
      header,
      @html.div(
        class="mc-side-panels",
        Map([
          (
            "\{slot.wire_name()}-\{active_panel.id}",
            @html.div(class="mc-side-panel", active_panel.content),
          ),
        ]),
      ),
    ],
  )
  let splitter = dock_slot_splitter(slot, model, emit)
  let prefix = slot.wire_name()
  match slot {
    Navigation => {
      out.push(("\{prefix}-aside", aside))
      out.push(("\{prefix}-splitter", splitter))
    }
    Inspector | Secondary => {
      out.push(("\{prefix}-splitter", splitter))
      out.push(("\{prefix}-aside", aside))
    }
  }
}

///|
/// Top-bar quiet icon toggle for Slot 2 (`Navigation Pane`).
fn navigation_pane_button(
  model : Model,
  emit : @cmd.Emit[Msg],
  roles : ReadOnlyArray[DockPanelRole],
) -> @html.Html {
  let has_panels = !roles.is_empty()
  let open = slot_is_visible(
    Navigation,
    roles,
    navigation_pane=model.navigation_pane,
    inspector_pane=model.companion_panel,
    secondary_sidebar=model.secondary_sidebar,
  )
  let label = if open { "Hide navigation pane" } else { "Show navigation pane" }
  let glyph : @assets.Icon = if open { PanelLeftClose } else { PanelLeftOpen }
  let next : NavigationPane = if open {
    NavigationHidden
  } else {
    NavigationShown
  }
  @rui.button(
    variant=Ghost,
    size=IconSm,
    id=navigation_pane_control_id,
    class=if open { "mc-dock-toggle active" } else { "mc-dock-toggle" },
    title=if has_panels {
      label
    } else {
      "Navigation Pane (no panels in this view)"
    },
    attrs=enabled_attrs(has_panels)
      .aria_label(label)
      .aria_expanded(open.to_string()),
    on_click=if has_panels {
      emit(ActionChosen(ToggleNavigationPane(next)))
    } else {
      @cmd.none
    },
    @assets.decorative_icon(glyph),
  )
}

///|
/// Top-bar quiet icon toggle for Slot 3 (`Inspector`).
fn inspector_pane_button(
  model : Model,
  emit : @cmd.Emit[Msg],
  roles : ReadOnlyArray[DockPanelRole],
) -> @html.Html {
  let has_panels = !roles.is_empty()
  let open = slot_is_visible(
    Inspector,
    roles,
    navigation_pane=model.navigation_pane,
    inspector_pane=model.companion_panel,
    secondary_sidebar=model.secondary_sidebar,
  )
  let label = if open { "Hide inspector" } else { "Show inspector" }
  let next_insp = model.companion_panel.other()
  @rui.button(
    variant=Ghost,
    size=IconSm,
    id=inspector_pane_control_id,
    class=if open { "mc-dock-toggle active" } else { "mc-dock-toggle" },
    title=if has_panels { label } else { "Inspector (no panels in this view)" },
    attrs=enabled_attrs(has_panels)
      .aria_label(label)
      .aria_expanded(open.to_string()),
    on_click=if has_panels {
      emit(ActionChosen(ToggleInspectorPane(next_insp)))
    } else {
      @cmd.none
    },
    @assets.decorative_icon(Columns),
  )
}

///|
/// Top-bar quiet icon toggle for Slot 4 (`Secondary Sidebar`).
fn secondary_sidebar_button(
  model : Model,
  emit : @cmd.Emit[Msg],
  roles : ReadOnlyArray[DockPanelRole],
) -> @html.Html {
  let has_panels = !roles.is_empty()
  let open = slot_is_visible(
    Secondary,
    roles,
    navigation_pane=model.navigation_pane,
    inspector_pane=model.companion_panel,
    secondary_sidebar=model.secondary_sidebar,
  )
  let label = if open {
    "Hide secondary sidebar"
  } else {
    "Show secondary sidebar"
  }
  let glyph : @assets.Icon = if open { PanelRightClose } else { PanelRightOpen }
  let next : SecondarySidebar = if open {
    SecondaryHidden
  } else {
    SecondaryShown
  }
  @rui.button(
    variant=Ghost,
    size=IconSm,
    id=secondary_sidebar_control_id,
    class=if open { "mc-dock-toggle active" } else { "mc-dock-toggle" },
    title=if has_panels {
      label
    } else {
      "Secondary Sidebar (no panels docked here)"
    },
    attrs=enabled_attrs(has_panels)
      .aria_label(label)
      .aria_expanded(open.to_string()),
    on_click=if has_panels {
      emit(ActionChosen(ToggleSecondarySidebar(next)))
    } else {
      @cmd.none
    },
    @assets.decorative_icon(glyph),
  )
}

///|
/// One row of the project panel: a name and its value.
fn project_fact(
  name : String,
  value : String,
  mono~ : Bool = false,
) -> @html.Html {
  @html.div(class="mc-fact", [
    @html.dt(name),
    @html.dd(class=if mono { "mc-fact-mono" } else { "" }, value),
  ])
}

///|
/// The content of the project panel of the shell: the project, the active workspace,
/// and the gates.
fn project_panel_content(
  project : @app.Project,
  model : Model,
) -> Array[@html.Html] {
  let active_ws = model.active_workspace_value()
  let project_facts : Array[@html.Html] = []
  if project.caption is Some(caption) {
    project_facts.push(project_fact("Repository", caption.to_string()))
  }
  project_facts.push(project_fact("Folder", project.path, mono=true))
  let sections : Array[@html.Html] = []
  let folder = match active_ws {
    Some(workspace) => workspace.folder
    None => project.folder
  }
  if folder is Missing {
    sections.push(
      @html.p(class="mc-warning mc-side-note", [
        @html.span(style=["font-weight:600"], folder_not_found),
        @html.span(
          ". Put the folder back at this path, or remove the project from the list.",
        ),
      ]),
    )
  }
  sections.push(
    @html.section(class="mc-side-section", [
      @html.span(class="mc-kicker", "Project"),
      @html.div(class="mc-side-name", [
        @html.span(
          class="mc-tree-glyph mc-glyph-brand",
          @assets.project_backend_icon(project.backend, size=Lg),
        ),
        @html.span(class="mc-side-name-text", project.title.to_string()),
      ]),
      @html.dl(class="mc-facts", project_facts),
    ]),
  )
  if active_ws is Some(workspace) {
    let facts : Array[@html.Html] = [
      project_fact("Name", workspace.name.to_string()),
    ]
    match workspace.position {
      OnLine(revision~, ..) | Detached(revision~) =>
        facts.push(project_fact("Revision", revision.short(), mono=true))
      Unborn(..) | Unversioned => ()
    }
    facts.push(project_fact("Folder", workspace.path, mono=true))
    sections.push(
      @html.section(class="mc-side-section", [
        @html.span(class="mc-kicker", "Workspace"),
        @html.div(class="mc-side-name", [workspace_pill(workspace)]),
        @html.dl(class="mc-facts", facts),
      ]),
    )
  }
  if model.active_live_sdlc() is Some(sdlc) {
    let facts : Array[@html.Html] = []
    if !sdlc.evaluations.is_empty() {
      facts.push(
        @html.div(class="mc-fact", [
          @html.dt("Scorecard"),
          @html.dd(
            match sdlc.rollup_outcome {
              Scored(score~, grade~) =>
                @html.span(
                  class=live_grade_class(grade.to_string()),
                  "Grade \{grade} · \{@state.format_shown_score(score)}",
                )
              Unscored => @html.span(class="mc-pill-muted", "No score")
            },
          ),
        ]),
      )
    }
    facts.push(project_fact("Workflow", sdlc.effective_workflow.title))
    facts.push(
      project_fact(
        "Floor",
        "Score >= \{sdlc.effective_workflow.score_floor.value.to_int()}",
      ),
    )
    sections.push(
      @html.section(class="mc-side-section", [
        @html.span(class="mc-kicker", "Gates"),
        @html.dl(class="mc-facts", facts),
      ]),
    )
  }
  [@html.div(class="mc-side-scroll", sections)]
}

///|
/// Home uses fixed slots and leaves the perspective assignments unchanged.
pub fn home_workbench(
  model : Model,
  emit : @cmd.Emit[Msg],
  canvas : @html.Html,
  activity~ : DockPanel?,
  setup~ : DockPanel?,
) -> @html.Html {
  let children : Array[(String, @html.Html)] = [("stage", canvas)]
  if activity is Some(panel) {
    append_visible_dock(
      children,
      Inspector,
      panel,
      single_panel_header(Inspector, panel, panel.title, emit),
      model,
      emit,
    )
  }
  if setup is Some(panel) {
    append_visible_dock(
      children,
      Secondary,
      panel,
      single_panel_header(Secondary, panel, panel.title, emit),
      model,
      emit,
    )
  }
  @html.div(class="mc-shell-workbench mc-home-workbench", Map(children))
}

///|
fn home_panel_button(
  panel : @state.HomePanel,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  guard panel.available(model) else { return @html.nothing }
  let open = panel.shown(model)
  let (id, title, icon) : (String, String, @assets.Icon) = match panel {
    Activity => (inspector_pane_control_id, "Tracked activity", Activity)
    YourSetup =>
      (
        secondary_sidebar_control_id,
        "Your setup",
        if open {
          PanelRightClose
        } else {
          PanelRightOpen
        },
      )
  }
  let label = (if open { "Hide " } else { "Show " }) + title
  @rui.button(
    variant=Ghost,
    size=IconSm,
    id~,
    class=if open { "mc-dock-toggle active" } else { "mc-dock-toggle" },
    title=label,
    attrs=@html.Attrs::build().aria_label(label).aria_expanded(open.to_string()),
    on_click=emit(ActionChosen(panel.toggle(model))),
    @assets.decorative_icon(icon),
  )
}
