///|
/// The programs of the suite, which `mise run test:launch` builds.
priv struct Programs {
  /// The command that the scenarios test, with its first arguments.
  command : ReadOnlyArray[String]
  /// The program that the command uses as a browser. It writes the address that it gets.
  /// A copy of it is a desktop app without a window.
  browser : String
  /// Small native fixture binary for DRY source-provider scenarios.
  dry_provider : String
}

///|
/// Reads the paths of the programs from the environment.
fn Programs::of_env() -> Programs raise {
  let path = fn(variable : String) -> String raise {
    match @env.get_env_var(variable) {
      Some(path) if !path.is_empty() => path
      _ =>
        fail(
          "\{variable} is not set. Run this suite with 'mise run test:launch'.",
        )
    }
  }
  let command = path("MISSION_CONTROL_TEST_CLI")
  let browser = path("MISSION_CONTROL_TEST_BROWSER")
  let dry_provider = match
    @env.get_env_var("MISSION_CONTROL_TEST_DRY_PROVIDER") {
    Some(p) if !p.is_empty() => p
    _ => browser
  }
  {
    command: if command.has_suffix(".wasm") {
      ["moonrun", command, "--"]
    } else {
      [command]
    },
    browser,
    dry_provider,
  }
}

///|
/// The instance of a command that names no other one. It has a free port.
let default_instance : String = "review-42"

///|
/// The instances that have a fixed port.
let fixed_port_instances : Array[String] = [
  "stable", "insiders", "nightly", "dev",
]

///|
/// The limit of one command, in milliseconds. A start needs 20 seconds at most.
let command_limit : Int32 = 40_000

///|
/// How long a scenario waits for something that another process does, in milliseconds.
let wait_limit : Int32 = 10_000

///|
/// What a command did.
priv struct Run {
  exit : Int32
  stdout : String
  stderr : String
}

///|
/// A command that continues while the next steps run.
priv struct Started {
  process : @process.Process
  stdout : StringBuilder
  stderr : StringBuilder
}

///|
/// The folder and the state of one scenario.
priv struct Place {
  programs : Programs
  /// The folder that is `/` in the texts of the scenario.
  root : String
  group : @async.TaskGroup[Unit]
  /// The environment variables of the commands.
  variables : Map[String, String]
  /// The ports of the names `PORT` and `OTHER_PORT`.
  ports : Map[String, Int32]
  /// What the commands did, for the report of a failure.
  transcript : Array[String]
  runs : Array[Run]
  mut budget : BudgetSession?
  mut started : Started?
  /// The text of `server.json`, which has the secret of one server.
  mut record : String
  browsers : Map[String, Map[String, Session]]
  views : Map[String, View]
  mut answer : Answer?
  mut agent_turn_result : (Int32, String, String)?
  /// The last resource view that a view of the scenario read.
  mut resource_view : @app.ResourceViewReply?
  /// The last scorecard that a view of the scenario read.
  mut scorecard : @app.ScorecardReply?
  /// The last rule plan of a project that a view of the scenario read.
  mut rule_plan : @app.WireRulePlanReply?
  /// Responsiveness metrics captured by an analysis-worker board-load step.
  mut analysis_metrics : AnalysisRunMetrics?
  /// Worker PIDs parsed from `server.log` before stopping the server.
  mut worker_pids : Array[Int32]
  /// The last list of problems that a view of the scenario read.
  mut problems : @app.WorkspaceProblems?
}

///|
let separator : String = if @async.platform is Windows { "\\" } else { "/" }

///|
fn platform() -> @core.Platform {
  @server.machine_platform()
}

///|
/// Runs a scenario in an empty folder. Then it stops each server of the base folder of
/// the scenario, ends each process that the scenario started, and removes the folder.
async fn with_place(
  programs : Programs,
  transcript : Array[String],
  run : async (Place) -> Unit,
) -> Unit {
  let made = @fs.tmpdir(prefix="mc-launch-")
  // The folder for temporary files can be a link or a short name.
  let root = @fs.realpath(made)
  errdefer @async.protect_from_cancel(() => {
    remove_folder(root) catch {
      error => transcript.push("\{root} is still there: \{error}")
    }
  })
  @async.with_task_group(async fn(group) {
    let place = {
      programs,
      budget: None,
      root,
      group,
      variables: {
        "MISSION_CONTROL_HOME": root + separator + "base",
        "MISSION_CONTROL_INSTANCE": default_instance,
        "MISSION_CONTROL_BACKGROUND": "",
        "BROWSER": programs.browser + " browser",
        "MISSION_CONTROL_TEST_OPENED": root + separator + "opened.txt",
        // The user can have a real desktop app.
        "MISSION_CONTROL_DESKTOP": "",
        "MISSION_CONTROL_TEST_APPS": root + separator + "apps.txt",
        // The suite can run in an SSH session, and an empty value is no session.
        "SSH_CONNECTION": "",
        "SSH_TTY": "",
      },
      ports: Map([]),
      transcript,
      runs: [],
      started: None,
      record: "",
      browsers: Map([]),
      views: Map([]),
      answer: None,
      agent_turn_result: None,
      resource_view: None,
      scorecard: None,
      rule_plan: None,
      analysis_metrics: None,
      worker_pids: [],
      problems: None,
    }
    let failure = try run(place) catch {
      error => Some(error)
    } noraise {
      _ => None
    }
    if failure is Some(_) {
      place.add_logs()
    }
    place.stop_servers(failed=failure is Some(_)) catch {
      error if failure is None => raise error
      error => transcript.push("The servers did not stop: \{error}")
    }
    if failure is Some(error) {
      raise error
    }
    group.return_immediately(())
  })
  remove_folder(root)
}

///|
/// Removes the folder of a scenario, which can have Git repositories. A
/// program that ends can have a file open for a moment, so the function tries
/// for some time.
async fn remove_folder(path : String) -> Unit {
  let folder = @core.FolderPath(path, platform())
  let end = @async.now() + wait_limit.to_int64()
  for ;; {
    @server.remove_tree(folder) catch {
      error => {
        guard @async.now() < end else { raise error }
        @async.sleep(100)
        continue
      }
    }
    break
  }
}

///|
/// The base folder of the scenario.
fn Place::base(self : Place) -> @core.BaseFolder raise {
  @core.BaseFolder::of_env(platform(), {
    "MISSION_CONTROL_HOME": self.variables["MISSION_CONTROL_HOME"],
  })
}

///|
fn Place::instance(self : Place, name : String) -> @core.InstanceFolder raise {
  self.base().instance(@app.InstanceName::InstanceName(name))
}

///|
/// Stops each server of the scenario. A command that failed can have a server that
/// still starts.
async fn Place::stop_servers(self : Place, failed~ : Bool) -> Unit {
  for round in 0..<(if failed { 3 } else { 1 }) {
    if round > 0 {
      @async.sleep(500)
    }
    for found in @server.find_all(self.base()) {
      found.server().stop()
    }
  }
}

///|
/// Adds the log of each server to the transcript.
async fn Place::add_logs(self : Place) -> Unit {
  let instances = self.base().instances()
  let names = @fs.readdir(instances, sort=true) catch { _ => [] }
  for name in names {
    let log = [instances, name, "server.log"].join(separator)
    let text = @fs.read_file(log).text() catch { _ => "no log" }
    self.transcript.push(hide_secrets("--- log of \{name}\n\{text}"))
  }
}

///|
/// The number of characters of a secret, a token, a cookie or a view key.
let secret_length : Int32 = 43

///|
/// Replaces each secret in a text. A secret has 43 characters of base64url.
fn hide_secrets(text : String) -> String {
  let out = StringBuilder()
  let run = StringBuilder()
  let mut length = 0
  let flush = fn() {
    out.write_string(
      if length >= secret_length {
        "SECRET"
      } else {
        run.to_string()
      },
    )
    run.reset()
    length = 0
  }
  for c in text {
    if c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_') {
      run.write_char(c)
      length += 1
    } else {
      flush()
      out.write_char(c)
    }
  }
  flush()
  out.to_string()
}

///|
/// The words of a command line. A word in double quotes can have spaces.
fn words(line : String) -> Array[String] {
  let out = []
  let word = StringBuilder()
  let mut quoted = false
  for c in line {
    match c {
      '"' => quoted = !quoted
      ' ' if !quoted => {
        out.push(word.to_string())
        word.reset()
      }
      c => word.write_char(c)
    }
  }
  out.push(word.to_string())
  out.filter(word => !word.is_empty())
}

///|
/// The path of this machine for a path of a scenario, such as `/code/docs` or
/// `C:\code\docs`.
fn Place::path(self : Place, text : String) -> String {
  let rest = match text {
    [.. "C:\\", .. rest] | ['/', .. rest] => rest.to_owned()
    _ => return text
  }
  if rest.is_empty() {
    self.root
  } else {
    self.root + separator + rest.replace_all(old="/", new=separator)
  }
}

///|
/// The text for people without the folder of the scenario: `/code/docs` in place of the
/// real path.
fn Place::plain(self : Place, text : String) -> String {
  let text = text.replace_all(old=self.root, new="")
  if @async.platform is Windows {
    text.replace_all(old="\\", new="/")
  } else {
    text
  }
}

///|
/// A port on which nothing listens.
async fn free_port() -> Int32 {
  let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
  defer server.close()
  server.addr.port()
}

///|
/// The port of a name. The first use takes a free one.
async fn Place::port(self : Place, name : String) -> Int32 {
  if self.ports.get(name) is Some(port) {
    return port
  }
  for ;; {
    let port = free_port()
    let used = self.ports.values().any(used => used == port)
    if !used && (port < 3090 || port > 3093) {
      self.ports[name] = port
      return port
    }
  }
}

///|
/// Replaces the names in a text: the version, and the ports.
async fn Place::fill(self : Place, text : String) -> String {
  let mut text = text.replace_all(
    old="VERSION",
    new=@contracts.version().to_string(),
  )
  if text.contains("SERVER_PORT") {
    let port = self.server().port().to_int()
    text = text.replace_all(old="SERVER_PORT", new="\{port}")
  }
  for name in ["OTHER_PORT", "PORT"] {
    if text.contains(name) {
      text = text.replace_all(old=name, new="\{self.port(name)}")
    }
  }
  text
}

///|
/// The server of the default instance.
async fn Place::server(
  self : Place,
  instance~ : String = default_instance,
) -> @server.RunningServer {
  match @server.find(self.instance(instance)) {
    Some(found) => found.server()
    None => fail("no server of the instance \{instance} runs")
  }
}

///|
/// The text of `server.json` of the default instance. It is different for each server.
async fn Place::read_record(self : Place) -> String {
  @fs.read_file(self.instance(default_instance).record()).text()
}

///|
/// Stops a scenario that would start a server on a port of a real instance. The user can
/// have this instance.
async fn Place::check_port(self : Place, args : ArrayView[String]) -> Unit {
  guard args is ["web" | "serve" | "project", ..] &&
    !args.contains("--port") &&
    !args.contains("--help") else {
    return
  }
  let name = match args.search("--instance") {
    Some(i) if i + 1 < args.length() => args[i + 1]
    _ =>
      match self.variables["MISSION_CONTROL_INSTANCE"] {
        "" => "stable"
        name => name
      }
  }
  if fixed_port_instances.contains(name) &&
    @server.find(self.instance(name)) is None {
    fail("a scenario must start the instance \{name} with '--port 0'")
  }
}

///|
/// The file in which the browser writes the addresses that it gets.
fn Place::opened(self : Place) -> String {
  self.variables["MISSION_CONTROL_TEST_OPENED"]
}

///|
/// The program of a desktop app in a folder of the scenario.
fn Place::app(self : Place, folder : String) -> String raise {
  let folder = @core.FolderPath(self.path(folder), platform())
  @core.desktop_program(folder).to_string()
}

///|
/// Puts the desktop app of the scenarios in a folder, as an installed one.
async fn Place::install_app(self : Place, folder : String) -> Unit {
  let program = self.app(folder)
  guard program.rev_split_once(separator) is Some((parent, _)) else {
    fail("no folder")
  }
  @fs.mkdir(parent, recursive=true, allow_exist=true)
  @fs.write_file(
    program,
    @fs.read_file(self.programs.browser).binary(),
    create_mode=CreateNew,
    permission=0o700,
  )
}

///|
/// The paths and the arguments of the desktop apps that started.
async fn Place::started_apps(self : Place) -> Array[String] {
  let path = self.variables["MISSION_CONTROL_TEST_APPS"]
  if @fs.exists(path) {
    lines(@fs.read_file(path).text())
  } else {
    []
  }
}

///|
/// The program and the arguments of a command line of a scenario.
async fn Place::command(self : Place, line : String) -> (String, Array[String]) {
  guard words(self.fill(line)) is ["mission-control", .. args] else {
    fail("a command starts with mission-control")
  }
  self.check_port(args)
  let args = args.map(arg => self.path(arg))
  (
    self.programs.command[0],
    [..self.programs.command.iter().collect()[1:], ..args],
  )
}

///|
/// Runs a command and keeps what it did.
async fn Place::run(
  self : Place,
  line : String,
  folder~ : String = "/",
  stdin_text~ : String? = None,
) -> Run {
  let (program, args) = self.command(line)
  self.transcript.push(hide_secrets("$ \{line}   (in \{folder})"))
  let stdin_path : String? = match stdin_text {
    Some(text) => {
      let path = "\{self.root}\{separator}stdin-\{self.runs.length()}.txt"
      @fs.write_file(path, @utf8.encode(text))
      Some(path)
    }
    None => None
  }
  let input = @process.redirect_from_file(
    match stdin_path {
      Some(path) => path
      None => if @async.platform is Windows { "NUL" } else { "/dev/null" }
    },
  )
  let (exit, stdout, stderr) = @async.with_timeout(
    command_limit,
    () => {
      @process.collect_output(
        program,
        args,
        extra_env=self.variables,
        stdin=input,
        cwd=self.path(folder),
        no_console_window=true,
      )
    },
    error=Failure("'\{line}' did not end in \{command_limit} ms"),
  )
  if stdin_path is Some(path) {
    ignore(@fs.remove(path, allow_missing=true) catch { _ => () })
  }
  let run = { exit, stdout: stdout.text(), stderr: stderr.text(), }
  self.transcript.push(
    hide_secrets("\{run.stdout}\{run.stderr}exit \{run.exit}"),
  )
  self.runs.push(run)
  run
}

///|
/// Runs a command that must have success, for the state of a scenario.
async fn Place::given(
  self : Place,
  line : String,
  folder~ : String = "/",
) -> Run {
  let run = self.run(line, folder~)
  guard run.exit == 0 else { fail("'\{line}' exits with \{run.exit}") }
  run
}

///|
/// The last command.
fn Place::last(self : Place) -> Run raise {
  guard self.runs.last() is Some(run) else { fail("no command ran") }
  run
}

///|
/// The lines of a text without their line ends.
fn lines(text : String) -> Array[String] {
  let lines = text
    .split("\n")
    .map(line => line.trim_end(chars="\r").to_owned())
    .collect()
  if lines.last() is Some("") {
    ignore(lines.pop())
  }
  lines
}

///|
/// The records on the standard output of a command.
fn Run::records(self : Run) -> Array[@output.Record] raise {
  lines(self.stdout).map(line => @output.Line::parse(line).record())
}

///|
fn Run::last_record(self : Run) -> @output.Record raise {
  guard self.records().last() is Some(record) else {
    fail("no record on standard output")
  }
  record
}

///|
/// The link that a command printed: its address, and the part after it.
fn Run::link(self : Run) -> Link raise {
  for line in lines(self.stdout) {
    if Link::parse(line) is Some(link) {
      return link
    }
  }
  fail("no link on standard output")
}

///|
/// A link of the server of an instance.
priv struct Link {
  port : Int32
  /// The path and the query.
  target : String
}

///|
/// Reads a text that is only a link.
fn Link::parse(text : String) -> Link? {
  guard text.strip_prefix("http://127.0.0.1:") is Some(rest) &&
    rest.split_once("/?access_token=") is Some((port, token)) &&
    token.length() == secret_length &&
    hide_secrets(token.to_owned()) == "SECRET" else {
    return None
  }
  Some({
    port: @string.parse_int(port) catch {
      _ => return None
    },
    target: "/?access_token=\{token}",
  })
}

///|
/// Waits until a condition is true.
async fn wait_until(what : String, condition : async () -> Bool) -> Unit {
  let end = @async.now() + wait_limit.to_int64()
  while !condition() {
    guard @async.now() < end else { fail("\{what}: not in \{wait_limit} ms") }
    @async.sleep(20)
  }
}

///|
/// Starts a command that continues. The end of the scenario ends it.
async fn Place::start(
  self : Place,
  line : String,
  variables~ : Map[String, String] = {},
) -> Started {
  let (program, args) = self.command(line)
  self.transcript.push("$ \{line}   (it continues)")
  let (out, stdout) = @process.read_from_process()
  let (err, stderr) = @process.read_from_process()
  let env = self.variables.copy()
  for name, value in variables {
    env[name] = value
  }
  let process = @process.spawn(
    self.group,
    program,
    args,
    extra_env=env,
    stdout~,
    stderr~,
    cwd=self.root,
    no_console_window=true,
    cancel_handler=@process.hard_cancel(),
    no_wait=true,
  )
  let started = { process, stdout: StringBuilder(), stderr: StringBuilder(), }
  let read = fn(pipe : @process.ReadFromProcess, text : StringBuilder) {
    self.group.spawn_bg(no_wait=true, allow_failure=true, () => {
      defer pipe.close()
      while pipe.read_until("\n") is Some(line) {
        self.transcript.push(hide_secrets(line))
        text.write_string(line + "\n")
      }
    })
  }
  read(out, started.stdout)
  read(err, started.stderr)
  self.started = Some(started)
  started
}

///|
test "the secrets are not in a report" {
  let secret = "a".repeat(40) + "-_9"
  @expect.expect(
    hide_secrets("http://127.0.0.1:1/?access_token=\{secret}\nkey \{secret}."),
  ).to_equal("http://127.0.0.1:1/?access_token=SECRET\nkey SECRET.")
  let path = "/tmp/mc-launch-1234/base/instances/review-42"
  @expect.expect(hide_secrets(path)).to_equal(path)
}

///|
test "the words of a command line" {
  @expect.expect(words("a \"b c\" --d")).to_equal(["a", "b c", "--d"])
}
