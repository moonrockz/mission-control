///|
test "parse_git_local_env_vars handles valid output, non-zero exit, and empty output" {
  assert_eq(
    parse_git_local_env_vars(0, "GIT_DIR\r\nGIT_WORK_TREE\n\nGIT_INDEX_FILE\n"),
    Ok(
      ReadOnlyArray::from_array(["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE"]),
    ),
  )
  assert_true(parse_git_local_env_vars(1, "GIT_DIR\n") is Err(_))
  assert_true(parse_git_local_env_vars(0, "   \n\n") is Err(_))
}

///|
test "filter_git_local_env respects POSIX case-sensitivity and Windows case-insensitivity" {
  let local_names = ReadOnlyArray::from_array([
    "GIT_DIR", "GIT_INDEX_FILE", "GIT_WORK_TREE",
  ])
  let env : Map[String, String] = Map([
    ("PATH", "/usr/bin"),
    ("GIT_DIR", "/caller/.git"),
    ("git_index_file", "/caller/.git/index"),
    ("HOME", "/home/dev"),
  ])
  let posix = filter_git_local_env(env, local_names, Posix)
  assert_eq(posix.get("PATH"), Some("/usr/bin"))
  assert_eq(posix.get("GIT_DIR"), None)
  assert_eq(posix.get("git_index_file"), Some("/caller/.git/index"))

  let win = filter_git_local_env(env, local_names, Windows)
  assert_eq(win.get("PATH"), Some("/usr/bin"))
  assert_eq(win.get("GIT_DIR"), None)
  assert_eq(win.get("git_index_file"), None)
}

///|
test "set_env_var deduplicates mixed-case keys on Windows only" {
  let win : Map[String, String] = Map([("git_attr_nosystem", "0")])
  set_env_var(win, "GIT_ATTR_NOSYSTEM", "1", Windows)
  assert_eq(win.get("git_attr_nosystem"), None)
  assert_eq(win.get("GIT_ATTR_NOSYSTEM"), Some("1"))

  let posix : Map[String, String] = Map([("git_attr_nosystem", "0")])
  set_env_var(posix, "GIT_ATTR_NOSYSTEM", "1", Posix)
  assert_eq(posix.get("git_attr_nosystem"), Some("0"))
  assert_eq(posix.get("GIT_ATTR_NOSYSTEM"), Some("1"))
}
