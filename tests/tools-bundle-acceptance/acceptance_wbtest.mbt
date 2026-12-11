///|
/// The two passes of a test run, kept local to each test and `BundleWorld` with no package-global
/// mutable state.
priv enum Pass {
  Record(Map[String, Inputs])
  Check(Map[String, Outcome])
}

///|
let lock_path = "openspec/extensions.lock.json"

///|
let factory_lock_path = ".config/factory.lock.json"

///|
let config_path = "openspec/config.yaml"

///|
let retired_script = "scripts/openspec-ext.mbtx"

///|
fn tool(version : String) -> @extension.Tool raise {
  @extension.Tool::Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version::Version(version),
  )
}

///|
fn engine_tool(version : String) -> @bundle.Tool raise {
  @bundle.Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version::Version(version),
  )
}

///|
fn mpath(text : String) -> @bundle.ManagedPath raise {
  @bundle.ManagedPath(text)
}

///|
fn schema(name : String) -> @extension.SchemaName raise {
  guard @extension.SchemaName::parse(name) is Some(schema) else {
    fail("unknown schema \{name}")
  }
  schema
}

///|
fn test_factory_layout() -> @bundle.LockLayout {
  @bundle.factory_layout([@bundle.SelectionRule("agents", ["claude", "codex"])])
}

///|
fn test_factory_bundle(selection : @bundle.Selection) -> @bundle.Bundle raise {
  let ids = selection.get("agents").unwrap_or([])
  let files = [
    @bundle.ManagedFile(
      mpath(".agents/skills/example/SKILL.md"),
      @utf8.encode("# Example\n"),
    ),
  ]
  if ids.contains("claude") {
    files.push(
      @bundle.ManagedFile(
        mpath(".claude/skills/example/SKILL.md"),
        @utf8.encode("# Claude wrapper\n"),
      ),
    )
  }
  @bundle.Bundle(Factory, files~, known=[
    mpath(".agents/skills/example/SKILL.md"),
    mpath(".claude/skills/example/SKILL.md"),
  ])
}

///|
fn split_agents(text : String) -> Array[String] {
  text.split(",").map(s => s.to_owned()).collect()
}

///|
/// A change of the repository before the action of a scenario.
#derive(Debug)
priv enum Prepare {
  Installed(String, String)
  FactoryInstalled(String, String)
  HandCopy(crlf~ : Bool)
  Append(String, String)
  Remove(String)
  Config(String)
  RemoveLock
  Lock(String)
  LockKey(String)
  FactoryLockKey(String)
  FactoryLockUnknown(String, String, String)
  LegacyLock
}

///|
/// The command of a scenario.
#derive(Debug)
priv enum Action {
  Install(String?, String)
  CheckSnapshot
  Setup(String)
  FactoryInstall(String, String)
  FactoryCheckSnapshot
  FactoryCheckBundle(String)
}

///|
#derive(Debug)
priv struct Inputs {
  prepare : Array[Prepare]
  action : Action
}

///|
/// What a scenario can see after its action.
priv struct Outcome {
  /// The output lines: the success line, the problems of a check or the refusal.
  lines : Array[String]
  /// Each file of the repository has the same bytes before and after the action.
  unchanged : Bool
  /// Each schema file that existed before the action has the same bytes after it.
  copy_kept : Bool
  lock : String?
  factory_lock : String?
  config : String?
  files : Map[String, String]
  /// The lines of a bundle check after the action, by the tool version of the action.
  bundle_check : String
  /// The lines of a factory bundle check after the action, by the tool version of the action.
  factory_bundle_check : String
}

///|
struct BundleWorld {
  pass : Pass
  prepare : Array[Prepare]
  mut outcome : Outcome?
}

///|
fn BundleWorld::recording(recorded : Map[String, Inputs]) -> BundleWorld {
  { pass: Record(recorded), prepare: [], outcome: None, }
}

///|
fn BundleWorld::checking(outcomes : Map[String, Outcome]) -> BundleWorld {
  { pass: Check(outcomes), prepare: [], outcome: None, }
}

///|
fn BundleWorld::act(self : BundleWorld, action : Action) -> Unit {
  let inputs = { prepare: self.prepare.copy(), action, }
  let key = @debug.to_string(inputs)
  match self.pass {
    Record(recorded) => recorded[key] = inputs
    Check(outcomes) => self.outcome = outcomes.get(key)
  }
}

///|
/// The outcome of the scenario in the check pass, and `None` in the record pass.
fn BundleWorld::result(self : BundleWorld) -> Outcome? raise {
  match (self.pass, self.outcome) {
    (Record(_), _) => None
    (Check(_), Some(outcome)) => Some(outcome)
    (Check(_), None) => fail("the scenario ran no command")
  }
}

///|
/// The file keys of a lock text, in the order of the lock.
fn lock_keys(lock : String?) -> Array[String] raise {
  guard lock is Some(text) &&
    @json.parse(text) is Object(fields) &&
    fields.get("files") is Some(Object(files)) else {
    fail("the repository has no lock with files")
  }
  files.keys().collect()
}

///|
fn lock_field(lock : String?, field : String) -> String raise {
  guard lock is Some(text) &&
    @json.parse(text) is Object(fields) &&
    fields.get(field) is Some(String(value)) else {
    fail("the lock has no \{field}")
  }
  value
}

///|
fn lock_agents(lock : String?) -> Array[String] raise {
  guard lock is Some(text) &&
    @json.parse(text) is Object(fields) &&
    fields.get("selection") is Some(Object(selection)) &&
    selection.get("agents") is Some(Array(items)) else {
    fail("the lock has no selection.agents")
  }
  items.map(item => {
    guard item is String(id) else { fail("non-string agent id") }
    id
  })
}

///|
impl @moonspec.World for BundleWorld with fn configure(self, setup) {
  setup.given0("an empty repository", () => ())
  setup.given2("a {string} install by tools version {string}", (
    name : String,
    version : String,
  ) => self.prepare.push(Installed(name, version)))
  setup.given2(
    "a test factory install with agents {string} by tools version {string}",
    (agents : String, version : String) => {
      self.prepare.push(FactoryInstalled(agents, version))
    },
  )
  setup.given0("the files of moonrockz-design.zip without a lock", () => {
    self.prepare.push(HandCopy(crlf=false))
  })
  setup.given0(
    "the files of moonrockz-design.zip with CRLF line endings and no lock",
    () => self.prepare.push(HandCopy(crlf=true)),
  )
  setup.given2("the user appends {string} to {string}", (
    text : String,
    path : String,
  ) => self.prepare.push(Append(text, path)))
  setup.given1("the user removes {string}", (path : String) => {
    self.prepare.push(Remove(path))
  })
  setup.given1("the config selects {string}", (name : String) => {
    self.prepare.push(Config(name))
  })
  setup.given0("the lock is removed", () => self.prepare.push(RemoveLock))
  setup.given1("the lock is {string}", (text : String) => {
    self.prepare.push(Lock(text))
  })
  setup.given1("the lock records the key {string}", (key : String) => {
    self.prepare.push(LockKey(key))
  })
  setup.given1("the factory lock records the key {string}", (key : String) => {
    self.prepare.push(FactoryLockKey(key))
  })
  setup.given3(
    "the factory lock adds selection key {string} with {string} and agent {string}",
    (key : String, value : String, agent : String) => {
      self.prepare.push(FactoryLockUnknown(key, value, agent))
    },
  )
  setup.given0(
    "a format 1 html-design lock that records the retired script, which is absent",
    () => self.prepare.push(LegacyLock),
  )
  setup.when2("the user installs {string} with tools version {string}", (
    name : String,
    version : String,
  ) => self.act(Install(Some(name), version)))
  setup.when1("the user installs with tools version {string}", (
    version : String,
  ) => self.act(Install(None, version)))
  setup.when0("the user checks the snapshot", () => self.act(CheckSnapshot))
  setup.when1("the user runs setup with OpenSpec {string}", (version : String) => {
    self.act(Setup(version))
  })
  setup.when2(
    "the user installs the test factory bundle with agents {string} and tools version {string}",
    (agents : String, version : String) => {
      self.act(FactoryInstall(agents, version))
    },
  )
  setup.when0("the user checks the factory snapshot", () => {
    self.act(FactoryCheckSnapshot)
  })
  setup.when1(
    "the user runs the factory bundle check with tools version {string}",
    (version : String) => self.act(FactoryCheckBundle(version)),
  )
  setup.then1("the output is {string}", (expected : String) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.lines.iter().join("; ")).to_equal(expected)
  })
  setup.then0("no file changes", () => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.unchanged).to_be_true()
  })
  setup.then0("the schema files keep their bytes", () => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.copy_kept).to_be_true()
  })
  setup.then2("the lock names {string} and tools version {string}", (
    name : String,
    version : String,
  ) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect([
      lock_field(outcome.lock, "extension"),
      lock_field(outcome.lock, "tool"),
      lock_field(outcome.lock, "version"),
    ]).to_equal([name, "moonrockz/mission-control-tools", version])
  })
  setup.then2(
    "the factory lock records agents {string} and tools version {string}",
    (agents : String, version : String) => {
      guard self.result() is Some(outcome) else { return }
      @expect.expect(lock_field(outcome.factory_lock, "bundle")).to_equal(
        "factory",
      )
      @expect.expect(lock_field(outcome.factory_lock, "version")).to_equal(
        version,
      )
      @expect.expect(lock_agents(outcome.factory_lock)).to_equal(
        split_agents(agents),
      )
    },
  )
  setup.then1("the file {string} exists", (path : String) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.files.contains(path)).to_be_true()
  })
  setup.then1("the file {string} is absent", (path : String) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.files.contains(path)).to_be_false()
  })
  setup.then1("the lock records the seven files of {string}", (name : String) => {
    guard self.result() is Some(outcome) else { return }
    let expected = @extension.schema_bundle(schema(name))
      .files()
      .map(file => file.path().text())
    @expect.expect(expected.length()).to_equal(7)
    @expect.expect(lock_keys(outcome.lock)).to_equal(expected)
  })
  setup.then1("the lock does not record {string}", (path : String) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(lock_keys(outcome.lock).contains(path)).to_be_false()
  })
  setup.then1("the config file selects {string}", (name : String) => {
    guard self.result() is Some(outcome) else { return }
    guard outcome.config is Some(config) else { fail("no config") }
    @expect.expect(config.has_prefix("schema: \{name}\n")).to_be_true()
  })
  setup.then1("the bundle check of the same tool version is {string}", (
    expected : String,
  ) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.bundle_check).to_equal(expected)
  })
  setup.then2("the factory bundle check of version {string} is {string}", (
    _version : String,
    expected : String,
  ) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.factory_bundle_check).to_equal(expected)
  })
}

///|
/// Each regular file under `root`, by its path relative to `root`. A link is the text `link`.
async fn snapshot(root : String) -> Map[String, String] {
  let files : Map[String, String] = Map([])
  async fn visit(relative : String) -> Unit {
    let folder = if relative == "" { root } else { "\{root}/\{relative}" }
    for name in @fs.readdir(folder, include_hidden=true, sort=true) {
      let path = if relative == "" { name } else { "\{relative}/\{name}" }
      match @fs.kind("\{root}/\{path}", follow_symlink=false) {
        Directory => visit(path)
        SymLink => files[path] = "link"
        _ => files[path] = @fs.read_file("\{root}/\{path}").text()
      }
    }
  }

  visit("")
  files
}

///|
async fn write_text(root : String, path : String, text : String) -> Unit {
  let full = "\{root}/\{path}"
  match full.rev_find("/") {
    Some(index) =>
      @fs.mkdir(full[:index].to_owned(), recursive=true, allow_exist=true)
    None => ()
  }
  @fs.write_file(full, text)
}

///|
async fn install_test_factory(
  repository : @extension.RepositoryPath,
  agents : String,
  version : String,
) -> @bundle.BundleName {
  let selection = @bundle.Selection::single("agents", split_agents(agents))
  let bundle = test_factory_bundle(selection)
  @host.install_bundle(
    repository,
    test_factory_layout(),
    engine_tool(version),
    choose=(_, _) => @host.Choice(bundle, selection~),
  )
}

///|
async fn check_test_factory(
  repository : @extension.RepositoryPath,
  level : @bundle.CheckLevel,
) -> Array[String] {
  let report = @host.check_bundle(
    repository,
    test_factory_layout(),
    bundle=selection => try! test_factory_bundle(selection),
    expected=Factory,
    level~,
  ) catch {
    error => return ["\{error}"]
  }
  match report.problems() {
    [] => ["OK"]
    problems =>
      problems.map(p => {
        let where_ = p.file_path().map(x => " " + x.text()).unwrap_or("")
        p.code() + where_
      })
  }
}

///|
async fn prepare(root : String, step : Prepare) -> Unit {
  let repository = @extension.RepositoryPath(root)
  match step {
    Installed(name, version) => {
      let _ = @host.install_schema(
        repository,
        tool(version),
        Some(schema(name)),
      )
    }
    FactoryInstalled(agents, version) => {
      let _ = install_test_factory(repository, agents, version)
    }
    HandCopy(crlf~) =>
      for file in @extension.schema_bundle(MoonrockzDesign).files() {
        let text = @utf8.decode_lossy(file.content())
        let copy = if crlf {
          text.replace_all(old="\n", new="\r\n")
        } else {
          text
        }
        write_text(root, file.path().text(), copy)
      }
    Append(text, path) => {
      let before = @fs.read_file("\{root}/\{path}").text()
      write_text(root, path, before + text + "\n")
    }
    Remove(path) => @fs.remove("\{root}/\{path}")
    Config(name) => write_text(root, config_path, "schema: \{name}\n")
    RemoveLock => @fs.remove("\{root}/\{lock_path}")
    Lock(text) => write_text(root, lock_path, text)
    LockKey(key) => {
      let text = @fs.read_file("\{root}/\{lock_path}").text()
      guard @json.parse(text) is Object(fields) &&
        fields.get("files") is Some(Object(files)) else {
        fail("the lock has no files object")
      }
      files.set(key, Json::string("0".repeat(64)))
      write_text(
        root,
        lock_path,
        Json::object(fields).stringify(indent=2) + "\n",
      )
    }
    FactoryLockKey(key) => {
      let text = @fs.read_file("\{root}/\{factory_lock_path}").text()
      guard @json.parse(text) is Object(fields) &&
        fields.get("files") is Some(Object(files)) else {
        fail("the factory lock has no files object")
      }
      files.set(key, Json::string("0".repeat(64)))
      write_text(
        root,
        factory_lock_path,
        Json::object(fields).stringify(indent=2) + "\n",
      )
    }
    FactoryLockUnknown(key, value, agent) => {
      let text = @fs.read_file("\{root}/\{factory_lock_path}").text()
      guard @json.parse(text) is Object(fields) &&
        fields.get("selection") is Some(Object(selection)) &&
        selection.get("agents") is Some(Array(agents)) else {
        fail("the factory lock has no selection.agents")
      }
      let next_agents = agents.copy()
      next_agents.push(Json::string(agent))
      selection.set("agents", Json::array(next_agents))
      selection.set(key, Json::array([Json::string(value)]))
      write_text(
        root,
        factory_lock_path,
        Json::object(fields).stringify(indent=2) + "\n",
      )
    }
    LegacyLock => {
      // The bundled script of format 1 installed html-design and its own script. The script is
      // gone, but the lock still records it.
      let _ = @host.install_schema(repository, tool("0.1.0"), Some(HtmlDesign))
      let hashes : Map[String, Json] = Map([])
      for file in @extension.files() {
        hashes[file.path()] = Json::string(
          @extension.digest(file.content()).text(),
        )
      }
      hashes[retired_script] = Json::string(
        @extension.digest("old script").text(),
      )
      let lock : Json = {
        "format": 1,
        "extension": "html-design",
        "module": "moonrockz/openspec-ext",
        "version": "0.1.0",
        "files": Json::object(hashes),
      }
      write_text(root, lock_path, lock.stringify(indent=2) + "\n")
    }
  }
}

///|
async fn check_lines(
  repository : @extension.RepositoryPath,
  level : @extension.CheckLevel,
) -> Array[String] {
  let report = @host.check_schema(repository, level) catch {
    error => return ["\{error}"]
  }
  match report.problems() {
    [] => ["\{report.schema().text()} snapshot: OK"]
    problems => problems.map(problem => problem.message())
  }
}

///|
async fn run(inputs : Inputs) -> Outcome {
  let root = @fs.tmpdir(prefix="tools-bundle-acceptance")
  defer @fs.rmdir(root, recursive=true)
  let repository = @extension.RepositoryPath(root)
  for step in inputs.prepare {
    prepare(root, step)
  }
  let before = snapshot(root)
  let (lines, version, is_factory) = match inputs.action {
    Install(option, version) => {
      let selected = match option {
        Some(name) => Some(schema(name))
        None => None
      }
      let lines = try {
        let installed = @host.install_schema(
          repository,
          tool(version),
          selected,
        )
        ["\{installed.text()}: OK"]
      } catch {
        error => ["\{error}"]
      }
      (lines, version, false)
    }
    CheckSnapshot => (check_lines(repository, Snapshot), "0.3.0", false)
    Setup(openspec) => {
      let arguments : Array[String] = []
      let lines = try {
        let checked = @host.setup_schema_with(repository, _ => Some(openspec), (
          _,
          _,
          _,
          given,
        ) => {
          arguments.push_iter(given.iter())
          0
        })
        [
          "\{checked.text()} snapshot: OK",
          "init " + arguments[1:].iter().join(" "),
        ]
      } catch {
        error => ["\{error}"]
      }
      (lines, "0.3.0", false)
    }
    FactoryInstall(agents, version) => {
      let lines = try {
        let installed = install_test_factory(repository, agents, version)
        ["\{installed.text()}: OK"]
      } catch {
        error => ["\{error}"]
      }
      (lines, version, true)
    }
    FactoryCheckSnapshot =>
      (check_test_factory(repository, SnapshotLevel), "0.3.0", true)
    FactoryCheckBundle(version) =>
      (
        check_test_factory(repository, BundleLevel(engine_tool(version))),
        version,
        true,
      )
  }
  let after = snapshot(root)
  let bundle_check = if is_factory {
    ""
  } else {
    check_lines(repository, Bundle(tool(version))).iter().join("; ")
  }
  let factory_bundle_check = if is_factory {
    check_test_factory(repository, BundleLevel(engine_tool(version)))
    .iter()
    .join("; ")
  } else {
    ""
  }
  let copy_kept = before
    .iter()
    .all(entry => {
      !entry.0.has_prefix("openspec/schemas/") ||
      after.get(entry.0) == Some(entry.1)
    })
  {
    lines,
    unchanged: before.to_array() == after.to_array(),
    copy_kept,
    lock: after.get(lock_path),
    factory_lock: after.get(factory_lock_path),
    config: after.get(config_path),
    files: after,
    bundle_check,
    factory_bundle_check,
  }
}

///|
async test "schema and factory bundle acceptance" {
  let options = @moonspec.RunOptions::RunOptions([
    @moonspec.FeatureSource::File(
      "tools-bundle-acceptance/features/schemas.feature",
    ),
    @moonspec.FeatureSource::File(
      "tools-bundle-acceptance/features/factory_layout.feature",
    ),
  ])
  let recorded : Map[String, Inputs] = Map([])
  @moonspec.run_or_fail(() => BundleWorld::recording(recorded), options)
  let outcomes : Map[String, Outcome] = Map([])
  for key, inputs in recorded {
    outcomes[key] = run(inputs)
  }
  @moonspec.run_or_fail(() => BundleWorld::checking(outcomes), options)
}
