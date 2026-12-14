// The world of the dictionary scenarios. A dictionary command reads and writes
// the files of a workspace, and one scenario can run more than one command. So
// a scenario is a script: the files of a machine in memory and the commands, in
// the order of the scenario. The suite runs the script of each command again
// from an empty machine, so a command sees the files that the commands before
// it wrote.

///|
/// The phase of a run of the dictionary scenarios. See `Phase`.
let dictionary_phase : Ref[Phase] = Ref(Record)

///|
/// One step of the script of a dictionary scenario. A path is absolute, or
/// starts at the working directory.
priv enum ScriptStep {
  PutFile(String, String)
  PutFolder(String)
  /// A link at the first path to the second path.
  PutLink(String, String)
  /// The system refuses each read of the file.
  RefuseRead(String)
  /// The system refuses each change of a file and of a folder.
  RefuseChanges
  /// A second program gives the file this text after the next read of the file.
  SecondWriter(String, String)
  /// A second program makes the file after the next answer that it is missing.
  SecondMaker(String, String)
  SetEnv(String, String)
  /// The system of the machine and the working directory of the commands.
  UseMachine(@core.Platform, String)
  RunCommand(Array[String])
  /// The terms that the server gives for the workspace of the working directory.
  ServerTerms
  /// The labels that the Prose Term Audit of the server reports for a document.
  ServerLabels(String)
}

///|
fn platform_name(platform : @core.Platform) -> String {
  match platform {
    Windows => "Windows"
    MacOs => "macOS"
    Linux => "Linux"
  }
}

///|
fn ScriptStep::key(self : ScriptStep) -> String {
  let parts : Array[String] = match self {
    PutFile(path, text) => ["file", path, text]
    PutFolder(path) => ["folder", path]
    PutLink(path, target) => ["link", path, target]
    RefuseRead(path) => ["refuse-read", path]
    RefuseChanges => ["refuse-changes"]
    SecondWriter(path, text) => ["second-writer", path, text]
    SecondMaker(path, text) => ["second-maker", path, text]
    SetEnv(name, value) => ["env", name, value]
    UseMachine(platform, folder) => ["machine", platform_name(platform), folder]
    RunCommand(args) => ["run", ..args]
    ServerTerms => ["server-terms"]
    ServerLabels(path) => ["server-labels", path]
  }
  parts.join("\u{1}")
}

///|
fn script_key(script : Array[ScriptStep]) -> String {
  script.map(step => step.key()).join("\u{2}")
}

///|
/// What the last command of a script did.
priv struct Ran {
  outcome : @command.Outcome
  /// The text of each file before the command, by its path.
  before : Map[String, String]
  /// The files after the command.
  files : @command.MemoryFiles
  /// The name of each call that the command made to the launcher of servers.
  server_calls : Array[String]
}

///|
/// The scripts of the record pass, by their keys.
let dictionary_scripts : Map[String, Array[ScriptStep]] = Map([])

///|
/// The result of each script that ends with a command.
let dictionary_runs : Map[String, Ran] = Map([])

///|
/// The answer of the server for each script that ends with a question to it.
let server_answers : Map[String, Array[String]] = Map([])

///|
/// The scenario state of the dictionary scenarios. Each scenario owns its World.
struct DictionaryWorld {
  script : Array[ScriptStep]
  mut platform : @core.Platform
  mut working_dir : String
  mut ran : Ran?
}

///|
fn DictionaryWorld::DictionaryWorld() -> DictionaryWorld {
  { script: [], platform: Linux, working_dir: "/w", ran: None, }
}

///|
/// The result of the command in the check pass; `None` in the record pass.
fn DictionaryWorld::result(self : DictionaryWorld) -> Ran? raise {
  match (dictionary_phase.val, self.ran) {
    (Record, _) => None
    (Check, Some(ran)) => Some(ran)
    (Check, None) => fail("the scenario ran no command")
  }
}

///|
/// The absolute path of `text` on the machine of the scenario.
fn machine_path(
  text : String,
  platform : @core.Platform,
  working_dir : String,
) -> @core.FolderPath {
  let base = @core.FolderPath::FolderPath(working_dir, platform) catch {
    _ => abort("the working directory '\{working_dir}' is not an absolute path")
  }
  @core.FolderPath::resolve(text, base) catch {
    _ => abort("'\{text}' is not a path")
  }
}

///|
fn DictionaryWorld::path(
  self : DictionaryWorld,
  text : String,
) -> @core.FolderPath {
  machine_path(text, self.platform, self.working_dir)
}

///|
/// The path of a file of the local dictionary folder of the working directory.
fn dictionary_path(file : String) -> String {
  ".mission-control/dictionary/" + file
}

///|
/// Adds a step to the script of the scenario.
fn DictionaryWorld::add(self : DictionaryWorld, step : ScriptStep) -> Unit {
  self.script.push(step)
}

///|
/// Records the script in the record pass. Gives its key.
fn DictionaryWorld::recorded_key(
  self : DictionaryWorld,
  last : ScriptStep,
) -> String {
  let script = self.script.copy()
  script.push(last)
  let key = script_key(script)
  if dictionary_phase.val is Record {
    dictionary_scripts[key] = script
  }
  key
}

///|
/// A launcher of servers that starts nothing and keeps the name of each call.
/// A dictionary command must not call it.
priv struct WatchedLauncher {
  calls : Array[String]
}

///|
impl @command.Launcher for WatchedLauncher with fn start(self, _, _, late~) {
  ignore(late)
  self.calls.push("start")
  raise no_launcher
}

///|
impl @command.Launcher for WatchedLauncher with fn start_desktop(
  self,
  _,
  folder~,
  late~,
) {
  ignore((folder, late))
  self.calls.push("start_desktop")
  raise no_launcher
}

///|
impl @command.Launcher for WatchedLauncher with fn running(self, _) {
  self.calls.push("running")
  raise no_launcher
}

///|
impl @command.Launcher for WatchedLauncher with fn link(self, _, _, _) {
  self.calls.push("link")
  raise no_launcher
}

///|
impl @command.Launcher for WatchedLauncher with fn code(self, _, _) {
  self.calls.push("code")
  raise no_launcher
}

///|
impl @command.Launcher for WatchedLauncher with fn call(self, _, name, _) {
  self.calls.push("call \{name}")
  raise no_launcher
}

///|
impl @command.Launcher for WatchedLauncher with fn post_tool_json(
  self,
  _,
  path,
  _,
) {
  self.calls.push("post_tool_json \{path}")
  raise no_launcher
}

///|
impl @command.Launcher for WatchedLauncher with fn post_hosted_tool_json(
  self,
  server_url~,
  token~,
  path~,
  body~,
) {
  ignore((server_url, token, body))
  self.calls.push("post_hosted_tool_json \{path}")
  raise no_launcher
}

///|
impl @command.Launcher for WatchedLauncher with fn stream_agent_session(
  self,
  _,
  session_id~,
  after~,
  turn_id~,
  on_event~,
) {
  ignore((session_id, after, turn_id, on_event))
  self.calls.push("stream_agent_session")
  raise no_launcher
}

///|
impl @command.Launcher for WatchedLauncher with fn probe_agent_providers(
  self,
  _,
) {
  self.calls.push("probe_agent_providers")
  []
}

///|
impl @command.Launcher for WatchedLauncher with fn stop(self, _) {
  self.calls.push("stop")
  raise no_launcher
}

///|
impl @command.Launcher for WatchedLauncher with fn serve(
  self,
  _,
  _,
  ready~,
  permit~,
  extension_host~,
) {
  ignore((ready, permit, extension_host))
  self.calls.push("serve")
  raise no_launcher
}

///|
impl @command.Launcher for WatchedLauncher with fn open_browser(self, _) {
  self.calls.push("open_browser")
  NotOpened("this suite has no browser")
}

///|
impl @command.Launcher for WatchedLauncher with fn copy_to_clipboard(self, _) {
  self.calls.push("copy_to_clipboard")
  Skipped("this suite has no clipboard")
}

///|
/// The machine of a script: its files, and what a command gets from it.
priv struct DictionaryMachine {
  files : @command.MemoryFiles
  env_vars : Map[String, String]
  mut platform : @core.Platform
  mut working_dir : String
}

///|
fn DictionaryMachine::path(
  self : DictionaryMachine,
  text : String,
) -> @core.FolderPath {
  machine_path(text, self.platform, self.working_dir)
}

///|
/// The text of each file of the machine, by its path.
fn DictionaryMachine::texts(self : DictionaryMachine) -> Map[String, String] {
  let texts : Map[String, String] = Map([])
  for path in self.files.file_paths() {
    if self.files.text(path) is Some(text) {
      texts[path.to_string()] = text
    }
  }
  texts
}

///|
/// A host for one command on the machine. The second value has the calls that
/// the command makes to the launcher of servers.
fn DictionaryMachine::host(
  self : DictionaryMachine,
) -> (@command.Host, Array[String]) {
  let (base, _, _) = host_of({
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
    args: [],
    machine: Machine::linux(),
  })
  let calls : Array[String] = []
  let host : @command.Host = {
    ..base,
    working_dir: self.working_dir,
    env_vars: self.env_vars.copy(),
    platform: match self.platform {
      Windows => Some(Windows)
      MacOs => Some(MacOs)
      Linux => Some(Linux)
    },
    launcher: WatchedLauncher::{ calls, },
    workspace_files: self.files,
    repo_setup: @command.NoopRepoSetupHost::{ },
  }
  (host, calls)
}

///|
/// Answers an inquiry of the core with the files of the machine, as the server
/// answers it with the files of the disk.
async fn[T] DictionaryMachine::answer(
  self : DictionaryMachine,
  inquiry : @core.Inquiry[T],
) -> T {
  let mut step = inquiry
  for _ in 0..<1000000 {
    match step {
      Done(value) => return value
      Run(_, next) => step = next(NotInstalled)
      Look(path, next) => step = next(self.files.look(path))
      Names(path, next) => step = next(self.files.names(path))
      ReadFile(path, next) =>
        step = next(self.files.read_file(path, @core.ReadLimit::standard()))
      ReadFileUpTo(path, limit, next) =>
        step = next(self.files.read_file(path, limit))
      RealPath(path, next) => step = next(self.files.real_path(path))
    }
  }
  abort("an inquiry of the server did not end")
}

///|
/// The dictionary that the server gives for the workspace of the working
/// directory, with the steps of `list_workspace_dictionary`: the mounts of the
/// configuration files, the sources of the workspace, and the dictionary with
/// the Prose Term Audit of `intent`.
async fn DictionaryMachine::server_dictionary(
  self : DictionaryMachine,
  documents : Array[@app.WirePacketDocument],
) -> @app.WorkspaceDictionary {
  let root = self.path(self.working_dir)
  let workspace = @core.workspace_id_of(root)
  let host_env : @core.HostEnv = {
    platform: self.platform,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: ReadOnlyArray::from_iter(self.env_vars.iter()),
  }
  let config = self.answer(
    @core.load_workspace_mounts(Some(workspace), Some(root), host_env),
  )
  let sources = self.answer(
    @core.compose_workspace_sources(
      workspace,
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      config.mounts,
      config.source_problems(),
      plan=config.plan,
    ),
  )
  let intent : @app.WorkspaceIntent = {
    workspace,
    items: if documents.is_empty() {
      []
    } else {
      [
        {
          id: "urn:mc:intent:acceptance-11111111",
          slug: "acceptance",
          title: "Acceptance",
          adapter: @app.AdapterId::openspec(),
          stage: "implement",
          status: Active,
          origin_path: "openspec/changes/acceptance",
          task_progress: { completed: 0, total: 1, },
          packet: { documents: ReadOnlyArray::from_array(documents), },
        },
      ]
    },
    specs: [],
    diagnostics: [],
  }
  self.answer(
    @core.inspect_workspace_dictionary(workspace, root, sources, intent),
  )
}

///|
/// The lines of a text, without the line ends.
fn text_lines(text : String) -> Array[String] {
  text
  .split("\n")
  .map(line => line.to_owned().trim_end(chars="\r").to_owned())
  .collect()
}

///|
/// Runs one script from an empty machine and keeps the result of its last step.
async fn run_script(key : String, script : Array[ScriptStep]) -> Unit {
  let machine : DictionaryMachine = {
    files: @command.MemoryFiles::new(),
    env_vars: Map([]),
    platform: Linux,
    working_dir: "/w",
  }
  machine.files.add_folder(machine.path(machine.working_dir))
  for index, step in script {
    let last = index == script.length() - 1
    match step {
      PutFile(path, text) => machine.files.add_file(machine.path(path), text)
      PutFolder(path) => machine.files.add_folder(machine.path(path))
      PutLink(path, target) =>
        machine.files.add_link(machine.path(path), machine.path(target))
      RefuseRead(path) =>
        machine.files.refuse_read(machine.path(path), "Permission denied")
      RefuseChanges => machine.files.refuse_changes("Permission denied")
      SecondWriter(path, text) =>
        machine.files.change_after_read(machine.path(path), text)
      SecondMaker(path, text) =>
        machine.files.create_after_missing(machine.path(path), text)
      SetEnv(name, value) => machine.env_vars[name] = value
      UseMachine(platform, folder) => {
        machine.platform = platform
        machine.working_dir = folder
        machine.files.add_folder(machine.path(folder))
      }
      RunCommand(args) => {
        let before = machine.texts()
        let (host, server_calls) = machine.host()
        let outcome = @command.execute(args, host)
        if last {
          dictionary_runs[key] = {
            outcome,
            before,
            files: machine.files,
            server_calls,
          }
        }
      }
      ServerTerms =>
        if last {
          let dictionary = machine.server_dictionary([])
          server_answers[key] = dictionary.concepts
            .iter()
            .map(concept => "\{concept.iri}\t\{concept.pref_label}")
            .collect()
        }
      ServerLabels(path) =>
        if last {
          let text = machine.files.text(machine.path(path)).unwrap_or("")
          let dictionary = machine.server_dictionary([
            {
              step: 1,
              role: Proposal,
              title: path,
              path,
              summary: "",
              review: None,
              source_lines: ReadOnlyArray::from_array(text_lines(text)),
              requirements: [],
              tasks: [],
            },
          ])
          server_answers[key] = dictionary.findings
            .iter()
            .map(finding => finding.term)
            .collect()
        }
    }
  }
}

///|
/// Runs every recorded script.
async fn run_dictionary_scripts() -> Unit {
  for key, script in dictionary_scripts {
    run_script(key, script)
  }
}

///|
/// The words of a command line. Single quotes keep the spaces of an argument,
/// and `''` is an empty argument.
fn command_words(text : String) -> Array[String] raise {
  let words : Array[String] = []
  let current = StringBuilder()
  let mut quoted = false
  let mut started = false
  for ch in text {
    if ch == '\'' {
      quoted = !quoted
      started = true
    } else if ch == ' ' && !quoted {
      if started {
        words.push(current.to_string())
        current.reset()
        started = false
      }
    } else {
      current.write_char(ch)
      started = true
    }
  }
  if quoted {
    fail("a quote of the command '\{text}' has no end")
  }
  if started {
    words.push(current.to_string())
  }
  words
}

///|
/// Each line of standard output. An output entry can hold several lines.
fn output_lines(o : @command.Outcome) -> Array[String] {
  stdout_lines(o)
  .iter()
  .flat_map(entry => entry.split("\n").map(line => line.to_owned()))
  .collect()
}

///|
/// The same texts in the order of their characters, each text one time.
fn sorted_distinct(texts : Array[String]) -> Array[String] {
  let sorted = texts.copy()
  sorted.sort_by((a, b) => a.lexical_compare(b))
  let out : Array[String] = []
  for text in sorted {
    if out.last() != Some(text) {
      out.push(text)
    }
  }
  out
}

///|
impl @moonspec.World for DictionaryWorld with fn configure(self, setup) {
  configure_dictionary_steps(self, setup)
}
