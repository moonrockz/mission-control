///|
/// The base folder `base` of a platform.
fn desktop_base(
  platform : @core.Platform,
  base : String,
) -> @core.BaseFolder raise {
  @core.BaseFolder::of_env(platform, { "MISSION_CONTROL_HOME": base })
}

///|
/// The texts of the programs that `mission-control desktop` looks for.
fn candidates(
  platform : @core.Platform,
  base : String,
  instance : String,
  app? : String,
  channel~ : @contracts.Channel = Stable,
) -> Array[String] raise {
  let env = match app {
    Some(app) => Map([("MISSION_CONTROL_DESKTOP", app)])
    None => Map([])
  }
  @core.desktop_candidates(
    desktop_base(platform, base),
    name(instance),
    channel,
    env,
  )
  .iter()
  .map(path => path.to_string())
  .collect()
}

///|
test "the search for the desktop app has the order variable, instance, channel" {
  assert_eq(candidates(Linux, "/b", "dev", app="/opt/mc/app"), [
    "/opt/mc/app", "/b/desktop/dev/mission-control-desktop", "/b/desktop/stable/mission-control-desktop",
  ])
  assert_eq(candidates(Linux, "/b", "dev", channel=Nightly), [
    "/b/desktop/dev/mission-control-desktop", "/b/desktop/nightly/mission-control-desktop",
  ])
}

///|
test "the program of the desktop app on each system" {
  assert_eq(candidates(Windows, "C:\\b", "stable"), [
    "C:\\b\\desktop\\stable\\mission-control-desktop.exe",
  ])
  assert_eq(candidates(Linux, "/b", "stable"), [
    "/b/desktop/stable/mission-control-desktop",
  ])
  assert_eq(candidates(MacOs, "/b", "stable"), [
    "/b/desktop/stable/Mission Control Desktop.app/Contents/MacOS/mission-control-desktop",
  ])
}

///|
test "the variable of the desktop app needs a complete path" {
  let installed = ["/b/desktop/stable/mission-control-desktop"]
  for app in ["", "app", "./app", "../app"] {
    assert_eq(candidates(Linux, "/b", "stable", app~), installed)
  }
  let installed = ["C:\\b\\desktop\\stable\\mission-control-desktop.exe"]
  for app in ["app.exe", "\\app.exe", "C:app.exe"] {
    assert_eq(candidates(Windows, "C:\\b", "stable", app~), installed)
  }
}

///|
/// A user sees the bundle as the app.
test "the variable can name a bundle on macOS" {
  let program = "/Applications/Mission Control Desktop.app/Contents/MacOS/mission-control-desktop"
  for app in ["/Applications/Mission Control Desktop.app", program] {
    assert_eq(candidates(MacOs, "/b", "stable", app~)[0], program)
  }
  assert_eq(candidates(Linux, "/b", "stable", app="/a/x.app")[0], "/a/x.app")
}

///|
test "the folder of an app is below the folder desktop" {
  let folder = desktop_base(Windows, "C:\\b").desktop(name("review-42"))
  assert_eq(folder.to_string(), "C:\\b\\desktop\\review-42")
}
