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
test "a view with no project can add one and stop" {
  let view = TestView()
  view.send(ConnectionChanged(Connected))
  assert_eq(titles(view), ["Add project…", "Stop Mission Control"])
  view.send(ProjectsListed([]))
  assert_eq(titles(view), ["Add project…", "Stop Mission Control"])
}

///|
test "the actions are the projects of the list and then the commands" {
  let view = connected_view()
  assert_eq(titles(view), [
    "research", "docs", "Add project…", "Stop Mission Control",
  ])
  // Only the open project can go from the list.
  view.send(HashChanged(Some(id(2))))
  assert_eq(titles(view), [
    "research", "docs", "Add project…", "Remove project from list", "Stop Mission Control",
  ])
  assert_eq(actions(view.model)[3], RemoveProject(project(2, "/work/docs")))
  view.send(HashChanged(Some(id(99))))
  assert_eq(titles(view).length(), 4)
}

///|
test "an action that needs the server is disabled with no connection" {
  let view = connected_view()
  view.send(HashChanged(Some(id(1))))
  for state in [ConnectionState::Connecting, Reconnecting] {
    view.send(ConnectionChanged(state))
    assert_eq(titles(view), [
      "research", "docs", "-Add project…", "-Remove project from list", "-Stop Mission Control",
    ])
  }
  view.send(ConnectionChanged(Connected))
  assert_true(actions(view.model).all(action => action.enabled(view.model)))
}

///|
test "the projects and the commands are two groups" {
  let view = connected_view()
  view.send(HashChanged(Some(id(1))))
  assert_eq(actions(view.model).map(Action::group), [
    Projects,
    Projects,
    Commands,
    Commands,
    Commands,
  ])
}

///|
test "the search finds an action by its title, a similar word or the path" {
  let view = connected_view()
  view.send(HashChanged(Some(id(1))))
  let found = query => {
    actions(view.model)
    .filter(action => finds(query, action.title(), action.search_words()))
    .map(Action::title)
  }
  assert_eq(found("docs work"), ["docs"])
  // The entry that removes the open project also shows its name and its path.
  assert_eq(found("/code/"), ["research", "Remove project from list"])
  assert_eq(found("remove research"), ["Remove project from list"])
  assert_eq(found("project add"), ["Add project…"])
  assert_eq(found("create"), ["Add project…"])
  assert_eq(found("delete"), ["Remove project from list"])
  assert_eq(found("quit"), ["Stop Mission Control"])
  assert_eq(found("stop"), ["Stop Mission Control"])
  assert_eq(found("xyz"), [])
}

///|
test "a disabled action does nothing" {
  let view = connected_view()
  let commands = [
    AddProject,
    RemoveProject(project(1, "/code/research")),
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
