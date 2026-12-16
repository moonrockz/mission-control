///|
/// The phase of the scenarios of the extensions. The steps are synchronous and the load of
/// the extensions is not, so the scenarios run two times, as the scenarios of the command do.
let load_phase : Ref[Phase] = Ref(Record)

///|
/// What a scenario gives the command before a run.
priv struct LoadInputs {
  /// The text files, with their absolute paths.
  texts : Array[(String, String)]
  /// The module files, with their absolute paths and their sizes.
  modules : Array[(String, Int64)]
  /// Each link, with the path of the file that it names.
  links : Array[(String, String)]
  env_vars : Array[(String, String)]
  has_host : Bool
  /// The extensions that each rule plan of the run uses.
  uses : Array[String]
  /// The number of rule plans.
  plans : Int32
  /// True when the scenario also runs the command `serve`.
  serves : Bool
}

///|
fn LoadInputs::key(self : LoadInputs) -> String {
  let parts = self.texts.map(f => f.0 + "\u{1}" + f.1)
  parts.push("\u{2}" + self.modules.map(f => "\{f.0}=\{f.1}").join("\u{4}"))
  parts.push("\u{3}" + self.links.map(f => "\{f.0}=\{f.1}").join("\u{4}"))
  parts.push("\u{6}" + self.env_vars.map(e => e.0 + "=" + e.1).join("\u{4}"))
  parts.push(
    "\u{7}\{self.has_host} \{self.plans} \{self.serves} " +
    self.uses.join("\u{4}"),
  )
  parts.join("\u{5}")
}

///|
/// What a run gave.
priv struct LoadOutcome {
  /// For each rule plan, each used extension with `loaded` or the reason that it is
  /// unavailable.
  states : Array[Array[(String, String)]]
  /// The message of each finding of the rule plans about an extension.
  findings : Array[String]
  /// The number of reads of each file, by its absolute path.
  reads : Map[String, Int32]
  /// The number of times that the command listed each folder, by its absolute path.
  lists : Map[String, Int32]
  /// Each module that the host got: its size, its memory limit, its deadline and its digest.
  modules : Array[(Int32, Int32, Int32, String?)]
  /// The reply of the call port of each rule plan, which is the number of its load.
  replies : Array[Int32]
  warnings : Array[String]
  /// What each server that the command started got: the permit, and `program` for the
  /// extension host of the program, `none` for no host and `other` for a different host.
  served : Array[(String, String)]
  /// Each warning that the command `serve` wrote on standard error.
  serve_warnings : Array[String]
}

///|
let load_recorded : Map[String, LoadInputs] = Map([])

///|
let load_outcomes : Map[String, LoadOutcome] = Map([])

///|
/// The files of a scenario, with a count of each read of a file and of each list of a folder.
priv struct CountingStore {
  inner : &@provider.DocumentStore
  reads : Map[String, Int32]
  lists : Map[String, Int32]
}

///|
fn CountingStore::count(self : CountingStore, path : @okf.StorePath) -> Unit {
  let key = "/" + path.to_string()
  self.reads[key] = self.reads.get(key).unwrap_or(0) + 1
}

///|
impl @provider.DocumentStore for CountingStore with fn list(self, dir) {
  let key = "/" + dir.to_string()
  self.lists[key] = self.lists.get(key).unwrap_or(0) + 1
  self.inner.list(dir)
}

///|
impl @provider.DocumentStore for CountingStore with fn read_text(self, path) {
  self.count(path)
  self.inner.read_text(path)
}

///|
impl @provider.DocumentStore for CountingStore with fn read_bytes(self, path) {
  self.count(path)
  self.inner.read_bytes(path)
}

///|
impl @provider.DocumentStore for CountingStore with fn write_text(
  self,
  path,
  text,
) {
  self.inner.write_text(path, text)
}

///|
impl @provider.DocumentStore for CountingStore with fn write_bytes(
  self,
  path,
  bytes,
) {
  self.inner.write_bytes(path, bytes)
}

///|
impl @provider.DocumentStore for CountingStore with fn delete(self, path) {
  self.inner.delete(path)
}

///|
impl @provider.DocumentStore for CountingStore with fn modified(self, path) {
  self.inner.modified(path)
}

///|
/// The configuration files of a scenario. It gives the kind and the size of a module file
/// without a read of its content, as the files of a real machine do.
priv struct ProbingFiles {
  files : @settings.StoreFiles
  sizes : Map[String, Int64]
}

///|
impl @settings.ConfigFiles for ProbingFiles with fn read(self, path) {
  self.files.read(path)
}

///|
impl @settings.ConfigFiles for ProbingFiles with fn list(self, dir) {
  self.files.list(dir)
}

///|
impl @settings.ConfigFiles for ProbingFiles with fn probe(self, path) {
  match self.sizes.get(path.to_string()) {
    Some(size) => Some((Regular, size))
    None => self.files.probe(path)
  }
}

///|
/// A call port that replies with the number of its load. For the exports `classify_v1` and
/// `check_v1` it is the guest of the module that the host got: see `classifier_guest_reply`
/// and `check_guest_reply`.
priv struct NumberedPort {
  number : Int32
  /// The text of the module file, which names the guest.
  guest : String
  /// The number of the classifier requests of this port.
  mut classified : Int32
  /// The classifier requests of each port of the host, in the order of the calls.
  requests : Array[String]
  /// The number of the check requests of this port.
  mut checked : Int32
  /// The check requests of each port of the host, in the order of the calls.
  check_requests : Array[String]
}

///|
impl @extension.ExtensionPort for NumberedPort with fn call(
  self,
  export_name,
  request,
) {
  if export_name.as_str() == "check_v1" {
    let text = @utf8.decode_lossy(request)
    let earlier = self.checked
    self.checked += 1
    self.check_requests.push(text)
    return @utf8.encode(check_guest_reply(self.guest, earlier, text))
  }
  guard export_name.as_str() == "classify_v1" else {
    return Bytes::makei(1, _ => self.number.to_byte())
  }
  let text = @utf8.decode_lossy(request)
  let earlier = self.classified
  self.classified += 1
  self.requests.push(text)
  @utf8.encode(classifier_guest_reply(self.guest, earlier, text))
}

///|
impl @extension.ExtensionPort for NumberedPort with fn stop_reason(_) {
  None
}

///|
/// A host that keeps each module that it gets and loads each one.
priv struct CountingHost {
  modules : Array[@extension.ExtensionModule]
  /// The classifier requests of each call port, in the order of the calls.
  requests : Array[String]
  /// The check requests of each call port, in the order of the calls.
  check_requests : Array[String]
}

///|
fn CountingHost::new() -> CountingHost {
  { modules: [], requests: [], check_requests: [], }
}

///|
impl @extension.ExtensionHost for CountingHost with fn load(self, module_) {
  self.modules.push(module_)
  Loaded(NumberedPort::{
    number: self.modules.length(),
    guest: @utf8.decode_lossy(module_.bytes),
    classified: 0,
    requests: self.requests,
    checked: 0,
    check_requests: self.check_requests,
  })
}

///|
/// The content of a module file in the store. A file of many bytes has only its first bytes
/// there: the checks of the size use the size that the files give, and a scenario that
/// refuses a file does not read it.
fn module_content(size : Int64) -> String {
  let length = if size > 16L { 16 } else { size.to_int() }
  String::make(length, 'x')
}

///|
/// Runs the command for one scenario: the load of the extensions, and then the merge of each
/// rule plan with the source of the run.
async fn run_load(inputs : LoadInputs) -> LoadOutcome {
  let memory = @memory.MemoryStore()
  let known : Array[String] = []
  for file in inputs.texts {
    memory.put(@okf.StorePath(file.0[1:].to_owned()), file.1)
    known.push(file.0)
  }
  let sizes : Map[String, Int64] = Map([])
  for file in inputs.modules {
    memory.put(@okf.StorePath(file.0[1:].to_owned()), module_content(file.1))
    sizes[file.0] = file.1
    known.push(file.0)
  }
  let links : Map[String, String] = Map::from_array(inputs.links)
  let exists = (path : String) => {
    links.contains(path) ||
    known.iter().any(file => file == path || file.has_prefix(path + "/"))
  }
  let store = CountingStore::{ inner: memory, reads: Map([]), lists: Map([]), }
  let host_double = CountingHost::new()
  let extension_host : &@extension.ExtensionHost? = if inputs.has_host {
    Some(host_double)
  } else {
    None
  }
  let env_vars : Map[String, String] = Map::from_array(inputs.env_vars)
  let written : Array[String] = []
  let launcher = AcceptanceLauncher::{
    issue_fixture: None,
    setup_fixture: None,
    device_io: None,
    github_session: None,
    linked_account: None,
    files: Map([]),
    folders: Map([]),
    env_vars: ReadOnlyArray::from_array(inputs.env_vars),
    runs: None,
    products: None,
    workflows_unavailable: None,
    server_version: None,
    server_workflow_version: None,
    intent_replies: [],
    served: [],
  }
  let host : @command.Host = {
    store,
    config_files: ProbingFiles::{ files: @settings.StoreFiles(memory), sizes, },
    working_dir: "/w",
    env_vars,
    platform: Some(Linux),
    read_stdin: fn() { "" },
    read_stdin_line: None,
    clock: @okf.FixedClock(@okf.Instant::of_millis(0L)),
    launcher,
    desktop_app: (_, _) => {
      raise @desktop.ProviderError::Failed("This suite has no desktop app.")
    },
    log: (_, work) => (work(@logging.null_logger()), NoSteps),
    real_folder: fn(folder) noraise { folder },
    // A link has the real path of its file, and a path that is absent has none.
    real_folder_strict: fn(folder) noraise {
      let path = folder.to_string()
      match links.get(path) {
        Some(target) =>
          Some(@core.FolderPath::FolderPath(target, Linux)) catch {
            _ => None
          }
        None => if exists(path) { Some(folder) } else { None }
      }
    },
    write: fn(line) noraise { if line is Stderr(text) { written.push(text) } },
    stderr_is_terminal: false,
    extension_host,
    workspace_files: @command.MemoryFiles::new(),
    repo_setup: @command.NoopRepoSetupHost::{ },
  }
  let names = inputs.uses.map(name => @extension.ExtensionName(name))
  let run = @command.load_extensions(host, names)
  let place = @settings.SearchPlace(env_vars~, platform=Some(Linux)).in_folder(
    "/w",
  )
  let states = []
  let findings = []
  let replies = []
  let bundle = @okf.BundleLabel::BundleLabel("notes")
  for _ in 0..<inputs.plans {
    let plan = @packs.RulePlan::merge(
      [],
      @packs.PolicyLayer(),
      [],
      extensions=run.source(),
      extension_uses=names.map(name => @packs.ExtensionUse(name, PolicyRoot)),
    )
    states.push(
      plan
      .extensions()
      .iter()
      .map(extension => {
        let state = match extension.availability() {
          Available => "loaded"
          other => other.describe()
        }
        ("\{extension.name}", state)
      })
      .collect(),
    )
    for problem in plan.unusable_extensions() {
      findings.push(problem.message())
    }
    for name in names {
      if plan.call_extension(
          name,
          PolicyRoot,
          bundle,
          @extension.ExportName::outline(),
          b"",
        )
        is Replied(reply) {
        replies.push(reply[0].to_int())
      }
    }
  }
  let modules = host_double.modules.map(module_ => {
    (
      module_.bytes.length(),
      module_.limits.memory().mebibytes(),
      module_.limits.deadline().milliseconds(),
      module_.digest.map(digest => digest.as_str()),
    )
  })
  let served = []
  if inputs.serves {
    // The launcher of the suite starts no server. It keeps what the command gives it.
    ignore(@command.execute(["serve"], host))
    for pair in launcher.served {
      let (permit, given) = pair
      let permit_text = match permit {
        Allow => "allow"
        Deny => "deny"
      }
      let host_text = match given {
        None => "none"
        Some(given_host) => {
          // A load through the host of the server reaches the host of the program.
          let before = host_double.modules.length()
          ignore(
            given_host.load(
              @extension.ExtensionModule(@extension.ExtensionName("probe"), b""),
            ),
          )
          if host_double.modules.length() == before + 1 {
            "program"
          } else {
            "other"
          }
        }
      }
      served.push((permit_text, host_text))
    }
  }
  {
    states,
    findings,
    reads: store.reads,
    lists: store.lists,
    modules,
    replies,
    warnings: run.warnings.iter().map(p => place.format_problem(p)).collect(),
    served,
    serve_warnings: written.filter(line => line.has_prefix("Warning: ")),
  }
}

///|
/// The state of a scenario of the extensions.
struct LoadWorld {
  texts : Array[(String, String)]
  modules : Array[(String, Int64)]
  links : Array[(String, String)]
  env_vars : Array[(String, String)]
  mut has_host : Bool
  mut outcome : LoadOutcome?
  /// The names of the scenarios that ran.
  ran : Array[String]
}

///|
fn LoadWorld::LoadWorld(ran : Array[String]) -> LoadWorld {
  {
    texts: [],
    modules: [],
    links: [],
    env_vars: [],
    has_host: true,
    outcome: None,
    ran,
  }
}

///|
/// The outcome of the run in the check pass, and `None` in the record pass.
fn LoadWorld::result(self : LoadWorld) -> LoadOutcome? raise {
  match (load_phase.val, self.outcome) {
    (Record, _) => None
    (Check, Some(outcome)) => Some(outcome)
    (Check, None) => fail("the scenario ran no command")
  }
}

///|
fn LoadWorld::run(
  self : LoadWorld,
  uses : Array[String],
  plans : Int32,
  serves~ : Bool = false,
) -> Unit {
  let inputs : LoadInputs = {
    texts: self.texts.copy(),
    modules: self.modules.copy(),
    links: self.links.copy(),
    env_vars: self.env_vars.copy(),
    has_host: self.has_host,
    uses,
    plans,
    serves,
  }
  let key = inputs.key()
  match load_phase.val {
    Record => load_recorded[key] = inputs
    Check => self.outcome = load_outcomes.get(key)
  }
}

///|
/// The state of an extension in each rule plan of the run. The plans agree in each scenario.
fn LoadOutcome::state(self : LoadOutcome, name : String) -> String raise {
  let found = []
  for plan in self.states {
    for pair in plan {
      if pair.0 == name && !found.contains(pair.1) {
        found.push(pair.1)
      }
    }
  }
  guard found is [state] else {
    let states = found.join(" | ")
    fail("the rule plans give `\{name}` the states \{states}")
  }
  state
}

///|
impl @moonspec.World for LoadWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => self.ran.push(ctx.scenario().scenario_name))
  setup.given2("the user {string} with the home folder {string}", (
    _name : String,
    home : String,
  ) => self.env_vars.push(("HOME", home)))
  setup.given2("the configuration file {string}:", (
    path : String,
    doc : @moonspec.DocString,
  ) => self.texts.push((path, doc.content + "\n")))
  setup.given2("the module file {string} of {int} bytes", (
    path : String,
    size : Int32,
  ) => self.modules.push((path, size.to_int64())))
  setup.given1("the path {string} is a folder", (path : String) => {
    self.texts.push((path + "/readme.txt", "A folder.\n"))
  })
  setup.given2("the path {string} is a link to {string}", (
    path : String,
    target : String,
  ) => self.links.push((path, target)))
  setup.given2("the environment variable {string} is {string}", (
    name : String,
    value : String,
  ) => self.env_vars.push((name, value)))
  setup.given0("the machine gives the permit for the extensions of a project", () => {
    self.env_vars.push(("MISSION_CONTROL__EXTENSIONS__PROJECT", "allow"))
  })
  setup.given0("the program has no extension host", () => self.has_host = false)
  setup.when1("a run uses the extension {string}", (name : String) => {
    self.run([name], 1)
  })
  setup.when2(
    "the rule plans of {int} bundles each use the extension {string}",
    (plans : Int32, name : String) => self.run([name], plans),
  )
  setup.when0("the user runs the command serve", () => {
    self.run([], 0, serves=true)
  })
  setup.then1("the server gets the permit {string}", (permit : String) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.served.map(pair => pair.0)).to_equal([permit])
  })
  setup.then0("the server gets the extension host of the program", () => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.served.map(pair => pair.1)).to_equal(["program"])
  })
  setup.then0("the server gets no extension host", () => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.served.map(pair => pair.1)).to_equal(["none"])
  })
  setup.then1("the extension {string} is loaded", (name : String) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.state(name), label=name).to_equal("loaded")
  })
  setup.then2("the extension {string} is unavailable because {string}", (
    name : String,
    reason : String,
  ) => {
    guard self.result() is Some(outcome) else { return }
    let state = outcome.state(name)
    @expect.expect(state.contains(reason), label=state).to_equal(true)
    // The rule plan reports it one time, with the name and the reason.
    let finding = "the extension `\{name}` is unavailable: \{state}"
    @expect.expect(outcome.findings, label=name).to_equal([finding])
  })
  setup.then2("the reason of {string} names {string}", (
    name : String,
    text : String,
  ) => {
    guard self.result() is Some(outcome) else { return }
    let state = outcome.state(name)
    @expect.expect(state.contains(text), label=state).to_equal(true)
  })
  setup.then2("the command reads the file {string} {int} times", (
    path : String,
    times : Int32,
  ) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.reads.get(path).unwrap_or(0), label=path).to_equal(
      times,
    )
  })
  setup.then2("the command lists the folder {string} {int} times", (
    path : String,
    times : Int32,
  ) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.lists.get(path).unwrap_or(0), label=path).to_equal(
      times,
    )
  })
  setup.then1("the host loads {int} modules", (count : Int32) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.modules.length()).to_equal(count)
  })
  setup.then3(
    "the host gets a module of {int} bytes with {int} MiB of memory and a deadline of {int} milliseconds",
    (size : Int32, memory : Int32, deadline : Int32) => {
      guard self.result() is Some(outcome) else { return }
      @expect.expect(
        outcome.modules.map(module_ => (module_.0, module_.1, module_.2)),
      ).to_equal([(size, memory, deadline)])
    },
  )
  setup.then1("the host gets the digest {string}", (digest : String) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.modules.map(module_ => module_.3)).to_equal([
      Some(digest),
    ])
  })
  setup.then0("the command prints no warning", () => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.warnings).to_equal([])
  })
  setup.then1("the command warns {string}", (text : String) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(
      outcome.warnings.iter().any(warning => warning.contains(text)),
      label=outcome.warnings.join(" | "),
    ).to_equal(true)
  })
  setup.then1("the command serve warns {string}", (text : String) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(
      outcome.serve_warnings.iter().any(warning => warning.contains(text)),
      label=outcome.serve_warnings.join(" | "),
    ).to_equal(true)
  })
  setup.then0("the command serve prints no warning", () => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(outcome.serve_warnings).to_equal([])
  })
  setup.then1("the rule plans have no finding about {string}", (name : String) => {
    guard self.result() is Some(outcome) else { return }
    @expect.expect(
      outcome.findings.filter(finding => finding.contains("`\{name}`")),
    ).to_equal([])
  })
  setup.then0("each rule plan has its own call port", () => {
    guard self.result() is Some(outcome) else { return }
    // A call port replies with the number of its load, so each reply is of a different port.
    let distinct = []
    for reply in outcome.replies {
      if !distinct.contains(reply) {
        distinct.push(reply)
      }
    }
    @expect.expect_all(s => {
      s.expect(outcome.replies.length()).to_equal(outcome.states.length())
      s.expect(distinct.length()).to_equal(outcome.states.length())
    })
  })
}

///|
let extension_scenarios : Array[String] = [
  "Cloned repository without the permit", "Permit of the user file", "Permit of the environment",
  "Trusted declaration without the permit", "Wrong value of the permit", "Repository that gives the permit to itself",
  "Permit in the local override file", "Program without a host", "Extension without a declaration",
  "File outside the project", "File outside the project that is absent", "Folder link out of the project with an absent file",
  "Link to a file outside the project", "Absolute path in a project file", "File outside the project in the local override file",
  "Project file that changes the file of a user declaration", "Absolute path in the user file",
  "Relative path in a configuration file of the config directory", "File that is too large",
  "File with the largest size", "File that is absent", "File of a trusted declaration that is absent",
  "Folder in place of a file", "Declaration that nothing uses", "Extension that two bundles use",
  "Server of the native form with the permit of the environment", "Server of the wasm form",
  "Server with the permit of the user file", "Server in a repository that gives the permit to itself",
  "Server with a wrong value of the permit", "Server on a machine with a correct permit",
]

///|
async test "the command loads the extensions of a run" {
  let options = @moonspec.RunOptions::RunOptions([
    @moonspec.FeatureSource::File("cli-acceptance/features/extensions.feature"),
  ])
  // The first pass records the runs, the test does them, and the second pass checks them.
  load_phase.val = Record
  let recorded_names = []
  @moonspec.run_or_fail(() => LoadWorld::LoadWorld(recorded_names), options)
  assert_eq(recorded_names, extension_scenarios)
  assert_eq(load_recorded.length(), extension_scenarios.length())
  for key, inputs in load_recorded {
    load_outcomes[key] = run_load(inputs)
  }
  load_phase.val = Check
  let checked_names = []
  @moonspec.run_or_fail(() => LoadWorld::LoadWorld(checked_names), options)
  assert_eq(checked_names, extension_scenarios)
}
