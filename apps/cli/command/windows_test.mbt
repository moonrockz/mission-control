///|
/// The files of a test on Windows: each store path of `files` on the drive `C:`.
fn on_c(files : Array[(String, String)]) -> Array[(String, String)] {
  files.map(file => ("C:/\{file.0}", file.1))
}

///|
/// A host on Windows over `store`, working in `working_dir`. The inquiries of the
/// core read `files`, which are the files of the store.
fn windows_on(
  store : &@provider.DocumentStore,
  files~ : Array[(String, String)] = [],
  working_dir~ : String = "C:\\w",
  stdin~ : String = "",
  env_vars~ : Map[String, String] = Map([]),
  extension_host~ : &@extension.ExtensionHost? = None,
) -> @command.Host {
  let workspace_files = @command.MemoryFiles::new()
  for file in files {
    workspace_files.add_file(
      @core.FolderPath(file.0.replace_all(old="/", new="\\"), Windows) catch {
        _ => panic()
      },
      file.1,
    )
  }
  {
    ..host(stdin~),
    workspace_files,
    store,
    config_files: @settings.StoreFiles(store),
    platform: Some(Windows),
    working_dir,
    env_vars,
    extension_host,
  }
}

///|
/// A host on Windows over files in memory, working in `C:\w`.
fn windows(
  files~ : Array[(String, String)] = on_c(decisions),
  working_dir~ : String = "C:\\w",
  stdin~ : String = "",
  env_vars~ : Map[String, String] = Map([]),
  extension_host~ : &@extension.ExtensionHost? = None,
) -> @command.Host {
  windows_on(
    memory(files),
    files~,
    working_dir~,
    stdin~,
    env_vars~,
    extension_host~,
  )
}

///|
fn memory(files : Array[(String, String)]) -> @memory.MemoryStore {
  let store = @memory.MemoryStore()
  for file in files {
    store.put(@okf.StorePath(file.0) catch { _ => panic() }, file.1)
  }
  store
}

///|
/// The files of a store that ignores the case of letters, as a folder of Windows does: each
/// path is in lower case in the inner store.
priv struct FoldingStore {
  inner : @memory.MemoryStore
}

///|
fn FoldingStore::new(files : Array[(String, String)]) -> FoldingStore {
  { inner: memory(files.map(file => (file.0.to_lower(), file.1))), }
}

///|
fn folded(path : @okf.StorePath) -> @okf.StorePath raise @provider.StoreError {
  @okf.StorePath(path.to_string().to_lower()) catch {
    _ => raise NotFound(FileAt(path))
  }
}

///|
impl @provider.DocumentStore for FoldingStore with fn list(self, dir) {
  if dir.is_root() {
    return self.inner.list(dir)
  }
  let lower = @okf.StoreDir(dir.to_string().to_lower()) catch {
    _ => raise @provider.StoreError::NotFound(DirectoryAt(dir))
  }
  self.inner.list(lower)
}

///|
impl @provider.DocumentStore for FoldingStore with fn read_text(self, path) {
  self.inner.read_text(folded(path))
}

///|
impl @provider.DocumentStore for FoldingStore with fn read_bytes(self, path) {
  self.inner.read_bytes(folded(path))
}

///|
impl @provider.DocumentStore for FoldingStore with fn write_text(
  self,
  path,
  text,
) {
  self.inner.write_text(folded(path), text)
}

///|
impl @provider.DocumentStore for FoldingStore with fn write_bytes(
  self,
  path,
  bytes,
) {
  self.inner.write_bytes(folded(path), bytes)
}

///|
impl @provider.DocumentStore for FoldingStore with fn delete(self, path) {
  self.inner.delete(folded(path))
}

///|
impl @provider.DocumentStore for FoldingStore with fn modified(self, path) {
  self.inner.modified(folded(path))
}

///|
/// The files of a store whose listing of one folder also has an entry that the store cannot
/// read, as a file that Windows locks.
priv struct LockedStore {
  inner : @memory.MemoryStore
  /// The folder with the locked entry.
  folder : String
  /// The name of the locked entry.
  locked : String
}

///|
impl @provider.DocumentStore for LockedStore with fn list(self, dir) {
  let entries = self.inner.list(dir)
  if dir.to_string() == self.folder {
    entries.push({
      name: @okf.EntryName(self.locked) catch {
        _ => panic()
      },
      kind: Unreadable("Access is denied."),
    })
  }
  entries
}

///|
impl @provider.DocumentStore for LockedStore with fn read_text(self, path) {
  self.inner.read_text(path)
}

///|
impl @provider.DocumentStore for LockedStore with fn read_bytes(self, path) {
  self.inner.read_bytes(path)
}

///|
impl @provider.DocumentStore for LockedStore with fn write_text(
  self,
  path,
  text,
) {
  self.inner.write_text(path, text)
}

///|
impl @provider.DocumentStore for LockedStore with fn write_bytes(
  self,
  path,
  bytes,
) {
  self.inner.write_bytes(path, bytes)
}

///|
impl @provider.DocumentStore for LockedStore with fn delete(self, path) {
  self.inner.delete(path)
}

///|
impl @provider.DocumentStore for LockedStore with fn modified(self, path) {
  self.inner.modified(path)
}

///|
/// A host of extensions that loads no module. The tests here need a host only so that the
/// command looks at the file of an extension.
priv struct NoModules {}

///|
impl @extension.ExtensionHost for NoModules with fn load(_, _) {
  Unavailable(NoHost)
}

///|
/// A bundle of OKF 0.2 with a concept without a type, which is an error.
fn broken_bundle(folder : String) -> Array[(String, String)] {
  [
    ("\{folder}/index.md", "---\nokf_version: \"0.2\"\n---\n"),
    ("\{folder}/bad.md", "---\ntype: \"\"\n---\n"),
    ("\{folder}/other.md", "---\ntype: Note\n---\n"),
  ]
}

///|
fn error_findings(outcome : @command.Outcome) -> Array[String] {
  findings(outcome).filter(f => f.has_prefix("concept-missing-type"))
}

///|
async test "kb validate reads each path form of Windows" {
  for
    target in [
      "C:\\w\\docs", "C:/w/docs", "c:\\w\\docs", "\"C:\\w\\docs\"", "\\\\?\\C:\\w\\docs",
      "\\w\\docs", "docs", "docs\\", "..\\w\\docs", "docs.", "docs ",
    ] {
    let outcome = @command.execute(
      ["kb", "validate", target, "--format", "jsonl"],
      windows(),
    )
    assert_eq(outcome.exit.to_int(), 0, msg=target)
    assert_eq(summary(outcome).checked.to_int(), 3, msg=target)
    assert_eq(findings(outcome), ["link-broken /decisions/0001.md"], msg=target)
  }
  for target in ["docs\\decisions", "docs/decisions", "C:\\w\\docs\\decisions"] {
    let outcome = @command.execute(
      ["kb", "validate", target, "--format", "jsonl"],
      windows(),
    )
    assert_eq(summary(outcome).checked.to_int(), 2, msg=target)
  }
}

///|
async test "kb validate refuses the path forms that Windows cannot read" {
  let cases = [
    (
      "C:docs", "mission-control: the path 'C:docs' has a drive and no '\\' after it. Windows reads it from the current folder of drive C:, which the command cannot know. Give 'C:\\<folder>\\docs', or a path without a drive.",
    ),
    (
      "\\\\fileserver\\team\\kb", "mission-control: the kb commands do not read a network path yet: '\\\\fileserver\\team\\kb'. Map the share to a drive letter, or copy the files to a local folder.",
    ),
    (
      "\\\\?\\UNC\\fileserver\\team\\kb", "mission-control: the kb commands do not read a network path yet: '\\\\?\\UNC\\fileserver\\team\\kb'. Map the share to a drive letter, or copy the files to a local folder.",
    ),
    (
      "\\\\.\\x", "mission-control: '\\\\.\\x' is not a path of a file or a folder.",
    ),
  ]
  for case in cases {
    let (target, message) = case
    let outcome = @command.execute(["kb", "validate", target], windows())
    assert_eq(outcome.exit.to_int(), 2, msg=target)
    assert_eq(stderr(outcome), [message], msg=target)
    assert_eq(stdout(outcome), [], msg=target)
  }
}

///|
async test "a kb command in a folder of a network share stops with exit code 1" {
  let outcome = @command.execute(
    ["kb", "validate"],
    windows(working_dir="\\\\fileserver\\team\\kb"),
  )
  assert_eq(outcome.exit.to_int(), 1)
  assert_eq(stderr(outcome), [
    "mission-control: the kb commands do not read a network path yet: '\\\\fileserver\\team\\kb'. Map the share to a drive letter, or copy the files to a local folder.",
  ])
}

///|
async test "a name with a backslash on the command line on Linux is refused" {
  let files = decisions +
    [("w/notes/old/index.md", "---\nokf_version: \"0.3\"\n---\n")]
  let outcome = @command.execute(["kb", "validate", "notes\\old"], host(files~))
  assert_eq(outcome.exit.to_int(), 2)
  assert_eq(stderr(outcome), [
    "mission-control: the path 'notes\\old' has a name with '\\', which the kb commands cannot read.",
  ])
}

///|
async test "a bundle below a folder whose name starts with a dot" {
  let windows_files = decisions.map(file => {
    ("C:/Users/ana/.t3/x/\{file.0}", file.1)
  })
  for args in [["docs"], []] {
    let outcome = @command.execute(
      ["kb", "validate", "--format", "jsonl"] + args,
      windows(files=windows_files, working_dir="C:\\Users\\ana\\.t3\\x\\w"),
    )
    assert_eq(outcome.exit.to_int(), 0)
    assert_eq(summary(outcome).checked.to_int(), 3)
  }
  let linux_files = decisions.map(file => ("w/.t3/x/\{file.0}", file.1))
  for args in [["docs"], []] {
    let outcome = @command.execute(
      ["kb", "validate", "--format", "jsonl"] + args,
      { ..host(files=linux_files), working_dir: "/w/.t3/x/w", },
    )
    assert_eq(outcome.exit.to_int(), 0)
    assert_eq(summary(outcome).checked.to_int(), 3)
  }
  // A bundle below a dot folder below the search is not found.
  let hidden = decisions + broken_bundle("w/.cache/kb")
  let outcome = @command.execute(
    ["kb", "validate", "--format", "jsonl"],
    host(files=hidden),
  )
  assert_eq(summary(outcome).checked.to_int(), 3)
}

///|
async test "a bundle on another drive has the label of its drive, and reads back" {
  let files = on_c(decisions) +
    broken_bundle("D:/kb").filter(file => file.0 != "D:/kb/other.md")
  let outcome = @command.execute(
    ["kb", "validate", "D:\\kb", "--format", "jsonl"],
    windows(files~),
  )
  assert_eq(outcome.exit.to_int(), 1)
  let found = records(outcome).filter_map(record => {
    if record is Finding({ subject: Document(label, path), .. }) {
      Some("\{label} \{path}")
    } else {
      None
    }
  })
  // The error and the warning of `bad.md` both name it.
  assert_eq(found, ["D/kb /bad.md", "D/kb /bad.md"])
  let piped = stdout(outcome)
    .filter(line => line.contains("\"finding\""))
    .join("\n")
  let again = @command.execute(
    ["kb", "validate", "--stdin", "--format", "jsonl"],
    windows(files~, stdin=piped),
  )
  assert_eq(again.exit.to_int(), 1)
  assert_eq(summary(again).checked.to_int(), 1)
  assert_eq(error_findings(again), ["concept-missing-type /bad.md"])
}

///|
async test "two spellings of one bundle load it one time" {
  let files = on_c(decisions)
  let store = FoldingStore::new(files)
  let outcome = @command.execute(
    ["kb", "validate", "C:\\W\\Docs", "c:\\w\\docs", "--format", "jsonl"],
    windows_on(store, files~),
  )
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(findings(outcome), ["link-broken /decisions/0001.md"])
  assert_eq(summary(outcome).checked.to_int(), 3)
}

///|
async test "two spellings in two file targets validate both files" {
  let store = FoldingStore::new(on_c(broken_bundle("w/b")))
  let outcome = @command.execute(
    ["kb", "validate", "B\\other.md", "b\\bad.md", "--format", "jsonl"],
    windows_on(store),
  )
  assert_eq(outcome.exit.to_int(), 1)
  assert_eq(error_findings(outcome), ["concept-missing-type /bad.md"])
  assert_eq(summary(outcome).checked.to_int(), 2)
}

///|
async test "two spellings of one pack in kb.use load it one time" {
  let files = on_c(
    decisions +
    [
      (
        "w/mission-control.toml", "[kb]\nuse = [\"rules/house.yaml\", \"RULES\\\\HOUSE.YAML\"]\n",
      ),
      ("w/rules/house.yaml", owner_pack),
    ],
  )
  let validated = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    windows_on(FoldingStore::new(files)),
  )
  let found = findings(validated)
  assert_true(
    !found.iter().any(finding => finding.has_prefix("rule-override-refused")),
    msg=found.join(", "),
  )
  assert_true(found.contains("decision-needs-owner /decisions/0001.md"))
  let listed = @command.execute(
    ["kb", "rules", "list", "docs", "--format", "jsonl"],
    windows_on(FoldingStore::new(files)),
  )
  let sources = records(listed).filter_map(record => {
    if record is Rule(rule) && rule.name.to_string() == "decision-needs-owner" {
      Some(rule.source)
    } else {
      None
    }
  })
  assert_eq(sources, ["rules/house.yaml"])
}

///|
async test "two spellings of one pack on the command line check it one time" {
  let files = on_c(decisions + [("w/rules/house.yaml", owner_pack)])
  let outcome = @command.execute(
    ["kb", "rules", "check", "rules\\house.yaml", "RULES\\HOUSE.YAML"],
    windows_on(FoldingStore::new(files)),
  )
  assert_eq(outcome.exit.to_int(), 0)
  assert_true(
    stderr(outcome).contains("1 rule packs checked, 0 with problems"),
    msg=stderr(outcome).join("\n"),
  )
}

///|
async test "two spellings of one pack in kb.use test it one time" {
  let run = async fn(uses : String) {
    let files = on_c(
      decisions +
      fixture_files +
      [
        ("w/mission-control.toml", "[kb]\nuse = [\{uses}]\n"),
        ("w/rules/tested.yaml", tested_pack),
      ],
    )
    let outcome = @command.execute(
      ["kb", "rules", "test", "--format", "jsonl"],
      windows_on(FoldingStore::new(files)),
    )
    records(outcome).filter(record => record is Test(_)).length()
  }
  let once = run("\"rules/tested.yaml\"")
  assert_true(once > 0)
  assert_eq(run("\"rules/tested.yaml\", \"RULES/Tested.yaml\""), once)
}

///|
async test "a name with a dot at the end is the name without it" {
  let outcome = @command.execute(
    ["kb", "validate", "b", "b.", "--format", "jsonl"],
    windows(files=on_c(broken_bundle("w/b"))),
  )
  assert_eq(outcome.exit.to_int(), 1)
  assert_eq(error_findings(outcome), ["concept-missing-type /bad.md"])
}

///|
async test "a target longer than the limit of Windows names the limit" {
  let names = Array::makei(30, i => "folder\{i}")
  let folder = "w/" + names.join("/")
  let files = on_c(broken_bundle(folder))
  let target = "C:\\" + folder.replace_all(old="/", new="\\")
  assert_true(target.length() > 260)
  let outcome = @command.execute(["kb", "validate", target], windows(files~))
  assert_eq(outcome.exit.to_int(), 2)
  let message = stderr(outcome).join("\n")
  assert_true(message.contains("260"), msg=message)
  assert_true(message.contains("folder29"), msg=message)
  assert_false(message.contains("does not exist"), msg=message)
}

///|
async test "a long path that the system refuses keeps the reason of the system" {
  let names = Array::makei(27, i => "folder\{i}")
  let folder = "w/" + names.join("/")
  let target = "C:\\" + folder.replace_all(old="/", new="\\")
  assert_true(target.length() < 260)
  let locked = "locked-entry-with-a-long-name.md"
  assert_true(target.length() + 1 + locked.length() > 260)
  let store = LockedStore::{
    inner: memory(on_c(broken_bundle(folder))),
    folder: "C:/" + folder,
    locked,
  }
  let outcome = @command.execute(["kb", "validate", target], windows_on(store))
  assert_eq(outcome.exit.to_int(), 1)
  let message = stderr(outcome).join("\n")
  assert_true(message.contains(locked), msg=message)
  assert_true(message.has_suffix(": Access is denied."), msg=message)
  assert_false(message.contains("260"), msg=message)
}

///|
async test "an entry that the command cannot read is named in the message" {
  let store = LockedStore::{
    inner: memory(on_c(decisions)),
    folder: "C:/w/docs",
    locked: "locked.md",
  }
  let outcome = @command.execute(["kb", "validate", "docs"], windows_on(store))
  assert_eq(outcome.exit.to_int(), 1)
  assert_eq(stderr(outcome), [
    "mission-control: cannot read 'docs\\locked.md': Access is denied.",
  ])
  // An unreadable entry beside the folder of the target does not stop a walk.
  let beside = LockedStore::{
    inner: memory(on_c(decisions)),
    folder: "C:/w",
    locked: "pagefile.sys",
  }
  let outcome = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    windows_on(beside),
  )
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(summary(outcome).checked.to_int(), 3)
}

///|
async test "a finding has the path of the platform in the text form and / in a record" {
  let text = @command.execute(["kb", "validate", "docs"], windows())
  let lines = stdout(text)
  assert_true(
    lines.iter().any(line => line.has_prefix("docs\\decisions\\0001.md:")),
    msg=lines.join("\n"),
  )
  // The text output below the working folder differs from Linux only in `\`.
  let linux = stdout(
    @command.execute(["kb", "validate", "docs"], host(files=decisions)),
  )
  assert_eq(lines.map(line => line.replace_all(old="\\", new="/")), linux)
  // The JSONL records are the same on each system.
  let jsonl = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    windows(),
  )
  let linux_jsonl = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    host(files=decisions),
  )
  assert_eq(stdout(jsonl), stdout(linux_jsonl))
}

///|
async test "a rule record and a test record have the form of their output" {
  let files = on_c(
    decisions +
    fixture_files +
    [("w/rules/house.yaml", owner_pack), ("w/rules/tested.yaml", tested_pack)],
  )
  let text = @command.execute(
    ["kb", "rules", "list", "docs", "--use", "rules\\house.yaml"],
    windows(files~),
  )
  assert_eq(text.exit.to_int(), 0)
  assert_true(
    stdout(text).contains(
      "decision-needs-owner  error  rules\\house.yaml  (default)",
    ),
    msg=stdout(text).join("\n"),
  )
  let jsonl = @command.execute(
    [
      "kb", "rules", "list", "docs", "--use", "rules\\house.yaml", "--format", "jsonl",
    ],
    windows(files~),
  )
  let sources = records(jsonl).filter_map(record => {
    if record is Rule(rule) && rule.name.to_string() == "decision-needs-owner" {
      Some(rule.source)
    } else {
      None
    }
  })
  assert_eq(sources, ["rules/house.yaml"])
  let tested = @command.execute(
    ["kb", "rules", "test", "rules\\tested.yaml"],
    windows(files~),
  )
  assert_true(
    stdout(tested).contains("pass rules\\tested.yaml fixtures\\missing-owner"),
    msg=stdout(tested).join("\n"),
  )
  let tested_jsonl = @command.execute(
    ["kb", "rules", "test", "rules\\tested.yaml", "--format", "jsonl"],
    windows(files~),
  )
  let tests = records(tested_jsonl).filter_map(record => {
    if record is Test(test_record) {
      Some("\{test_record.pack} \{test_record.fixture}")
    } else {
      None
    }
  })
  assert_eq(tests, [
    "rules/tested.yaml fixtures/missing-owner", "rules/tested.yaml fixtures/missing-owner",
  ])
}

///|
async test "kb.use of a project file on Windows" {
  let files = on_c(
    decisions +
    [
      ("w/mission-control.toml", "[kb]\nuse = [\"rules/house.yaml\"]\n"),
      ("w/rules/house.yaml", owner_pack),
    ],
  )
  let outcome = @command.execute(
    ["kb", "rules", "list", "--format", "jsonl"],
    windows(files~, working_dir="C:\\w\\docs"),
  )
  assert_eq(outcome.exit.to_int(), 0)
  let sources = records(outcome).filter_map(record => {
    if record is Rule(rule) && rule.name.to_string() == "decision-needs-owner" {
      Some(rule.source)
    } else {
      None
    }
  })
  assert_eq(sources, ["C:/w/rules/house.yaml"])
  let validated = @command.execute(
    ["kb", "validate", "--format", "jsonl"],
    windows(files~, working_dir="C:\\w\\docs"),
  )
  assert_true(
    findings(validated).contains("decision-needs-owner /decisions/0001.md"),
  )
}

///|
/// The messages of the `config-invalid` findings of a run.
fn config_messages(outcome : @command.Outcome) -> Array[String] {
  records(outcome).filter_map(record => {
    if record is Finding(finding) &&
      finding.rule.to_string() == "config-invalid" {
      Some(finding.message)
    } else {
      None
    }
  })
}

///|
async test "a setting that is not a setting names its file below the working folder on Windows" {
  let files = on_c(
    decisions + [("w/mission-control.toml", "[kb]\nbogus = 1\n")],
  )
  let jsonl = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    windows(files~),
  )
  assert_eq(config_messages(jsonl), [
    "mission-control.toml: `kb.bogus` is not a setting",
  ])
  let text = @command.execute(["kb", "validate", "docs"], windows(files~))
  let lines = stdout(text) + stderr(text)
  assert_true(
    lines.iter().any(line => line.contains("mission-control.toml: `kb.bogus`")),
  )
  assert_true(lines.iter().all(line => !line.contains("C:/")))
}

///|
async test "a setting that is not a setting names its file below the working folder on Linux" {
  let files = decisions + [("w/mission-control.toml", "[kb]\nbogus = 1\n")]
  let jsonl = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    host(files~),
  )
  assert_eq(config_messages(jsonl), [
    "mission-control.toml: `kb.bogus` is not a setting",
  ])
}

///|
async test "a pack of kb.use from a parent folder is absolute in a record on Linux" {
  let files = decisions +
    [
      ("w/mission-control.toml", "[kb]\nuse = [\"rules/house.yaml\"]\n"),
      ("w/rules/house.yaml", owner_pack),
    ]
  let outcome = @command.execute(["kb", "rules", "list", "--format", "jsonl"], {
    ..host(files~),
    working_dir: "/w/docs",
  })
  assert_eq(outcome.exit.to_int(), 0)
  let sources = records(outcome).filter_map(record => {
    if record is Rule(rule) && rule.name.to_string() == "decision-needs-owner" {
      Some(rule.source)
    } else {
      None
    }
  })
  assert_eq(sources, ["/w/rules/house.yaml"])
}

///|
async test "a backslash in kb.use and in a fixture works on Linux" {
  let pack = tested_pack.replace_all(
    old="fixtures/missing-owner",
    new="fixtures\\missing-owner",
  )
  let files = decisions +
    fixture_files +
    [
      ("w/mission-control.yaml", "kb:\n  use: ['rules\\tested.yaml']\n"),
      ("w/rules/tested.yaml", pack),
    ]
  let outcome = @command.execute(
    ["kb", "rules", "test", "--format", "jsonl"],
    host(files~),
  )
  let tests = records(outcome).filter_map(record => {
    if record is Test(test_record) {
      Some(
        "\{test_record.pack} \{test_record.fixture} \{test_record.error is None}",
      )
    } else {
      None
    }
  })
  assert_eq(tests, [
    "rules/tested.yaml fixtures/missing-owner true", "rules/tested.yaml fixtures/missing-owner true",
  ])
}

///|
/// A pack whose rule asks the extension `team-checks`.
let extension_pack : String =
  #|pack: team-notes
  #|rules:
  #|  - name: decision-checked
  #|    severity: warn
  #|    select: { type: Decision }
  #|    extension: team-checks
  #|tests:
  #|  - fixture: ../docs
  #|    expect: []
  #|

///|
/// The files of a project that declares `team-checks` with the file `file`.
fn extension_project(root : String, file : String) -> Array[(String, String)] {
  decisions.map(item => (root + item.0[1:].to_owned(), item.1)) +
  [
    (
      "\{root}/mission-control.toml",
      "[kb]\nuse = [\"rules/notes.yaml\"]\n\n[kb.extensions.team-checks]\nfile = '\{file}'\n",
    ),
    ("\{root}/rules/notes.yaml", extension_pack),
  ]
}

///|
/// The `extension-unavailable` finding of a run, as its JSONL line.
fn unavailable_lines(outcome : @command.Outcome) -> Array[String] {
  stdout(outcome).filter(line => line.contains("extension-unavailable"))
}

///|
async test "the reason of an extension file outside the project names no folder of the host" {
  let permit = Map([("MISSION_CONTROL__EXTENSIONS__PROJECT", "allow")])
  let on_windows = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    windows(
      files=extension_project("C:/w", "../other/team-checks.wasm"),
      env_vars=permit,
      extension_host=Some(NoModules::{ }),
    ),
  )
  let on_linux = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    {
      ..host(files=extension_project("w", "../other/team-checks.wasm")),
      env_vars: permit,
      extension_host: Some(NoModules::{ }),
    },
  )
  let lines = unavailable_lines(on_windows)
  assert_eq(lines.length(), 1, msg=stdout(on_windows).join("\n"))
  assert_true(lines[0].contains("`../other/team-checks.wasm`"), msg=lines[0])
  assert_true(lines[0].contains("is outside the project folder"), msg=lines[0])
  assert_false(lines[0].contains("C:"), msg=lines[0])
  assert_eq(lines, unavailable_lines(on_linux))
}

///|
async test "the reason of an absent extension file has the form of the output" {
  let permit = Map([("MISSION_CONTROL__EXTENSIONS__PROJECT", "allow")])
  let on_windows = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    windows(
      files=extension_project("C:/w", "extensions/absent.wasm"),
      env_vars=permit,
      extension_host=Some(NoModules::{ }),
    ),
  )
  let on_linux = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    {
      ..host(files=extension_project("w", "extensions/absent.wasm")),
      env_vars: permit,
      extension_host: Some(NoModules::{ }),
    },
  )
  let lines = unavailable_lines(on_windows)
  assert_eq(lines.length(), 1, msg=stdout(on_windows).join("\n"))
  assert_true(
    lines[0].contains("the file `extensions/absent.wasm` is absent"),
    msg=lines[0],
  )
  assert_false(lines[0].contains("C:"), msg=lines[0])
  assert_eq(lines, unavailable_lines(on_linux))
  // The text form names the path of the platform.
  let text = @command.execute(
    ["kb", "validate", "docs"],
    windows(
      files=extension_project("C:/w", "extensions\\absent.wasm"),
      env_vars=permit,
      extension_host=Some(NoModules::{ }),
    ),
  )
  assert_true(
    stdout(text)
    .join("\n")
    .contains("the file `extensions\\absent.wasm` is absent"),
    msg=stdout(text).join("\n"),
  )
  // A `\` in the file of a declaration is a separator on Linux.
  let backslash = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    {
      ..host(files=extension_project("w", "extensions\\absent.wasm")),
      env_vars: permit,
      extension_host: Some(NoModules::{ }),
    },
  )
  assert_eq(unavailable_lines(backslash), lines)
}

///|
async test "the reason of a refused extension file has the form of the output" {
  let permit = Map([("MISSION_CONTROL__EXTENSIONS__PROJECT", "allow")])
  let files = extension_project("C:/w", "extensions/team-checks.wasm") +
    [("C:/w/extensions/team-checks.wasm/inner.txt", "x")]
  let jsonl = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    windows(files~, env_vars=permit, extension_host=Some(NoModules::{ })),
  )
  let lines = unavailable_lines(jsonl)
  assert_eq(lines.length(), 1, msg=stdout(jsonl).join("\n"))
  assert_true(
    lines[0].contains(
      "the path `extensions/team-checks.wasm` is a folder, not a regular file",
    ),
    msg=lines[0],
  )
  let text = @command.execute(
    ["kb", "validate", "docs"],
    windows(files~, env_vars=permit, extension_host=Some(NoModules::{ })),
  )
  assert_true(
    stdout(text)
    .join("\n")
    .contains(
      "the path `extensions\\team-checks.wasm` is a folder, not a regular file",
    ),
    msg=stdout(text).join("\n"),
  )
}

///|
async test "the extension file of a user declaration on Windows" {
  let env_vars = Map([("APPDATA", "C:\\Users\\ana\\AppData\\Roaming")])
  let files = on_c(decisions) +
    [
      (
        "C:/Users/ana/AppData/Roaming/mission-control/mission-control.toml", "[kb]\nuse = [\"C:/w/rules/notes.yaml\"]\n\n[kb.extensions.team-checks]\nfile = 'C:\\ext\\team-checks.wasm'\n",
      ),
      ("C:/w/rules/notes.yaml", extension_pack),
    ]
  let outcome = @command.execute(
    ["kb", "validate", "docs", "--format", "jsonl"],
    windows(files~, env_vars~, extension_host=Some(NoModules::{ })),
  )
  let lines = unavailable_lines(outcome)
  assert_eq(lines.length(), 1, msg=stdout(outcome).join("\n"))
  assert_true(
    lines[0].contains("the file `C:/ext/team-checks.wasm` is absent"),
    msg=lines[0],
  )
}

///|
async test "kb rules test reads the extension file of a project on Windows" {
  let permit = Map([("MISSION_CONTROL__EXTENSIONS__PROJECT", "allow")])
  let outcome = @command.execute(
    ["kb", "rules", "test", "rules\\notes.yaml", "--format", "jsonl"],
    windows(
      files=extension_project("C:/w", "extensions/absent.wasm"),
      env_vars=permit,
      extension_host=Some(NoModules::{ }),
    ),
  )
  let errors = records(outcome).filter_map(record => {
    if record is Test(test_record) {
      test_record.error
    } else {
      None
    }
  })
  assert_eq(errors.length(), 1, msg=stdout(outcome).join("\n"))
  assert_true(
    errors[0].contains("the file `extensions/absent.wasm` is absent"),
    msg=errors[0],
  )
}
