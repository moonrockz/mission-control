// Whitebox tests for the left strip on top of the perspectives (design UI-1,
// spec `app/workspace-shell` "Strip items open views").

///|
/// A connected view with the project `research` open.
fn open_view() -> TestView raise {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  view.take_page() |> ignore
  view
}

///|
test "each perspective has a strip item that shows it again" {
  for perspective in [Plan, Build, Review, Knowledge] {
    let item = StripItem::of_perspective(perspective)
    let delivery = DeliveryView::of_perspective(perspective).unwrap_or(
      DeliveryBuild,
    )
    assert_eq(item.perspective(delivery), Some(perspective))
  }
  assert_eq(StripItem::all().map(StripItem::key), [
    "1", "2", "3", "4", "5", "6", "7", "8",
  ])
  for item in StripItem::all() {
    assert_eq(StripItem::of_key(item.key()), Some(item))
  }
  assert_eq(StripItem::of_key("9"), None)
  assert_eq(StripItem::all().filter(StripItem::divider_after), [Knowledge])
}

///|
test "scenario Intent opens Plan" {
  let view = open_view()
  view.send(ActionChosen(SetPerspective(Knowledge)))
  view.send(ActionChosen(SelectStripItem(Intent)))
  assert_eq(view.model.strip, Intent)
  assert_eq(view.model.perspective, Plan)
  assert_eq(view.model.open_id(), Some(id(1)))
}

///|
test "scenario Automation: Process keeps the project and the perspective" {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Process)))
  assert_eq(view.model.strip, Process)
  assert_eq(view.model.perspective, Plan)
  assert_eq(view.model.open_id(), Some(id(1)))
  // Agents opens Sessions without mounting the drawer.
  view.send(ActionChosen(SelectStripItem(Agents)))
  assert_eq(view.model.strip, Agents)
  assert_eq(view.model.agents.view, ComposerView)
  assert_false(view.model.agents.open)
}

///|
test "scenario No open project: the strip marks Intent alone" {
  let view = connected_view()
  view.send(ActionChosen(SelectStripItem(Delivery)))
  view.send(ActionChosen(SelectStripItem(Intent)))
  assert_eq(view.model.strip, Intent)
  assert_eq(view.model.open_id(), None)
  assert_eq(view.model.perspective, Plan)
  assert_eq(view.take_page(), [])
}

///|
test "scenario Jump to Review keeps the strip correct" {
  let view = open_view()
  assert_eq(view.model.strip, Intent)
  view.send(LivePacketOpened("chg-audit", 1))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.strip, Delivery)
}

///|
test "Delivery opens Roadmaps, even after a visit to Review" {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Delivery)))
  assert_eq(view.model.delivery_tab(), RoadmapsTab)
  view.send(ActionChosen(SetPerspective(Review)))
  assert_eq(view.model.delivery_view, DeliveryReview)
  view.send(ActionChosen(SelectStripItem(Knowledge)))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.delivery_view, DeliveryReview)
  view.send(ActionChosen(SelectStripItem(Delivery)))
  assert_eq(view.model.delivery_tab(), RoadmapsTab)
  assert_eq(view.model.strip, Delivery)
}

///|
test "Back returns to the strip item of the last step" {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Products)))
  view.send(ActionChosen(SelectStripItem(Delivery)))
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Products)
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Intent)
  view.send(ActionChosen(NavigateForward))
  assert_eq(view.model.strip, Products)
}

///|
/// The view with the project `research` open and the strip on `Products`, so
/// that each step must change the strip.
fn products_view() -> TestView raise {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Products)))
  view
}

///|
test "step 1 of 9: SetPerspective sets the strip" {
  let view = products_view()
  view.send(ActionChosen(SetPerspective(Build)))
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.delivery_view, DeliveryBuild)
}

///|
test "step 2 of 9: JumpToSymbol sets the strip" {
  let view = products_view()
  view.send(
    ActionChosen(JumpToSymbol(iri="urn:x:pan", label="PAN", kind="Concept")),
  )
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.strip, Knowledge)
}

///|
test "step 3 of 9: JumpToSpec sets the strip and the last Delivery view" {
  let view = products_view()
  view.send(
    ActionChosen(JumpToSpec(index=0, title="Spec", path="openspec/specs/a.md")),
  )
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.delivery_view, DeliveryReview)
}

///|
test "step 4 of 9: JumpToKbDoc sets the strip" {
  let view = products_view()
  view.send(
    ActionChosen(JumpToKbDoc(doc_id="kb-1", title="Runbook", path="kb/run.md")),
  )
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.strip, Knowledge)
}

///|
test "step 5 of 9: SetKnowledgeView sets the strip" {
  let view = products_view()
  view.send(ActionChosen(SetKnowledgeView(Rules)))
  assert_eq(view.model.knowledge_view, Rules)
  assert_eq(view.model.strip, Knowledge)
}

///|
test "step 6 of 9: LivePacketOpened sets the strip" {
  let view = products_view()
  view.send(LivePacketOpened("chg-audit", 2))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.delivery_view, DeliveryReview)
}

///|
test "step 7 of 9: LiveSpecOpened sets the strip" {
  let view = products_view()
  view.send(LiveSpecOpened(0))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.strip, Delivery)
}

///|
test "step 8 of 9: OpenConceptInDictionary sets the strip" {
  let view = products_view()
  view.send(OpenConceptInDictionary(Pan))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.strip, Knowledge)
}

///|
test "step 9 of 9: OpenBacklinkInReview sets the strip" {
  let view = products_view()
  view.send(OpenBacklinkInReview(ChgRefund, Spec))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.strip, Delivery)
  // Back from the jump gives the item before it.
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Products)
}

///|
test "scenario Perspective keyboard shortcuts: keys 1 to 8 select the strip items" {
  let keys = ["1", "2", "3", "4", "5", "6", "7", "8"]
  let shortcuts = keys.map(key => shortcut(key, mac=false))
  assert_eq(shortcuts, [
    Some(SelectStrip(Home)),
    Some(SelectStrip(Intent)),
    Some(SelectStrip(Agents)),
    Some(SelectStrip(Delivery)),
    Some(SelectStrip(Knowledge)),
    Some(SelectStrip(Products)),
    Some(SelectStrip(Process)),
    Some(SelectStrip(People)),
  ])
  assert_eq(shortcut("9", mac=false), None)
  assert_eq(shortcut("0", mac=false), None)
  assert_eq(shortcut("ctrl+3", mac=false), None)
  // No key works while a text field has the focus.
  assert_eq(
    Shortcut::of_key(
      key="3",
      code="Digit3",
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      composing=false,
      mac=false,
      typing=true,
    ),
    None,
  )
  let view = open_view()
  for item in StripItem::all() {
    view.press(SelectStrip(item))
    assert_eq(view.model.strip, item)
  }
  assert_eq(SelectStrip(Process).text(mac=true), "7")
  assert_eq(SelectStrip(Home).aria(mac=false), "1")
}

///|
test "scenario No open project: the key 2 marks Intents" {
  let view = connected_view()
  view.press(SelectStrip(Intent))
  assert_eq(view.model.strip, Intent)
  assert_eq(view.model.open_id(), None)
}

///|
test "no key of the strip works while a dialog or Settings is open" {
  let view = open_view()
  view.send(PaletteOpened)
  assert_true(view.model.shortcut_msg(SelectStrip(Delivery)) is None)
  view.send(CloseDialog)
  view.send(ActionChosen(OpenSettings))
  assert_true(view.model.shortcut_msg(SelectStrip(Delivery)) is None)
}

///|
test "the arrow keys of the switch move only between Build and Review" {
  let tabs = StripItem::Delivery.switch_tabs()
  assert_eq(tabs, [Build, Review])
  assert_eq(Review.move_tab("ArrowRight", tabs), Some(Build))
  assert_eq(Build.move_tab("ArrowRight", tabs), Some(Review))
  assert_eq(Build.move_tab("ArrowLeft", tabs), Some(Review))
  assert_eq(Review.move_tab("ArrowLeft", tabs), Some(Build))
  assert_eq(Review.move_tab("Home", tabs), Some(Build))
  assert_eq(Build.move_tab("End", tabs), Some(Review))
  assert_eq(Build.move_tab("ArrowDown", tabs), None)
  assert_eq(Plan.move_tab("ArrowRight", tabs), None)
  for
    item in [
      StripItem::Home,
      Products,
      Intent,
      Knowledge,
      Agents,
      Process,
      People,
    ] {
    assert_eq(item.switch_tabs(), [])
  }
}

///|
test "scenario Arrow keys stay in Delivery" {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Delivery)))
  view.send(ActionChosen(SetPerspective(Review)))
  view.take_page() |> ignore
  let tabs = view.model.strip.switch_tabs()
  guard Review.move_tab("ArrowRight", tabs) is Some(next) else {
    fail("the switch must move")
  }
  view.send(PerspectiveTabMoved(next))
  assert_eq(view.model.perspective, Build)
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.take_page(), [Focus(PerspectiveTab(Build))])
}

///|
test "the palette has one action for each strip item, also with no project" {
  for view in [connected_view(), open_view()] {
    let items = actions(view.model).filter_map(action => {
      match action {
        SelectStripItem(item) => Some(item)
        _ => None
      }
    })
    assert_eq(items, StripItem::all())
    for item in StripItem::all() {
      assert_true(SelectStripItem(item).enabled(view.model))
      assert_eq(SelectStripItem(item).category(), Some(Navigation))
    }
  }
}

///|
test "the route of Home has the address #/home" {
  assert_eq(parse_route("#/home"), HomeRoute)
  assert_eq(Route::HomeRoute.to_hash(), "#/home")
  assert_eq(Route::HomeRoute.project(), None)
  assert_eq(Route::HomeRoute.workspace(), None)
  assert_eq(parse_route("#/home/x"), NoRoute)
}

///|
test "scenario Navigate back to Home" {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  assert_eq(view.model.route(), HomeRoute)
  assert_eq(view.take_page(), [PushHash(HomeRoute)])
  view.send(ActionChosen(SelectStripItem(Delivery)))
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.take_page(), [PushHash(ProjectRoute(id(1)))])
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Home)
  assert_eq(view.model.route(), HomeRoute)
  assert_eq(view.take_page(), [PushHash(HomeRoute)])
  assert_true(view.model.history.can_go_forward())
  // The browser tells the address that the view set, and nothing changes.
  view.send(HashChanged(HomeRoute))
  assert_eq(view.model.strip, Home)
  assert_eq(view.take_page(), [])
}

///|
test "scenario Home keeps the open project" {
  let view = connected_view()
  view.send(HashChanged(WorkspaceRoute(id(1), ws_id(7))))
  view.send(ActionChosen(SelectStripItem(Delivery)))
  view.send(ActionChosen(SetPerspective(Review)))
  view.take_page() |> ignore
  let place = view.model.open_place
  view.send(ActionChosen(SelectStripItem(Home)))
  assert_eq(view.model.open_id(), Some(id(1)))
  assert_eq(view.model.active_workspace_id(), Some(ws_id(7)))
  assert_eq(view.model.open_place, place)
  view.send(ActionChosen(SelectStripItem(Delivery)))
  assert_eq(view.model.open_place, place)
  assert_eq(view.model.active_workspace_id(), Some(ws_id(7)))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.take_page(), [
    PushHash(HomeRoute),
    PushHash(WorkspaceRoute(id(1), ws_id(7))),
  ])
}

///|
test "the address #/home selects Home and keeps the open project" {
  let view = open_view()
  view.send(HashChanged(HomeRoute))
  assert_eq(view.model.strip, Home)
  assert_eq(view.model.open_id(), Some(id(1)))
  assert_eq(view.take_page(), [])
  // A project route after #/home is a change, also for the same project.
  view.send(HashChanged(ProjectRoute(id(1))))
  assert_eq(view.model.strip, Intent)
  assert_eq(view.model.route(), ProjectRoute(id(1)))
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Home)
}

///|
test "a page that loads #/home opens Home with no project" {
  let view = connected_view()
  view.send(HashChanged(HomeRoute))
  assert_eq(view.model.strip, Home)
  assert_eq(view.model.open_id(), None)
  assert_eq(view.model.route(), HomeRoute)
}

///|
test "the address stays #/home when the open project goes from the list" {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  view.take_page() |> ignore
  view.send(ProjectRemoved(id(1)))
  assert_eq(view.model.open_id(), None)
  assert_eq(view.model.strip, Home)
  assert_true(
    view
    .take_page()
    .all(effect => {
      match effect {
        PushHash(route) | ReplaceHash(route) => route == HomeRoute
        _ => true
      }
    }),
  )
}

///|
test "a project that opens from Home shows the item of its perspective" {
  let view = connected_view()
  view.send(HashChanged(HomeRoute))
  view.take_page() |> ignore
  view.send(ActionChosen(OpenProject(project(2, "/work/docs"))))
  assert_eq(view.model.strip, Intent)
  assert_eq(view.model.route(), ProjectRoute(id(2)))
  assert_true(view.take_page().contains(PushHash(ProjectRoute(id(2)))))
}

///|
test "scenario Open the open workspace again from Home" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  let w2 = sample_workspace(2, "billing", "/worktrees/billing", branch="b")
  view.send(HashChanged(WorkspaceRoute(p1.id, w2.id)))
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([w1, w2], default_id=w1.id),
    ),
  )
  view.send(ActionChosen(SetPerspective(Build)))
  view.send(ActionChosen(SelectStripItem(Home)))
  view.take_page() |> ignore
  let back = view.model.history.back_len()
  // The command palette opens the workspace that is open.
  view.send(ActionChosen(OpenWorkspace(p1, w2)))
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.route(), WorkspaceRoute(p1.id, w2.id))
  assert_eq(view.model.history.back_len(), back + 1)
  assert_eq(view.take_page(), [PushHash(WorkspaceRoute(p1.id, w2.id))])
  // The place is open and the strip shows it, so a second open changes nothing.
  let shown = view.model
  view.send(ActionChosen(OpenWorkspace(p1, w2)))
  assert_eq(view.model, shown)
  assert_eq(view.take_page(), [])
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Home)
}

///|
test "scenario Reopen a project from Home, Sessions and Automation" {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  view.take_page() |> ignore
  let back = view.model.history.back_len()
  view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
  assert_eq(view.model.strip, Intent)
  assert_eq(view.model.route(), ProjectRoute(id(1)))
  assert_eq(view.model.history.back_len(), back + 1)
  assert_eq(view.take_page(), [PushHash(ProjectRoute(id(1)))])
  for item in [StripItem::Agents, Process] {
    // The project list keeps the active view and the same address.
    view.send(ActionChosen(SelectStripItem(item)))
    let back = view.model.history.back_len()
    view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
    assert_eq(view.model.strip, item)
    assert_eq(view.model.history.back_len(), back)
    assert_eq(view.take_page(), [])
    // An explicit browser navigation opens the project's perspective.
    view.send(HashChanged(ProjectRoute(id(1))))
    assert_eq(view.model.strip, Intent)
  }
}

///|
test "scenario Open a project from the first page and go back to Home" {
  let view = home_view()
  // The browser gives the address with no route when the page starts.
  view.send(HashChanged(NoRoute))
  view.send(ActionChosen(OpenProject(project(2, "/work/docs"))))
  assert_true(view.model.history.can_go_back())
  view.take_page() |> ignore
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Home)
  assert_eq(view.model.route(), HomeRoute)
  assert_true(view.take_page().contains(PushHash(HomeRoute)))
}

///|
test "the Show control of an action item keeps Home in the history" {
  let view = home_view()
  view.send(HashChanged(HomeRoute))
  view.send(RunShown(id(2), BranchRun(@app.LineName("fix/ledger"))))
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.open_id(), Some(id(2)))
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Home)
  assert_eq(view.model.route(), HomeRoute)
}

///|
test "an address after the first page keeps Home in the history" {
  let view = home_view()
  view.send(HashChanged(NoRoute))
  // The user writes the address of a project in the browser.
  view.send(HashChanged(ProjectRoute(id(1))))
  assert_true(view.model.history.can_go_back())
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Home)
}

///|
test "the address that the page opens with takes the place of the first entry" {
  let view = home_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  assert_eq(view.model.open_id(), Some(id(1)))
  assert_false(view.model.history.can_go_back())
  // A second place after it is a new entry.
  view.send(ActionChosen(OpenProject(project(2, "/work/docs"))))
  assert_eq(view.model.history.back_len(), 1)
}

///|
test "Sidebar previews one choice without changing Delivery or the project list" {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Delivery)))
  view.send(SidebarResized(SidebarWidth::clamped(340)))
  view.send(ActionChosen(OpenSettings))
  view.send(SettingsTabChosen(Appearance))
  view.take_page() |> ignore
  let before = view.model
  view.send(SidebarPresentationChosen(IconsOnly))
  let effects = view.take_page()
  @expect.expect_all(s => {
    s.expect(before.sidebar_presentation).to_equal(IconsAndNames)
    s.expect(view.model.sidebar_presentation).to_equal(IconsOnly)
    s.expect(effects).to_equal([StoreSidebarPresentation(IconsOnly)])
    s.expect(view.model.strip).to_equal(Delivery)
    s.expect(view.model.settings).to_equal(Open(Appearance))
    s.expect(view.model.sidebar_width.pixels()).to_equal(340)
    s.expect(view.model.primary_sidebar).to_equal(before.primary_sidebar)
  })
  view.send(SidebarPresentationChosen(IconsOnly))
  @expect.expect(view.take_page()).to_equal([])
  view.send(CloseSettings)
  view.send(ActionChosen(SelectStripItem(Home)))
  @expect.expect(view.model.sidebar_presentation).to_equal(IconsOnly)
}
