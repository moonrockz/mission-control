///|
test "the isolated Git settings turn off each setting of a machine that changes a test" {
  let settings = @core.isolated_git_settings()
  let value_of = (name : String) => {
    settings.iter().find_first(s => s.name == name).map(s => s.value)
  }
  // A commit needs an identity, and the machine can have none.
  assert_eq(value_of("user.name"), Some("Test User"))
  assert_eq(value_of("user.email"), Some("test@example.com"))
  // A signature needs a key of the user.
  assert_eq(value_of("commit.gpgsign"), Some("false"))
  assert_eq(value_of("tag.gpgsign"), Some("false"))
  // Git for Windows changes line ends by default.
  assert_eq(value_of("core.autocrlf"), Some("false"))
  assert_eq(value_of("core.eol"), Some("lf"))
  // Hooks of the user do not run.
  assert_eq(value_of("core.hooksPath"), Some("no-hooks"))
  // No process of Git has a file of the repository open after the test.
  assert_eq(value_of("gc.auto"), Some("0"))
  assert_eq(value_of("maintenance.auto"), Some("false"))
  assert_eq(value_of("core.fsmonitor"), Some("false"))
  assert_eq(settings.length(), 10)
}

///|
test "each isolated Git setting has its own name" {
  let names = @core.isolated_git_settings().map(s => s.name)
  for i, name in names {
    assert_false(names[:i].contains(name), msg=name)
  }
}
