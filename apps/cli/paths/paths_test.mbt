///|
fn windows_run() -> @paths.RunPaths {
  @paths.RunPaths("C:\\Users\\ana\\.t3\\worktrees\\shop", Windows) catch {
    _ => panic()
  }
}

///|
fn refused(run : @paths.RunPaths, text : String) -> @paths.PathRefused? {
  try {
    ignore(run.resolve(text))
    None
  } catch {
    e => Some(e)
  }
}

///|
test "the path forms that the kb commands read on Windows" {
  let run = windows_run()
  let cases = [
    ("C:\\x", "C:\\x"),
    ("C:/x", "C:\\x"),
    ("c:\\x", "C:\\x"),
    ("\"C:\\x\"", "C:\\x"),
    ("\\\\?\\C:\\x", "C:\\x"),
    ("\\x", "C:\\x"),
    (
      "docs\\releases\\1.4.md", "C:\\Users\\ana\\.t3\\worktrees\\shop\\docs\\releases\\1.4.md",
    ),
    ("docs/releases", "C:\\Users\\ana\\.t3\\worktrees\\shop\\docs\\releases"),
    ("..\\y", "C:\\Users\\ana\\.t3\\worktrees\\y"),
    ("docs.", "C:\\Users\\ana\\.t3\\worktrees\\shop\\docs"),
    ("docs \\a. .", "C:\\Users\\ana\\.t3\\worktrees\\shop\\docs\\a"),
    ("D:\\kb", "D:\\kb"),
  ]
  for case in cases {
    let (text, path) = case
    assert_eq(run.resolve(text).to_string(), path, msg=text)
  }
}

///|
test "the path forms that the kb commands refuse on Windows" {
  let run = windows_run()
  assert_eq(refused(run, "C:acme_retail"), Some(DriveRelative("C:acme_retail")))
  assert_eq(
    refused(run, "\\\\fileserver\\team\\kb"),
    Some(NetworkPath("\\\\fileserver\\team\\kb")),
  )
  assert_eq(
    refused(run, "\\\\?\\UNC\\server\\share\\x"),
    Some(NetworkPath("\\\\?\\UNC\\server\\share\\x")),
  )
  assert_eq(refused(run, "\\\\.\\x"), Some(NotAPath("\\\\.\\x")))
  assert_eq(refused(run, "\\\\\\x"), Some(NotAPath("\\\\\\x")))
  assert_eq(refused(run, ""), Some(NotAPath("")))
}

///|
test "a name of only dots and spaces is refused on Windows" {
  let run = windows_run()
  for text in ["docs\\decisions\\.. ", " ", "docs\\...", "docs\\. .\\a"] {
    assert_eq(refused(run, text), Some(NotAPath(text)), msg=text)
  }
  // `.` and `..` name the folder and its parent.
  assert_eq(refused(run, "docs\\.\\a\\.."), None)
}

///|
test "a device name and a stream name are refused on Windows" {
  let run = windows_run()
  let texts = [
    "NUL", "nul", "con", "PRN", "aux", "COM1", "com9", "LPT1", "lpt9", "nul.txt",
    "docs\\CON.md", "docs\\aux .md", "docs\\nul.", "C:\\docs::$DATA", "docs\\a.md:x",
    "docs\\a:b\\c",
  ]
  for text in texts {
    assert_eq(refused(run, text), Some(NotAPath(text)), msg=text)
  }
  // A name that only starts like a device is a name.
  for text in ["nullable", "console.md", "COM10", "LPT", "auxiliary\\a.md"] {
    assert_eq(refused(run, text), None, msg=text)
  }
  // A committed file is read with the same rule.
  let error = try {
    ignore(run.resolve_in_file("rules/nul.yaml", run.working()))
    None
  } catch {
    e => Some(e)
  }
  assert_eq(error, Some(NotAPath("rules/nul.yaml")))
}

///|
test "device names and dots are names on Linux and macOS" {
  for platform in [@core.Platform::Linux, MacOs] {
    let run = @paths.RunPaths("/home/ana", platform) catch { _ => panic() }
    for text in ["nul", "CON.md", "...", "a:b", " "] {
      assert_eq(refused(run, text), None, msg=text)
    }
  }
}

///|
test "a name with a backslash is refused on Linux and macOS" {
  for platform in [@core.Platform::Linux, MacOs] {
    let run = @paths.RunPaths("/home/ana", platform) catch { _ => panic() }
    assert_eq(refused(run, "notes\\old"), Some(BackslashInName("notes\\old")))
    // A committed file reads `\` as a separator.
    assert_eq(
      run.resolve_in_file("rules\\notes.yaml", run.working()).to_string(),
      "/home/ana/rules/notes.yaml",
    )
  }
}

///|
test "a working folder on a share is refused" {
  let error = try {
    ignore(@paths.RunPaths("\\\\fileserver\\team\\kb", Windows))
    None
  } catch {
    e => Some(e)
  }
  assert_eq(error, Some(NetworkPath("\\\\fileserver\\team\\kb")))
}

///|
test "the messages of the refused paths" {
  assert_eq(
    @paths.PathRefused::DriveRelative("C:acme_retail").message(),
    "the path 'C:acme_retail' has a drive and no '\\' after it. Windows reads it from the current folder of drive C:, which the command cannot know. Give 'C:\\<folder>\\acme_retail', or a path without a drive.",
  )
  assert_eq(
    @paths.PathRefused::NetworkPath("\\\\fileserver\\team\\kb").message(),
    "the kb commands do not read a network path yet: '\\\\fileserver\\team\\kb'. Map the share to a drive letter, or copy the files to a local folder.",
  )
  assert_eq(
    @paths.PathRefused::NotAPath("\\\\.\\x").message(),
    "'\\\\.\\x' is not a path of a file or a folder.",
  )
  assert_eq(
    @paths.PathRefused::BackslashInName("notes\\old").message(),
    "the path 'notes\\old' has a name with '\\', which the kb commands cannot read.",
  )
}

///|
test "the forms of a path in the output" {
  let run = windows_run()
  let below = run.resolve("docs\\releases\\1.4.md")
  assert_eq(run.shown(below), "docs\\releases\\1.4.md")
  assert_eq(run.written(below), "docs/releases/1.4.md")
  let other = run.resolve("D:\\kb\\a.md")
  assert_eq(run.shown(other), "D:\\kb\\a.md")
  assert_eq(run.written(other), "D:/kb/a.md")
  // A record names the working folder without a folder of the host.
  assert_eq(run.written(run.working()), ".")
  assert_eq(run.shown(run.working()), "C:\\Users\\ana\\.t3\\worktrees\\shop")
  assert_eq(run.label(run.resolve("D:\\kb")), "D/kb")
  assert_eq(run.label(run.working()), ".")
  assert_eq(run.label(run.resolve("docs")), "docs")
  assert_eq(run.label_folders("D/kb").1.map(f => f.to_string()), Some("D:\\kb"))
  let linux = @paths.RunPaths("/home/ana", Linux) catch { _ => panic() }
  assert_eq(linux.label(linux.resolve("/srv/kb")), "srv/kb")
  assert_eq(linux.written(linux.resolve("/srv/kb/a.md")), "/srv/kb/a.md")
}

///|
test "the store paths of the machine" {
  let run = windows_run()
  assert_eq(
    run.store_dir(run.resolve("docs")).to_string(),
    "C:/Users/ana/.t3/worktrees/shop/docs",
  )
  assert_eq(run.store_dir(run.resolve("D:\\kb")).to_string(), "D:/kb")
  let linux = @paths.RunPaths("/home/ana", Linux) catch { _ => panic() }
  assert_eq(linux.store_dir(linux.resolve("kb")).to_string(), "home/ana/kb")
  assert_eq(linux.store_dir(linux.resolve("/")).is_root(), true)
}

///|
test "a path over the limit of Windows" {
  let run = windows_run()
  let long = run.resolve("C:\\" + "a".repeat(300))
  assert_true(run.over_limit(long))
  assert_false(run.over_limit(run.resolve("docs")))
  assert_true(run.limit_message(long).contains("260"))
}
