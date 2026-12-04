///|
test "a machine has the app of its system and its processor" {
  let cases : Array[(@core.Platform, String, String, @desktop.AppPlatform?)] = [
    (Windows, "AMD64", "windows-x64", Some(WindowsX64)),
    // Windows on arm64 runs programs for x64.
    (Windows, "ARM64", "windows-arm64", Some(WindowsX64)),
    (Windows, "x86", "windows-x86", None),
    (MacOs, "arm64\n", "darwin-arm64", Some(DarwinArm64)),
    (MacOs, "x86_64", "darwin-x64", None),
    (Linux, "x86_64", "linux-x64", Some(LinuxX64)),
    (Linux, "aarch64", "linux-arm64", None),
    (Linux, "", "linux-", None),
  ]
  for case in cases {
    let (system, processor, name, app) = case
    let machine = @desktop.Machine(system, processor)
    assert_eq(machine.name(), name)
    assert_eq(machine.app(), app)
  }
}

///|
test "each platform has its own name" {
  for platform in @desktop.app_platforms {
    assert_eq(@desktop.AppPlatform::of_name(platform.name()), Some(platform))
  }
  assert_eq(@desktop.AppPlatform::of_name("darwin-x64"), None)
}
