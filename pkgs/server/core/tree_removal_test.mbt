// The rules of each platform for the removal of a folder tree. Each test gives
// the platform as a value, so each rule has its test on each machine.

///|
fn unlock_of(
  text : String,
  platform : @core.Platform,
) -> @core.UnlockCall raise {
  @core.unlock_call(@core.FolderPath::FolderPath(text, platform))
}

///|
test "Windows clears the read-only, hidden and system flags of each file in the tree" {
  let call = unlock_of("C:\\Temp\\mc-app-1", Windows)
  assert_eq(call.program, "attrib")
  assert_eq(call.args, ["-R", "-H", "-S", "C:\\Temp\\mc-app-1\\*", "/S", "/D"])
}

///|
test "Windows gets a clean path, also from a text with other separators" {
  let call = unlock_of("c:/Temp//mc app/", Windows)
  assert_eq(call.args[3], "C:\\Temp\\mc app\\*")
}

///|
test "Linux and macOS give the owner the right to change each folder and file in the tree" {
  for platform in [@core.Platform::Linux, MacOs] {
    let call = unlock_of("/tmp/mc-app-1", platform)
    assert_eq(call.program, "chmod")
    assert_eq(call.args, ["-R", "u+rwX", "/tmp/mc-app-1"])
  }
}

///|
test "the program of Windows goes into a link, and the program of Linux and macOS does not" {
  assert_eq(unlock_of("C:\\Temp\\mc-app-1", Windows).links, ChangesTarget)
  for platform in [@core.Platform::Linux, MacOs] {
    assert_eq(unlock_of("/tmp/mc-app-1", platform).links, LeavesTarget)
  }
}

///|
test "an unlock call runs only when it changes nothing out of the tree" {
  let windows = unlock_of("C:\\Temp\\mc-app-1", Windows)
  assert_true(windows.is_safe_for(NoLink))
  assert_false(windows.is_safe_for(WithLink))
  for platform in [@core.Platform::Linux, MacOs] {
    let call = unlock_of("/tmp/mc-app-1", platform)
    assert_true(call.is_safe_for(NoLink))
    assert_true(call.is_safe_for(WithLink))
  }
}

///|
test "no platform removes the tree of a root" {
  let refused = (text : String, platform : @core.Platform) => {
    try {
      ignore(unlock_of(text, platform))
      false
    } catch {
      @core.TreeRemovalError::RootFolder(_) => true
      _ => false
    }
  }
  assert_true(refused("/", Linux))
  assert_true(refused("/", MacOs))
  assert_true(refused("C:\\", Windows))
  assert_true(refused("\\\\server\\share", Windows))
  assert_false(refused("/tmp", Linux))
}
