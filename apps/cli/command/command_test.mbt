///|
/// A host over an in-memory file system, working in `/w`.
fn host(
  files~ : Array[(String, String)] = [],
  stdin~ : String = "",
) -> @command.Host {
  let store = @memory.MemoryStore()
  for file in files {
    store.put(@okf.StorePath(file.0) catch { _ => panic() }, file.1)
  }
  {
    store,
    config_files: @settings.StoreFiles(store),
    working_dir: "/w",
    env_vars: Map([]),
    platform: Some(Linux),
    read_stdin: fn() { stdin },
    read_stdin_line: None,
    clock: @okf.FixedClock(@okf.Instant::of_millis(0L)),
    launcher: launcher(),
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
  }
}

///|
fn stdout(outcome : @command.Outcome) -> Array[String] {
  outcome.lines.filter_map(l => if l is Stdout(t) { Some(t) } else { None })
}

///|
fn stderr(outcome : @command.Outcome) -> Array[String] {
  outcome.lines.filter_map(l => if l is Stderr(t) { Some(t) } else { None })
}

///|
async test "version prints the contract version" {
  let outcome = @command.execute(["version"], host())
  assert_eq(stdout(outcome), [
    "mission-control " + @contracts.version().to_string(),
  ])
  assert_eq(outcome.exit.to_int(), 0)
}

///|
async test "help is the default and lists the nouns" {
  let outcome = @command.execute([], host())
  assert_eq(stdout(outcome), [
    "Usage: mission-control <command>\n\nCommands:\n  kb                 Check and inspect knowledge bundles\n  config             Show the configuration\n  project            Add, remove, list and show projects\n  workspace          List and show peer workspaces\n  run                List the work in flight of a project\n  product            List, author, archive, and manage products, suites, and components\n  dictionary         Show, change and audit the terms of the Data Dictionary\n  agent              List providers and run AI agent sessions\n  tool               Discover, describe, and invoke Mission Control tools\n  web                Open Mission Control in the browser\n  token              Issue an access code to reconnect a browser view\n  desktop            Open Mission Control in a window\n  desktop install    Install the desktop app\n  desktop update     Update the desktop app\n  status             Show the instances of Mission Control that run\n  stop               Stop Mission Control\n  serve              Run the server of Mission Control in this terminal\n  mcp                Run the opt-in stdio MCP adapter for Mission Control tools\n  doctor             Diagnose environment, configuration, mounts, and workspace setup\n  help               Print this help\n  version            Print the version",
  ])
}

///|
async test "an unknown command is a usage error" {
  let outcome = @command.execute(["nope"], host())
  assert_eq(stderr(outcome)[0], "mission-control: unknown command 'nope'")
  assert_eq(outcome.exit.to_int(), 2)
  assert_eq(stdout(outcome), [])
}

///|
async test "a noun without a verb prints the usage of the noun" {
  let outcome = @command.execute(["kb", "rules"], host())
  assert_eq(outcome.exit.to_int(), 2)
  let text = stderr(outcome)[0]
  assert_true(text.has_prefix("Usage: mission-control kb rules <command>"))
  assert_true(text.contains("  kb rules test "))
}

///|
async test "group help forms print usage to stdout and exit 0" {
  for args in [["kb", "help"], ["kb", "--help"], ["kb", "-h"], ["help", "kb"]] {
    let outcome = @command.execute(args, host())
    assert_eq(outcome.exit.to_int(), 0)
    assert_eq(stderr(outcome), [])
    let text = stdout(outcome)[0]
    assert_true(text.has_prefix("Usage: mission-control kb <command>"))
    assert_true(text.contains("  kb validate "))
  }
  let nested = @command.execute(["kb", "rules", "help"], host())
  assert_eq(nested.exit.to_int(), 0)
  assert_true(
    stdout(nested)[0].has_prefix("Usage: mission-control kb rules <command>"),
  )
  let project_help = @command.execute(["project", "help"], host())
  assert_eq(project_help.exit.to_int(), 0)
  assert_true(
    stdout(project_help)[0].has_prefix(
      "Usage: mission-control project <command>",
    ),
  )
  let cmd_help = @command.execute(["help", "kb", "validate"], host())
  assert_eq(cmd_help.exit.to_int(), 0)
  assert_true(
    stdout(cmd_help)[0].has_prefix("Usage: mission-control kb validate "),
  )
  let bad = @command.execute(["help", "nope"], host())
  assert_eq(bad.exit.to_int(), 2)
  assert_eq(stderr(bad)[0], "mission-control: unknown command 'nope'")
}

///|
async test "an invalid option is a usage error that names it" {
  let outcome = @command.execute(["kb", "validate", "--format", "xml"], host())
  assert_eq(outcome.exit.to_int(), 2)
  assert_eq(
    stderr(outcome)[0],
    "mission-control: 'xml' is not a valid value of '--format': use text or jsonl",
  )
}

///|
async test "config show lists each setting with its origin" {
  let files = [
    (
      "w/mission-control.yaml", "kb:\n  use: [openspec]\n  disable: [link-broken]\n",
    ),
  ]
  let jsonl = @command.execute(
    ["config", "show", "--format", "jsonl"],
    host(files~),
  )
  assert_eq(jsonl.exit.to_int(), 0)
  let lines = stdout(jsonl)
  assert_true(lines.length() >= 2)
  for line in lines {
    guard @output.Line::parse(line).record() is Setting(setting) else {
      fail("not a setting: \{line}")
    }
    if setting.key == "kb.use" {
      assert_eq(setting.origin, "/w/mission-control.yaml")
      assert_eq(setting.value, Json::array([Json::string("openspec")]))
    }
  }
  let text = @command.execute(["config", "show"], host(files~))
  assert_true(
    stdout(text).contains("kb.use = [\"openspec\"]  (/w/mission-control.yaml)"),
  )
}

///|
async test "exit codes run from 0 to 255" {
  assert_eq(@command.ExitCode::success().to_int(), 0)
  assert_eq(@command.ExitCode::failure().to_int(), 1)
  assert_eq(@command.ExitCode::usage().to_int(), 2)
  assert_eq(@command.ExitCode::ExitCode(255).to_int(), 255)
  for value in [-1, 256] {
    let refused = try @command.ExitCode::ExitCode(value) catch {
      e => Some(e)
    } noraise {
      _ => None
    }
    assert_eq(refused, Some(InvalidExitCode(value)))
  }
}

///|
async test "a failure after the start ends with an error record and exit code 1" {
  let files = [("w/mission-control.yaml", "kb: [unclosed\n")]
  let jsonl = @command.execute(
    ["config", "show", "--format", "jsonl"],
    host(files~),
  )
  assert_eq(jsonl.exit.to_int(), 1)
  let lines = stdout(jsonl)
  guard lines.last() is Some(last) &&
    @output.Line::parse(last).record() is Error(error) else {
    fail("no error record")
  }
  assert_true(error.message.has_prefix("cannot read the configuration"))
  assert_true(
    stderr(jsonl)[0].has_prefix(
      "mission-control: cannot read the configuration",
    ),
  )
  // Text mode writes no record, only the message.
  let text = @command.execute(["config", "show"], host(files~))
  assert_eq(text.exit.to_int(), 1)
  assert_eq(stdout(text), [])
}

///|
async test "--help after a command prints its usage" {
  let outcome = @command.execute(["kb", "validate", "--help"], host())
  assert_eq(outcome.exit.to_int(), 0)
  let text = stdout(outcome)[0]
  assert_true(text.has_prefix("Usage: mission-control kb validate [TARGET...]"))
  assert_true(text.contains("--related[=DEPTH]"))
}

///|
async test "the kb commands run on Windows" {
  let windows = { ..host(), platform: Some(Windows), working_dir: "C:\\w", }
  let outcome = @command.execute(["kb", "validate"], windows)
  assert_eq(outcome.exit.to_int(), 2)
  assert_eq(stderr(outcome), [
    "mission-control: no OKF bundle is at or above 'C:\\w'",
  ])
  assert_eq(@command.execute(["version"], windows).exit.to_int(), 0)
  assert_eq(@command.execute(["config", "show"], windows).exit.to_int(), 0)
}
