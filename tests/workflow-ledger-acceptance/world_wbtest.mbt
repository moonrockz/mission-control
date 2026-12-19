///|
priv struct RealServerLauncher {
  server : @server.RunningServer
}

///|
fn RealServerLauncher::info(self : RealServerLauncher) -> @command.ServerInfo {
  {
    instance: self.server.instance(),
    port: self.server.port(),
    version: self.server.version(),
  }
}

///|
impl @command.Launcher for RealServerLauncher with fn start(
  self,
  _name,
  _port,
  late~,
) {
  ignore(late)
  self.info()
}

///|
impl @command.Launcher for RealServerLauncher with fn start_desktop(
  self,
  _name,
  folder~,
  late~,
) {
  ignore((folder, late))
  self.info()
}

///|
impl @command.Launcher for RealServerLauncher with fn running(self, _base) {
  ignore(self)
  []
}

///|
impl @command.Launcher for RealServerLauncher with fn link(
  self,
  _server,
  _surface,
  _project,
) {
  self.server.address()
}

///|
impl @command.Launcher for RealServerLauncher with fn call(
  self,
  _server,
  name,
  request,
) {
  self.server.call_json(name, request) catch {
    @server.ServerCallError::Refused(msg) => raise @command.Refused(msg)
    @server.ServerCallError::UnsupportedCommand(msg) =>
      raise @command.UnsupportedCommand(msg)
    err => raise @command.NotReachable(@debug.to_string(err))
  }
}

///|
impl @command.Launcher for RealServerLauncher with fn stop(self, _) {
  ignore(self)
  @command.StopOutcome::WasStopped
}

///|
impl @command.Launcher for RealServerLauncher with fn post_tool_json(_, _, _, _) {
  raise NotReachable("no tool")
}

///|
impl @command.Launcher for RealServerLauncher with fn post_hosted_tool_json(
  _,
  server_url~,
  token~,
  path~,
  body~,
) {
  ignore((server_url, token, path, body))
  raise NotReachable("no hosted tool")
}

///|
impl @command.Launcher for RealServerLauncher with fn serve(
  self,
  _,
  _,
  ready~,
  permit~,
  extension_host~,
) {
  ignore((self, ready, permit, extension_host))
}

///|
impl @command.Launcher for RealServerLauncher with fn open_browser(self, _) {
  ignore(self)
  @command.BrowserOutcome::Opened
}

///|
impl @command.Launcher for RealServerLauncher with fn code(self, _, _) {
  ignore(self)
  {
    code: @core.AccessCode("1234-5678") catch {
      _ => panic()
    },
    expires_in_seconds: 60,
  }
}

///|
impl @command.Launcher for RealServerLauncher with fn copy_to_clipboard(self, _) {
  ignore(self)
  @command.ClipboardOutcome::Copied
}

///|
impl @command.Launcher for RealServerLauncher with fn probe_agent_providers(
  self,
  _,
) {
  ignore(self)
  []
}

///|
impl @command.Launcher for RealServerLauncher with fn stream_agent_session(
  self,
  _,
  session_id~,
  after~,
  turn_id~,
  on_event~,
) {
  ignore((self, session_id, after, turn_id, on_event))
}

///|
fn config_platform_of(platform : @core.Platform) -> @config.Platform {
  match platform {
    Linux => Linux
    MacOs => MacOs
    Windows => Windows
  }
}

///|
priv struct LedgerEnv {
  temp_root : @core.FolderPath
  platform : @core.Platform
  project_root : @core.FolderPath
  home_root : @core.FolderPath
  instance : @core.InstanceFolder
  server : @server.RunningServer
  git_env : Map[String, String]
  mut project_id : @app.ProjectId?
  mut has_git : Bool
  mut initial_git_refs : String
  mut origin_dir : @core.FolderPath?
  mut initial_factory_sha : String
  mut initial_main_sha : String
  mut initial_issues_content : String
  mut saved_preview_digest : String
  mut saved_repair_id : String
  mut saved_repair_confirm_cmd : String
  mut saved_archive_id : String
  mut saved_summary_digest : String
  mut saved_decision_fact_id : String
  /// The file with the links after a scenario changed it.
  mut private_links : String
  mut last_outcome : @command.Outcome?
  mut last_work : @app.MilestoneWork?
  mut last_change : (
    @app.ChangeMilestoneWorkRequest,
    @app.ChangeMilestoneWorkReply,
  )?
  mut last_result : @app.RecordMilestoneResultReply?
}

///|
async fn with_ledger_env(run : async (LedgerEnv) -> Unit) -> Unit {
  let platform = @server.machine_platform()
  let temp_root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-workflow-ledger-")),
    platform,
  )
  defer @server.remove_tree(temp_root)
  let project_root = temp_root.join_tree(@app.TreePath("search-project"))
  @fs.mkdir(project_root.to_string(), recursive=true, allow_exist=true)
  let home_root = temp_root.join_tree(@app.TreePath("home"))
  let instance = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": home_root.to_string(),
  }).instance(@app.InstanceName::dev())
  let git_env : Map[String, String] = Map([
    ("GIT_CONFIG_NOSYSTEM", "1"),
    ("GIT_ATTR_NOSYSTEM", "1"),
    ("GIT_CONFIG_GLOBAL", temp_root.child("empty-gitconfig").to_string()),
  ])
  let ready = @aqueue.Queue(kind=Unbounded)
  @async.with_task_group(group => {
    let serving = group.spawn(no_wait=true, () => {
      @server.serve(
        { folder: instance, port: Free, version: @contracts.version(), },
        running => ignore(ready.try_put(running) catch { _ => false }),
        reads=group,
      )
    })
    let server = ready.get()
    run({
      temp_root,
      platform,
      project_root,
      home_root,
      instance,
      server,
      git_env,
      project_id: None,
      has_git: false,
      initial_git_refs: "",
      origin_dir: None,
      initial_factory_sha: "",
      initial_main_sha: "",
      initial_issues_content: "",
      saved_preview_digest: "",
      saved_repair_id: "",
      saved_repair_confirm_cmd: "",
      saved_archive_id: "",
      saved_summary_digest: "",
      saved_decision_fact_id: "",
      private_links: "",
      last_outcome: None,
      last_work: None,
      last_change: None,
      last_result: None,
    })
    server.stop()
    serving.wait()
  })
}

///|
async fn LedgerEnv::git_in(
  self : LedgerEnv,
  dir : @core.FolderPath,
  args : Array[String],
) -> String {
  let env : Map[String, String] = Map([])
  for k, v in self.git_env {
    env[k] = v
  }
  env["GIT_AUTHOR_DATE"] = "@1765700000 +0000"
  env["GIT_COMMITTER_DATE"] = "@1765700000 +0000"
  env["GIT_TERMINAL_PROMPT"] = "0"
  let argv : Array[String] = []
  for setting in @core.isolated_git_settings() {
    argv.push("-c")
    argv.push("\{setting.name}=\{setting.value}")
  }
  for a in args {
    argv.push(a)
  }
  let (code, out, err) = @process.collect_output(
    "git",
    argv,
    extra_env=env,
    cwd=dir.to_string(),
    no_console_window=true,
  )
  guard code == 0 else {
    let joined = args.join(" ")
    fail("git \{joined} failed (\{code}): \{err.text()}")
  }
  out.text()
}

///|
async fn LedgerEnv::git(self : LedgerEnv, args : Array[String]) -> String {
  self.git_in(self.project_root, args)
}

///|
async fn LedgerEnv::write_file(
  self : LedgerEnv,
  rel : String,
  content : String,
) -> Unit {
  let file = self.project_root.join_tree(@app.TreePath(rel))
  guard file.parent() is Some(parent) else {
    fail("expected parent dir for \{rel}")
  }
  @fs.mkdir(parent.to_string(), recursive=true, allow_exist=true)
  @fs.write_file(
    file.to_string(),
    @utf8.encode(content),
    create_mode=CreateOrTruncate,
  )
}

///|
async fn LedgerEnv::setup_project_without_git(self : LedgerEnv) -> Unit {
  let added = self.server.call(@app.add_project, {
    path: self.project_root.to_string(),
    title: Some(@app.ProjectTitle("Search Project")),
    caption: None,
  })
  self.project_id = Some(added.project.id)
  self.has_git = false
}

///|
async fn LedgerEnv::setup_git_project_with_lifecycle(self : LedgerEnv) -> Unit {
  ignore(self.git(["init", "--quiet", "--initial-branch=main"]))
  for setting in @core.isolated_git_settings() {
    ignore(self.git(["config", setting.name, setting.value]))
  }
  self.write_file(
    ".mission-control/workflow.toml", "[workflow]\npreset = \"product-lifecycle-v1\"\n",
  )
  ignore(self.git(["add", "."]))
  ignore(self.git(["commit", "--quiet", "-m", "chore: init workspace"]))
  self.initial_git_refs = self.git(["show-ref"])
  self.has_git = true
  let added = self.server.call(@app.add_project, {
    path: self.project_root.to_string(),
    title: Some(@app.ProjectTitle("Search Project")),
    caption: None,
  })
  self.project_id = Some(added.project.id)
}

///|
async fn LedgerEnv::setup_git_project_with_origin_and_journal(
  self : LedgerEnv,
) -> Unit {
  let origin_dir = self.temp_root.child("origin.git")
  let seed_dir = self.temp_root.child("seed-repo")
  @fs.mkdir(origin_dir.to_string(), recursive=true, allow_exist=true)
  @fs.mkdir(seed_dir.to_string(), recursive=true, allow_exist=true)
  ignore(self.git_in(origin_dir, ["init", "--bare", "--initial-branch=main"]))
  ignore(self.git_in(seed_dir, ["init", "--quiet", "--initial-branch=main"]))
  @fs.mkdir(
    seed_dir.child(".mission-control").to_string(),
    recursive=true,
    allow_exist=true,
  )
  @fs.mkdir(
    seed_dir.child(".beads").to_string(),
    recursive=true,
    allow_exist=true,
  )
  let issues_seed = "{\"id\":\"moonbase-demo-1\",\"status\":\"open\"}\n"
  @fs.write_file(
    seed_dir.child(".mission-control").child("workflow.toml").to_string(),
    @utf8.encode("[workflow]\npreset = \"product-lifecycle-v1\"\n"),
    create_mode=CreateOrTruncate,
  )
  @fs.write_file(
    seed_dir.child("mission-control.toml").to_string(),
    @utf8.encode(
      "[workflow_ledger]\nenabled = true\nbranch = \"workflow-ledger\"\n",
    ),
    create_mode=CreateOrTruncate,
  )
  @fs.write_file(
    seed_dir.child(".beads").child("issues.jsonl").to_string(),
    @utf8.encode(issues_seed),
    create_mode=CreateOrTruncate,
  )
  ignore(self.git_in(seed_dir, ["add", "."]))
  ignore(self.git_in(seed_dir, ["commit", "--quiet", "-m", "chore: init"]))
  ignore(
    self.git_in(seed_dir, ["remote", "add", "origin", origin_dir.to_string()]),
  )
  ignore(self.git_in(seed_dir, ["push", "-u", "origin", "main"]))
  self.initial_main_sha = self
    .git_in(origin_dir, ["rev-parse", "refs/heads/main"])
    .trim()
    .to_owned()

  // Seed `factory-ledger` orphan branch on origin.
  ignore(self.git_in(seed_dir, ["checkout", "--orphan", "factory-ledger"]))
  ignore(self.git_in(seed_dir, ["rm", "-rf", "."]))
  @fs.write_file(
    seed_dir.child("situation.json").to_string(),
    @utf8.encode("{\"factory\":\"untouched\"}\n"),
    create_mode=CreateOrTruncate,
  )
  ignore(self.git_in(seed_dir, ["add", "situation.json"]))
  ignore(
    self.git_in(seed_dir, ["commit", "--quiet", "-m", "seed factory-ledger"]),
  )
  ignore(self.git_in(seed_dir, ["push", "origin", "factory-ledger"]))
  self.initial_factory_sha = self
    .git_in(origin_dir, ["rev-parse", "refs/heads/factory-ledger"])
    .trim()
    .to_owned()

  // Clone into self.project_root (remove empty placeholder dir first).
  @server.remove_tree(self.project_root)
  ignore(
    self.git_in(self.temp_root, [
      "clone",
      "--branch",
      "main",
      origin_dir.to_string(),
      self.project_root.to_string(),
    ]),
  )
  self.origin_dir = Some(origin_dir)
  self.initial_issues_content = issues_seed
  self.initial_git_refs = self.git(["show-ref"])
  self.has_git = true
  let added = self.server.call(@app.add_project, {
    path: self.project_root.to_string(),
    title: Some(@app.ProjectTitle("Search Project")),
    caption: None,
  })
  self.project_id = Some(added.project.id)
}

///|
/// Runs commands in a second clone of the shared origin, with its own server
/// and its own private ledger.
async fn LedgerEnv::with_second_clone(
  self : LedgerEnv,
  run : async (LedgerEnv) -> Unit,
) -> Unit {
  guard self.origin_dir is Some(origin_dir) else {
    fail("origin_dir not initialized")
  }
  let clone = self.temp_root.child("second-clone")
  let home_root = self.temp_root.child("second-home")
  for folder in [clone, home_root] {
    if @fs.exists(folder.to_string()) {
      @server.remove_tree(folder)
    }
  }
  ignore(
    self.git_in(self.temp_root, [
      "clone",
      "--branch",
      "main",
      origin_dir.to_string(),
      clone.to_string(),
    ]),
  )
  let instance = @core.BaseFolder::of_env(self.platform, {
    "MISSION_CONTROL_HOME": home_root.to_string(),
  }).instance(@app.InstanceName::dev())
  let ready = @aqueue.Queue(kind=Unbounded)
  @async.with_task_group(group => {
    let serving = group.spawn(no_wait=true, () => {
      @server.serve(
        { folder: instance, port: Free, version: @contracts.version(), },
        running => ignore(ready.try_put(running) catch { _ => false }),
        reads=group,
      )
    })
    let server = ready.get()
    let added = server.call(@app.add_project, {
      path: clone.to_string(),
      title: Some(@app.ProjectTitle("Second Clone")),
      caption: None,
    })
    run({
      ..self,
      project_root: clone,
      home_root,
      instance,
      server,
      project_id: Some(added.project.id),
      private_links: "",
      last_outcome: None,
      last_work: None,
      last_change: None,
      last_result: None,
    })
    server.stop()
    serving.wait()
  })
}

///|
async fn LedgerEnv::write_complete_refine_artifacts(
  self : LedgerEnv,
  intent_id : String,
  dir : String,
) -> Unit {
  self.write_file(
    "\{dir}/\{intent_id}-design.md",
    "---\ntype: Design\ntitle: Offline Search Design\nwork_item: \{intent_id}\n---\n# Design\n",
  )
  self.write_file(
    "\{dir}/\{intent_id}-spec.md",
    "---\ntype: Requirements Specification\ntitle: Offline Search Spec\nwork_item: \{intent_id}\n---\n# Spec\n",
  )
  self.write_file(
    "\{dir}/\{intent_id}-tasks.md",
    "---\ntype: Task List\ntitle: Offline Search Tasks\nwork_item: \{intent_id}\n---\n# Tasks\n",
  )
  self.write_file(
    "\{dir}/\{intent_id}-review.md",
    "---\ntype: Review Verdict\ntitle: Offline Search Review\nwork_item: \{intent_id}\n---\n# Review\nApproved.\n",
  )
}

///|
/// Splits a single shell-like CLI command line supporting double-quoted strings.
fn split_cli_args(raw : String) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  let mut in_quotes = false
  let mut has_token = false
  for c in raw.trim() {
    if c == '"' {
      in_quotes = !in_quotes
      has_token = true
    } else if !in_quotes && (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
      if has_token {
        out.push(cur.to_string())
        cur.reset()
        has_token = false
      }
    } else {
      cur.write_char(c)
      has_token = true
    }
  }
  if has_token {
    out.push(cur.to_string())
  }
  out
}

///|
/// The files of the project, for a command that only reads them.
priv struct ProjectFiles {
  machine : @server.RealMachine
}

///|
impl @command.WorkspaceFiles for ProjectFiles with fn look(self, path) {
  self.machine.look(path)
}

///|
impl @command.WorkspaceFiles for ProjectFiles with fn names(self, path) {
  self.machine.names(path)
}

///|
impl @command.WorkspaceFiles for ProjectFiles with fn read_file(
  self,
  path,
  limit,
) {
  self.machine.read_file(path, limit)
}

///|
impl @command.WorkspaceFiles for ProjectFiles with fn real_path(self, path) {
  self.machine.real_path(path)
}

///|
impl @command.WorkspaceFiles for ProjectFiles with fn make_folder(_, _) {
  Failed("These files are only for reads.")
}

///|
impl @command.WorkspaceFiles for ProjectFiles with fn write_file(_, _, _) {
  Failed("These files are only for reads.")
}

///|
/// Runs one command. With `real_files` the command reads the files of the
/// project, as the real program does, and not empty stores.
async fn LedgerEnv::run_cli(
  self : LedgerEnv,
  cmd_text : String,
  real_files~ : Bool = false,
) -> Unit {
  if real_files {
    @async.with_task_group(reads => {
      self.run_cli_with(
        cmd_text,
        ProjectFiles::{ machine: @server.RealMachine(reads), },
        real_store=true,
      )
    })
  } else {
    self.run_cli_with(cmd_text, @command.MemoryFiles::new(), real_store=false)
  }
}

///|
async fn LedgerEnv::run_cli_with(
  self : LedgerEnv,
  cmd_text : String,
  workspace_files : &@command.WorkspaceFiles,
  real_store~ : Bool,
) -> Unit {
  let args = split_cli_args(cmd_text)
  let store : &@provider.DocumentStore = if real_store {
    let layout : @provider.MachineLayout = if self.platform is Windows {
      WindowsDrives
    } else {
      RootSlash
    }
    @okf_fs.MachineStore(layout) as &@provider.DocumentStore
  } else {
    @memory.MemoryStore() as &@provider.DocumentStore
  }
  let host : @command.Host = {
    store,
    config_files: @settings.StoreFiles(store),
    working_dir: self.project_root.to_string(),
    env_vars: Map([
      ("MISSION_CONTROL_HOME", self.home_root.to_string()),
      ("MISSION_CONTROL_INSTANCE", "dev"),
    ]),
    platform: Some(config_platform_of(self.platform)),
    read_stdin: fn() { "" },
    read_stdin_line: None,
    clock: @okf.FixedClock(@okf.Instant::of_millis(0L)),
    launcher: RealServerLauncher::{ server: self.server, },
    desktop_app: (_, _) => {
      raise @desktop.ProviderError::Failed("This suite has no desktop app.")
    },
    log: (_, work) => (work(@logging.null_logger()), NoSteps),
    real_folder: fn(folder) noraise { folder },
    real_folder_strict: fn(folder) noraise { Some(folder) },
    write: fn(_) noraise {  },
    stderr_is_terminal: false,
    extension_host: None,
    workspace_files,
    repo_setup: @command.NoopRepoSetupHost::{ },
  }
  self.last_outcome = Some(@command.execute(args[:], host))
}

///|
/// The main workspace of the project.
async fn LedgerEnv::main_workspace(self : LedgerEnv) -> @app.WorkspaceRef {
  guard self.project_id is Some(project) else { fail("no project") }
  guard self.server.call(@app.list_workspaces, project) is Populated(set) else {
    fail("no workspace")
  }
  { project, workspace: set.default_id(), }
}

///|
/// The products of the catalog.
async fn LedgerEnv::catalog(
  self : LedgerEnv,
) -> ReadOnlyArray[@app.DeclaredProduct] {
  match self.server.call(@app.list_products, self.main_workspace()) {
    Available(report) => report.products
    Unavailable(reason) => fail(reason)
  }
}

///|
/// The findings of the last `kb validate` command with JSONL about one kind of
/// subject, each as its rule and its message, in order.
fn LedgerEnv::validation_findings(
  self : LedgerEnv,
  about~ : String,
) -> Array[String] raise {
  let found : Array[String] = []
  for line in self.stdout_lines() {
    if @json.parse(line)
      is Object(
        {
          "finding": Object(
            {
              "rule": String(rule),
              "message": String(text),
              "subject": String(subject),
              ..
            },
          ),
          ..
        },
      ) &&
      subject == about {
      found.push("\{rule}: \{text}")
    }
  }
  found.sort()
  found
}

///|
/// The findings of rules in the Problems panel, each as its rule and its
/// message, in order.
async fn LedgerEnv::panel_findings(self : LedgerEnv) -> Array[String] {
  let panel = self.server.call(
    @app.list_workspace_problems,
    self.main_workspace(),
  )
  let found : Array[String] = []
  for problem in panel.problems {
    if problem.source is Rule(rule~) {
      found.push("\{rule}: \{problem.message.to_string()}")
    }
  }
  found.sort()
  found
}

///|
fn LedgerEnv::stdout_lines(self : LedgerEnv) -> Array[String] raise {
  guard self.last_outcome is Some(outcome) else { fail("no CLI command ran") }
  let out : Array[String] = []
  for line in outcome.lines {
    if line is Stdout(text) {
      out.push(text)
    }
  }
  out
}

///|
fn LedgerEnv::stderr_lines(self : LedgerEnv) -> Array[String] raise {
  guard self.last_outcome is Some(outcome) else { fail("no CLI command ran") }
  let out : Array[String] = []
  for line in outcome.lines {
    if line is Stderr(text) {
      out.push(text)
    }
  }
  out
}

///|
fn LedgerEnv::parse_jsonl_records(
  self : LedgerEnv,
) -> Array[@output.WorkflowLedgerDiscoveryRecord] raise {
  let out : Array[@output.WorkflowLedgerDiscoveryRecord] = []
  for line in self.stdout_lines() {
    let parsed = @output.Line::parse(line)
    if parsed.record() is WorkflowLedgerDiscovery(rec) {
      out.push(rec)
    }
  }
  out
}

///|
fn LedgerEnv::parse_jsonl_links_records(
  self : LedgerEnv,
) -> Array[@output.WorkflowLedgerLinksRecord] raise {
  let out : Array[@output.WorkflowLedgerLinksRecord] = []
  for line in self.stdout_lines() {
    let parsed = @output.Line::parse(line)
    if parsed.record() is WorkflowLedgerLinks(rec) {
      out.push(rec)
    }
  }
  out
}

///|
fn LedgerEnv::parse_jsonl_pub_preview_records(
  self : LedgerEnv,
) -> Array[@output.WorkflowLedgerPublicationPreviewRecord] raise {
  let out : Array[@output.WorkflowLedgerPublicationPreviewRecord] = []
  for line in self.stdout_lines() {
    let parsed = @output.Line::parse(line)
    if parsed.record() is WorkflowLedgerPublicationPreview(rec) {
      out.push(rec)
    }
  }
  out
}

///|
/// Previews and confirms a publication with these options for the selection.
async fn LedgerEnv::publish(self : LedgerEnv, selection : String) -> Unit {
  self.run_cli("ledger publish preview \{selection} --format jsonl")
  guard self.parse_jsonl_pub_preview_records() is [preview] else {
    fail("expected one publication preview")
  }
  let digest = preview.selection_digest.to_string()
  self.run_cli(
    "ledger publish confirm --digest \{digest} \{selection} --format jsonl",
  )
}

///|
fn LedgerEnv::parse_jsonl_pub_status_records(
  self : LedgerEnv,
) -> Array[@output.WorkflowLedgerPublicationStatusRecord] raise {
  let out : Array[@output.WorkflowLedgerPublicationStatusRecord] = []
  for line in self.stdout_lines() {
    let parsed = @output.Line::parse(line)
    if parsed.record() is WorkflowLedgerPublicationStatus(rec) {
      out.push(rec)
    }
  }
  out
}

///|
/// Runs each command. Each one but the last must succeed.
async fn LedgerEnv::run_cli_commands(
  self : LedgerEnv,
  commands : String,
) -> Unit {
  let lines = commands
    .split("\n")
    .map(line => line.trim().to_owned())
    .filter(line => !line.is_empty())
    .collect()
  for i, line in lines {
    self.run_cli(line)
    if i < lines.length() - 1 {
      guard self.last_outcome is Some(outcome) else { fail("no outcome") }
      @expect.expect(
        outcome.exit.to_int(),
        label="\{line}\n\{(try! self.stderr_lines()).join("\n")}",
      ).to_equal(0)
    }
  }
}

///|
/// The line without the spaces that align the columns.
fn single_spaces(line : String) -> String {
  line
  .split(" ")
  .filter(word => !word.is_empty())
  .map(word => word.to_owned())
  .collect()
  .join(" ")
}

///|
/// Checks that the messages and then the output have each expected line, in this
/// order. A line of the output can have more text after the expected one.
fn LedgerEnv::expect_lines(self : LedgerEnv, expected : String) -> Unit raise {
  let found = [..self.stderr_lines(), ..self.stdout_lines()]
  let mut next = 0
  for raw in expected.split("\n") {
    let wanted = single_spaces(raw.to_owned())
    if wanted.is_empty() {
      continue
    }
    while next < found.length() &&
          !single_spaces(found[next]).has_prefix(wanted) {
      next += 1
    }
    guard next < found.length() else {
      fail("no line `\{wanted}` in this order in:\n\{found.join("\n")}")
    }
    next += 1
  }
}

///|
/// Changes a stored link of the private ledger to a record that no version can
/// read.
async fn LedgerEnv::damage_private_links(self : LedgerEnv) -> Unit {
  self.rewrite_private_links("\"link_id\"", "\"lost_id\"")
}

///|
/// Replaces a text in each stream of the private ledger that has a link.
async fn LedgerEnv::rewrite_private_links(
  self : LedgerEnv,
  old : String,
  new : String,
) -> Unit {
  let projects = @core.FolderPath(self.instance.path(), self.platform)
    .child("workflow-ledger")
    .child("projects")
  let mut damaged = false
  for project in @fs.readdir(projects.to_string()) {
    let streams = projects.child(project).child("streams")
    guard @fs.exists(streams.to_string()) else { continue }
    for name in @fs.readdir(streams.to_string()) {
      let file = streams.child(name).to_string()
      let text = @fs.read_file(file).text()
      if text.contains("\"LinkAdded\"") {
        @expect.expect(text.contains(old), label=old).to_be_true()
        @fs.write_file(
          file,
          text.replace_all(old~, new~),
          create_mode=CreateOrTruncate,
        )
        damaged = true
      }
    }
  }
  @expect.expect(damaged, label="a stored link").to_be_true()
}

///|
/// Checks that the JSONL records of the last command are the reply of the server.
async fn LedgerEnv::expect_planning_records(self : LedgerEnv) -> Unit {
  let workspace = self.main_workspace()
  guard self.server.call(@app.list_planning, {
      attached: false,
      workspace,
      scope: Private,
    })
    is Available(report) else {
    fail("no planning data")
  }
  let expected : Array[@output.Record] = []
  for item in report.roadmaps {
    expected.push(PlanningRoadmap({ workspace, scope: Private, item, }))
  }
  for item in report.milestones {
    expected.push(PlanningMilestone({ workspace, scope: Private, item, }))
  }
  for item in report.workstreams {
    expected.push(PlanningWorkstream({ workspace, scope: Private, item, }))
  }
  let found = (try! self.stdout_lines()).map(line => {
    (try! @output.Line::parse(line)).record()
  })
  assert_eq(found, expected)
}

///|
async fn LedgerEnv::run_cli_in(
  self : LedgerEnv,
  working_dir : @core.FolderPath,
  home_dir : @core.FolderPath,
  server : @server.RunningServer,
  cmd_text : String,
) -> @command.Outcome {
  let args = split_cli_args(cmd_text)
  let store = @memory.MemoryStore()
  let host : @command.Host = {
    store,
    config_files: @settings.StoreFiles(store),
    working_dir: working_dir.to_string(),
    env_vars: Map([
      ("MISSION_CONTROL_HOME", home_dir.to_string()),
      ("MISSION_CONTROL_INSTANCE", "dev"),
    ]),
    platform: Some(config_platform_of(self.platform)),
    read_stdin: fn() { "" },
    read_stdin_line: None,
    clock: @okf.FixedClock(@okf.Instant::of_millis(0L)),
    launcher: RealServerLauncher::{ server, },
    desktop_app: (_, _) => {
      raise @desktop.ProviderError::Failed("This suite has no desktop app.")
    },
    log: (_, work) => (work(@logging.null_logger()), NoSteps),
    real_folder: fn(folder) noraise { folder },
    real_folder_strict: fn(folder) noraise { Some(folder) },
    write: fn(_) noraise {  },
    stderr_is_terminal: false,
    extension_host: None,
    workspace_files: @command.MemoryFiles::new(),
    repo_setup: @command.NoopRepoSetupHost::{ },
  }
  @command.execute(args[:], host)
}
