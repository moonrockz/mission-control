///|
test "build_isolated_child_env strips caller GIT_DIR/GIT_WORK_TREE and sets NOSYSTEM flags" {
  let local_names = ReadOnlyArray::from_array([
    "GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE",
  ])
  let posix_in : Map[String, String] = Map([
    ("PATH", "/usr/bin"),
    ("GIT_DIR", "/other/.git"),
    ("GIT_WORK_TREE", "/other"),
    ("HOME", "/home/dev"),
  ])
  let posix_out = build_isolated_child_env(posix_in, local_names, Posix)
  assert_eq(posix_out.get("PATH"), Some("/usr/bin"))
  assert_eq(posix_out.get("HOME"), Some("/home/dev"))
  assert_eq(posix_out.get("GIT_DIR"), None)
  assert_eq(posix_out.get("GIT_WORK_TREE"), None)
  assert_eq(posix_out.get("GIT_ATTR_NOSYSTEM"), Some("1"))
  assert_eq(posix_out.get("GIT_CONFIG_NOSYSTEM"), Some("1"))

  let win_in : Map[String, String] = Map([
    ("Path", "C:\\Program Files\\Git\\cmd"),
    ("git_dir", "C:\\other\\.git"),
    ("git_attr_nosystem", "0"),
  ])
  let win_out = build_isolated_child_env(win_in, local_names, Windows)
  assert_eq(win_out.get("Path"), Some("C:\\Program Files\\Git\\cmd"))
  assert_eq(win_out.get("git_dir"), None)
  assert_eq(win_out.get("git_attr_nosystem"), None)
  assert_eq(win_out.get("GIT_ATTR_NOSYSTEM"), Some("1"))
  assert_eq(win_out.get("GIT_CONFIG_NOSYSTEM"), Some("1"))
}

///|
async test "resolve_git skips relative PATH entries and accepts only git.exe on Windows" {
  let posix_env : Map[String, String] = Map([
    ("PATH", ":.:./bin:/no-git:/usr/bin:"),
  ])
  let posix_probed : Array[String] = []
  let posix_bin = resolve_git(Linux, posix_env, path => {
    posix_probed.push(path)
    path == "/usr/bin/git" || path == "./git"
  })
  assert_eq(posix_bin, "/usr/bin/git")
  assert_eq(posix_probed, ["/no-git/git", "/usr/bin/git"])

  let win_env : Map[String, String] = Map([
    ("Path", ".;.\\bin;C:\\cmd-only;\"C:\\Program Files\\Git\\cmd\""),
  ])
  let win_probed : Array[String] = []
  let win_bin = resolve_git(Windows, win_env, path => {
    win_probed.push(path)
    path == "C:\\cmd-only\\git.cmd" ||
    path == "C:\\Program Files\\Git\\cmd\\git.exe"
  })
  assert_eq(win_bin, "C:\\Program Files\\Git\\cmd\\git.exe")
  assert_eq(win_probed, [
    "C:\\cmd-only\\git.exe", "C:\\Program Files\\Git\\cmd\\git.exe",
  ])

  let missing = try {
    ignore(resolve_git(Linux, Map([("PATH", ".:./bin")]), _ => true))
    None
  } catch {
    err => Some(err)
  }
  assert_true(missing is Some(GitNotStarted(_)))
}

///|
async test "guard_segments refuses symlinks on parent or leaf and fails closed on inspect error" {
  let symlink_err = try {
    ignore(
      guard_segments(Linux, "/repo", ["openspec", "port.yaml"], path => {
        if path == "/repo/openspec" {
          Link
        } else {
          Regular
        }
      }),
    )
    None
  } catch {
    err => Some(err)
  }
  assert_true(symlink_err is Some(Symlink("/repo/openspec")))

  let inspect_err = try {
    ignore(
      guard_segments(Linux, "/repo", ["openspec", "port.yaml"], path => {
        raise CannotInspect("\{path}: EACCES")
      }),
    )
    None
  } catch {
    err => Some(err)
  }
  assert_true(inspect_err is Some(CannotInspect(_)))
}

///|
test "decode_git_utf8 rejects invalid UTF-8 bytes" {
  assert_eq(decode_git_utf8(["ls-tree"], b"ok\x00"), "ok\u{0}")
  let bad = try {
    ignore(decode_git_utf8(["ls-tree"], b"bad\xff"))
    None
  } catch {
    err => Some(err)
  }
  assert_true(bad is Some(UnreadableOutput(_)))
}
