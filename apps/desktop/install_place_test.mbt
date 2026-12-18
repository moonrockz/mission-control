///|
/// The place of the app of an instance in the base folder `home`.
fn install_place(
  instance : String,
  platform~ : @core.Platform,
  home~ : String,
) -> @desktop.InstallPlace raise {
  let base = @core.BaseFolder::of_env(platform, { "MISSION_CONTROL_HOME": home })
  @desktop.InstallPlace(
    @app.InstanceName::InstanceName(instance),
    base,
    platform,
  )
}

///|
/// The paths of a place in a fixed order.
fn paths(place : @desktop.InstallPlace) -> Array[String] {
  let paths = [
    place.folder(),
    place.app(),
    place.program(),
    place.binary(),
    place.record_file(),
  ]
  if place.instance_file() is Some(path) {
    paths.push(path)
  }
  paths.map(path => path.to_string())
}

///|
test "each instance has its own place below the base folder" {
  let windows = install_place("desk-trial", platform=Windows, home="C:\\b")
  assert_eq(windows.instance().to_string(), "desk-trial")
  assert_eq(paths(windows), [
    "C:\\b\\desktop\\desk-trial", "C:\\b\\desktop\\desk-trial", "C:\\b\\desktop\\desk-trial\\mission-control-desktop.exe",
    "C:\\b\\desktop\\desk-trial\\mission-control-desktop.exe", "C:\\b\\desktop\\desk-trial\\mission-control-app.json",
    "C:\\b\\desktop\\desk-trial\\mission-control-instance.txt",
  ])
  // The file with the instance is next to the program that runs, because the app looks
  // there.
  assert_eq(paths(install_place("dev", platform=Linux, home="/b")), [
    "/b/desktop/dev", "/b/desktop/dev", "/b/desktop/dev/mission-control-desktop",
    "/b/desktop/dev/bin/mission-control-desktop", "/b/desktop/dev/mission-control-app.json",
    "/b/desktop/dev/bin/mission-control-instance.txt",
  ])
}

///|
test "a bundle has the instance only when it is not the one of its channel" {
  let app = "/b/desktop/dev/Mission Control Desktop.app"
  assert_eq(paths(install_place("dev", platform=MacOs, home="/b")), [
    "/b/desktop/dev",
    app,
    "\{app}/Contents/MacOS/mission-control-desktop",
    "\{app}/Contents/MacOS/mission-control-desktop",
    "/b/desktop/dev/mission-control-app.json",
    "\{app}/Contents/Resources/mission-control-instance.txt",
  ])
  let stable = install_place("stable", platform=MacOs, home="/b")
  assert_eq(stable.instance_file(), None)
  let base = @core.BaseFolder::of_env(MacOs, { "MISSION_CONTROL_HOME": "/b" })
  let insiders_own = @desktop.InstallPlace(
    @app.InstanceName::InstanceName("insiders"),
    base,
    MacOs,
    app_channel=Insiders,
  )
  assert_eq(insiders_own.instance_file(), None)
  let stable_in_insiders = @desktop.InstallPlace(
    @app.InstanceName::InstanceName("insiders"),
    base,
    MacOs,
    app_channel=Stable,
  )
  assert_true(stable_in_insiders.instance_file() is Some(_))
  for platform in ([Windows, Linux] : Array[@core.Platform]) {
    let home = if platform is Windows { "C:\\b" } else { "/b" }
    assert_true(
      install_place("stable", platform~, home~).instance_file() is Some(_),
    )
  }
}
