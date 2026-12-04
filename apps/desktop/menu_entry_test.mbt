///|
/// The way to open the app of an instance that is installed with these variables.
fn app_entry(
  env : Map[String, String],
  instance~ : String = "dev",
  platform~ : @core.Platform = Linux,
) -> @desktop.AppEntry raise {
  let base = @core.BaseFolder::of_env(platform, env)
  let instance = @app.InstanceName::InstanceName(instance)
  let place = @desktop.InstallPlace(instance, base, platform)
  @desktop.AppEntry::of_env(place, platform, env)
}

///|
/// The entry in the application menu of Linux.
fn menu_entry(env : Map[String, String]) -> @desktop.MenuEntry raise {
  guard app_entry(env) is ApplicationMenu(entry) else { fail("no entry") }
  entry
}

///|
test "the entry starts the installed app and has the identifier of its windows" {
  let entry = menu_entry({ "HOME": "/home/ana" })
  assert_eq(
    entry.file().to_string(),
    "/home/ana/.local/share/applications/dev.moonrockz.mission-control.dev.desktop",
  )
  assert_eq(
    entry.text(),
    "[Desktop Entry]\nType=Application\nName=Mission Control (dev)\nComment=List and open the projects on this machine\nTryExec=/home/ana/.local/share/moonrockz/mission-control/desktop/dev/mission-control-desktop\nExec=\"/home/ana/.local/share/moonrockz/mission-control/desktop/dev/mission-control-desktop\"\nIcon=dev.moonrockz.mission-control.dev\nTerminal=false\nCategories=Development;\nStartupWMClass=dev.moonrockz.mission-control.dev\nStartupNotify=false\n",
  )
  assert_eq(
    entry.icon_theme().to_string(),
    "/home/ana/.local/share/icons/hicolor",
  )
  assert_eq(entry.icon_file(), "dev.moonrockz.mission-control.dev.png")
  let entry = menu_entry({ "HOME": "/home/ana", "XDG_DATA_HOME": "/data" })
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
    let entry = menu_entry({ "XDG_DATA_HOME": data })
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
test "the Start menu and the folder Applications have the name of the window" {
  let windows = { "LOCALAPPDATA": "C:\\data" }
  let mac = { "HOME": "/Users/ana" }
  assert_eq(
    app_entry(windows, instance="stable", platform=Windows),
    StartMenu(name="Mission Control"),
  )
  assert_eq(
    app_entry(windows, platform=Windows),
    StartMenu(name="Mission Control (dev)"),
  )
  let bundle = (instance : String) => {
    guard app_entry(mac, instance~, platform=MacOs) is Applications(bundle~) else {
      fail("no bundle")
    }
    bundle.to_string()
  }
  assert_eq(bundle("stable"), "/Users/ana/Applications/Mission Control.app")
  assert_eq(bundle("dev"), "/Users/ana/Applications/Mission Control (dev).app")
}

///|
test "a trial folder has no entry on each system" {
  let cases : Array[(@core.Platform, String, String)] = [
    (Windows, "LOCALAPPDATA", "C:\\data"),
    (MacOs, "HOME", "/Users/ana"),
    (Linux, "HOME", "/home/ana"),
  ]
  for case in cases {
    let (platform, variable, folder) = case
    let env = (home : String) => {
      Map([(variable, folder), ("MISSION_CONTROL_HOME", home)])
    }
    assert_eq(app_entry(env(folder), platform~), NoEntry)
    assert_true(!(app_entry(env(""), platform~) is NoEntry))
  }
}
