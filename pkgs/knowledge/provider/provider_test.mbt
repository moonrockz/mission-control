///|
test "store root messages name no host path" {
  let root = @provider.StoreRoot("/srv/kb")
  assert_eq(
    root.relative_message("ENOENT: no such file, open '/srv/kb/a/b.md'"),
    "ENOENT: no such file, open 'a/b.md'",
  )
  assert_eq(root.relative_message("/srv/kb: missing"), ".: missing")
  // Text that only contains the root text does not change.
  assert_eq(
    root.relative_message("see /srv/kbx and /x/srv/kb/a.md"),
    "see /srv/kbx and /x/srv/kb/a.md",
  )
  let slash = @provider.StoreRoot("/")
  assert_eq(slash.relative_message("open '/a.md'"), "open 'a.md'")
  assert_eq(slash.relative_message("a/b c/d"), "a/b c/d")
  let short = @provider.StoreRoot("a")
  assert_eq(short.relative_message("open a/x.md (data)"), "open x.md (data)")
  assert_eq(short.relative_message("a bad path: a"), ". bad path: .")
}

///|
test "store root paths join without a double slash" {
  assert_eq(@provider.StoreRoot("/").join(["a.md"]), "/a.md")
  assert_eq(
    @provider.StoreRoot("/srv/kb/").join(["x", "a.md"]),
    "/srv/kb/x/a.md",
  )
  assert_eq(@provider.StoreRoot("kb").join([]), "kb")
}

///|
test "a root that is a Windows drive keeps its separator" {
  // `C:` alone is the current directory of the drive.
  let root = @provider.StoreRoot("C:/")
  assert_eq(root.to_string(), "C:/")
  assert_eq(root.join([]), "C:/")
  assert_eq(root.join(["x", "a.md"]), "C:/x/a.md")
  assert_eq(root.relative_message("open 'C:/a.md'"), "open 'a.md'")
  assert_eq(@provider.StoreRoot("C:/kb/").to_string(), "C:/kb")
  assert_eq(@provider.StoreRoot("ab:/").to_string(), "ab:")
}

///|
test "store root messages name no Windows host path" {
  // The host can change the separators of the root.
  for text in ["C:\\srv\\kb", "C:/srv/kb", "C:\\srv\\kb\\", "C:\\srv/kb/"] {
    let root = @provider.StoreRoot(text)
    assert_eq(root.relative_message("open 'C:\\srv\\kb\\a.md'"), "open 'a.md'")
    assert_eq(
      root.relative_message("open 'C:\\srv\\kb/b/a.md'"),
      "open 'b/a.md'",
    )
    assert_eq(root.relative_message("open 'C:/srv/kb/a.md'"), "open 'a.md'")
    assert_eq(root.relative_message("scandir 'C:\\srv\\kb'"), "scandir '.'")
    assert_eq(
      root.relative_message("see C:\\srv\\kbx and D:\\srv\\kb\\a.md"),
      "see C:\\srv\\kbx and D:\\srv\\kb\\a.md",
    )
  }
  let share = @provider.StoreRoot("\\\\server\\share")
  assert_eq(
    share.relative_message("open '\\\\server\\share\\a.md'"),
    "open 'a.md'",
  )
}

///|
test "store root messages name no host path in an escaped message" {
  // `moonbitlang/async` escapes the path, and then the whole message.
  let windows = @provider.StoreRoot("C:\\srv\\kb")
  assert_eq(
    windows.relative_message(
      "OSError(\"open(): \\\"C:\\\\\\\\srv\\\\\\\\kb/a.md\\\": denied\")",
    ),
    "OSError(\"open(): \\\"a.md\\\": denied\")",
  )
  assert_eq(
    windows.relative_message(
      "\"readdir(): \\\"C:\\\\\\\\srv\\\\\\\\kb\\\": denied\"",
    ),
    "\"readdir(): \\\".\\\": denied\"",
  )
  let unix = @provider.StoreRoot("/srv/kb")
  assert_eq(
    unix.relative_message("\"readdir(): \\\"/srv/kb\\\": denied\""),
    "\"readdir(): \\\".\\\": denied\"",
  )
  let slash = @provider.StoreRoot("/")
  assert_eq(
    slash.relative_message("\"open(): \\\"/a.md\\\": denied\""),
    "\"open(): \\\"a.md\\\": denied\"",
  )
}
