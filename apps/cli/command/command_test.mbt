///|
/// A host over an in-memory file system, working in `/w`.
fn host(
  files~ : Array[(String, String)] = [],
  stdin~ : String = "",
) -> @command.Host {
  let store = @memory.MemoryStore()
  // The inquiries of the core read the same files as the document store.
  let workspace_files = @command.MemoryFiles::new()
  for file in files {
    store.put(@okf.StorePath(file.0) catch { _ => panic() }, file.1)
    workspace_files.add_file(
      @core.FolderPath("/" + file.0, Linux) catch {
        _ => panic()
      },
      file.1,
    )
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
    workspace_files,
    repo_setup: @command.NoopRepoSetupHost::{ },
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
    "Usage: mission-control <command>\n\nCommands:\n  kb                 Check and inspect knowledge bundles\n  config             Show the configuration\n  project            Add, remove, list and show projects\n  workspace          List and show peer workspaces\n  run                List and manage runs and live workflow runs of a project\n  trigger            Inspect and control workflow triggers\n  approval           Review pending trigger requests\n  action             Inspect pending trigger actions\n  product            List, author, archive, and manage products, suites, and components\n  planning           Show the milestones, workstreams and roadmaps of a project\n  workflow           List, show, validate, and inspect workflows\n  intent             Inspect, adopt, materialize, and reconcile product-to-framework intent\n  work               Track GitHub issues, Discussions and failed Actions attempts\n  ledger             Record and query workflow ledger discoveries, revisions, and intent handoffs\n  dictionary         Show, change and audit the terms of the Data Dictionary\n  agent              List providers and run AI agent sessions\n  tool               Discover, describe, and invoke Mission Control tools\n  decision           Evaluate and replay deterministic Rego delivery decisions\n  attest             Record, verify, revoke, and publish commit- and digest-bound attestations\n  release            Inspect channel grades, post-release verification, and release promotion\n  flag               Manage and evaluate out-of-band runtime feature flags\n  campaign           Export redaction-safe Delivery Campaign briefings\n  improve            Review evidence and decide workflow improvements\n  web                Open Mission Control in the browser\n  token              Issue an access code to reconnect a browser view\n  desktop            Open Mission Control in a window\n  desktop install    Install the desktop app\n  desktop update     Update the desktop app\n  status             Show the instances of Mission Control that run\n  stop               Stop Mission Control\n  serve              Run the server of Mission Control in this terminal\n  mcp                Run the opt-in stdio MCP adapter for Mission Control tools\n  doctor             Diagnose environment, configuration, mounts, and workspace setup\n  setup              Resume guided setup for this instance or a repository\n  dry                Report duplication and possible reuse from a source snapshot on stdin\n  help               Print this help\n  version            Print the version",
  ])
}

///|
async test "intent noun without verb prints intent usage to stderr and exits 2" {
  let outcome = @command.execute(["intent"], host())
  assert_eq(outcome.exit.to_int(), 2)
  assert_eq(stdout(outcome), [])
  let text = stderr(outcome)[0]
  assert_true(text.has_prefix("Usage: mission-control intent <command>"))
  assert_true(text.contains("intent status"))
  assert_true(text.contains("intent adopt"))
  assert_true(text.contains("intent materialize"))
  assert_true(text.contains("intent reconcile"))
}

///|
async test "intent reconcile --approve without --draft-digest exits 2" {
  let outcome = @command.execute(
    ["intent", "reconcile", "kb/bookmarks/removal.md", "--approve"],
    host(),
  )
  assert_eq(outcome.exit.to_int(), 2)
  assert_eq(stdout(outcome), [])
  assert_true(stderr(outcome)[0].contains("--draft-digest"))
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

///|
priv struct WorkflowProbeLauncher {
  calls : Array[String]
  info_reply : @app.AppInfo
  show_reply : @app.WorkflowDetailReply?
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn start(
  _,
  name,
  _,
  late~,
) {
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
impl @command.Launcher for WorkflowProbeLauncher with fn start_desktop(
  _,
  _,
  folder~,
  late~,
) {
  ignore((folder, late))
  raise NotReachable("no desktop")
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn running(_, _) {
  []
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn link(_, _, _, _) {
  raise NotReachable("no link")
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn call(
  self,
  _,
  name,
  _request,
) {
  self.calls.push(name)
  let root = @core.FolderPath::FolderPath("/w", Linux) catch { _ => panic() }
  let proj_id = @core.project_id_of(Folder(root))
  let ws_id = @core.workspace_id_of(root)
  match name {
    "app_info" => self.info_reply.to_json()
    "list_projects" => {
      let p : @app.Project = {
        id: proj_id,
        title: @app.ProjectTitle("demo") catch {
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
      ToJson::to_json([p])
    }
    "resolve_launch_target" =>
      @app.WorkspaceRef::{ project: proj_id, workspace: ws_id, }.to_json()
    "list_workspaces" => {
      let ws : @app.Workspace = {
        id: ws_id,
        name: @app.WorkspaceName("main") catch {
          _ => panic()
        },
        path: "/w",
        backend: @app.BackendId::folder(),
        folder: Present,
        position: Unversioned,
        opened: None,
      }
      let set = @app.WorkspaceSet([ws], default_id=ws.id) catch { _ => panic() }
      @app.ProjectWorkspaces::Populated(set).to_json()
    }
    "show_workflow" =>
      match self.show_reply {
        Some(reply) => reply.to_json()
        None => raise Refused("no show reply")
      }
    _ => raise Refused("unexpected call: \{name}")
  }
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn stop(_, _) {
  raise NotReachable("no stop")
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn post_tool_json(
  _,
  _,
  _,
  _,
) {
  raise NotReachable("no tool")
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn post_hosted_tool_json(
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
impl @command.Launcher for WorkflowProbeLauncher with fn serve(
  _,
  _,
  _,
  ready~,
  permit~,
  extension_host~,
) {
  ignore((ready, permit, extension_host))
  raise NotReachable("no serve")
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn open_browser(_, _) {
  Opened
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn code(_, _, _) {
  raise NotReachable("no code")
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn copy_to_clipboard(_, _) {
  Copied
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn stream_agent_session(
  _,
  _,
  session_id~,
  after~,
  turn_id~,
  on_event~,
) {
  ignore((session_id, after, turn_id, on_event))
  raise NotReachable("no stream")
}

///|
impl @command.Launcher for WorkflowProbeLauncher with fn probe_agent_providers(
  _,
  _,
) {
  []
}

///|
async test "workflow commands reject base 0.15.0 server omitting workflow_contract_version before any workflow RPC" {
  let instance = @app.InstanceName::of_channel(Stable)
  // Case 1: base 0.15.0 server omits workflow_contract_version (`None`).
  let probe_omitted : WorkflowProbeLauncher = {
    calls: [],
    info_reply: {
      instance,
      version: @contracts.version(),
      workflow_contract_version: None,
    },
    show_reply: None,
  }
  let res_omitted = @command.execute(
    ["workflow", "list", "--format", "jsonl"],
    { ..host(), launcher: probe_omitted, },
  )
  assert_eq(res_omitted.exit.to_int(), 1)
  assert_eq(probe_omitted.calls, ["app_info"])
  guard stdout(res_omitted) is [line] &&
    @output.Line::parse(line).record() is Error(err) else {
    fail("expected single error record")
  }
  assert_true(err.message.contains("workflow contract version"))

  // Case 2: server advertises mismatched workflow_contract_version (`Some(1)`).
  let probe_old : WorkflowProbeLauncher = {
    calls: [],
    info_reply: {
      instance,
      version: @contracts.version(),
      workflow_contract_version: Some(1),
    },
    show_reply: None,
  }
  let res_old = @command.execute(
    ["workflow", "effective", "--format", "jsonl"],
    { ..host(), launcher: probe_old, },
  )
  assert_eq(res_old.exit.to_int(), 1)
  assert_eq(probe_old.calls, ["app_info"])
  guard stdout(res_old) is [line2] &&
    @output.Line::parse(line2).record() is Error(err2) else {
    fail("expected single error record")
  }
  assert_true(err2.message.contains("1"))
  assert_true(err2.message.contains("\{@app.workflow_contract_version}"))
}

///|
async test "workflow show preserves change-pack optional step flags and removals in text and JSONL" {
  let root = @core.FolderPath::FolderPath("/w", Linux)
  let ws_id = @core.workspace_id_of(root)
  let instance = @app.InstanceName::of_channel(Stable)
  let pack_name = @app.WireWorkflowName::WireWorkflowName("team-tweak")
  let base_name = @app.WireWorkflowName::WireWorkflowName(
    "product-lifecycle-v1",
  )
  let role_po : @app.WireWorkflowRole = {
    iri: @app.WireIri::WireIri(
      "https://mission-control.local/ns/role#product-owner",
    ),
    label: "Product owner",
  }
  let role_sec : @app.WireWorkflowRole = {
    iri: @app.WireIri::WireIri(
      "https://mission-control.local/ns/role#security-reviewer",
    ),
    label: "Security reviewer",
  }
  let detail : @app.WireWorkflowPackDetail = {
    name: pack_name,
    title: "Team Tweak",
    description: None,
    kind: ChangePack,
    extends: Some(base_name),
    layer: Workspace,
    source: PackFile(".mission-control/workflows/team-tweak.yaml"),
    active: false,
    score_floor: None,
    score_floor_overridable: None,
    initial: None,
    stages: [
      {
        id: @app.WireStageId::WireStageId("refine"),
        label: "refine",
        enabled: None,
        overridable: None,
        requires: [],
        produces: [],
        stage_steps: [
          {
            id: @app.WireStepId::WireStepId("adversarial-review"),
            label: None,
            description: None,
            enabled: None,
            overridable: None,
            roles: [role_sec],
          },
        ],
        roles: [],
        remove_roles: [role_po],
        nested_workflows: [],
        remove_workflows: [@app.WireWorkflowName::WireWorkflowName("lid-v1")],
      },
    ],
    transitions: [],
  }
  let make_probe = () => WorkflowProbeLauncher::{
    calls: [],
    info_reply: {
      instance,
      version: @contracts.version(),
      workflow_contract_version: Some(@app.workflow_contract_version),
    },
    show_reply: Some(Ready(workspace=ws_id, pack=detail)),
  }
  let text_out = @command.execute(["workflow", "show", "team-tweak"], {
    ..host(),
    launcher: make_probe(),
  })
  assert_eq(text_out.exit.to_int(), 0)
  let text = stdout(text_out).join("\n")
  assert_true(text.contains("remove-roles: Product owner"))
  assert_true(text.contains("remove-workflows: lid-v1"))
  assert_true(text.contains("- adversarial-review (roles: Security reviewer)"))
  assert_false(text.contains("[disabled]"))
  assert_false(text.contains("[enabled]"))
  let jsonl_out = @command.execute(
    ["workflow", "show", "team-tweak", "--format", "jsonl"],
    { ..host(), launcher: make_probe(), },
  )
  assert_eq(jsonl_out.exit.to_int(), 0)
  let jsonl_line = stdout(jsonl_out)[0]
  assert_true(jsonl_line.contains("\"remove_roles\":["))
  assert_true(jsonl_line.contains("\"remove_workflows\":[\"lid-v1\"]"))
  assert_false(jsonl_line.contains("\"enabled\""))
  assert_false(jsonl_line.contains("\"overridable\""))
}

///|
async test "dry uses text by default and a single versioned JSONL report or error on request" {
  let stdin =
    #|{"format":1,"files":[{"side":"candidate","repo":"r","revision":"rev","id":"urn:mc:res:01jf2m00000000000000000000","path":"test.mbt","language":"moonbit","package_name":"p","targets":["js"],"text":"pub fn a() { 1 }\nfn b() { 1 }"}]}
  let plain = @command.execute(["dry"], host(stdin~))
  assert_eq(plain.exit.to_int(), 0)
  assert_true(stdout(plain)[0].contains("change score 90/100"))
  let unsupported = stdin
    .replace_all(old="moonbit", new="unknown")
    .replace_all(old="test.mbt", new="Writer.scala")
  let partial = @command.execute(["dry"], host(stdin=unsupported))
  assert_true(
    stdout(partial)
    .join("\n")
    .contains("Writer.scala@rev · unsupported language"),
  )
  let args = ["dry", "--format", "jsonl"]
  let good = @command.execute(args, host(stdin~))
  assert_eq(stdout(good).length(), 1)
  assert_true(
    @output.Line::parse(stdout(good)[0]).record()
    is DryReport({ "change_score": 90, "findings": [_], .. }),
  )
  let bad = @command.execute(args, host(stdin="{}"))
  assert_eq(bad.exit.to_int(), 1)
  assert_true(@output.Line::parse(stdout(bad)[0]).record() is Error(_))
  let usage = @command.execute(["dry", "--format", "xml"], host())
  assert_eq(usage.exit.to_int(), 2)
  assert_true(stderr(usage)[0].contains("xml"))
}
