///|
test "the search finds words in any order" {
  let words = ["create", "folder"]
  assert_true(finds("project add", "Add project…", words))
  assert_true(finds("  ADD ", "Add project…", words))
  assert_true(finds("folder add", "Add project…", words))
  assert_true(finds("docs work", "docs", ["/work/docs"]))
  assert_false(finds("docs work", "docs", ["/home/docs"]))
  assert_true(finds("", "Add project…", words))
  assert_true(finds(" \t ", "Add project…", words))
  // One word of the text must not start in the title and end in a search word.
  assert_false(finds("docs/work", "docs", ["/work/docs"]))
}

///|
test "the search ignores the case of each alphabet, and each kind of space" {
  assert_true(finds("études", "ÉTUDES", []))
  assert_true(finds("ПРОЕКТ", "Мой проект", []))
  assert_true(finds("άλφα", "Άλφα", []))
  assert_true(finds("հայ", "ՀԱՅ", []))
  assert_true(finds("straße", "STRASSE", []))
  assert_true(finds("ёж", "ЁЖ", []))
  assert_true(finds("docs\u{3000}work", "docs", ["/work/docs"]))
}

///|
/// The titles of the actions of a view, with `-` before each one that is disabled.
fn titles(view : TestView) -> ReadOnlyArray[String] {
  actions(view.model).map(action => {
    if action.enabled(view.model) {
      action.title()
    } else {
      "-" + action.title()
    }
  })
}

///|
test "a view with no project can add one, open settings, and stop" {
  let view = TestView()
  view.send(ConnectionChanged(Connected))
  assert_eq(titles(view), [
    "Add project…", "Go to Home", "Go to Intents", "Go to Agents", "Go to Delivery",
    "Go to Knowledge", "Go to Linked Data", "Go to Processes", "Go to People", "Home: Today",
    "Home: My reviews", "Home: Setup", "Today persona: Product owner", "Today persona: Director of Engineering",
    "Today persona: Director of Product", "Today persona: Architect", "Today persona: Engineering Lead",
    "Today persona: Team Lead", "Today persona: Engineer", "-Navigate Back", "-Navigate Forward",
    "Open Settings (UI)", "-Open Project Config (TOML)", "-Open Local Override Config (TOML)",
    "Open User Config (TOML)", "Open Global Config (TOML)", "Open Diagnostics", "Show Problems",
    "Hide primary sidebar", "Show per-section reading times", "Disable voice narration",
    "Sign out", "Stop Mission Control",
  ])
  view.send(ProjectsListed([]))
  assert_eq(titles(view), [
    "Add project…", "Go to Home", "Go to Intents", "Go to Agents", "Go to Delivery",
    "Go to Knowledge", "Go to Linked Data", "Go to Processes", "Go to People", "Home: Today",
    "Home: My reviews", "Home: Setup", "Today persona: Product owner", "Today persona: Director of Engineering",
    "Today persona: Director of Product", "Today persona: Architect", "Today persona: Engineering Lead",
    "Today persona: Team Lead", "Today persona: Engineer", "-Navigate Back", "-Navigate Forward",
    "Open Settings (UI)", "-Open Project Config (TOML)", "-Open Local Override Config (TOML)",
    "Open User Config (TOML)", "Open Global Config (TOML)", "Open Diagnostics", "Show Problems",
    "Hide primary sidebar", "Show per-section reading times", "Disable voice narration",
    "Sign out", "Stop Mission Control",
  ])
}

///|
test "the actions are the projects of the list and then the commands" {
  let view = connected_view()
  assert_eq(titles(view), [
    "research", "docs", "Add project…", "Go to Home", "Go to Intents", "Go to Agents",
    "Go to Delivery", "Go to Knowledge", "Go to Linked Data", "Go to Processes",
    "Go to People", "Home: Today", "Home: My reviews", "Home: Setup", "Today persona: Product owner",
    "Today persona: Director of Engineering", "Today persona: Director of Product",
    "Today persona: Architect", "Today persona: Engineering Lead", "Today persona: Team Lead",
    "Today persona: Engineer", "-Navigate Back", "-Navigate Forward", "Add feedback…",
    "Open Settings (UI)", "-Open Project Config (TOML)", "-Open Local Override Config (TOML)",
    "Open User Config (TOML)", "Open Global Config (TOML)", "Open Diagnostics", "Show Problems",
    "Hide primary sidebar", "Show per-section reading times", "Disable voice narration",
    "Sign out", "Stop Mission Control",
  ])
  // Only the open project can go from the list, and perspectives appear when a project is open.
  view.send(HashChanged(ProjectRoute(id(2))))
  assert_eq(titles(view), [
    "research", "docs", "Add project…", "Remove project from list", "Switch to Plan",
    "Switch to Build", "Switch to Review", "Switch to Knowledge", "Open Data Dictionary",
    "Open Knowledge Base", "Open Rules", "Products: Catalog", "Products: Capabilities",
    "Delivery: Roadmaps", "Collapse project header", "Go to Home", "Go to Intents",
    "Go to Agents", "Go to Delivery", "Go to Knowledge", "Go to Linked Data", "Go to Processes",
    "Go to People", "Home: Today", "Home: My reviews", "Home: Setup", "Today persona: Product owner",
    "Today persona: Director of Engineering", "Today persona: Director of Product",
    "Today persona: Architect", "Today persona: Engineering Lead", "Today persona: Team Lead",
    "Today persona: Engineer", "-Navigate Back", "-Navigate Forward", "Add feedback…",
    "Open Settings (UI)", "-Open Project Config (TOML)", "-Open Local Override Config (TOML)",
    "Open User Config (TOML)", "Open Global Config (TOML)", "Open Diagnostics", "Show Problems",
    "Open Agent Sessions", "-Enlist Agent", "Hide primary sidebar", "Hide navigation pane",
    "Hide inspector", "Show secondary sidebar", "Show per-section reading times",
    "Disable voice narration", "Sign out", "Stop Mission Control",
  ])
  assert_eq(actions(view.model)[3], RemoveProject(project(2, "/work/docs")))
  view.send(HashChanged(ProjectRoute(id(99))))
  assert_eq(titles(view).length(), 36)
}

///|
test "an action that needs the server is disabled with no connection" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  for state in [ConnectionState::Connecting, Reconnecting] {
    view.send(ConnectionChanged(state))
    assert_eq(titles(view), [
      "research", "docs", "-Add project…", "-Remove project from list", "Switch to Plan",
      "Switch to Build", "Switch to Review", "Switch to Knowledge", "Open Data Dictionary",
      "Open Knowledge Base", "Open Rules", "Products: Catalog", "Products: Capabilities",
      "Delivery: Roadmaps", "Collapse project header", "Go to Home", "Go to Intents",
      "Go to Agents", "Go to Delivery", "Go to Knowledge", "Go to Linked Data", "Go to Processes",
      "Go to People", "Home: Today", "Home: My reviews", "Home: Setup", "Today persona: Product owner",
      "Today persona: Director of Engineering", "Today persona: Director of Product",
      "Today persona: Architect", "Today persona: Engineering Lead", "Today persona: Team Lead",
      "Today persona: Engineer", "-Navigate Back", "-Navigate Forward", "Open Settings (UI)",
      "-Open Project Config (TOML)", "-Open Local Override Config (TOML)", "-Open User Config (TOML)",
      "-Open Global Config (TOML)", "Open Diagnostics", "Show Problems", "-Open Agent Sessions",
      "-Enlist Agent", "Hide primary sidebar", "Hide navigation pane", "Hide inspector",
      "Show secondary sidebar", "Show per-section reading times", "Disable voice narration",
      "-Sign out", "-Stop Mission Control",
    ])
  }
  view.send(ConnectionChanged(Connected))
  // Back and Forward stay disabled until navigation history has entries.
  assert_eq(titles(view), [
    "research", "docs", "Add project…", "Remove project from list", "Switch to Plan",
    "Switch to Build", "Switch to Review", "Switch to Knowledge", "Open Data Dictionary",
    "Open Knowledge Base", "Open Rules", "Products: Catalog", "Products: Capabilities",
    "Delivery: Roadmaps", "Collapse project header", "Go to Home", "Go to Intents",
    "Go to Agents", "Go to Delivery", "Go to Knowledge", "Go to Linked Data", "Go to Processes",
    "Go to People", "Home: Today", "Home: My reviews", "Home: Setup", "Today persona: Product owner",
    "Today persona: Director of Engineering", "Today persona: Director of Product",
    "Today persona: Architect", "Today persona: Engineering Lead", "Today persona: Team Lead",
    "Today persona: Engineer", "-Navigate Back", "-Navigate Forward", "Add feedback…",
    "Open Settings (UI)", "-Open Project Config (TOML)", "-Open Local Override Config (TOML)",
    "Open User Config (TOML)", "Open Global Config (TOML)", "Open Diagnostics", "Show Problems",
    "Open Agent Sessions", "-Enlist Agent", "Hide primary sidebar", "Hide navigation pane",
    "Hide inspector", "Show secondary sidebar", "Show per-section reading times",
    "Disable voice narration", "Sign out", "Stop Mission Control",
  ])
}

///|
test "the projects and the commands are two groups" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  let groups = actions(view.model).map(Action::group)
  assert_eq(groups[0], Projects)
  assert_eq(groups[1], Projects)
  for i in 2..<groups.length() {
    assert_eq(groups[i], Commands)
  }
}

///|
test "the search finds an action by its title, a similar word or the path" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  let found = query => view.model.results(query).map(Action::title)
  for name in ["linked data", "config db", "configdb"] {
    assert_eq(found(name), ["Go to Linked Data"])
  }
  assert_eq(found("docs work"), ["docs"])
  // The entry that removes the open project also shows its name and its path.
  assert_eq(found("/code/"), ["research", "Remove project from list"])
  assert_eq(found("remove research"), ["Remove project from list"])
  assert_eq(found("project add"), ["Add project…"])
  assert_eq(found("create"), ["Add project…"])
  assert_eq(found("delete"), ["Remove project from list"])
  assert_eq(found("logout"), ["Sign out"])
  assert_eq(found("quit"), ["Stop Mission Control"])
  assert_eq(found("stop"), ["Stop Mission Control"])
  assert_eq(found("review"), ["Switch to Review", "Home: My reviews"])
  assert_eq(found("build"), ["Switch to Build"])
  assert_eq(found("settings ui"), ["Open Settings (UI)"])
  assert_eq(found("diagnostics"), ["Open Diagnostics"])
  assert_eq(found("back"), ["Navigate Back", "Add feedback…"])
  assert_eq(found("observation"), ["Add feedback…"])
  assert_eq(found("forward"), ["Navigate Forward"])
  assert_eq(found("primary hide"), ["Hide primary sidebar"])
  assert_eq(found("side bar"), [
    "Hide primary sidebar", "Hide navigation pane", "Show secondary sidebar",
  ])
  for word in ["ribbon", "minimize", "header", "strip compact"] {
    assert_eq(found(word), ["Collapse project header"])
  }
  // Toggle finds the header, the Problems tab and all four dock slot toggles.
  assert_eq(found("toggle"), [
    "Collapse project header", "Show Problems", "Hide primary sidebar", "Hide navigation pane",
    "Hide inspector", "Show secondary sidebar",
  ])
  assert_eq(found("xyz"), [])
}

///|
test "a disabled action does nothing" {
  let view = connected_view()
  let commands = [
    AddProject,
    RemoveProject(project(1, "/code/research")),
    SignOut,
    StopApp,
  ]
  view.send(ConnectionChanged(Reconnecting))
  let before = view.model
  for action in commands {
    view.send(ActionChosen(action))
    assert_eq(view.model, before)
  }
  assert_eq(view.take_page(), [])
  assert_eq(view.waiting(), [])
}

///|
test "the action for the primary sidebar changes the state that the user sees" {
  let view = TestView()
  let found = () => {
    actions(view.model).filter(action => action.id() == PrimarySidebarId)
  }
  assert_eq(found(), [SetPrimarySidebar(Hidden)])
  view.send(ActionChosen(SetPrimarySidebar(Hidden)))
  assert_eq(found(), [SetPrimarySidebar(Shown)])
  assert_eq(found()[0].title(), "Show primary sidebar")
  // A small window has a sheet, and not the primary sidebar.
  view.send(WindowResized(Small))
  assert_eq(found(), [])
  assert_false(SetPrimarySidebar(Shown).enabled(view.model))
}

///|
test "ActionId::key distinguishes long IRIs and KB document IDs sharing a 48-char prefix" {
  let a = ActionId::SymbolId(
    "https://example.org/ontology/mission-control/v1/SettlementAccount",
  )
  let b = ActionId::SymbolId(
    "https://example.org/ontology/mission-control/v1/ClearingAccount",
  )
  assert_not_eq(a.key(), b.key())
  let doc_a = ActionId::KbDocEntryId(
    "urn:mc:src:mission-control-docs-1a2b3c4d:/architecture/overview.md",
  )
  let doc_b = ActionId::KbDocEntryId(
    "urn:mc:src:mission-control-docs-1a2b3c4d:/architecture/security.md",
  )
  assert_not_eq(doc_a.key(), doc_b.key())
}

///|
test "SaveConfigFileRequested refuses to overwrite when config_files has not loaded" {
  let view = connected_view()
  view.send(ActionChosen(OpenConfigEditor(User)))
  // While config_files is still Loading, SaveConfigFileRequested MUST NOT issue SaveConfigFile.
  let before_calls = view.waiting().length()
  view.send(SaveConfigFileRequested)
  assert_eq(view.waiting().length(), before_calls)
  assert_true(view.model.config_file_save is ConfigFileSaveFailed(_))
}

///|
test "Home ignores the sidebar command and preserves visibility and width for workspaces" {
  for initial in [PrimarySidebar::Shown, Hidden] {
    let view = TestView(primary_sidebar=initial)
    let width = view.model.sidebar_width
    view.send(ActionChosen(SelectStripItem(Home)))
    assert_false(
      actions(view.model).iter().any(a => a.id() == PrimarySidebarId),
    )
    assert_true(view.model.shortcut_msg(ChangePrimarySidebar) is None)
    view.send(ActionChosen(SetPrimarySidebar(initial.other())))
    view.send(ActionChosen(SelectStripItem(Intent)))
    assert_eq(view.model.primary_sidebar, initial)
    assert_eq(view.model.sidebar_width, width)
    assert_true(
      actions(view.model).contains(SetPrimarySidebar(initial.other())),
    )
  }
}
