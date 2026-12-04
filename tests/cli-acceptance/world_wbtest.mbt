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
/// The inputs of a command, recorded in the first pass.
priv struct Inputs {
  files : Array[(String, String)]
  stdin : String
  args : Array[String]
}

///|
let recorded : Map[String, Inputs] = Map([])

///|
fn Inputs::key(self : Inputs) -> String {
  let parts = self.files.map(f => f.0 + "\u{1}" + f.1)
  parts.push("\u{2}" + self.stdin)
  parts.push("\u{3}" + self.args.join("\u{4}"))
  parts.join("\u{5}")
}

///|
/// The scenario state of the CLI acceptance suite. Each scenario owns its World.
struct CliWorld {
  files : Array[(String, String)]
  mut stdin : String
  mut outcome : @command.Outcome?
}

///|
fn CliWorld::CliWorld() -> CliWorld {
  { files: [], stdin: "", outcome: None, }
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
/// The launcher of commands that start no server.
struct NoLauncher {}

///|
/// The reason of each call of `NoLauncher`.
let no_launcher : @command.LaunchFailure = NotReachable(
  "This suite has no server.",
)

///|
impl @command.Launcher for NoLauncher with fn start(_, _, _, late~) {
  ignore(late)
  raise no_launcher
}

///|
impl @command.Launcher for NoLauncher with fn start_desktop(
  _,
  _,
  folder~,
  late~,
) {
  ignore((folder, late))
  raise no_launcher
}

///|
impl @command.Launcher for NoLauncher with fn running(_, _) {
  raise no_launcher
}

///|
impl @command.Launcher for NoLauncher with fn link(_, _, _, _) {
  raise no_launcher
}

///|
impl @command.Launcher for NoLauncher with fn call(_, _, _, _) {
  raise no_launcher
}

///|
impl @command.Launcher for NoLauncher with fn stop(_, _) {
  raise no_launcher
}

///|
impl @command.Launcher for NoLauncher with fn serve(_, _, _, ready~) {
  ignore(ready)
  raise no_launcher
}

///|
impl @command.Launcher for NoLauncher with fn open_browser(_, _) {
  NotOpened("this suite has no browser")
}

///|
/// A host over an in-memory file system, working in `/w`.
fn host_of(inputs : Inputs) -> @command.Host {
  let store = @memory.MemoryStore()
  for file in inputs.files {
    store.put(@okf.StorePath(file.0) catch { _ => panic() }, file.1)
  }
  let stdin = inputs.stdin
  {
    store,
    config_files: @settings.StoreFiles(store),
    working_dir: "/w",
    env_vars: Map([]),
    platform: Some(Linux),
    read_stdin: fn() { stdin },
    clock: @okf.FixedClock(@okf.Instant::of_millis(0L)),
    launcher: NoLauncher::{ },
    desktop_app: (_, _) => {
      raise @desktop.ProviderError::Failed("This suite has no desktop app.")
    },
    log: (_, work) => (work(@logging.null_logger()), NoSteps),
    real_folder: fn(folder) noraise { folder },
    write: fn(_) noraise {  },
    stderr_is_terminal: false,
  }
}

///|
/// Runs every recorded command.
async fn run_recorded() -> Unit {
  for key, inputs in recorded {
    outcomes[key] = @command.execute(inputs.args, host_of(inputs))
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
}
