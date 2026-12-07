// Unit tests for primary and secondary sidebar widths, collapse states, and
// storage round-trips.

///|
test "SidebarWidth clamps bounds and parses stored values safely" {
  assert_eq(SidebarWidth::default().pixels(), 272)
  assert_eq(SidebarWidth::clamped(100).pixels(), 200)
  assert_eq(SidebarWidth::clamped(900).pixels(), 520)
  assert_eq(SidebarWidth::clamped(340).pixels(), 340)

  assert_eq(SidebarWidth::of_stored(""), SidebarWidth::default())
  assert_eq(SidebarWidth::of_stored("not-a-number"), SidebarWidth::default())
  assert_eq(SidebarWidth::of_stored(" 360 "), SidebarWidth::clamped(360))
  assert_eq(SidebarWidth::of_stored("50"), SidebarWidth::clamped(200))
  assert_eq(SidebarWidth::of_stored("9999"), SidebarWidth::clamped(520))
  assert_eq(SidebarWidth::clamped(340).stored(), "340")
}

///|
test "SidebarWidth step_by respects min and max bounds" {
  let w = SidebarWidth::clamped(210)
  assert_eq(w.step_by(-16).pixels(), 200)
  assert_eq(w.step_by(48).pixels(), 258)
  assert_eq(SidebarWidth::clamped(510).step_by(48).pixels(), 520)
}

///|
test "SecondarySidebarWidth and collapse states round-trip cleanly" {
  assert_eq(SecondarySidebarWidth::default().pixels(), 248)
  assert_eq(SecondarySidebarWidth::clamped(120).pixels(), 190)
  assert_eq(SecondarySidebarWidth::clamped(800).pixels(), 440)
  assert_eq(
    SecondarySidebarWidth::of_stored("310"),
    SecondarySidebarWidth::clamped(310),
  )
  assert_eq(
    SecondarySidebarWidth::of_stored("bad"),
    SecondarySidebarWidth::default(),
  )
  assert_eq(SecondarySidebarWidth::clamped(310).stored(), "310")

  assert_eq(SecondarySidebar::of_stored("hidden"), SecondaryHidden)
  assert_eq(SecondarySidebar::of_stored("shown"), SecondaryShown)
  // With no text of the UI, the user made no choice.
  for text in ["", "perspective", "Shown", "open"] {
    assert_eq(SecondarySidebar::of_stored(text), SecondaryByPerspective)
  }
  for
    state in [
      SecondarySidebar::SecondaryByPerspective,
      SecondaryShown,
      SecondaryHidden,
    ] {
    assert_eq(SecondarySidebar::of_stored(state.stored()), state)
  }

  assert_eq(CompanionPanel::of_stored("hidden"), CompanionHidden)
  assert_eq(CompanionPanel::of_stored("shown"), CompanionShown)
  assert_eq(CompanionShown.other(), CompanionHidden)
}

///|
test "the text of the browser for the panel of the secondary sidebar" {
  for panel in [SecondaryPanel::PerspectivePanel, ProjectPanel] {
    assert_eq(SecondaryPanel::of_stored(panel.stored()), panel)
  }
  assert_eq(SecondaryPanel::ProjectPanel.stored(), "project")
  assert_eq(SecondaryPanel::PerspectivePanel.stored(), "perspective")
  // Each text that the UI does not write gives the panel of the perspective.
  for text in ["", "Project", "packet", "hidden"] {
    assert_eq(SecondaryPanel::of_stored(text), PerspectivePanel)
  }
  // Each panel has its own tab ID, and the control of the top bar has a different one.
  assert_eq(
    SecondaryPanel::ProjectPanel.control_id(),
    "secondary-panel-project",
  )
  assert_eq(
    SecondaryPanel::PerspectivePanel.control_id(),
    "secondary-panel-perspective",
  )
  assert_eq(secondary_sidebar_control_id, "secondary-sidebar-control")
}

///|
test "the left arrow makes the secondary sidebar wider, because it is at the right" {
  let width = SecondarySidebarWidth::default()
  let resized = (key, shift) => {
    match secondary_splitter_key(key~, shift~, width) {
      Some(SecondarySidebarResized(next)) => Some(next.pixels())
      _ => None
    }
  }
  assert_eq(resized("ArrowLeft", false), Some(264))
  assert_eq(resized("ArrowRight", false), Some(232))
  assert_eq(resized("ArrowLeft", true), Some(296))
  assert_eq(resized("ArrowRight", true), Some(200))
  assert_eq(resized("Home", false), Some(min_secondary_width))
  assert_eq(resized("End", false), Some(max_secondary_width))
  assert_eq(resized("Enter", false), Some(default_secondary_width))
  assert_eq(resized("a", false), None)
}

///|
test "the right arrow makes the navigation panel wider when docked on the left" {
  let width = SecondarySidebarWidth::default()
  let resized = (key, shift) => {
    match secondary_splitter_key(key~, shift~, width, placement=LeftNav) {
      Some(SecondarySidebarResized(next)) => Some(next.pixels())
      _ => None
    }
  }
  assert_eq(resized("ArrowRight", false), Some(264))
  assert_eq(resized("ArrowLeft", false), Some(232))
  assert_eq(resized("ArrowRight", true), Some(296))
  assert_eq(resized("ArrowLeft", true), Some(200))
}

///|
test "the secondary sidebar shows the selected panel, or the project panel" {
  let shown = (sidebar, selected, perspective_panel) => {
    SecondaryPanel::shown(sidebar~, selected~, perspective_panel~)
  }
  let panels = [SecondaryPanel::PerspectivePanel, ProjectPanel]
  // A closed sidebar shows no panel.
  for selected in panels {
    for perspective_panel in [true, false] {
      assert_eq(shown(SecondaryHidden, selected, perspective_panel), None)
    }
  }
  // An open sidebar shows the selected panel of a perspective that gives a panel.
  for selected in panels {
    assert_eq(shown(SecondaryShown, selected, true), Some(selected))
  }
  // A perspective with no panel has only the project panel.
  for selected in panels {
    assert_eq(shown(SecondaryShown, selected, false), Some(ProjectPanel))
  }
  // With no choice of the user, only a perspective that gives a panel shows the
  // sidebar.
  for selected in panels {
    assert_eq(shown(SecondaryByPerspective, selected, true), Some(selected))
    assert_eq(shown(SecondaryByPerspective, selected, false), None)
  }
}

///|
test "the control of the top bar closes an open secondary sidebar and opens a closed one" {
  assert_eq(
    SecondarySidebar::after_control(Some(PerspectivePanel)),
    SecondaryHidden,
  )
  assert_eq(
    SecondarySidebar::after_control(Some(ProjectPanel)),
    SecondaryHidden,
  )
  assert_eq(SecondarySidebar::after_control(None), SecondaryShown)
  // The control always changes if the sidebar shows a panel, and the result is the
  // same when the perspective gets or loses its panel.
  for
    sidebar in [
      SecondarySidebar::SecondaryByPerspective,
      SecondaryShown,
      SecondaryHidden,
    ] {
    for selected in [SecondaryPanel::PerspectivePanel, ProjectPanel] {
      for perspective_panel in [true, false] {
        let before = SecondaryPanel::shown(
          sidebar~,
          selected~,
          perspective_panel~,
        )
        let next = SecondarySidebar::after_control(before)
        for later in [true, false] {
          let after = SecondaryPanel::shown(
            sidebar=next,
            selected~,
            perspective_panel=later,
          )
          assert_eq(after is Some(_), !(before is Some(_)))
        }
      }
    }
  }
}

///|
test "four-slot dock role assignment, visibility, and shared-slot active resolution" {
  let default_cfg = @app.PanelDockConfig::default()
  let assigned = assign_dock_roles(
    default_cfg,
    has_navigation=true,
    has_inspector=true,
    has_project=true,
  )
  assert_eq(assigned.navigation.iter().collect(), [NavigationRole])
  assert_eq(assigned.inspector.iter().collect(), [InspectorRole])
  assert_eq(assigned.secondary.iter().collect(), [ProjectRole])

  // Default visibility: Navigation and Inspector open; Secondary (Project only) collapsed until toggled.
  assert_true(
    slot_is_visible(
      Navigation,
      assigned.navigation,
      navigation_pane=NavigationShown,
      inspector_pane=CompanionShown,
      secondary_sidebar=SecondaryByPerspective,
    ),
  )
  assert_true(
    slot_is_visible(
      Inspector,
      assigned.inspector,
      navigation_pane=NavigationShown,
      inspector_pane=CompanionShown,
      secondary_sidebar=SecondaryByPerspective,
    ),
  )
  assert_false(
    slot_is_visible(
      Secondary,
      assigned.secondary,
      navigation_pane=NavigationShown,
      inspector_pane=CompanionShown,
      secondary_sidebar=SecondaryByPerspective,
    ),
  )
  assert_true(
    slot_is_visible(
      Secondary,
      assigned.secondary,
      navigation_pane=NavigationShown,
      inspector_pane=CompanionShown,
      secondary_sidebar=SecondaryShown,
    ),
  )

  // Empty slots always collapse to zero width regardless of toggle state.
  let board = assign_dock_roles(
    default_cfg,
    has_navigation=false,
    has_inspector=false,
    has_project=true,
  )
  assert_false(
    slot_is_visible(
      Navigation,
      board.navigation,
      navigation_pane=NavigationShown,
      inspector_pane=CompanionShown,
      secondary_sidebar=SecondaryShown,
    ),
  )
  assert_false(
    slot_is_visible(
      Inspector,
      board.inspector,
      navigation_pane=NavigationShown,
      inspector_pane=CompanionShown,
      secondary_sidebar=SecondaryShown,
    ),
  )

  // Shared slot collects multiple panels and resolves selected tab safely.
  let shared_cfg : @app.PanelDockConfig = {
    navigation: Navigation,
    inspector: Secondary,
    project: Secondary,
  }
  let shared = assign_dock_roles(
    shared_cfg,
    has_navigation=true,
    has_inspector=true,
    has_project=true,
  )
  assert_eq(shared.inspector.length(), 0)
  assert_eq(shared.secondary.iter().collect(), [InspectorRole, ProjectRole])
  assert_eq(resolve_slot_role(shared.secondary, None), Some(InspectorRole))
  assert_eq(
    resolve_slot_role(shared.secondary, Some(ProjectRole)),
    Some(ProjectRole),
  )
  assert_eq(
    resolve_slot_role(shared.secondary, Some(NavigationRole)),
    Some(InspectorRole),
  )
}

///|
/// A panel of the inspector with the id `id`.
fn inspector_panel(id : String) -> @ui.DockPanel {
  { id, icon: Layers, label: id, title: id, count: "", content: [], }
}

///|
fn inspector_model() -> Model {
  Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
}

///|
test "the inspector shows its first panel until the user chooses another" {
  let one : ReadOnlyArray[@ui.DockPanel] = [inspector_panel("links")]
  let two : ReadOnlyArray[@ui.DockPanel] = [
    inspector_panel("links"),
    inspector_panel("comments"),
  ]
  let model = inspector_model()
  let chosen = step(model, InspectorPanelChosen(Inspector, "comments")).0
  assert_eq(model.inspector_panel_id(), None)
  assert_eq(model.selected_inspector_panel(one).map(p => p.id), Some("links"))
  assert_eq(model.selected_inspector_panel(two).map(p => p.id), Some("links"))
  assert_eq(model.selected_inspector_panel([]).map(p => p.id), None)
  assert_eq(chosen.inspector_panel_id(), Some("comments"))
  assert_eq(
    chosen.selected_inspector_panel(two).map(p => p.id),
    Some("comments"),
  )
  assert_eq(chosen.slot_active_role(Inspector), Some(InspectorRole))
}

///|
test "a chosen panel id that the view does not have falls back to the first panel" {
  let model = step(inspector_model(), InspectorPanelChosen(Inspector, "gone")).0
  let panels : ReadOnlyArray[@ui.DockPanel] = [
    inspector_panel("metadata"),
    inspector_panel("comments"),
  ]
  assert_eq(
    model.selected_inspector_panel(panels).map(p => p.id),
    Some("metadata"),
  )
}

///|
test "each perspective keeps its own chosen panel of the inspector" {
  let review = { ..inspector_model(), perspective: Review, }
  let chosen = step(review, InspectorPanelChosen(Inspector, "comments")).0
  let knowledge = { ..chosen, perspective: Knowledge, }
  let knowledge_chosen = step(
      knowledge,
      InspectorPanelChosen(Inspector, "links"),
    ).0
  let back = { ..knowledge_chosen, perspective: Review, }
  assert_eq(knowledge.inspector_panel_id(), None)
  assert_eq(knowledge_chosen.inspector_panel_id(), Some("links"))
  assert_eq(back.inspector_panel_id(), Some("comments"))
}

///|
test "a panel chosen in a shared slot makes the inspector the active role" {
  let shared = step(
      inspector_model(),
      PanelDockSlotChosen(InspectorRole, Secondary),
    ).0
  let on_project = step(shared, DockSlotTabChosen(Secondary, ProjectRole)).0
  let chosen = step(on_project, InspectorPanelChosen(Secondary, "comments")).0
  assert_eq(on_project.slot_active_role(Secondary), Some(ProjectRole))
  assert_eq(chosen.slot_active_role(Secondary), Some(InspectorRole))
  assert_eq(chosen.inspector_panel_id(), Some("comments"))
}
