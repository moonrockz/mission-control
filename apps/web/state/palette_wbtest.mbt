///|
/// The shortcut of a key with its modifiers, for example `ctrl+shift+p` with the key `p`.
/// `code` is the key on the keyboard, and not its character.
fn shortcut(
  text : String,
  mac~ : Bool,
  composing~ : Bool = false,
  code~ : String = "",
) -> Shortcut? {
  let parts = text.split("+").map(part => part.to_owned()).to_array()
  Shortcut::of_key(
    key=parts[parts.length() - 1],
    code~,
    ctrl=parts.contains("ctrl"),
    alt=parts.contains("alt"),
    meta=parts.contains("meta"),
    shift=parts.contains("shift"),
    composing~,
    mac~,
  )
}

///|
/// The key opens the palette.
fn pressed(
  text : String,
  mac~ : Bool,
  composing~ : Bool = false,
  code~ : String = "",
) -> Bool {
  shortcut(text, mac~, composing~, code~) == Some(OpenPalette)
}

///|
test "the shortcuts of Windows and Linux open the palette" {
  let open = text => pressed(text, mac=false)
  for text in ["ctrl+k", "ctrl+K", "ctrl+shift+P", "ctrl+shift+p"] {
    assert_true(open(text))
  }
  // Ctrl+Alt is AltGr on Windows, which types a character.
  for
    text in [
      "k", "shift+K", "ctrl+shift+K", "ctrl+p", "meta+k", "meta+shift+P", "ctrl+meta+k",
      "ctrl+alt+k", "ctrl+alt+shift+P", "ctrl+j", "ctrl+Enter",
    ] {
    assert_false(open(text))
  }
}

///|
test "the shortcuts of macOS open the palette" {
  let open = text => pressed(text, mac=true)
  for text in ["meta+k", "meta+K", "meta+shift+P", "meta+shift+p"] {
    assert_true(open(text))
  }
  // In a text field of macOS, Ctrl+K deletes to the end of the line.
  for
    text in [
      "ctrl+k", "ctrl+shift+P", "meta+p", "meta+alt+k", "ctrl+meta+k", "k", "meta+shift+K",
    ] {
    assert_false(open(text))
  }
}

///|
test "a key of an input method does not open the palette" {
  assert_false(pressed("ctrl+k", mac=false, composing=true))
  assert_false(pressed("meta+k", mac=true, composing=true))
}

///|
test "a keyboard with no Latin letters opens the palette with the same keys" {
  let open = (text, code) => pressed(text, code~, mac=false)
  // Russian, Greek and Hebrew.
  for text in ["ctrl+л", "ctrl+Л", "ctrl+κ", "ctrl+ל"] {
    assert_true(open(text, "KeyK"))
  }
  assert_true(open("ctrl+shift+З", "KeyP"))
  assert_true(pressed("meta+л", code="KeyK", mac=true))
  assert_false(open("ctrl+з", "KeyP"))
  assert_false(open("ctrl+о", "KeyJ"))
  // A character of ASCII has a shortcut of its own. These keys are of Dvorak and
  // Colemak.
  assert_false(open("ctrl+t", "KeyK"))
  assert_false(open("ctrl+shift+:", "KeyP"))
  assert_true(open("ctrl+k", "KeyV"))
  assert_false(open("ctrl+Dead", "KeyK"))
}

///|
test "one shortcut changes the primary sidebar" {
  let found = (text, mac) => shortcut(text, mac~) == Some(ChangePrimarySidebar)
  for text in ["ctrl+b", "ctrl+B"] {
    assert_true(found(text, false))
  }
  for text in ["meta+b", "meta+B"] {
    assert_true(found(text, true))
  }
  // Ctrl+Shift+B is a shortcut of some browsers.
  for
    text in [
      "b", "shift+B", "ctrl+shift+B", "ctrl+alt+b", "meta+b", "ctrl+meta+b", "ctrl+v",
    ] {
    assert_false(found(text, false))
  }
  // In a text field of macOS, Ctrl+B moves the cursor.
  for text in ["ctrl+b", "meta+shift+B", "meta+alt+b", "ctrl+meta+b"] {
    assert_false(found(text, true))
  }
  assert_eq(shortcut("ctrl+b", mac=false, composing=true), None)
  // Russian, and then a key of Dvorak that has its own character.
  assert_eq(
    shortcut("ctrl+и", mac=false, code="KeyB"),
    Some(ChangePrimarySidebar),
  )
  assert_eq(shortcut("ctrl+x", mac=false, code="KeyB"), None)
}

///|
test "the page shows the first shortcut" {
  assert_eq(OpenPalette.text(mac=false), "Ctrl+K")
  assert_eq(OpenPalette.text(mac=true), "⌘K")
  assert_eq(ChangePrimarySidebar.text(mac=false), "Ctrl+B")
  assert_eq(ChangePrimarySidebar.text(mac=true), "⌘B")
  assert_eq(ChangePrimarySidebar.aria(mac=false), "Control+B")
  assert_eq(ChangePrimarySidebar.aria(mac=true), "Meta+B")
}

///|
/// The user presses the shortcut. Without a message, the view does nothing.
fn TestView::press(self : TestView, shortcut : Shortcut) -> Unit {
  if self.model.shortcut_msg(shortcut) is Some(msg) {
    self.send(msg)
  }
}

///|
test "the shortcut of the primary sidebar does the same as its control" {
  let view = connected_view()
  for state in [PrimarySidebar::Hidden, Shown] {
    guard view.model.shortcut_msg(ChangePrimarySidebar)
      is Some(ActionChosen(action)) else {
      fail("the shortcut does nothing")
    }
    assert_eq(action, SetPrimarySidebar(state))
    view.press(ChangePrimarySidebar)
    assert_eq(view.model.primary_sidebar, state)
  }
  view.send(ConnectionChanged(Reconnecting))
  view.press(ChangePrimarySidebar)
  assert_eq(view.model.primary_sidebar, PrimarySidebar::Hidden)
}

///|
test "the shortcut of the primary sidebar does nothing in a dialog or a small window" {
  let opens : Array[Msg] = [
    PaletteOpened,
    ActionChosen(AddProject),
    ActionChosen(SignOut),
    ActionChosen(StopApp),
    WindowResized(Small),
  ]
  for msg in opens {
    let view = connected_view()
    view.send(msg)
    view.take_page() |> ignore
    let before = view.model
    view.press(ChangePrimarySidebar)
    assert_eq(view.model, before)
    assert_eq(view.take_page(), [])
  }
}

///|
test "the shortcut of the palette opens it, also in a small window" {
  let view = connected_view()
  view.send(WindowResized(Small))
  view.press(OpenPalette)
  assert_true(view.model.dialog is Palette(..))
}

///|
test "the selection moves when a small window loses the selected action" {
  let view = connected_view()
  view.send(PaletteOpened)
  view.send(PaletteTyped("primary"))
  assert_eq(view.selected(), Some(PrimarySidebarId))
  view.send(WindowResized(Small))
  assert_eq(view.selected(), None)
}

///|
test "the palette opens empty, and only when no other dialog is open" {
  let view = connected_view()
  view.send(PaletteOpened)
  let research = Some(OpenId(id(1)))
  assert_eq(view.model.dialog, Palette(query="", selected=research))
  assert_eq(view.take_page(), [ShowDialog(PaletteElement)])
  view.send(PaletteTyped("re"))
  assert_eq(view.model.dialog, Palette(query="re", selected=research))
  // The user presses the shortcut again.
  view.send(PaletteOpened)
  assert_eq(view.model.dialog, Palette(query="re", selected=research))
  view.send(DialogClosed(PaletteElement))
  assert_eq(view.model.dialog, NoDialog)
  // The browser sends the text, a key or the pointer late.
  let late : Array[Msg] = [
    PaletteTyped("res"),
    PaletteMoved(Down),
    PalettePointed(AddId),
    PaletteEntered(seen=actions(view.model)),
  ]
  view.take_page() |> ignore
  for msg in late {
    view.send(msg)
    assert_eq(view.model.dialog, NoDialog)
  }
  assert_eq(view.take_page(), [])
  for action in [AddProject, StopApp] {
    view.send(ActionChosen(action))
    view.take_page() |> ignore
    let before = view.model
    view.send(PaletteOpened)
    assert_eq(view.model, before)
    assert_eq(view.take_page(), [])
    view.send(CloseDialog)
  }
}

///|
test "the palette opens with no connection" {
  let view = TestView()
  view.send(PaletteOpened)
  assert_eq(view.model.dialog, Palette(query="", selected=Some(AddId)))
}

///|
test "an action of the palette closes it and does the same as its control" {
  let chosen : Array[Action] = [
    OpenProject(project(2, "/work/docs")),
    AddProject,
    RemoveProject(project(1, "/code/research")),
    SetPerspective(Review),
    OpenSettings,
    SetPrimarySidebar(Hidden),
    SignOut,
    StopApp,
  ]
  for action in chosen {
    let control = connected_view()
    let palette = connected_view()
    for view in [control, palette] {
      view.send(HashChanged(ProjectRoute(id(1))))
      view.reply("open_project", project(1, "/code/research"))
      ignore(view.take("list_workspaces"))
    }
    palette.send(PaletteOpened)
    palette.take_page() |> ignore
    control.send(ActionChosen(action))
    palette.send(ActionChosen(action))
    assert_eq(
      { ..palette.model, diagnostics: control.model.diagnostics, },
      control.model,
    )
    assert_eq(palette.waiting(), control.waiting())
    // The palette closes first, so a dialog can give the focus back to the element
    // that had it before the palette.
    assert_eq(
      palette.take_page(),
      [HideDialog(PaletteElement), ..control.take_page(), KeepFocus],
    )
  }
}

///|
test "a disabled action does not close the palette" {
  let view = connected_view()
  view.send(PaletteOpened)
  view.send(PaletteTyped("stop"))
  view.send(ConnectionChanged(Reconnecting))
  view.take_page() |> ignore
  view.send(ActionChosen(StopApp))
  view.enter()
  assert_eq(view.model.dialog, Palette(query="stop", selected=Some(StopId)))
  assert_eq(view.take_page(), [])
}

///|
test "the late end of the palette does not close the dialog that it opened" {
  let view = connected_view()
  for action in [AddProject, StopApp] {
    view.send(PaletteOpened)
    view.send(ActionChosen(action))
    let open = view.model.dialog
    assert_true(open != NoDialog)
    view.take_page() |> ignore
    // The browser reports the end in a later task.
    view.send(DialogClosed(PaletteElement))
    assert_eq(view.model.dialog, open)
    assert_eq(view.take_page(), [])
    view.send(CloseDialog)
  }
}

///|
test "a view that ended has no palette" {
  let view = connected_view()
  view.send(PaletteOpened)
  view.take_page() |> ignore
  view.send(ConnectionChanged(Restarted))
  assert_eq(view.model.dialog, NoDialog)
  assert_eq(view.take_page(), [HideDialog(PaletteElement), KeepFocus])
  view.send(PaletteOpened)
  assert_eq(view.model.dialog, NoDialog)
}

///|
/// The action that is selected in the open palette.
fn TestView::selected(self : TestView) -> ActionId? raise {
  guard self.model.dialog is Palette(selected~, ..) else {
    fail("the palette is not open")
  }
  selected
}

///|
/// The user presses Enter in a page that shows the state of now.
fn TestView::enter(self : TestView) -> Unit {
  self.send(PaletteEntered(seen=actions(self.model)))
}

///|
test "the arrow keys go through the results and around" {
  let view = connected_view()
  view.send(PaletteOpened)
  view.take_page() |> ignore
  let order = [
    OpenId(id(2)),
    AddId,
    StripItemId(Home),
    StripItemId(Intent),
    StripItemId(Agents),
    StripItemId(Delivery),
    StripItemId(Knowledge),
    StripItemId(Products),
    StripItemId(Process),
    StripItemId(People),
    HomeViewId(Today),
    HomeViewId(MyReviews),
    HomeViewId(Setup),
    HomePersonaId(ProductOwner),
    HomePersonaId(EngineeringDirector),
    HomePersonaId(ProductDirector),
    HomePersonaId(Architect),
    HomePersonaId(EngineeringLead),
    HomePersonaId(TeamLead),
    HomePersonaId(Engineer),
    NavigateBackId,
    NavigateForwardId,
    FeedbackId,
    SettingsId,
    ConfigEditorId(Project),
    ConfigEditorId(LocalOverride),
    ConfigEditorId(User),
    ConfigEditorId(Global),
    DiagnosticsId,
    ProblemsId,
    PrimarySidebarId,
    SectionReadingTimeId,
    VoiceNarrationId,
    SignOutId,
    StopId,
    OpenId(id(1)),
  ]
  for expected in order {
    view.send(PaletteMoved(Down))
    assert_eq(view.selected(), Some(expected))
    assert_eq(view.take_page(), [ShowEntry(expected)])
  }
  view.send(PaletteMoved(Up))
  assert_eq(view.selected(), Some(StopId))
  // Only the results.
  view.send(PaletteTyped("add project"))
  assert_eq(view.selected(), Some(AddId))
  view.send(PaletteMoved(Down))
  assert_eq(view.selected(), Some(AddId))
  // No result has no selection.
  view.send(PaletteTyped("xyz"))
  assert_eq(view.selected(), None)
  view.take_page() |> ignore
  for msg in ([PaletteMoved(Up), PaletteMoved(Down)] : Array[Msg]) {
    view.send(msg)
    assert_eq(view.selected(), None)
  }
  view.enter()
  assert_eq(view.model.dialog, Palette(query="xyz", selected=None))
  assert_eq(view.take_page(), [])
}

///|
test "new text selects the first result" {
  let view = connected_view()
  view.send(PaletteOpened)
  view.send(PaletteMoved(Up))
  assert_eq(view.selected(), Some(StopId))
  view.take_page() |> ignore
  view.send(PaletteTyped("docs"))
  assert_eq(view.selected(), Some(OpenId(id(2))))
  assert_eq(view.take_page(), [ShowEntry(OpenId(id(2)))])
}

///|
test "the pointer selects an action, and the list does not scroll" {
  let view = connected_view()
  view.send(PaletteOpened)
  view.take_page() |> ignore
  view.send(PalettePointed(StopId))
  assert_eq(view.selected(), Some(StopId))
  // The page can be old, and the action is no result now.
  view.send(PalettePointed(OpenId(id(9))))
  assert_eq(view.selected(), Some(StopId))
  view.send(PaletteTyped("docs"))
  view.take_page() |> ignore
  view.send(PalettePointed(StopId))
  assert_eq(view.selected(), Some(OpenId(id(2))))
  assert_eq(view.take_page(), [])
}

///|
test "Enter runs the selected action, also before the page shows the new text" {
  let view = connected_view()
  let seen = actions(view.model)
  view.send(PaletteOpened)
  view.send(PaletteTyped("docs"))
  view.send(PaletteEntered(seen~))
  assert_eq(view.model.dialog, NoDialog)
  assert_eq(view.model.open_id(), Some(id(2)))
  // The second Enter in the same frame.
  view.take_page() |> ignore
  view.send(PaletteEntered(seen~))
  assert_eq(view.take_page(), [])
  view.send(PaletteOpened)
  view.send(PaletteTyped("delete"))
  view.enter()
  assert_eq(view.waiting(), [
    "app:open_project", "app:list_workspaces", "app:remove_project",
  ])
}

///|
test "a disabled action can be selected, and Enter does nothing" {
  let view = connected_view()
  view.send(ConnectionChanged(Reconnecting))
  view.send(PaletteOpened)
  view.send(PaletteMoved(Down))
  view.send(PaletteMoved(Down))
  assert_eq(view.selected(), Some(AddId))
  view.enter()
  assert_eq(view.selected(), Some(AddId))
  assert_eq(view.waiting(), [])
}

///|
test "the selection stays with its action when the list changes" {
  let view = connected_view()
  view.send(PaletteOpened)
  view.send(PaletteMoved(Down))
  view.take_page() |> ignore
  let docs = OpenId(id(2))
  // Another place, other details and more commands.
  view.send(
    ProjectsListed([
      project(5, "/a/first"),
      { ..project(2, "/work/docs", folder=Missing), opened: None, },
      project(1, "/code/research"),
    ]),
  )
  assert_eq(view.selected(), Some(docs))
  // The rows of the sidebar also have a new order.
  assert_eq(view.take_page(), [KeepFocus, ShowEntry(docs)])
  view.send(HashChanged(ProjectRoute(id(1))))
  assert_eq(view.selected(), Some(docs))
  // A short loss of the connection.
  view.send(ConnectionChanged(Reconnecting))
  view.send(ConnectionChanged(Connected))
  assert_eq(view.selected(), Some(docs))
  view.send(PaletteMoved(Up))
  view.enter()
  assert_eq(view.model.open_id(), Some(id(5)))
}

///|
test "a selected command stays selected when a project comes or goes" {
  let view = connected_view()
  view.send(PaletteOpened)
  view.send(PalettePointed(StopId))
  view.send(ProjectsListed([project(1, "/code/research")]))
  assert_eq(view.selected(), Some(StopId))
  view.send(ProjectsListed([]))
  assert_eq(view.selected(), Some(StopId))
}

///|
test "Enter for an action that went away runs no other action" {
  let view = connected_view()
  view.send(PaletteOpened)
  view.send(PaletteMoved(Down))
  let seen = actions(view.model)
  view.send(ProjectsListed([project(1, "/code/research")]))
  assert_eq(view.selected(), Some(OpenId(id(1))))
  // The page still shows the old list.
  view.send(PaletteEntered(seen~))
  assert_eq(view.model.open_id(), None)
  assert_eq(view.selected(), Some(OpenId(id(1))))
  // The page shows the new selection.
  view.enter()
  assert_eq(view.model.open_id(), Some(id(1)))
}

///|
test "Enter never removes a project that came after the last look at the page" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  ignore(view.take("list_workspaces"))
  view.send(PaletteOpened)
  view.send(PaletteTyped("remove"))
  assert_eq(view.selected(), Some(RemoveId(id(1))))
  let seen = actions(view.model)
  view.send(ProjectShown({ project: id(2), surface: Browser, }))
  assert_eq(view.selected(), Some(RemoveId(id(2))))
  view.take("open_project") |> ignore
  view.take("list_workspaces") |> ignore
  view.send(PaletteEntered(seen~))
  assert_eq(view.waiting(), [])
  // The entry has the name of the other project now.
  view.enter()
  assert_eq(view.waiting(), ["app:remove_project"])
  assert_true(view.take("remove_project").request.contains("p-00000002"))
}

///|
test "Enter runs an unchanged filtered selection when an unrelated action appears" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  ignore(view.take("list_workspaces"))
  view.send(PaletteOpened)
  view.send(PaletteTyped("remove"))
  view.send(ProjectShown({ project: id(2), surface: Browser, }))
  assert_eq(view.selected(), Some(RemoveId(id(2))))
  view.take("open_project") |> ignore
  view.take("list_workspaces") |> ignore
  // The page renders `Remove docs` before `beta`'s workspaces finish loading,
  // so `RefreshProblems` is not yet in `seen`.
  let seen = actions(view.model)
  assert_false(seen.contains(RefreshProblems))
  let ws_id = @app.WorkspaceId("urn:mc:ws:docs-00000002")
  let ws : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main"),
    path: "/work/docs",
    backend: @app.BackendId::folder(),
    position: Unversioned,
    folder: Present,
    opened: None,
  }
  view.send(
    WorkspacesListed(
      id(2),
      Populated(@app.WorkspaceSet([ws], default_id=ws_id)),
    ),
  )
  assert_true(actions(view.model).contains(RefreshProblems))
  // `RefreshProblems` does not match `"remove"`, so the visible results never
  // changed and Enter must still remove project 2.
  view.send(PaletteEntered(seen~))
  assert_true(view.waiting().contains("app:remove_project"))
  assert_true(view.take("remove_project").request.contains("p-00000002"))
}

///|
test "Enter still waits when a newly added action matches the active query" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  ignore(view.take("list_workspaces"))
  view.send(PaletteOpened)
  view.send(PaletteTyped("refresh problems"))
  assert_eq(view.selected(), None)
  let seen = actions(view.model)
  assert_false(seen.contains(RefreshProblems))
  let ws_id = @app.WorkspaceId("urn:mc:ws:research-00000001")
  let ws : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main"),
    path: "/code/research",
    backend: @app.BackendId::folder(),
    position: Unversioned,
    folder: Present,
    opened: None,
  }
  view.send(
    WorkspacesListed(
      id(1),
      Populated(@app.WorkspaceSet([ws], default_id=ws_id)),
    ),
  )
  assert_eq(view.selected(), Some(RefreshProblemsId))
  let before_calls = view.waiting().length()
  // `RefreshProblems` matches `"refresh problems"`, so Enter with stale `seen`
  // must not run it until the page has shown the updated results.
  view.send(PaletteEntered(seen~))
  assert_eq(view.waiting().length(), before_calls)
  assert_true(view.model.dialog is Palette(..))
}

///|
test "the first result that comes is selected, and needs a new look" {
  let view = connected_view()
  view.send(PaletteOpened)
  view.send(PaletteTyped("notes"))
  assert_eq(view.selected(), None)
  let seen = actions(view.model)
  view.send(ProjectsListed([project(7, "/home/notes")]))
  assert_eq(view.selected(), Some(OpenId(id(7))))
  view.send(PaletteEntered(seen~))
  assert_eq(view.model.open_id(), None)
}

///|
test "a change that the page does not show keeps the place of the list" {
  let view = connected_view()
  view.send(PaletteOpened)
  view.send(PaletteTyped("docs"))
  view.take_page() |> ignore
  let seen = actions(view.model)
  let opened = {
    ..project(2, "/work/docs"),
    opened: Some(@app.UnixMillis::UnixMillis(1)),
  }
  view.send(ProjectsListed([project(1, "/code/research"), opened]))
  assert_eq(view.take_page(), [])
  // The page shows each of these.
  for
    changed in [
      project(2, "/home/docs"),
      project(2, "/home/docs", folder=Missing),
      { ..project(2, "/home/docs"), parent: Some("home"), },
      { ..project(2, "/home/docs"), name: "my docs", },
    ] {
    view.send(ProjectsListed([project(1, "/code/research"), changed]))
    assert_eq(view.take_page(), [ShowEntry(OpenId(id(2)))])
  }
  // Enter is for what the page shows.
  view.send(PaletteEntered(seen~))
  assert_eq(view.model.open_id(), None)
  view.send(ProjectsListed([project(1, "/code/research"), opened]))
  view.send(PaletteEntered(seen~))
  assert_eq(view.model.open_id(), Some(id(2)))
}

///|
test "each entry has its own element" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  assert_eq(actions(view.model).map(action => action.id().element()), [
    "palette-open-p-00000001", "palette-open-p-00000002", "palette-add", "palette-remove-p-00000001",
    "palette-perspective-plan", "palette-perspective-build", "palette-perspective-review",
    "palette-perspective-knowledge", "palette-knowledge-dictionary", "palette-knowledge-kb",
    "palette-knowledge-rules", "palette-products-mode-catalog", "palette-products-mode-capabilities",
    "palette-products-mode-roadmap", "palette-project-header", "palette-strip-home",
    "palette-strip-intent", "palette-strip-agents", "palette-strip-delivery", "palette-strip-knowledge",
    "palette-strip-products", "palette-strip-process", "palette-strip-people", "palette-home-view-today",
    "palette-home-view-my-reviews", "palette-home-view-setup", "palette-home-persona-product-owner",
    "palette-home-persona-engineering-director", "palette-home-persona-product-director",
    "palette-home-persona-architect", "palette-home-persona-engineering-lead", "palette-home-persona-team-lead",
    "palette-home-persona-engineer", "palette-nav-back", "palette-nav-forward", "palette-feedback",
    "palette-settings", "palette-config-project", "palette-config-local-override",
    "palette-config-user", "palette-config-global", "palette-diagnostics", "palette-problems",
    "palette-agent-sessions-open", "palette-agent-enlist", "palette-primary-sidebar",
    "palette-navigation-pane", "palette-inspector-pane", "palette-secondary-sidebar",
    "palette-section-reading-time", "palette-voice-narration", "palette-sign-out",
    "palette-stop",
  ])
}

///|
test "command palette parses mode and category prefixes and filters accurately" {
  assert_eq(PaletteQuery::parse("settings"), {
    mode: Unified,
    term: "settings",
  })
  assert_eq(PaletteQuery::parse("> user config"), {
    mode: CommandsOnly,
    term: "user config",
  })
  assert_eq(PaletteQuery::parse("> Preferences: Open"), {
    mode: CategoryFilter(Preferences),
    term: "Open",
  })
  assert_eq(PaletteQuery::parse("Preferences:"), {
    mode: CategoryFilter(Preferences),
    term: "",
  })
  assert_eq(PaletteQuery::parse("view: inspector"), {
    mode: CategoryFilter(View),
    term: "inspector",
  })
  assert_eq(PaletteQuery::parse("@ account"), {
    mode: SymbolsMode,
    term: "account",
  })
  assert_eq(PaletteQuery::parse("# launch"), {
    mode: DocumentsMode,
    term: "launch",
  })

  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  view.reply("open_project", project(1, "/code/research"))
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ws : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main"),
    path: "/code/research",
    position: Unversioned,
    backend: @app.BackendId::folder(),
    folder: Present,
    opened: None,
  }
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([ws], default_id=ws_id)),
  )
  let pref_titles = view.model
    .results("Preferences:")
    .map(Action::display_title)
  assert_eq(pref_titles, [
    "Preferences: Open Settings (UI)", "Preferences: Open Project Config (TOML)",
    "Preferences: Open Local Override Config (TOML)", "Preferences: Open User Config (TOML)",
    "Preferences: Open Global Config (TOML)", "Preferences: Show per-section reading times",
    "Preferences: Disable voice narration",
  ])
  let user_cfg = view.model.results("> user config")
  assert_eq(user_cfg.map(Action::display_title), [
    "Preferences: Open User Config (TOML)",
  ])
  assert_eq(view.model.results("view inspector").map(Action::display_title), [
    "View: Toggle Inspector",
  ])
  let dict : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [],
    concepts: [
      {
        iri: "https://example.org/Account",
        kind: Class,
        source_graph: None,
        graph_id: "g1",
        graph_name: "local",
        origin: Local,
        access: ReadWrite,
        pref_label: "Account",
        definition: "A ledger account.",
        alt_labels: [],
        deprecated: false,
        broader: [],
        narrower: [],
        related: [],
        exact_matches: [],
        different_from: [],
        builtin_ancestor: None,
        constraints: [],
        turtle: "",
        jsonld: "",
      },
    ],
    findings: [],
    ambiguities: [],
    problems: [],
  }
  view.send(DictionaryListed(ws_id, dict))
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [],
    specs: [
      {
        step: 0,
        role: RequirementsSpecification(Current),
        title: "cli/launch Specification",
        path: "openspec/specs/cli/launch/spec.md",
        summary: "Launch CLI.",
        review: None,
        source_lines: ["# Launch"],
        requirements: [],
        tasks: [],
      },
    ],
    diagnostics: [],
  }
  view.send(IntentListed(ws_id, intent))
  let sym_results = view.model.results("@ account")
  assert_eq(sym_results.length(), 1)
  assert_eq(sym_results[0].title(), "Account")
  let doc_results = view.model.results("# launch")
  assert_eq(doc_results.length(), 1)
  assert_eq(doc_results[0].title(), "cli/launch Specification")

  view.send(PaletteOpened)
  view.send(PaletteTyped("# launch"))
  view.send(PaletteEntered(seen=actions(view.model)))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.review_surface, ReviewReader)
  assert_eq(view.model.selected_live_doc, 0)
}

///|
test "Command Palette @ search hides Intrinsic concepts by default and shows them when show_intrinsic is enabled" {
  let view = connected_view()
  let ws_id = try! @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ws : @app.Workspace = {
    id: ws_id,
    name: try! @app.WorkspaceName("main"),
    path: "/code/research",
    backend: @app.BackendId::git(),
    folder: Present,
    position: Unversioned,
    opened: None,
  }
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([ws], default_id=ws.id)),
    ),
  )
  let dict : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [
      {
        id: "urn:mc:dict:intrinsic",
        name: "Mission Control Intrinsic",
        origin: Intrinsic,
        access: ReadOnly,
        origin_path: "builtin:mc",
        concept_count: 1,
      },
      {
        id: "urn:mc:dict:local",
        name: "Local",
        origin: Local,
        access: ReadWrite,
        origin_path: ".mission-control/dictionary",
        concept_count: 1,
      },
    ],
    concepts: [
      {
        iri: "urn:mc:vocab#Product",
        kind: Class,
        source_graph: Some("urn:mc:dict:intrinsic"),
        graph_id: "urn:mc:dict:intrinsic",
        graph_name: "Mission Control Intrinsic",
        origin: Intrinsic,
        access: ReadOnly,
        pref_label: "Product",
        definition: "A managed product.",
        alt_labels: [],
        deprecated: false,
        broader: [],
        narrower: [],
        related: [],
        exact_matches: [],
        different_from: [],
        builtin_ancestor: None,
        constraints: [],
        turtle: "",
        jsonld: "",
      },
      {
        iri: "https://example.org/Account",
        kind: Class,
        source_graph: Some("urn:mc:dict:local"),
        graph_id: "urn:mc:dict:local",
        graph_name: "Local",
        origin: Local,
        access: ReadWrite,
        pref_label: "Account",
        definition: "A ledger account.",
        alt_labels: [],
        deprecated: false,
        broader: [],
        narrower: [],
        related: [],
        exact_matches: [],
        different_from: [],
        builtin_ancestor: None,
        constraints: [],
        turtle: "",
        jsonld: "",
      },
    ],
    findings: [],
    ambiguities: [],
    problems: [],
  }
  view.send(DictionaryListed(ws_id, dict))
  // Hidden by default: @Product returns nothing while @Account works.
  assert_eq(view.model.results("@Product").length(), 0)
  assert_eq(view.model.results("@Account").length(), 1)

  // Enabled: @Product lists Product (Class) pointing to urn:mc:vocab#Product.
  view.send(ShowIntrinsicConceptsToggled(true))
  let shown = view.model.results("@Product")
  assert_eq(shown.length(), 1)
  assert_eq(shown[0].title(), "Product")
}
