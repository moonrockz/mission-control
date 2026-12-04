///|
/// The place of an installation with these arguments.
fn install_place(
  args : Array[String],
  platform~ : @core.Platform = Windows,
  home~ : String = "C:\\b",
) -> @desktop.InstallPlace raise {
  let base = @core.BaseFolder::of_env(platform, { "MISSION_CONTROL_HOME": home })
  @desktop.InstallPlace::parse(args, base, platform)
}

///|
test "an app from the repository is for the instance dev" {
  let place = install_place([])
  assert_eq(place.instance(), @app.InstanceName::dev())
  assert_eq(place.folder().to_string(), "C:\\b\\desktop\\dev")
}

///|
test "the option selects the instance of the app" {
  json_inspect(install_place(["--instance", "desk-trial"]), content={
    "instance": "desk-trial",
    "folder": "C:\\b\\desktop\\desk-trial",
    "program": "C:\\b\\desktop\\desk-trial\\mission-control-desktop.exe",
    "binary": "C:\\b\\desktop\\desk-trial\\mission-control-desktop.exe",
    "instance_file": "C:\\b\\desktop\\desk-trial\\mission-control-instance.txt",
  })
  json_inspect(install_place([], platform=MacOs, home="/b"), content={
    "instance": "dev",
    "folder": "/b/desktop/dev",
    "program": "/b/desktop/dev/Mission Control Desktop.app/Contents/MacOS/mission-control-desktop",
    "binary": "/b/desktop/dev/Mission Control Desktop.app/Contents/MacOS/mission-control-desktop",
    "instance_file": "/b/desktop/dev/mission-control-instance.txt",
  })
  // The file is next to the program that runs, because the app looks there.
  json_inspect(install_place([], platform=Linux, home="/b"), content={
    "instance": "dev",
    "folder": "/b/desktop/dev",
    "program": "/b/desktop/dev/mission-control-desktop",
    "binary": "/b/desktop/dev/bin/mission-control-desktop",
    "instance_file": "/b/desktop/dev/bin/mission-control-instance.txt",
  })
}

///|
/// The error of wrong arguments.
fn install_error(args : Array[String]) -> @desktop.ArgumentError? raise {
  try {
    ignore(install_place(args))
    None
  } catch {
    @desktop.ArgumentError::UnknownArgument(text) => Some(UnknownArgument(text))
    @desktop.ArgumentError::MissingValue(option) => Some(MissingValue(option))
    @desktop.ArgumentError::RepeatedOption(option) =>
      Some(RepeatedOption(option))
    @desktop.ArgumentError::WrongInstance(error) => Some(WrongInstance(error))
    error => raise error
  }
}

///|
test "a wrong argument gives no place" {
  let cases : Array[(Array[String], @desktop.ArgumentError)] = [
    (["--instance"], MissingValue(Instance)),
    (["--instance", "dev", "--instance", "dev"], RepeatedOption(Instance)),
    (["--folder", "C:\\a"], UnknownArgument("--folder")),
    (["dev"], UnknownArgument("dev")),
  ]
  for case in cases {
    assert_eq(install_error(case.0), Some(case.1))
  }
  for text in ["../stable", "dev\\..\\stable", "", "a".repeat(33)] {
    assert_true(
      install_error(["--instance", text]) is Some(WrongInstance(_)),
      msg=text,
    )
  }
}
