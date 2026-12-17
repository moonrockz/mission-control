///|
/// The phase of a run of the scenarios. Steps run synchronously, and the
/// command core is async, so the suite runs the scenarios two times: the first
/// pass records each command and its inputs, the async test runs them, and the
/// second pass checks the outcomes.
priv enum Phase {
  Record
  Check
}

///|
let phase : Ref[Phase] = Ref(Record)

///|
/// The outcomes of the recorded commands, by the text of their inputs.
let outcomes : Map[String, @command.Outcome] = Map([])

///|
/// What a recorded command did besides its output.
priv struct Effects {
  /// The number of reads of each file through the document store, by its absolute path.
  reads : Map[String, Int32]
  /// The number of modules that the extension host of the program got.
  loads : Int32
  /// The classifier requests that the call ports of the host got, in the order of the calls.
  requests : Array[String]
  /// The check requests that the call ports of the host got, in the order of the calls.
  check_requests : Array[String]
}

///|
/// The effects of the recorded commands, by the text of their inputs.
let effects : Map[String, Effects] = Map([])

///|
/// The inputs of a command, recorded in the first pass.
priv struct Inputs {
  files : Array[(String, String)]
  folders : Array[String]
  env_vars : Array[(String, String)]
  stdin : String
  /// The reply of the server to `list_runs`, as JSON text.
  runs : String?
  /// Optional override reply of the server to `list_products`, as JSON text.
  products : String?
  /// Optional override reason making workflow server commands return Unavailable.
  workflows_unavailable : String?
  /// Optional override contract version returned by `app_info`.
  server_version : String?
  /// Optional override workflow_contract_version returned by `app_info`
  /// (`None` = default current version, `Some("none")` = omitted, `Some("1")` = 1).
  server_workflow_version : String?
  /// Optional override replies for intent sync server commands (`(command_name, json)`).
  intent_replies : Array[(String, String)]
  /// The time of the clock, in milliseconds since 1970.
  now : Int64
  args : Array[String]
  /// The machine of the command.
  machine : Machine
}

///|
/// The machine that a command runs on: its system, its working folder, and how its folders
/// read names.
priv struct Machine {
  windows : Bool
  /// The working folder, in the form of the system.
  working : String
  /// True when the folders ignore the case of letters, as the folders of Windows do.
  folding : Bool
  /// The path of an entry that the machine lists but cannot read, in the form of the system.
  locked : String?
}

///|
/// A machine of Linux that works in `/w`.
fn Machine::linux() -> Machine {
  { windows: false, working: "/w", folding: false, locked: None, }
}

///|
fn Machine::key(self : Machine) -> String {
  "\{self.windows} \{self.working} \{self.folding} \{self.locked.unwrap_or("")}"
}

///|
/// The store path of a path of a scenario on the machine. A path that starts with `w/` is
/// in the working folder; a path with a drive or a root is absolute.
fn Machine::store_text(self : Machine, path : String) -> String {
  let slashed = path.replace_all(old="\\", new="/")
  match slashed.strip_prefix("w/") {
    Some(rest) => {
      let working = self.working.replace_all(old="\\", new="/")
      let base = match working.strip_prefix("/") {
        Some(tail) => tail.to_owned()
        None => working
      }
      if base == "" {
        rest.to_owned()
      } else {
        "\{base}/\{rest}"
      }
    }
    None =>
      match slashed.strip_prefix("/") {
        Some(rest) => rest.to_owned()
        None => slashed
      }
  }
}

///|
let recorded : Map[String, Inputs] = Map([])

///|
fn Inputs::key(self : Inputs) -> String {
  let parts = self.files.map(f => f.0 + "\u{1}" + f.1)
  parts.push("\u{6}" + self.folders.join("\u{4}"))
  parts.push("\u{7}" + self.env_vars.map(e => e.0 + "=" + e.1).join("\u{4}"))
  parts.push("\u{2}" + self.stdin)
  parts.push("\u{8}" + self.runs.unwrap_or("") + "\u{4}" + self.now.to_string())
  parts.push("\u{9}" + self.products.unwrap_or(""))
  parts.push(
    "\u{10}" +
    self.workflows_unavailable.unwrap_or("") +
    "\u{4}" +
    self.server_version.unwrap_or("") +
    "\u{4}" +
    self.server_workflow_version.unwrap_or("") +
    "\u{4}" +
    self.intent_replies.map(p => p.0 + "=" + p.1).join("\u{1}"),
  )
  parts.push("\u{3}" + self.args.join("\u{4}"))
  parts.push("\u{a}" + self.machine.key())
  parts.join("\u{5}")
}

///|
/// The scenario state of the CLI acceptance suite. Each scenario owns its World.
struct CliWorld {
  files : Array[(String, String)]
  folders : Array[String]
  env_vars : Array[(String, String)]
  mut stdin : String
  mut runs : String?
  mut products : String?
  mut workflows_unavailable : String?
  mut server_version : String?
  mut server_workflow_version : String?
  intent_replies : Array[(String, String)]
  mut now : Int64
  mut outcome : @command.Outcome?
  /// The outcome of the run before the last run of the scenario.
  mut previous : @command.Outcome?
  mut effects : Effects?
  mut machine : Machine
}

///|
fn CliWorld::CliWorld() -> CliWorld {
  {
    files: [],
    folders: [],
    env_vars: [],
    stdin: "",
    runs: None,
    products: None,
    workflows_unavailable: None,
    server_version: None,
    server_workflow_version: None,
    intent_replies: [],
    now: 0L,
    outcome: None,
    previous: None,
    effects: None,
    machine: Machine::linux(),
  }
}

///|
/// The effects of the command in the check pass; `None` in the record pass.
fn CliWorld::side_effects(self : CliWorld) -> Effects? raise {
  match (phase.val, self.effects) {
    (Record, _) => None
    (Check, Some(found)) => Some(found)
    (Check, None) => fail("the scenario ran no command")
  }
}

///|
/// The outcome of the command in the check pass; `None` in the record pass.
fn CliWorld::result(self : CliWorld) -> @command.Outcome? raise {
  match (phase.val, self.outcome) {
    (Record, _) => None
    (Check, Some(o)) => Some(o)
    (Check, None) => fail("the scenario ran no command")
  }
}

///|
/// In-memory launcher backed by the scenario's files and folders so `workspace
/// sources` runs the real 4-target config loader and source composer in memory.
struct AcceptanceLauncher {
  issue_fixture : IssueFixture?
  setup_fixture : SetupFixture?
  device_io : DeviceIO?
  github_session : @command.GitHubSession?
  linked_account : @app.PersonalAccount?
  files : Map[String, String]
  folders : Map[String, Bool]
  env_vars : ReadOnlyArray[(String, String)]
  runs : String?
  products : String?
  workflows_unavailable : String?
  server_version : String?
  server_workflow_version : String?
  intent_replies : ReadOnlyArray[(String, String)]
  /// What each `serve` gave to the server: the permit and the extension host.
  served : Array[(@core.ProjectExtensions, &@extension.ExtensionHost?)]
}

///|
fn[T] AcceptanceLauncher::run_inquiry(
  self : AcceptanceLauncher,
  inquiry : @core.Inquiry[T],
) -> T {
  let mut step = inquiry
  for _ in 0..<4096 {
    match step {
      Done(value) => return value
      Look(path, next) => {
        let key = path.to_string()
        let looked : @core.Looked = if self.folders.contains(key) {
          Folder
        } else if self.files.contains(key) {
          File
        } else {
          Missing
        }
        step = next(looked)
      }
      Names(dir, next) => {
        let dir_str = dir.to_string()
        let prefix = if dir_str == "/" { "/" } else { dir_str + "/" }
        let entries : Array[String] = []
        fn add_from(p : String) {
          guard p.has_prefix(prefix) else { return }
          let rest = p[prefix.length():].to_owned()
          let name = match rest.find("/") {
            Some(at) => rest[:at].to_owned()
            None => rest
          }
          if !name.is_empty() && !entries.contains(name) {
            entries.push(name)
          }
        }
        for p, _ in self.folders {
          add_from(p)
        }
        for p, _ in self.files {
          add_from(p)
        }
        step = next(
          if entries.is_empty() {
            Missing
          } else {
            Entries(ReadOnlyArray::from_array(entries))
          },
        )
      }
      ReadFile(path, next) | ReadFileUpTo(path, _, next) =>
        step = next(
          match self.files.get(path.to_string()) {
            Some(text) => Found(text)
            None => Missing
          },
        )
      RealPath(path, next) => {
        let key = path.to_string()
        step = next(
          if self.folders.contains(key) || self.files.contains(key) {
            Resolved(path)
          } else {
            Missing
          },
        )
      }
      Run(_, next) => step = next(NotInstalled)
    }
  }
  panic()
}

///|
fn acceptance_project() -> (@app.Project, @app.WorkspaceSet, @core.FolderPath) {
  let root = @core.FolderPath::FolderPath("/w", Linux) catch { _ => panic() }
  let proj_id = @core.project_id_of(Folder(root))
  let ws_id = @core.workspace_id_of(root)
  let proj : @app.Project = {
    id: proj_id,
    title: @app.ProjectTitle("acceptance") catch {
      _ => panic()
    },
    caption: None,
    name: "w",
    registration: None,
    demo: false,
    parent: None,
    backend: @app.BackendId::folder(),
    path: "/w",
    folder: Present,
    added: @app.UnixMillis(1000L) catch {
      _ => panic()
    },
    opened: None,
  }
  let ws : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("payments") catch {
      _ => panic()
    },
    path: "/w",
    backend: @app.BackendId::folder(),
    folder: Present,
    position: Unversioned,
    opened: None,
  }
  let set = @app.WorkspaceSet([ws], default_id=ws.id) catch { _ => panic() }
  (proj, set, root)
}

///|
let no_launcher : @command.LaunchFailure = NotReachable(
  "This suite has no server.",
)

///|
impl @command.Launcher for AcceptanceLauncher with fn start(_, name, _, late~) {
  ignore(late)
  {
    instance: name,
    version: @contracts.version(),
    port: @core.Port(3090) catch {
      _ => panic()
    },
  }
}

///|
impl @command.Launcher for AcceptanceLauncher with fn start_desktop(
  _,
  _,
  folder~,
  late~,
) {
  ignore((folder, late))
  raise no_launcher
}

///|
impl @command.Launcher for AcceptanceLauncher with fn running(_, _) {
  raise no_launcher
}

///|
impl @command.Launcher for AcceptanceLauncher with fn link(_, _, _, _) {
  raise no_launcher
}

///|

///|
fn AcceptanceLauncher::workflow_files(
  self : AcceptanceLauncher,
) -> @core.WorkflowFiles {
  let settings_text = self.files.get("/w/.mission-control/workflow.toml")
  let config_entries : Array[(String, String)] = []
  if self.files.get("/w/mission-control.toml") is Some(text) {
    config_entries.push(("mission-control.toml", text))
  }
  let policy = @core.parse_committed_project_workflow_policy(config_entries[:])
  let ws_packs : Array[@core.WorkflowPackFile] = []
  let prefix = "/w/.mission-control/workflows/"
  let paths : Array[String] = []
  for p, _ in self.files {
    if p.has_prefix(prefix) && p.has_suffix(".yaml") {
      paths.push(p)
    }
  }
  paths.sort()
  for p in paths {
    if self.files.get(p) is Some(text) {
      let rel = p["/w/".length():].to_owned()
      ws_packs.push(PackText(path=rel, text~))
    }
  }
  {
    settings_text,
    policy,
    policy_packs: [],
    workspace_packs: ReadOnlyArray::from_array(ws_packs),
    folder_file_count: None,
  }
}

///|
impl @command.Launcher for AcceptanceLauncher with fn github(self, _) {
  guard self.github_session is Some(session) else {
    raise Refused("No GitHub fixture.")
  }
  session
}

///|
impl @command.Launcher for AcceptanceLauncher with fn call(
  self,
  _,
  name,
  request,
) {
  let (proj, set, root) = acceptance_project()
  let ws = set.default_workspace()
  match (name, request) {
    ("issue_plan", _) if self.issue_fixture is Some(f) => f.call(request)
    ("list_workspace_work", _) if self.issue_fixture is Some(f) =>
      f.assignments(ws.id)
    ("claude_preferences", _) if self.issue_fixture is Some(f) =>
      f.preferences_call(request)
    ("guided_setup" | "setup_assist", _) if self.setup_fixture is Some(f) =>
      f.call(name, request)
    ("guided_setup", _) if self.github_session is Some(_) => {
      let report : @app.SetupReport = {
        associations: @app.AssociationCatalog::empty(),
        data: {
          ..@app.SetupData::empty(),
          persona: Some("engineer"),
          account: self.linked_account,
        },
        first_use: false,
        verified: None,
        creation: None,
        project: None,
        workspace: None,
        notice: None,
        overviews: [],
        catalog: [],
        repo_setup: None,
        factory_preview: None,
        discovery: "",
      }
      ToJson::to_json(report)
    }
    ("app_info", _) => {
      let version = match self.server_version {
        Some(raw) =>
          @contracts.Version::Version(raw) catch {
            _ => @contracts.version()
          }
        None => @contracts.version()
      }
      let workflow_contract_version : Int32? = match
        self.server_workflow_version {
        None => Some(@app.workflow_contract_version)
        Some("none") => None
        Some(raw) =>
          match (@json.parse(raw) catch { _ => Json::null() }) {
            Number(n, ..) => Some(n.to_int())
            _ => Some(0)
          }
      }
      let info : @app.AppInfo = {
        instance: @app.InstanceName("default") catch {
          _ => panic()
        },
        version,
        workflow_contract_version,
      }
      info.to_json()
    }
    ("list_projects", _) => ToJson::to_json([proj])
    ("list_workspaces", String(id)) if id == proj.id.to_string() =>
      @app.ProjectWorkspaces::Populated(set).to_json()
    ("list_workspace_sources", { "workspace": String(ws_id), .. }) if ws_id ==
      ws.id.to_string() => {
      let host_env : @core.HostEnv = {
        platform: Linux,
        system_config_dir: None,
        user_config_dir: None,
        env_vars: self.env_vars,
      }
      let cfg = self.run_inquiry(
        @core.load_workspace_mounts(Some(ws.id), Some(root), host_env),
      )
      let composed = self.run_inquiry(
        @core.compose_workspace_sources(
          ws.id,
          root,
          @core.default_source_adapters(),
          @core.default_mount_providers(),
          cfg.mounts,
          cfg.source_problems(),
        ),
      )
      composed.to_wire().to_json()
    }
    ("list_runs", String(id)) if id == proj.id.to_string() =>
      match self.runs {
        Some(text) => @json.parse(text) catch { _ => panic() }
        None => raise Refused("the scenario has no runs")
      }
    ("list_products", { "workspace": String(ws_id), .. }) if ws_id ==
      ws.id.to_string() =>
      match self.products {
        Some(text) => @json.parse(text) catch { _ => panic() }
        None => {
          let host_env : @core.HostEnv = {
            platform: Linux,
            system_config_dir: None,
            user_config_dir: None,
            env_vars: self.env_vars,
          }
          let cfg = self.run_inquiry(
            @core.load_workspace_mounts(Some(ws.id), Some(root), host_env),
          )
          let composed = self.run_inquiry(
            @core.compose_workspace_sources(
              ws.id,
              root,
              @core.default_source_adapters(),
              @core.default_mount_providers(),
              cfg.mounts,
              cfg.source_problems(),
            ),
          )
          self
          .run_inquiry(@core.inspect_workspace_products(ws.id, root, composed))
          .to_json()
        }
      }
    ("list_workflows", { "workspace": String(ws_id), .. }) if ws_id ==
      ws.id.to_string() =>
      match self.workflows_unavailable {
        Some(reason) =>
          @app.WorkspaceWorkflows::Unavailable(workspace=ws.id, reason~).to_json()
        None =>
          @core.list_workspace_workflows(ws.id, self.workflow_files()).to_json()
      }
    ("show_workflow", json) => {
      let req : @app.ShowWorkflowRequest = @json.from_json(json) catch {
        _ => raise Refused("bad show_workflow request")
      }
      guard req.workspace.workspace == ws.id else {
        raise Refused("unknown workspace")
      }
      match self.workflows_unavailable {
        Some(reason) =>
          @app.WorkflowDetailReply::Unavailable(workspace=ws.id, reason~).to_json()
        None =>
          @core.show_workspace_workflow(ws.id, req.name, self.workflow_files()).to_json()
      }
    }
    ("validate_workflows", { "workspace": String(ws_id), .. }) if ws_id ==
      ws.id.to_string() =>
      match self.workflows_unavailable {
        Some(reason) =>
          @app.WorkflowValidationReply::Unavailable(workspace=ws.id, reason~).to_json()
        None =>
          @core.validate_workspace_workflows(ws.id, self.workflow_files()).to_json()
      }
    ("inspect_effective_workflow", json) => {
      let req : @app.InspectWorkflowRequest = @json.from_json(json) catch {
        _ => raise Refused("bad inspect_effective_workflow request")
      }
      guard req.workspace.workspace == ws.id else {
        raise Refused("unknown workspace")
      }
      match self.workflows_unavailable {
        Some(reason) =>
          @app.EffectiveWorkflowReply::Unavailable(workspace=ws.id, reason~).to_json()
        None =>
          @core.inspect_workspace_effective_workflow(
            ws.id,
            req.preset,
            self.workflow_files(),
          ).to_json()
      }
    }
    (cmd_name, _) if self.intent_replies.iter().any(p => p.0 == cmd_name) => {
      guard self.intent_replies.iter().find_first(p => p.0 == cmd_name)
        is Some((_, raw)) else {
        raise Refused("missing intent reply")
      }
      let expanded = raw.replace_all(old="$WS_ID", new=ws.id.to_string())
      @json.parse(expanded) catch {
        _ => panic()
      }
    }
    _ => raise Refused("unknown call")
  }
}

///|
impl @command.Launcher for AcceptanceLauncher with fn stop(_, _) {
  raise no_launcher
}

///|
impl @command.Launcher for AcceptanceLauncher with fn post_tool_json(_, _, _, _) {
  raise no_launcher
}

///|
impl @command.Launcher for AcceptanceLauncher with fn post_hosted_tool_json(
  _,
  server_url~,
  token~,
  path~,
  body~,
) {
  ignore((server_url, token, path, body))
  raise no_launcher
}

///|
impl @command.Launcher for AcceptanceLauncher with fn stream_agent_session(
  _,
  _,
  session_id~,
  after~,
  turn_id~,
  on_event~,
) {
  ignore((session_id, after, turn_id, on_event))
  raise no_launcher
}

///|
impl @command.Launcher for AcceptanceLauncher with fn probe_agent_providers(
  _,
  _,
) {
  [
    {
      id: "claude",
      display_name: "Claude Code",
      availability: Available(version="2.1.339"),
      declared_capabilities: {
        stream_granularity: TokenDeltas,
        can_resume: true,
        structured_output: true,
        allowed_mutations: [ReadOnly, WorkspaceWrite],
      },
      effective_allowed_mutations: [ReadOnly, WorkspaceWrite],
      is_default: false,
      models: [],
      default_efforts: [],
      is_preferred: false,
    },
  ]
}

///|
impl @command.Launcher for AcceptanceLauncher with fn serve(
  self,
  _,
  _,
  ready~,
  permit~,
  extension_host~,
) {
  ignore(ready)
  self.served.push((permit, extension_host))
  raise no_launcher
}

///|
impl @command.Launcher for AcceptanceLauncher with fn open_browser(self, url) {
  if self.device_io is Some(io) {
    io.opened.push(url)
    return io.browser
  }
  NotOpened("this suite has no browser")
}

///|
impl @command.Launcher for AcceptanceLauncher with fn code(_, _, _) {
  raise no_launcher
}

///|
impl @command.Launcher for AcceptanceLauncher with fn copy_to_clipboard(
  self,
  text,
) {
  if self.device_io is Some(io) {
    io.writes.push(text)
    return io.clipboard
  }
  Skipped("this suite has no clipboard")
}

///|
/// A host over an in-memory file system, working in `/w`. The second value counts each read
/// of a file through the document store, and the third value is the extension host of the
/// program, which keeps each module that it gets.
fn host_of(
  inputs : Inputs,
  issue_fixture? : IssueFixture,
  setup_fixture? : SetupFixture,
  device_io? : DeviceIO,
  github_session? : @command.GitHubSession,
  linked_account? : @app.PersonalAccount,
) -> (@command.Host, CountingStore, CountingHost) {
  let machine = inputs.machine
  let store = @memory.MemoryStore()
  let double = MachineDouble::new(store, machine)
  let counting = CountingStore::{
    inner: double,
    reads: Map([]),
    lists: Map([]),
  }
  let extension_host = CountingHost::new()
  let file_map : Map[String, String] = Map([])
  let folder_map : Map[String, Bool] = Map([("/w", true)])
  for given in inputs.files {
    let file = (double.stored(machine.store_text(given.0)), given.1)
    store.put(@okf.StorePath(file.0) catch { _ => panic() }, file.1)
    let abs = "/" + file.0
    file_map[abs] = file.1
    // Register every ancestor directory of the file so in-memory folder probes
    // (`Look` / `RealPath`) observe nested bundle folders like `/w/kb/billing`.
    let parts = file.0.split("/").collect()
    let mut acc = ""
    for i in 0..<(parts.length() - 1) {
      acc = acc + "/" + parts[i].to_owned()
      folder_map[acc] = true
    }
  }
  for folder in inputs.folders {
    folder_map[folder] = true
  }
  // The inquiries of the core read the same files as the document store.
  let workspace_files = @command.MemoryFiles::new()
  for given in inputs.files {
    let text = machine.store_text(given.0)
    let (native, platform) : (String, @core.Platform) = if machine.windows {
      (text.replace_all(old="/", new="\\"), Windows)
    } else {
      ("/" + text, Linux)
    }
    let path = @core.FolderPath(native, platform) catch { _ => continue }
    workspace_files.add_file(path, given.1)
  }
  let env_map : Map[String, String] = Map([])
  for pair in inputs.env_vars {
    env_map[pair.0] = pair.1
  }
  let stdin = inputs.stdin
  let host : @command.Host = {
    store: counting,
    config_files: @settings.StoreFiles(double),
    working_dir: machine.working,
    env_vars: env_map,
    platform: if machine.windows {
      Some(Windows)
    } else {
      Some(Linux)
    },
    read_stdin: fn() { stdin },
    read_stdin_line: None,
    clock: @okf.FixedClock(@okf.Instant::of_millis(inputs.now)),
    launcher: AcceptanceLauncher::{
      issue_fixture,
      setup_fixture,
      device_io,
      github_session,
      linked_account,
      files: file_map,
      folders: folder_map,
      env_vars: ReadOnlyArray::from_array(inputs.env_vars),
      runs: inputs.runs,
      products: inputs.products,
      workflows_unavailable: inputs.workflows_unavailable,
      server_version: inputs.server_version,
      server_workflow_version: inputs.server_workflow_version,
      intent_replies: ReadOnlyArray::from_array(inputs.intent_replies),
      served: [],
    },
    desktop_app: (_, _) => {
      raise @desktop.ProviderError::Failed("This suite has no desktop app.")
    },
    log: (_, work) => (work(@logging.null_logger()), NoSteps),
    real_folder: fn(folder) noraise { folder },
    real_folder_strict: fn(folder) noraise { Some(folder) },
    write: fn(_) noraise {  },
    stderr_is_terminal: false,
    extension_host: Some(extension_host),
    workspace_files,
    repo_setup: @command.NoopRepoSetupHost::{ },
  }
  (host, counting, extension_host)
}

///|
/// Runs every recorded command.
async fn run_recorded() -> Unit {
  for key, inputs in recorded {
    let (host, store, extension_host) = host_of(inputs)
    outcomes[key] = @command.execute(inputs.args, host)
    effects[key] = {
      reads: store.reads,
      loads: extension_host.modules.length(),
      requests: extension_host.requests,
      check_requests: extension_host.check_requests,
    }
  }
}

///|
fn stdout_lines(o : @command.Outcome) -> Array[String] {
  o.lines.filter_map(l => if l is Stdout(t) { Some(t) } else { None })
}

///|
fn stderr_text(o : @command.Outcome) -> String {
  o.lines
  .filter_map(l => if l is Stderr(t) { Some(t) } else { None })
  .join("\n")
}

///|
fn records_of(o : @command.Outcome) -> Array[@output.Record] raise {
  stdout_lines(o).map(l => @output.Line::parse(l).record())
}

///|
fn items(text : String) -> Array[String] {
  if text.trim(chars=" ").length() == 0 {
    []
  } else {
    text.split(",").map(s => s.trim(chars=" ").to_owned()).collect()
  }
}

///|
impl @moonspec.World for CliWorld with fn configure(self, setup) {
  configure_steps(self, setup)
  configure_classifier_steps(self, setup)
  configure_check_steps(self, setup)
  configure_rule_test_steps(self, setup)
  configure_windows_steps(self, setup)
}
