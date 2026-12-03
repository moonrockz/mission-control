///|
fn file_error(text : String) -> @app.InstanceNameError? {
  try {
    ignore(@desktop.installed_instance(text))
    None
  } catch {
    error => Some(error)
  }
}

///|
test "the file of an installed app has one name" {
  for text in ["dev", "dev\r\n", "dev\n", "  dev \t\n"] {
    assert_eq(@desktop.installed_instance(text), name("dev"))
  }
}

///|
test "a file without a name gives no instance" {
  let cases : Array[(String, @app.InstanceNameRule)] = [
    ("../x", FirstCharacter),
    ("", Length),
    (" \r\n", Length),
    ("dev\nstable\n", Characters),
    ("dev stable", Characters),
  ]
  for case in cases {
    let (text, expected) = case
    guard file_error(text) is Some(InvalidInstanceName(rule~, ..)) else {
      fail("no error for \{text}")
    }
    assert_eq(rule, expected)
  }
}

///|
test "the file is next to the app" {
  let cases : Array[(@core.Platform, String, String)] = [
    (
      Windows,
      "C:\\apps\\dev\\mission-control-desktop.exe",
      "C:\\apps\\dev\\mission-control-instance.txt",
    ),
    (
      Linux,
      "/opt/mc/mission-control-desktop",
      "/opt/mc/mission-control-instance.txt",
    ),
    // A user sees the bundle as the app, and a file in it breaks its signature.
    (
      MacOs,
      "/Applications/Mission Control.app/Contents/MacOS/mission-control-desktop",
      "/Applications/mission-control-instance.txt",
    ),
    (
      MacOs,
      "/code/build/mission-control-desktop",
      "/code/build/mission-control-instance.txt",
    ),
    (
      MacOs,
      "/code/Contents/MacOS/mission-control-desktop",
      "/code/Contents/MacOS/mission-control-instance.txt",
    ),
    (
      Linux,
      "/opt/a.app/Contents/MacOS/mission-control-desktop",
      "/opt/a.app/Contents/MacOS/mission-control-instance.txt",
    ),
  ]
  for case in cases {
    let (platform, program, file) = case
    let program = @core.FolderPath::FolderPath(program, platform)
    assert_eq(
      @desktop.installed_instance_path(program, platform).to_string(),
      file,
    )
  }
}

///|
fn variables(instance : String?) -> Map[String, String] {
  let env_vars = Map([("PATH", "dev")])
  if instance is Some(text) {
    env_vars["MISSION_CONTROL_INSTANCE"] = text
  }
  env_vars
}

///|
test "the option wins over the variable" {
  let option = Some(name("insiders"))
  for variable in [None, Some("nightly"), Some("../x")] {
    assert_eq(@desktop.asked_instance(option, variables(variable)), option)
  }
}

///|
test "without the option, the variable gives the instance" {
  let nightly = @desktop.asked_instance(None, variables(Some("nightly")))
  assert_eq(nightly, Some(name("nightly")))
  for variable in [None, Some("")] {
    assert_eq(@desktop.asked_instance(None, variables(variable)), None)
  }
}

///|
test "a wrong variable gives no instance" {
  let error : @desktop.InstanceError? = try {
    ignore(@desktop.asked_instance(None, variables(Some("../x"))))
    None
  } catch {
    error => Some(error)
  }
  assert_eq(
    error,
    Some(InVariable(InvalidInstanceName(text="../x", rule=FirstCharacter))),
  )
}

///|
test "a message says where the wrong name is" {
  let path = folder("C:\\apps\\mission-control-instance.txt")
  let wrong = file_error("../x").unwrap()
  let cases : Array[(@desktop.InstanceError, Array[String])] = [
    (InVariable(wrong), ["MISSION_CONTROL_INSTANCE", "../x"]),
    (InFile(path~, wrong), [path.to_string(), "../x"]),
    (
      FileNotReadable(path~, reason="access denied"),
      [path.to_string(), "access denied"],
    ),
  ]
  for case in cases {
    let (error, texts) = case
    for text in texts {
      assert_true(error.message().contains(text), msg=error.message())
    }
  }
}
