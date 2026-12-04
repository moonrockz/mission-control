///|
/// The entry of an installation of the instance `dev` with these variables.
fn menu_entry(
  env : Map[String, String],
  platform~ : @core.Platform = Linux,
) -> @desktop.MenuEntry? raise {
  let base = @core.BaseFolder::of_env(platform, env)
  let place = @desktop.InstallPlace::parse([], base, platform)
  @desktop.MenuEntry::of_env(place, platform, env)
}

///|
test "the entry starts the installed app and has the identifier of its windows" {
  json_inspect(menu_entry({ "HOME": "/home/ana" }), content=[
    {
      "file": "/home/ana/.local/share/applications/dev.moonrockz.mission-control.dev.desktop",
      "text": "[Desktop Entry]\nType=Application\nName=Mission Control (dev)\nComment=List and open the projects on this machine\nTryExec=/home/ana/.local/share/moonrockz/mission-control/desktop/dev/mission-control-desktop\nExec=\"/home/ana/.local/share/moonrockz/mission-control/desktop/dev/mission-control-desktop\"\nIcon=dev.moonrockz.mission-control.dev\nTerminal=false\nCategories=Development;\nStartupWMClass=dev.moonrockz.mission-control.dev\nStartupNotify=false\n",
      "icon_theme": "/home/ana/.local/share/icons/hicolor",
      "icon_file": "dev.moonrockz.mission-control.dev.png",
    },
  ])
  guard menu_entry({ "HOME": "/home/ana", "XDG_DATA_HOME": "/data" })
    is Some(entry) else {
    fail("no entry")
  }
  assert_eq(
    entry.file().to_string(),
    "/data/applications/dev.moonrockz.mission-control.dev.desktop",
  )
}

///|
test "a path keeps its characters in the entry" {
  let cases = [
    // A space, and the characters that have a meaning between double quotes.
    ("/a b", "\"/a b", "/a b"),
    ("/a$b`c", "\"/a\\\\$b\\\\`c", "/a$b`c"),
    ("/a\"b", "\"/a\\\\\"b", "/a\"b"),
    ("/a\\b", "\"/a\\\\\\\\b", "/a\\\\b"),
    // A code of the menu, such as `%f`.
    ("/a%fb", "\"/a%%fb", "/a%fb"),
  ]
  for case in cases {
    let (data, exec, try_exec) = case
    guard menu_entry({ "XDG_DATA_HOME": data }) is Some(entry) else {
      fail("no entry: \{data}")
    }
    let rest = "/moonrockz/mission-control/desktop/dev/mission-control-desktop"
    assert_true(
      entry.text().contains("\nExec=\{exec}\{rest}\"\n"),
      msg=entry.text(),
    )
    assert_true(
      entry.text().contains("\nTryExec=\{try_exec}\{rest}\n"),
      msg=entry.text(),
    )
  }
}

///|
test "a trial folder and another system have no entry" {
  assert_eq(
    menu_entry({ "HOME": "/home/ana", "MISSION_CONTROL_HOME": "/trial" }),
    None,
  )
  assert_true(
    menu_entry({ "HOME": "/home/ana", "MISSION_CONTROL_HOME": "" }) is Some(_),
  )
  assert_eq(menu_entry({ "HOME": "/Users/ana" }, platform=MacOs), None)
  assert_eq(menu_entry({ "LOCALAPPDATA": "C:\\data" }, platform=Windows), None)
}
