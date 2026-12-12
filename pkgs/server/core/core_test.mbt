///|
fn name(text : String) -> @app.InstanceName {
  @app.InstanceName::InstanceName(text) catch {
    _ => abort("not an instance name: \{text}")
  }
}

///|
fn env(pairs : Array[(String, String)]) -> Map[String, String] {
  let map : Map[String, String] = Map([])
  for pair in pairs {
    map[pair.0] = pair.1
  }
  map
}

///|
/// The text of the folder of all instances.
fn base_text(
  platform : @core.Platform,
  pairs : Array[(String, String)],
) -> String raise @core.BaseFolderError {
  @core.BaseFolder::of_env(platform, env(pairs)).instances()
}

///|
/// The error that the environment gives, or `None`.
fn base_error(
  platform : @core.Platform,
  pairs : Array[(String, String)],
) -> @core.BaseFolderError? {
  try {
    ignore(@core.BaseFolder::of_env(platform, env(pairs)))
    None
  } catch {
    e => Some(e)
  }
}

///|
fn instance_path(
  platform : @core.Platform,
  pairs : Array[(String, String)],
  instance : String,
) -> String raise {
  @core.BaseFolder::of_env(platform, env(pairs)).instance(name(instance)).path()
}

///|
test "linux base folder from HOME" {
  assert_eq(
    instance_path(Linux, [("HOME", "/home/ana")], "stable"),
    "/home/ana/.local/share/moonrockz/mission-control/instances/stable",
  )
}

///|
test "linux base folder from XDG_DATA_HOME wins over HOME" {
  let result = base_text(Linux, [("HOME", "/home/ana"), ("XDG_DATA_HOME", "/d")])
  assert_eq(result, "/d/moonrockz/mission-control/instances")
}

///|
test "empty variables count as not set" {
  assert_eq(
    base_text(Linux, [("HOME", "/home/ana"), ("XDG_DATA_HOME", "")]),
    "/home/ana/.local/share/moonrockz/mission-control/instances",
  )
  assert_eq(
    base_text(Linux, [("HOME", "/home/ana"), ("MISSION_CONTROL_HOME", "")]),
    "/home/ana/.local/share/moonrockz/mission-control/instances",
  )
  assert_eq(base_error(Linux, [("HOME", "")]), Some(MissingVariable("HOME")))
}

///|
test "relative XDG_DATA_HOME is ignored" {
  assert_eq(
    base_text(Linux, [("HOME", "/h"), ("XDG_DATA_HOME", "data")]),
    "/h/.local/share/moonrockz/mission-control/instances",
  )
  // Without a usable HOME, the relative value does not help.
  assert_eq(
    base_error(Linux, [("XDG_DATA_HOME", "data")]),
    Some(MissingVariable("HOME")),
  )
  // MISSION_CONTROL_HOME stays strict.
  assert_eq(
    base_error(Linux, [("MISSION_CONTROL_HOME", "data"), ("HOME", "/h")]),
    Some(NotAbsolute(variable="MISSION_CONTROL_HOME", value="data")),
  )
}

///|
test "windows base folder" {
  assert_eq(
    instance_path(
      Windows,
      [("LOCALAPPDATA", "C:\\Users\\ana\\AppData\\Local")],
      "nightly",
    ),
    "C:\\Users\\ana\\AppData\\Local\\moonrockz\\mission-control\\instances\\nightly",
  )
  assert_eq(
    base_error(Windows, [("HOME", "/h")]),
    Some(MissingVariable("LOCALAPPDATA")),
  )
}

///|
test "macos base folder" {
  assert_eq(
    base_text(MacOs, [("HOME", "/Users/ana")]),
    "/Users/ana/Library/Application Support/moonrockz/mission-control/instances",
  )
}

///|
test "MISSION_CONTROL_HOME wins and each system that accepts the path uses it" {
  let pairs = [
    ("MISSION_CONTROL_HOME", "/tmp/case-1"),
    ("HOME", "/home/ana"),
    ("XDG_DATA_HOME", "/d"),
  ]
  assert_eq(
    instance_path(Linux, pairs, "stable"),
    "/tmp/case-1/instances/stable",
  )
  assert_eq(
    instance_path(MacOs, pairs, "stable"),
    "/tmp/case-1/instances/stable",
  )
  // A drive is needed on Windows.
  assert_eq(
    base_error(Windows, pairs),
    Some(NotAbsolute(variable="MISSION_CONTROL_HOME", value="/tmp/case-1")),
  )
  assert_eq(
    instance_path(
      Windows,
      [("MISSION_CONTROL_HOME", "D:/mc/"), ("LOCALAPPDATA", "C:\\x")],
      "dev",
    ),
    "D:\\mc\\instances\\dev",
  )
}

///|
test "missing and relative variables" {
  assert_eq(
    base_error(Linux, [("MISSION_CONTROL_HOME", "relative")]),
    Some(NotAbsolute(variable="MISSION_CONTROL_HOME", value="relative")),
  )
  assert_eq(base_error(Linux, []), Some(MissingVariable("HOME")))
  assert_eq(base_error(MacOs, []), Some(MissingVariable("HOME")))
  assert_eq(
    base_error(Linux, [("HOME", "home/ana")]),
    Some(NotAbsolute(variable="HOME", value="home/ana")),
  )
}

///|
test "instance folder files" {
  let folder = @core.BaseFolder::of_env(
    Linux,
    env([("MISSION_CONTROL_HOME", "/m")]),
  ).instance(name("review-42"))
  assert_eq(folder.path(), "/m/instances/review-42")
  assert_eq(folder.lock(), "/m/instances/review-42/server.lock")
  assert_eq(folder.record(), "/m/instances/review-42/server.json")
  assert_eq(folder.log(), "/m/instances/review-42/server.log")
  assert_eq(folder.projects(), "/m/instances/review-42/projects.toml")
  assert_eq(folder.name().to_string(), "review-42")
  assert_eq(folder.platform(), Linux)
  let windows = @core.BaseFolder::of_env(
    Windows,
    env([("LOCALAPPDATA", "C:\\L")]),
  ).instance(name("dev"))
  assert_eq(
    windows.projects(),
    "C:\\L\\moonrockz\\mission-control\\instances\\dev\\projects.toml",
  )
  assert_eq(windows.platform(), Windows)
}

///|
test "ports of the known instances" {
  for
    entry in [
      ("stable", 3090),
      ("insiders", 3091),
      ("nightly", 3092),
      ("dev", 3093),
    ] {
    let port = @core.Port::Port(entry.1)
    assert_eq(@core.PortChoice::for_command(name(entry.0)), Fixed(port))
    assert_eq(@core.PortChoice::for_desktop(name(entry.0)), Preferred(port))
  }
  assert_eq(@core.PortChoice::for_command(name("review-42")), Free)
  assert_eq(@core.PortChoice::for_desktop(name("review-42")), Free)
}

///|
test "port range" {
  assert_eq(@core.Port::Port(1).to_int(), 1)
  assert_eq(@core.Port::Port(65535).to_int(), 65535)
  assert_eq(port_error(0), Some(OutOfRange(0)))
  assert_eq(port_error(65536), Some(OutOfRange(65536)))
  assert_eq(port_error(-1), Some(OutOfRange(-1)))
  assert_eq(port_error(1), None)
  assert_eq(port_error(65535), None)
}

///|
fn port_error(value : Int32) -> @core.PortError? {
  try {
    ignore(@core.Port::Port(value))
    None
  } catch {
    e => Some(e)
  }
}

///|
fn linux(text : String) -> @core.FolderPath raise @core.FolderPathError {
  @core.FolderPath::FolderPath(text, Linux)
}

///|
fn win(text : String) -> @core.FolderPath raise @core.FolderPathError {
  @core.FolderPath::FolderPath(text, Windows)
}

///|
fn path_error(
  text : String,
  platform : @core.Platform,
) -> @core.FolderPathError? {
  try {
    let _ = @core.FolderPath::FolderPath(text, platform)
    None
  } catch {
    e => Some(e)
  }
}

///|
test "folder path is made clean" {
  let path = linux("/code/research/../research/")
  assert_eq(path.to_string(), "/code/research")
  assert_eq(path.name(), "research")
  assert_eq(path.parent_name(), Some("code"))
  assert_true(path.same_folder(linux("/code//research/./")))
  assert_eq(linux("/a/../..").to_string(), "/")
}

///|
test "folder path errors" {
  assert_eq(path_error("", Linux), Some(EmptyPath))
  assert_eq(path_error("", Windows), Some(EmptyPath))
  assert_eq(path_error("code/docs", Linux), Some(RelativePath("code/docs")))
  assert_eq(path_error("C:\\a", Linux), Some(RelativePath("C:\\a")))
  assert_eq(path_error("/a", Windows), Some(RelativePath("/a")))
  assert_eq(path_error("C:a", Windows), Some(RelativePath("C:a")))
  assert_eq(path_error("\\\\server", Windows), Some(RelativePath("\\\\server")))
  assert_eq(path_error("a\\b", Windows), Some(RelativePath("a\\b")))
  assert_eq(path_error("/a", Linux), None)
}

///|
test "a Windows path can be in one pair of double quotes" {
  // "Copy as path" in the Explorer gives this form.
  assert_eq(win("\"C:\\code\\docs\"").to_string(), "C:\\code\\docs")
  assert_eq(win("\"\\\\server\\share\"").to_string(), "\\\\server\\share")
  let base = win("D:\\Code")
  assert_eq(
    @core.FolderPath::resolve("\"C:\\code\\my docs\"", base).to_string(),
    "C:\\code\\my docs",
  )
  assert_eq(
    @core.FolderPath::resolve("\"..\\docs\"", base).to_string(),
    "D:\\docs",
  )
  assert_eq(path_error("\"\"", Windows), Some(EmptyPath))
  assert_eq(resolve_error("\"\"", base), Some(EmptyPath))
  // The error has the path without the quotes.
  assert_eq(path_error("\"docs\"", Windows), Some(RelativePath("docs")))
  // Each other form is no pair.
  for
    text in [
      "\"", "\"C:\\code", "\"\"C:\\code\"\"", "'C:\\code'", " \"C:\\code\"",
    ] {
    assert_true(path_error(text, Windows) is Some(RelativePath(_)), msg=text)
  }
}

///|
test "a double quote is a character of a name on macOS and Linux" {
  for platform in [@core.Platform::MacOs, Linux] {
    assert_eq(
      path_error("\"/code\"", platform),
      Some(RelativePath("\"/code\"")),
    )
  }
  assert_eq(linux("/\"code\"").name(), "\"code\"")
  assert_eq(
    @core.FolderPath::resolve("\"code\"", linux("/a")).to_string(),
    "/a/\"code\"",
  )
}

///|
test "windows verbatim and drive paths" {
  let verbatim = win("\\\\?\\c:\\Code\\Docs\\")
  assert_eq(verbatim.to_string(), "C:\\Code\\Docs")
  assert_eq(verbatim.name(), "Docs")
  assert_true(verbatim.same_folder(win("c:/code/docs")))
  assert_true(verbatim.contains(win("C:\\CODE\\docs\\sub")))
  assert_false(verbatim.contains(win("D:\\code\\docs")))
}

///|
test "windows unc path" {
  let unc = win("\\\\server\\share\\a")
  assert_eq(unc.to_string(), "\\\\server\\share\\a")
  assert_eq(unc.name(), "a")
  assert_eq(unc.parent_name(), Some("\\\\server\\share"))
  assert_eq(win("//server/share/a/../b/").to_string(), "\\\\server\\share\\b")
  assert_eq(
    win("\\\\?\\UNC\\server\\share\\a").to_string(),
    "\\\\server\\share\\a",
  )
  // `..` stops at the share.
  assert_eq(win("\\\\server\\share\\..").to_string(), "\\\\server\\share")
  assert_false(unc.same_folder(win("\\\\other\\share\\a")))
}

///|
test "linux and macos compare exact text" {
  assert_false(linux("/Code/Docs").same_folder(linux("/code/docs")))
  assert_true(
    @core.FolderPath::FolderPath("/a/b", MacOs).same_folder(
      @core.FolderPath::FolderPath("/a/b/", MacOs),
    ),
  )
  assert_false(
    @core.FolderPath::FolderPath("/A", MacOs).same_folder(
      @core.FolderPath::FolderPath("/a", MacOs),
    ),
  )
  // A backslash is a name character there.
  assert_eq(linux("/a\\b").name(), "a\\b")
}

///|
test "contains is by whole folder names" {
  let docs = linux("/code/docs")
  assert_true(docs.contains(docs))
  assert_true(docs.contains(linux("/code/docs/a/b")))
  assert_false(docs.contains(linux("/code/docs-old")))
  assert_false(docs.contains(linux("/code")))
  assert_true(linux("/").contains(docs))
  assert_false(docs.contains(win("C:\\code\\docs")))
}

///|
test "root has its text as name and no parent" {
  assert_eq(linux("/").name(), "/")
  assert_eq(linux("/").parent_name(), None)
  assert_eq(win("C:\\").name(), "C:\\")
  assert_eq(win("c:/").parent_name(), None)
  assert_eq(linux("/docs").parent_name(), Some("/"))
  assert_eq(win("C:\\docs").parent_name(), Some("C:\\"))
}

///|
test "resolve a relative path" {
  let base = linux("/code/docs")
  assert_eq(
    @core.FolderPath::resolve("../site", base).to_string(),
    "/code/site",
  )
  assert_eq(
    @core.FolderPath::resolve("./a/b/", base).to_string(),
    "/code/docs/a/b",
  )
  assert_eq(@core.FolderPath::resolve(".", base).to_string(), "/code/docs")
  assert_eq(@core.FolderPath::resolve("../../../..", base).to_string(), "/")
  // An absolute text ignores the base.
  assert_eq(@core.FolderPath::resolve("/etc", base).to_string(), "/etc")
}

///|
test "resolve on windows" {
  let base = win("D:\\Code\\Docs")
  assert_eq(
    @core.FolderPath::resolve("..\\Site", base).to_string(),
    "D:\\Code\\Site",
  )
  assert_eq(
    @core.FolderPath::resolve("../site/x", base).to_string(),
    "D:\\Code\\site\\x",
  )
  assert_eq(@core.FolderPath::resolve("\\a", base).to_string(), "D:\\a")
  assert_eq(@core.FolderPath::resolve("/a/../b", base).to_string(), "D:\\b")
  assert_eq(@core.FolderPath::resolve("E:\\x", base).to_string(), "E:\\x")
  assert_eq(
    @core.FolderPath::resolve("\\a", win("\\\\srv\\sh\\x")).to_string(),
    "\\\\srv\\sh\\a",
  )
  assert_eq(resolve_error("C:a", base), Some(DriveRelative("C:a")))
  assert_eq(resolve_error("\"c:x\\y\"", base), Some(DriveRelative("c:x\\y")))
}

///|
test "the volume and the names of a folder path" {
  let cases : Array[(@core.FolderPath, @core.FolderVolume, Array[String])] = [
    (linux("/"), Slash, []),
    (linux("/a/b"), Slash, ["a", "b"]),
    (@core.FolderPath::FolderPath("/a\\b", MacOs), Slash, ["a\\b"]),
    (win("C:\\"), Drive('C'), []),
    (win("c:/a"), Drive('C'), ["a"]),
    (win("\\\\?\\C:\\a"), Drive('C'), ["a"]),
    (win("\\\\server\\share\\a"), Share(server="server", share="share"), ["a"]),
    (
      win("\\\\?\\UNC\\srv\\sh\\a\\b"),
      Share(server="srv", share="sh"),
      ["a", "b"],
    ),
  ]
  for case in cases {
    let (path, volume, names) = case
    assert_eq(path.volume(), volume, msg=path.to_string())
    assert_eq(path.names().iter().collect(), names, msg=path.to_string())
  }
}

///|
test "resolve refuses an empty text" {
  assert_eq(resolve_error("", linux("/a")), Some(EmptyPath))
}

///|
fn resolve_error(
  text : String,
  base : @core.FolderPath,
) -> @core.FolderPathError? {
  try {
    ignore(@core.FolderPath::resolve(text, base))
    None
  } catch {
    e => Some(e)
  }
}

///|
/// Texts that start with two separators and have no valid root.
let malformed_roots : Array[String] = [
  "\\\\server", "\\\\", "\\\\?\\Volume{x}\\a", "\\\\?\\C:", "\\\\?\\a", "\\\\?\\",
  "\\\\.\\C:\\a", "\\\\\\server\\share\\a", "//server", "\\\\?\\UNC\\server",
]

///|
test "malformed roots are refused by the constructor and by resolve" {
  let base = win("D:\\Code\\Docs")
  for text in malformed_roots {
    assert_eq(path_error(text, Windows), Some(RelativePath(text)))
    assert_eq(resolve_error(text, base), Some(RelativePath(text)))
  }
}

///|
test "contains at roots" {
  assert_true(win("C:\\").contains(win("c:\\code")))
  assert_true(win("c:\\").contains(win("C:\\")))
  assert_false(win("C:\\").contains(win("D:\\code")))
  let share = win("\\\\server\\share")
  assert_true(share.contains(win("\\\\SERVER\\share\\a")))
  assert_true(share.contains(share))
  assert_false(share.contains(win("\\\\server\\other\\a")))
  assert_false(share.contains(win("C:\\a")))
}

///|
test "windows clean forms" {
  assert_eq(win("C:\\..\\a").to_string(), "C:\\a")
  assert_eq(win("C:\\\\a//b\\\\\\c").to_string(), "C:\\a\\b\\c")
  assert_eq(win("\\\\?\\C:\\").to_string(), "C:\\")
  assert_eq(win("\\\\?\\C:\\").name(), "C:\\")
  assert_eq(win("\\\\server\\share\\a\\").to_string(), "\\\\server\\share\\a")
  assert_eq(win("\\\\server\\share\\").to_string(), "\\\\server\\share")
}

///|
test "the address of a port is an address of this machine only" {
  inspect(
    @core.Port(3090).address().to_string(),
    content="http://127.0.0.1:3090",
  )
}

///|
test "the text of a server address has one form" {
  for port in [1, 3090, 65535] {
    let address = @core.Port(port).address()
    assert_eq(@core.ServerAddress(address.to_string()), address)
  }
  for
    text in [
      "", "http://127.0.0.1", "http://127.0.0.1:", "http://127.0.0.1:0", "http://127.0.0.1:65536",
      "http://127.0.0.1:03090", "http://127.0.0.1:+3090", "http://127.0.0.1:3090/",
      "http://127.0.0.1:99999999999", "https://127.0.0.1:3090", "http://localhost:3090",
      "http://example.com:3090", " http://127.0.0.1:3090",
    ] {
    let refused = try @core.ServerAddress(text) catch {
      NotServerAddress(named) => named
    } noraise {
      _ => fail("`\{text}` is an address")
    }
    assert_eq(refused, text)
  }
}

///|
test "ReadLimit accepts 1 byte to 64 MiB and refuses other sizes" {
  for bytes in [1, 1_048_576, 67_108_864] {
    assert_eq(@core.ReadLimit::ReadLimit(bytes).bytes(), bytes)
  }
  for bytes in [0, -1, 67_108_865] {
    let refused : Result[@core.ReadLimit, @core.ReadLimitError] = Ok(
      @core.ReadLimit::ReadLimit(bytes),
    ) catch {
      err => Err(err)
    }
    assert_eq(refused, Err(InvalidReadLimit(value=bytes)))
  }
}

///|
test "ReadLimit standard is 1 MiB and dictionary is 16 MiB" {
  assert_eq(@core.ReadLimit::standard().bytes(), 1_048_576)
  assert_eq(@core.ReadLimit::dictionary().bytes(), 16_777_216)
}

///|
test "Inquiry::then keeps the limit of a ReadFileUpTo step" {
  let limit = @core.ReadLimit::dictionary()
  let path = @core.FolderPath::FolderPath("/repo/a.ttl", Linux)
  let step : @core.Inquiry[Int32] = @core.Inquiry::ReadFileUpTo(path, limit, _ => {
    Done(1)
  }).then(n => Done(n + 1))
  match step {
    ReadFileUpTo(_, seen, resume_fn) => {
      assert_eq(seen, limit)
      assert_eq(resume_fn(Missing) is Done(2), true)
    }
    _ => fail("expected a ReadFileUpTo step")
  }
}
