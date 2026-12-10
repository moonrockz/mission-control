///|
/// The limit of one command, in milliseconds. The first `scala-cli` run on a machine
/// without a cache of Coursier downloads the compiler (a guess of the design, MARK-2).
let command_limit : Int32 = 600_000

///|
/// The number of the last lines of an output that a failure shows.
let tail_lines : Int32 = 40

///|
/// The task that installs the tools of the tutorials and runs the suite.
let task : String = "mise run test:tutorials"

///|
/// The programs and the folders of the suite, from the environment of the test.
priv struct Suite {
  /// The command under test.
  command : String
  /// The root of the repository, which has the kits of the stand-ins.
  repo : String
  platform : @core.Platform
}

///|
/// Reads the command under test and the root of the repository from the environment.
fn Suite::of_env() -> Suite raise {
  let path = fn(variable : String) -> String raise {
    match @env.get_env_var(variable) {
      Some(path) if !path.is_empty() => path
      _ => fail("\{variable} is not set. Run this suite with '\{task}'.")
    }
  }
  {
    command: path("MISSION_CONTROL_TEST_CLI"),
    repo: path("MISSION_CONTROL_TEST_REPO"),
    platform: @server.machine_platform(),
  }
}

///|
/// A folder of tutorial pages: its path on this machine, and the text that a report shows
/// before the name of a page.
priv struct Source {
  path : String
  shown : String
}

///|
/// A folder of fixture tutorials, in the repository.
fn Suite::fixtures(self : Suite, folder : String) -> Source raise {
  {
    path: self.join(self.repo, [
      "tests", "tutorials-acceptance", "fixtures", folder,
    ]),
    shown: "tutorials-acceptance/fixtures/\{folder}",
  }
}

///|
/// The tutorials of the docs site.
fn Suite::tutorials(self : Suite) -> Source raise {
  {
    path: self.join(self.repo, ["docs", "tutorials"]),
    shown: "docs/tutorials",
  }
}

///|
/// A path of this machine below a folder.
fn Suite::join(
  self : Suite,
  base : String,
  names : ArrayView[String],
) -> String raise {
  let separator = @core.FolderPath(base, self.platform).separator()
  [base, ..names].join(separator)
}

///|
/// What is above the folders of the chains in a scenario.
priv enum Above {
  /// The temporary folder of the machine.
  Nothing
  /// A folder with a file `mission-control.toml` that sets `kb.use`.
  ConfigFile
  /// A folder below a folder with this name, such as `.tmp`.
  DotFolder(String)
}

///|
/// The result of one chain.
priv struct ChainReport {
  /// The names of the tutorials of the chain, in order.
  names : Array[String]
  /// The report of the failure, or `None` when the chain passed.
  failure : String?
  /// The number of programs that the chain started.
  commands : Int32
  /// The tutorials that the chain started to run.
  ran : Array[String]
  /// The files and folders in the folder of the chain at its end, with `/`.
  entries : Array[String]
}

///|
/// Fails the step when the chain failed, with the report of the failure.
fn ChainReport::check(self : ChainReport) -> Unit raise {
  @expect.expect_all(s => {
    s.expect(self.failure, label=self.names.join(", ")).to_be_none()
  })
}

///|
/// The line of a chain in the report of a run.
fn ChainReport::line(self : ChainReport) -> String {
  match self.failure {
    None => "pass \{self.names.join(", ")}"
    Some(failure) => "fail \{self.names.join(", ")}\n\{failure}"
  }
}

///|
/// The result of a run of the suite.
priv struct RunReport {
  /// The failure before the first chain.
  before : String?
  chains : Array[ChainReport]
}

///|
/// A fault of a chain, which stops it.
priv suberror ChainFailure {
  ChainFailure(String)
}

///|
/// The last lines of an output.
fn tail(text : String) -> String {
  let lines = @support.normalize(text)
  if lines.is_empty() {
    return "    (nothing)"
  }
  let start = (lines.length() - tail_lines).max(0)
  lines.iter().drop(start).map(line => "    " + line).collect().join("\n")
}

///|
/// The lines of a text after a label, with the same indent.
fn labeled(label : String, lines : Array[String]) -> String {
  let indent = " ".repeat(label.length())
  if lines.is_empty() {
    return label + "(no line)"
  }
  lines
  .mapi((i, line) => if i == 0 { label + line } else { indent + line })
  .join("\n")
}

///|
/// The text of an expected line, as the page has it.
fn expected_text(line : @support.ExpectedLine) -> String {
  match line {
    AnyLines => "..."
    Text(pieces) =>
      pieces
      .iter()
      .map(piece => {
        match piece {
          Literal(text) => text
          Any => "..."
        }
      })
      .collect()
      .join("")
  }
}

///|
/// What a command did.
priv struct Ran {
  line : String
  exit : Int32
  stdout : String
  stderr : String
}

///|
/// The output of a command for a report.
fn Ran::outputs(self : Ran) -> String {
  "  standard output (last \{tail_lines} lines):\n\{tail(self.stdout)}\n  standard error (last \{tail_lines} lines):\n\{tail(self.stderr)}"
}

///|
/// The state of a chain while it runs.
priv struct ChainRun {
  suite : Suite
  source : Source
  /// The folder of the chain, which is the root of each folder of a tutorial.
  root : String
  /// The variables of each command: the home folder, the user folder and the base
  /// folder of the chain.
  variables : Map[String, String]
  /// The folder for a copy of a program with the ending `.exe`.
  tools : String
  mut folder : @support.Folder
  mut file : String
  mut line : Int32
  mut last : Ran?
  mut commands : Int32
}

///|
/// Stops the chain with a failure at the current block.
fn ChainRun::fail(self : ChainRun, message : String) -> ChainFailure {
  ChainFailure("  \{self.source.shown}/\{self.file}:\{self.line}: \{message}")
}

///|
/// The path of this machine of a folder of the chain.
fn ChainRun::path(self : ChainRun, folder : @support.Folder) -> String raise {
  self.suite.join(self.root, folder.names())
}

///|
/// The folder or the file of a path of the current block.
fn ChainRun::target(
  self : ChainRun,
  path : @support.TutorialPath,
  command : String,
) -> @support.Folder raise ChainFailure {
  self.folder.join(path) catch {
    _ =>
      raise self.fail(
        "`\{command}`: the path `\{path}` leaves the folder of the tutorial",
      )
  }
}

///|
/// True when a path is a folder.
async fn is_folder(path : String) -> Bool {
  @fs.exists(path) && @fs.kind(path) is Directory
}

///|
/// Copies a folder tree.
async fn copy_tree(from : String, to : String, separator : String) -> Unit {
  @fs.mkdir(to)
  for name in @fs.readdir(from, include_hidden=true, sort=true) {
    let source = from + separator + name
    let target = to + separator + name
    if @fs.kind(source) is Directory {
      copy_tree(source, target, separator)
    } else {
      @fs.write_file(
        target,
        @fs.read_file(source).binary(),
        create_mode=CreateNew,
      )
    }
  }
}

///|
/// The files and folders below a folder, with `/`, in order.
async fn entries(folder : String, separator : String) -> Array[String] {
  let out = []
  async fn visit(path : String, shown : String) -> Unit {
    for name in @fs.readdir(path, include_hidden=true, sort=true) {
      let entry = if shown.is_empty() { name } else { shown + "/" + name }
      out.push(entry)
      let child = path + separator + name
      if @fs.kind(child) is Directory && out.length() < 5000 {
        visit(child, entry)
      }
    }
  }
  if @fs.exists(folder) {
    visit(folder, "")
  }
  out
}

///|
/// The file that the system starts for a program of a run block.
async fn ChainRun::program(self : ChainRun, name : String) -> String {
  if name == @support.command_under_test {
    return self.suite.command
  }
  let platform = self.suite.platform
  let folders = @support.path_folders(
    @env.get_env_var("PATH").unwrap_or(""),
    platform,
  )
  let present = []
  for folder in folders {
    for file in @support.program_files(folder, name) {
      if @fs.exists(file) &&
        @fs.kind(file) is Regular &&
        (platform is Windows || @fs.can_execute(file)) {
        present.push(file)
      }
    }
  }
  match @support.find_program(name, folders.iter().collect()[:], present[:]) {
    Found(file) => file
    NeedsCopy(file) => {
      let copy = self.suite.join(self.tools, ["\{name}.exe"])
      if !@fs.exists(copy) {
        @fs.mkdir(self.tools, recursive=true, allow_exist=true)
        @fs.write_file(
          copy,
          @fs.read_file(file).binary(),
          create_mode=CreateOrTruncate,
        )
      }
      copy
    }
    Absent =>
      raise self.fail(
        "the program `\{name}` is not on the PATH. Run the tutorials with `\{task}`, which installs the tools of the tutorials",
      )
  }
}

///|
/// Starts a program of a run block in the current folder, without a shell.
async fn ChainRun::start(
  self : ChainRun,
  command : @support.CommandLine,
  call : @support.ProgramCall,
) -> Ran {
  let program = self.program(call.program)
  let variables = self.variables.copy()
  for variable in call.variables {
    variables[variable.name] = variable.value
  }
  let input = @process.redirect_from_file(
    if self.suite.platform is Windows {
      "NUL"
    } else {
      "/dev/null"
    },
  )
  self.commands += 1
  let (exit, stdout, stderr) = @async.with_timeout(
    command_limit,
    () => {
      @process.collect_output(
        program,
        call.args.iter().collect(),
        extra_env=variables,
        stdin=input,
        cwd=self.path(self.folder),
        no_console_window=true,
      )
    },
    error=self.fail("`\{command.text}` did not end in \{command_limit} ms"),
  ) catch {
    ChainFailure(_) as failure => raise failure
    error => raise self.fail("`\{command.text}` did not start: \{error}")
  }
  { line: command.text, exit, stdout: stdout.text(), stderr: stderr.text(), }
}

///|
/// Runs one command of a run block, and checks its exit code.
async fn ChainRun::command(
  self : ChainRun,
  command : @support.CommandLine,
  exit : Int32,
) -> Unit {
  match command.command {
    ChangeFolder(path) => {
      let target = self.target(path, command.text)
      guard is_folder(self.path(target)) else {
        raise self.fail(
          "`\{command.text}`: the folder `\{target}` does not exist",
        )
      }
      self.folder = target
    }
    MakeFolder(path) => {
      let target = self.target(path, command.text)
      let parent = target.parent().unwrap_or(@support.Folder::root())
      guard is_folder(self.path(parent)) else {
        raise self.fail(
          "`\{command.text}`: the folder `\{parent}` does not exist, and a POSIX shell does not make it",
        )
      }
      guard !@fs.exists(self.path(target)) else {
        raise self.fail("`\{command.text}`: the folder `\{target}` exists")
      }
      @fs.mkdir(self.path(target))
    }
    Start(call) => {
      let ran = self.start(command, call)
      self.last = Some(ran)
      if ran.exit != exit {
        raise self.fail(
          "`\{command.text}` exits with \{ran.exit}, and the block expects \{exit}\n\{ran.outputs()}",
        )
      }
    }
  }
}

///|
/// Runs one block of a tutorial.
async fn ChainRun::block(self : ChainRun, block : @support.Block) -> Unit {
  match block {
    Run(run) => {
      self.last = None
      let count = run.commands.length()
      for i, command in run.commands {
        let exit = if i == count - 1 { run.exit.code() } else { 0 }
        self.command(command, exit)
      }
    }
    Expected(stream, lines) => {
      guard self.last is Some(ran) else {
        raise self.fail("the expected output has no command before it")
      }
      let text = match stream {
        Stdout => ran.stdout
        Stderr => ran.stderr
      }
      let actual = @support.actual_lines(text, self.suite.platform)
      if !@support.output_matches(lines, actual) {
        raise self.fail(
          [
            "the \{stream} of `\{ran.line}` differs (exit code \{ran.exit})",
            labeled("  expected: ", lines.iter().map(expected_text).collect()),
            labeled("  actual:   ", actual.iter().collect()),
            ran.outputs(),
          ].join("\n"),
        )
      }
    }
    File(path, text) => {
      let target = self.target(path, "file=\{path}")
      let file = self.path(target)
      if target.parent() is Some(parent) {
        @fs.mkdir(self.path(parent), recursive=true, allow_exist=true)
      }
      @fs.write_file(file, @utf8.encode(text), create_mode=CreateOrTruncate)
    }
    Shown(_, Some(stand_in)) => {
      let target = self.target(
        stand_in.folder,
        "stand-in=\{stand_in.kit.stand_in_name()}",
      )
      let source = self.suite.join(
        self.suite.repo,
        stand_in.kit.source().split("/").map(name => name.to_owned()).collect()[:],
      )
      guard !@fs.exists(self.path(target)) else {
        raise self.fail("the folder `\{target}` of the stand-in exists")
      }
      copy_tree(
        source,
        self.path(target),
        @core.FolderPath(source, self.suite.platform).separator(),
      )
    }
    Shown(_, None) => ()
  }
}

///|
/// The variables of each command of a chain: new home, user and base folders below a
/// folder.
async fn chain_variables(suite : Suite, folder : String) -> Map[String, String] {
  let home = suite.join(folder, ["home"])
  let config = suite.join(home, [".config"])
  let app_data = suite.join(home, ["AppData", "Roaming"])
  // With a new USERPROFILE, Windows gives the local application folder below it, and a
  // program such as `extism-js` fails when that folder does not exist. The suite does not
  // set LOCALAPPDATA, so the caches of the tools, such as that of Coursier, stay.
  let local_app_data = suite.join(home, ["AppData", "Local"])
  let base = suite.join(folder, ["base"])
  for path in [config, app_data, local_app_data, base] {
    @fs.mkdir(path, recursive=true)
  }
  {
    "HOME": home,
    "USERPROFILE": home,
    "XDG_CONFIG_HOME": config,
    "APPDATA": app_data,
    "MISSION_CONTROL_HOME": base,
    "NO_COLOR": "1",
  }
}

///|
/// Runs the tutorials of a chain in a new empty folder below a temporary folder. The chain
/// stops at its first failure.
async fn run_chain(
  suite : Suite,
  source : Source,
  chain : @support.Chain,
  temp : String,
  index : Int32,
) -> ChainReport {
  let names = chain.tutorials.iter().map(t => "\{t.name}").collect()
  let folder = suite.join(temp, ["chain-\{index}"])
  let root = suite.join(folder, ["work"])
  @fs.mkdir(root, recursive=true)
  let run = {
    suite,
    source,
    root,
    variables: chain_variables(suite, folder),
    tools: suite.join(folder, ["tools"]),
    folder: @support.Folder::root(),
    file: "",
    line: 0,
    last: None,
    commands: 0,
  }
  let ran = []
  let failure = try {
    for tutorial in chain.tutorials {
      ran.push("\{tutorial.name}")
      run.file = "\{tutorial.name}"
      for fence in tutorial.fences {
        run.line = fence.line
        run.block(fence.block)
      }
    }
  } catch {
    ChainFailure(text) => Some(text)
    error => Some("  \{source.shown}/\{run.file}:\{run.line}: \{error}")
  } noraise {
    _ => None
  }
  let separator = @core.FolderPath(root, suite.platform).separator()
  {
    names,
    failure,
    commands: run.commands,
    ran,
    entries: entries(root, separator),
  }
}

///|
/// The variables of the environment of the suite whose name starts with
/// `MISSION_CONTROL__`. Such a variable changes a setting of each command.
fn setting_variables(environment : Map[String, String]) -> Array[String] {
  let out = environment
    .keys()
    .filter(name => name.has_prefix("MISSION_CONTROL__"))
    .collect()
  out.sort()
  out
}

///|
/// The first folder of a path whose name starts with `.`, from the root.
fn dot_folder(path : String, platform : @core.Platform) -> String? {
  let mut folder = try @core.FolderPath(path, platform) catch {
    _ => None
  } noraise {
    folder => Some(folder)
  }
  let mut found = None
  while folder is Some(current) {
    let name = current.name()
    if name.has_prefix(".") {
      found = Some(name)
    }
    folder = current.parent()
  }
  found
}

///|
/// The checks before the first chain (SUITE-2): no variable of a setting, no dot folder in
/// the path of the temporary folder, and no setting that `config show` prints in an empty
/// folder.
async fn before_first_chain(
  suite : Suite,
  environment : Map[String, String],
  temp : String,
) -> String? {
  match setting_variables(environment) {
    [] => ()
    names =>
      return Some(
        "the variables \{names.join(", ")} of the environment change a setting of each command; remove them before you run the tutorials",
      )
  }
  if dot_folder(temp, suite.platform) is Some(name) {
    return Some(
      "the temporary folder \{temp} is below the folder `\{name}`, and `kb` does not find a bundle below a folder whose name starts with `.`; set TMPDIR (TEMP on Windows) to another folder",
    )
  }
  let folder = suite.join(temp, ["config-check"])
  let work = suite.join(folder, ["work"])
  @fs.mkdir(work, recursive=true)
  let variables = chain_variables(suite, folder)
  let input = @process.redirect_from_file(
    if suite.platform is Windows {
      "NUL"
    } else {
      "/dev/null"
    },
  )
  let (exit, stdout, stderr) = @process.collect_output(
    suite.command,
    ["config", "show"],
    extra_env=variables,
    stdin=input,
    cwd=work,
    no_console_window=true,
  )
  let shown = @support.normalize(stdout.text())
  if exit != 0 || !shown.is_empty() {
    return Some(
      [
        "`mission-control config show` in an empty folder prints a setting, so a file or a variable of this machine can change a tutorial (exit code \{exit}):",
        ..shown.iter().map(line => "    " + line).collect(),
        ..@support.normalize(stderr.text())
        .iter()
        .map(line => "    " + line)
        .collect(),
      ].join("\n"),
    )
  }
  None
}

///|
/// Reads the tutorial pages of a folder. Gives the tutorials and a failed chain for each
/// page with a markup error.
async fn read_tutorials(
  suite : Suite,
  source : Source,
) -> (Array[@support.Tutorial], Array[ChainReport]) {
  let tutorials = []
  let failures = []
  if !@fs.exists(source.path) {
    return (tutorials, failures)
  }
  for file in @fs.readdir(source.path, sort=true) {
    guard file.has_suffix(".md") && file != @support.entry_page else {
      continue
    }
    let failed = (text : String) => {
      failures.push({
        names: [file],
        failure: Some(text),
        commands: 0,
        ran: [],
        entries: [],
      })
    }
    let name = @support.TutorialName(file) catch {
      _ => {
        failed(
          "  \{source.shown}/\{file}: the name of the page is not a tutorial name",
        )
        continue
      }
    }
    let text = @fs.read_file(suite.join(source.path, [file])).text()
    let tutorial = @support.Tutorial::parse(name, text) catch {
      MarkupErrors(errors) => {
        failed(
          errors.iter().map(e => "  \{source.shown}/\{e}").collect().join("\n"),
        )
        continue
      }
    }
    tutorials.push(tutorial)
  }
  (tutorials, failures)
}

///|
/// Runs the chains of the tutorials of a folder, or only the chain whose last tutorial has
/// the name `only`. Each chain runs in a new empty folder below one temporary folder, which
/// the function removes at the end.
async fn run_tutorials(
  suite : Suite,
  source : Source,
  variables : Map[String, String],
  above : Above,
  only : String?,
) -> RunReport {
  let base = @fs.realpath(@fs.tmpdir(prefix="mc-tutorials-"))
  defer @async.protect_from_cancel(() => remove_folder(suite, base))
  let temp = match above {
    Nothing => base
    ConfigFile => {
      @fs.write_file(
        suite.join(base, ["mission-control.toml"]),
        @utf8.encode("[kb]\nuse = [\"./rules/house.yaml\"]\n"),
        create_mode=CreateNew,
      )
      let temp = suite.join(base, ["run"])
      @fs.mkdir(temp)
      temp
    }
    DotFolder(name) => {
      let temp = suite.join(base, [name, "run"])
      @fs.mkdir(temp, recursive=true)
      @fs.realpath(temp)
    }
  }
  let environment = @env.get_env_vars()
  for name, value in variables {
    environment[name] = value
  }
  if before_first_chain(suite, environment, temp) is Some(text) {
    println("fail before the first chain\n  \{text}")
    { before: Some(text), chains: [], }
  } else {
    run_all(suite, source, temp, only)
  }
}

///|
/// Runs each chain of a folder of tutorials, one after the other.
async fn run_all(
  suite : Suite,
  source : Source,
  temp : String,
  only : String?,
) -> RunReport {
  let (tutorials, failures) = read_tutorials(suite, source)
  let broken = failures.filter_map(report => {
    try @support.TutorialName(report.names[0]) catch {
      _ => None
    } noraise {
      name => Some(name)
    }
  })
  let found = @support.chains(tutorials[:], broken=broken[:])
  for failure in found.failures {
    failures.push({
      names: ["\{failure.last}"],
      failure: Some("  \{source.shown}/\{failure.error}"),
      commands: 0,
      ran: [],
      entries: [],
    })
  }
  let reports = failures.filter(report => {
    only is None || report.names.last() == only
  })
  for i, chain in found.chains {
    let last = "\{chain.last().name}"
    guard only is None || only == Some(last) else { continue }
    reports.push(run_chain(suite, source, chain, temp, i))
  }
  for report in reports {
    println(report.line())
  }
  { before: None, chains: reports, }
}

///|
/// Removes the temporary folder of a run. A program that ends can have a file open for a
/// moment, so the function tries for some time.
async fn remove_folder(suite : Suite, path : String) -> Unit {
  let folder = @core.FolderPath(path, suite.platform) catch { _ => return }
  let end = @async.now() + 10_000
  for ;; {
    @server.remove_tree(folder) catch {
      error => {
        guard @async.now() < end else {
          println("the folder \{path} is still there: \{error}")
          return
        }
        @async.sleep(100)
        continue
      }
    }
    break
  }
}

///|
/// Checks that each chain of the tutorials of the docs site has a scenario in a feature
/// file: a step `When the suite runs the chain of "<last tutorial>"`.
async fn Suite::check_scenarios(self : Suite, feature : String) -> Unit {
  let text = @fs.read_file("tutorials-acceptance/features/\{feature}").text()
  let marker = "When the suite runs the chain of \""
  let scenarios = []
  for line in text.split("\n") {
    if line.trim().strip_prefix(marker) is Some(rest) &&
      rest.split_once("\"") is Some((name, _)) {
      scenarios.push(name.to_owned())
    }
  }
  let (tutorials, failures) = read_tutorials(self, self.tutorials())
  let continued = tutorials.filter_map(t => t.continues.map(name => "\{name}"))
  let ends = []
  for tutorial in tutorials {
    let name = "\{tutorial.name}"
    if !continued.contains(name) {
      ends.push(name)
    }
  }
  for report in failures {
    ends.push(report.names[0])
  }
  @expect.expect_all(s => {
    for name in ends {
      s
      .expect(scenarios, label="the scenarios of \{feature}")
      .to_contain_element(name)
    }
    for name in scenarios {
      s
      .expect(ends, label="the chains of docs/tutorials")
      .to_contain_element(name)
    }
  })
}
