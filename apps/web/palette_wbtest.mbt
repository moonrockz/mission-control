///|
/// A key with its modifiers, for example `ctrl+shift+p` with the key `p`.
fn pressed(text : String, mac~ : Bool, composing~ : Bool = false) -> Bool {
  let parts = text.split("+").map(part => part.to_owned()).to_array()
  opens_palette(
    key=parts[parts.length() - 1],
    ctrl=parts.contains("ctrl"),
    alt=parts.contains("alt"),
    meta=parts.contains("meta"),
    shift=parts.contains("shift"),
    composing~,
    mac~,
  )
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
test "the sidebar shows the first shortcut" {
  assert_eq(shortcut_text(mac=false), "Ctrl+K")
  assert_eq(shortcut_text(mac=true), "⌘K")
}

///|
test "the palette opens empty, and only when no other dialog is open" {
  let view = connected_view()
  view.send(PaletteOpened)
  assert_eq(view.model.dialog, Palette(query=""))
  assert_eq(view.take_page(), [ShowDialog(PaletteElement)])
  view.send(PaletteTyped("re"))
  assert_eq(view.model.dialog, Palette(query="re"))
  // The user presses the shortcut again.
  view.send(PaletteOpened)
  assert_eq(view.model.dialog, Palette(query="re"))
  view.send(DialogClosed(PaletteElement))
  assert_eq(view.model.dialog, NoDialog)
  // The browser sends text late.
  view.send(PaletteTyped("res"))
  assert_eq(view.model.dialog, NoDialog)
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
  assert_eq(view.model.dialog, Palette(query=""))
}

///|
test "an action of the palette closes it and does the same as its control" {
  let chosen : Array[Action] = [
    OpenProject(project(2, "/work/docs")),
    AddProject,
    RemoveProject(project(1, "/code/research")),
    StopApp,
  ]
  for action in chosen {
    let control = connected_view()
    let palette = connected_view()
    for view in [control, palette] {
      view.send(HashChanged(Some(id(1))))
      view.reply("open_project", project(1, "/code/research"))
    }
    palette.send(PaletteOpened)
    palette.take_page() |> ignore
    control.send(ActionChosen(action))
    palette.send(ActionChosen(action))
    assert_eq(palette.model, control.model)
    assert_eq(palette.waiting(), control.waiting())
    // The palette closes first, so a dialog can give the focus back to the element
    // that had it before the palette.
    assert_eq(
      palette.take_page(),
      [HideDialog(PaletteElement), ..control.take_page()],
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
  assert_eq(view.model.dialog, Palette(query="stop"))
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
test "the palette keeps its selection while the same actions are there" {
  let view = connected_view()
  let key = () => palette_key(view.model)
  let closed = key()
  view.send(PaletteOpened)
  let open = key()
  assert_not_eq(open, closed)
  view.send(PaletteTyped("docs"))
  // The server changed the time of a project.
  let opened = Some(@app.UnixMillis::UnixMillis(1))
  let touched = { ..project(2, "/work/docs"), opened, }
  view.send(ProjectsListed([project(1, "/code/research"), touched]))
  assert_eq(key(), open)
  // The list, an action or the connection changed.
  view.send(ConnectionChanged(Reconnecting))
  assert_not_eq(key(), open)
  view.send(ConnectionChanged(Connected))
  assert_eq(key(), open)
  view.send(HashChanged(Some(id(1))))
  assert_not_eq(key(), open)
  view.send(HashChanged(None))
  for
    changed in [
      project(2, "/home/docs"),
      project(2, "/work/docs", folder=Missing),
      project(3, "/work/docs"),
      { ..project(2, "/work/docs"), parent: Some("work"), },
    ] {
    view.send(ProjectsListed([project(1, "/code/research"), changed]))
    assert_not_eq(key(), open)
  }
}
