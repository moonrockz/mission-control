///|
/// A launcher in memory. It records its calls, and each test gives its answers.
priv struct FakeLauncher {
  calls : Array[String]
  /// The server that runs, or that `start` starts.
  server : @command.ServerInfo
  found : Array[@command.FoundInstance]
  failure : @command.LaunchFailure?
  /// Only a command of the server fails.
  refusal : String?
  projects : Array[@app.Project]
  workspaces : Map[String, @app.ProjectWorkspaces]
  sources : Map[String, @app.WorkspaceSources]
  browser : @command.BrowserOutcome
  clipboard : @command.ClipboardOutcome
  stopped : @command.StopOutcome
  is_late : Bool
  /// What the command wrote while the server ran.
  written : Array[@command.Out]
  mut written_in_serve : Int32
  agent_providers : Array[@app.AgentProviderStatus]
  agent_actions : Array[@app.AgentActionDescriptorDto]
  agent_sessions : Array[@app.AgentSessionSummaryDto]
  agent_stream_events : Array[@app.AgentSessionEvent]
  agent_apply_reply : @app.ApplyAgentProposalReply
  work_result : Result[Json, @command.LaunchFailure]?
  decision_report : @app.WorkspaceDecisionReport?
  planning_handler : ((String, Json) -> Result[Json, @command.LaunchFailure]?)?
}

///|
fn FakeLauncher::check(
  self : FakeLauncher,
  call : String,
) -> Unit raise @command.LaunchFailure {
  self.calls.push(call)
  if self.failure is Some(failure) {
    raise failure
  }
}

///|
fn choice_text(choice : @core.PortChoice) -> String {
  match choice {
    Fixed(port) => "fixed \{port.to_int()}"
    Preferred(port) => "preferred \{port.to_int()}"
    Free => "free"
  }
}

///|
impl @command.Launcher for FakeLauncher with fn start(self, name, choice, late~) {
  self.check("start \{name.to_string()} \{choice_text(choice)}")
  if self.is_late {
    late()
  }
  { ..self.server, instance: name, }
}

///|
impl @command.Launcher for FakeLauncher with fn start_desktop(
  self,
  name,
  folder~,
  late~,
) {
  let folder = folder.map(path => " \{path.to_string()}").unwrap_or("")
  self.check("desktop \{name.to_string()}\{folder}")
  if self.is_late {
    late()
  }
  { ..self.server, instance: name, }
}

///|
impl @command.Launcher for FakeLauncher with fn running(self, name) {
  self.check("running \{name.map(n => n.to_string()).unwrap_or("*")}")
  self.found.filter(found => {
    match (name, found) {
      (Some(name), Running(server, ..)) => server.instance == name
      _ => true
    }
  })
}

///|
impl @command.Launcher for FakeLauncher with fn link(
  self,
  server,
  surface,
  project,
) {
  guard surface is Browser else { raise NotReachable("not a browser link") }
  let project = project.map(id => " \{id}").unwrap_or("")
  self.check("link\{project}")
  "\{server.port.address().to_string()}/?access_token=secret"
}

///|
fn pid(short : String) -> @app.ProjectId {
  @app.ProjectId("urn:mc:proj:\{short}") catch {
    _ => panic()
  }
}

///|
fn wid(short : String) -> @app.WorkspaceId {
  @app.WorkspaceId("urn:mc:ws:\{short}") catch {
    _ => panic()
  }
}

///|
impl @command.Launcher for FakeLauncher with fn call(self, _, name, request) {
  self.check("\{name} \{request.stringify()}")
  if self.refusal is Some(text) {
    raise Refused(text)
  }
  match (name, request) {
    ("repository_setup", _) => {
      let plan : @app.RepositorySetupRequest = @json.from_json(request) catch {
        _ => raise Refused("Invalid repository setup request.")
      }
      let applied = plan.confirm == Some("reviewed")
      ToJson::to_json(@app.RepositorySetupReport::{
        path: "/w/docs",
        detected: { product: true, knowledge: false, workflow: false, },
        keep: ["Existing product"],
        add: ["Register docs"],
        conflicts: if plan.target is Starter("taken") {
          ["Location occupied"]
        } else {
          []
        },
        digest: "reviewed",
        demo: false,
        applied,
        open: if applied {
          Some({ project: pid("docs"), workspace: wid("main"), })
        } else {
          None
        },
      })
    }
    ("app_info", _) =>
      @app.AppInfo::{
        instance: self.server.instance,
        version: self.server.version,
        workflow_contract_version: None,
      }.to_json()
    (
      "query_work"
      | "change_work"
      | "query_mixed_work"
      | "change_mixed_work"
      | "query_work_projects"
      | "link_work_project",
      _,
    ) =>
      match self.work_result {
        Some(Ok(reply)) => reply
        Some(Err(error)) => raise error
        None => raise Refused("Unexpected work call.")
      }
    (
      "list_planning"
      | "refresh_counterparts"
      | "list_counterpart_choices"
      | "preview_milestone_mapping"
      | "save_milestone_mapping"
      | "create_github_milestone",
      _,
    ) =>
      match self.planning_handler {
        Some(handler) =>
          match handler(name, request) {
            Some(Ok(reply)) => reply
            Some(Err(error)) => raise error
            None => raise Refused("Unexpected planning call \{name}.")
          }
        None => raise Refused("Unexpected planning call \{name}.")
      }
    ("list_projects", _) => ToJson::to_json(self.projects)
    ("add_project", { "path": String(path), .. }) => {
      let title = match request {
        { "title": String(t), .. } => Some(t)
        _ => None
      }
      let caption = match request {
        { "caption": String(c), .. } => Some(c)
        _ => None
      }
      match self.projects.iter().find_first(project => project.path == path) {
        Some(project) =>
          @app.AddedProject::{
            project,
            addition: AlreadyListed,
            target: RepositoryOnly,
          }.to_json()
        None =>
          @app.AddedProject::{
            project: project("added-00000007", path, title?, caption?),
            addition: New,
            target: RepositoryOnly,
          }.to_json()
      }
    }
    ("remove_project", String(id)) =>
      match
        self.projects.iter().find_first(project => project.id.to_string() == id) {
        Some(project) => project.to_json()
        None => raise Refused("No project has the ID \{id}.")
      }
    ("open_project", String(id)) =>
      match
        self.projects.iter().find_first(project => project.id.to_string() == id) {
        Some(project) => project.to_json()
        None => {
          let short = if id.has_prefix("urn:mc:proj:") {
            id[12:].to_owned()
          } else {
            "p-00000001"
          }
          project(short, "/p").to_json()
        }
      }
    ("resolve_launch_target", String(path)) => {
      let mut best : @app.WorkspaceRef? = None
      let mut depth = -1
      for p in self.projects {
        let consider = (root : String, id : @app.WorkspaceId) => {
          if (path == root || path.has_prefix(root + "/")) &&
            root.length() > depth {
            depth = root.length()
            best = Some({ project: p.id, workspace: id, })
          }
        }
        match self.workspaces.get(p.id.to_string()) {
          Some(Populated(set)) =>
            for w in set.workspaces() {
              consider(w.path, w.id)
            }
          None => consider(p.path, wid(p.id.short_id()))
          _ => ()
        }
      }
      ToJson::to_json(best)
    }
    ("list_workspaces", String(id)) =>
      match self.workspaces.get(id) {
        Some(ws) => ws.to_json()
        None =>
          match
            self.projects
            .iter()
            .find_first(project => project.id.to_string() == id) {
            Some(p) => {
              let ws : @app.Workspace = {
                id: wid(p.id.short_id()),
                name: @app.WorkspaceName(p.name) catch {
                  _ => panic()
                },
                path: p.path,
                backend: p.backend,
                folder: p.folder,
                position: Unversioned,
                opened: p.opened,
              }
              let set = @app.WorkspaceSet([ws], default_id=ws.id) catch {
                _ => panic()
              }
              @app.ProjectWorkspaces::Populated(set).to_json()
            }
            None => raise Refused("No project has the ID \{id}.")
          }
      }
    (
      "open_workspace",
      { "project": String(proj_id), "workspace": String(ws_id), .. },
    ) =>
      match self.workspaces.get(proj_id) {
        Some(Populated(set)) =>
          match
            set.workspaces().iter().find_first(w => w.id.to_string() == ws_id) {
            Some(ws) => ws.to_json()
            None => raise Refused("No workspace has the ID \{ws_id}.")
          }
        _ => raise Refused("No workspace has the ID \{ws_id}.")
      }
    ("list_workspace_sources", { "workspace": String(ws_id), .. }) =>
      match self.sources.get(ws_id) {
        Some(ws_sources) => ws_sources.to_json()
        None =>
          @app.WorkspaceSources::{
            workspace: @app.WorkspaceId(ws_id) catch {
              _ => panic()
            },
            sources: [],
            problems: [],
          }.to_json()
      }
    ("list_agent_providers", _) =>
      Json::array(self.agent_providers.map(p => p.to_json()))
    ("list_agent_actions", _) =>
      Json::array(self.agent_actions.map(a => a.to_json()))
    ("apply_agent_proposal", _) => self.agent_apply_reply.to_json()
    ("list_agent_sessions", _) =>
      Json::array(self.agent_sessions.map(s => s.to_json()))
    ("read_agent_session", _) => {
      let sid = match request {
        { "session_id": String(s), .. } => s
        _ => "as-1"
      }
      let summary : @app.AgentSessionSummaryDto = match
        self.agent_sessions.get(0) {
        Some(s) => { ..s, session_id: sid, }
        None =>
          {
            session_id: sid,
            provider_id: "claude",
            status: Ready,
            mutation_policy: ReadOnly,
            action_id: "general",
            workspace_id: "/w",
            turn_count: 1,
            target_label: None,
            provenance: None,
            active_turn_id: None,
            external_handle: Some("ext-1"),
            total_usage: @app.AgentUsageDto::zero(),
            last_committed_sequence: 3L,
          }
      }
      let detail : @app.AgentSessionDetailDto = {
        summary,
        turns: [
          {
            turn_id: "turn-1",
            prompt: "Hello",
            status: Completed,
            streamed_text: "World",
            reasoning_text: "",
            answer: "World",
            structured_output: None,
            tool_activities: [],
            usage: None,
            proposals: [],
            verification: None,
          },
        ],
        last_committed_sequence: summary.last_committed_sequence,
        events: self.agent_stream_events,
      }
      detail.to_json()
    }
    ("start_agent_session", _) => {
      let reply : @app.StartAgentSessionReply = {
        session_id: "as-fake-1",
        turn_id: "turn-1",
        start_sequence: 2L,
      }
      reply.to_json()
    }
    ("send_agent_turn", _) => {
      let sid = match request {
        { "session_id": String(s), .. } => s
        _ => "as-fake-1"
      }
      let reply : @app.SendAgentTurnReply = {
        session_id: sid,
        turn_id: "turn-2",
        start_sequence: 5L,
      }
      reply.to_json()
    }
    ("cancel_agent_session", _) => {
      let sid = match request {
        { "session_id": String(s), .. } => s
        _ => "as-fake-1"
      }
      let reply : @app.CancelAgentSessionReply = {
        session_id: sid,
        turn_id: Some("turn-1"),
        status: Cancelling,
      }
      reply.to_json()
    }
    ("read_workspace_decision", _) =>
      match self.decision_report {
        Some(rep) => rep.to_json()
        None => raise Refused("no decision report stubbed")
      }
    _ => raise Refused("unknown call")
  }
}

///|
impl @command.Launcher for FakeLauncher with fn stop(self, name) {
  self.check("stop \{name.to_string()}")
  self.stopped
}

///|
impl @command.Launcher for FakeLauncher with fn post_hosted_tool_json(
  self,
  server_url~,
  token~,
  path~,
  body~,
) {
  self.check("post_hosted_tool_json \{server_url} \{path} \{token}")
  let info = self.server
  @command.Launcher::post_tool_json(self, info, path, body)
}

///|
impl @command.Launcher for FakeLauncher with fn post_tool_json(
  self,
  info,
  path,
  body,
) {
  self.check("post_tool_json \{path} \{body.stringify()}")
  if info.version.to_string() == "0.14.0" {
    return OlderServerUnsupported
  }
  match path {
    "/api/tools/list" => {
      let req : @app.ToolListRequest = @json.from_json(body) catch {
        err =>
          return JsonReply(
            status=400,
            body=@app.ToolCallReply::Err(
              tool="",
              error=@app.ToolError(ValidationError, err.to_string()),
            ).to_json(),
          )
      }
      let reply = @core.list_tools_for_caller(ExternalCaller, req)
      JsonReply(status=200, body=reply.to_json())
    }
    "/api/tools/describe" => {
      let req : @app.ToolDescribeRequest = @json.from_json(body) catch {
        err =>
          return JsonReply(
            status=400,
            body=@app.ToolCallReply::Err(
              tool="",
              error=@app.ToolError(ValidationError, err.to_string()),
            ).to_json(),
          )
      }
      match @core.describe_tool_for_caller(ExternalCaller, req) {
        Ok(desc) => JsonReply(status=200, body=desc.to_json())
        Err(err) =>
          JsonReply(
            status=err.code.http_status(),
            body=@app.ToolCallReply::Err(tool=req.tool, error=err).to_json(),
          )
      }
    }
    "/api/tools/call" => {
      let req : @app.ToolCallRequest = @json.from_json(body) catch {
        err =>
          return JsonReply(
            status=400,
            body=@app.ToolCallReply::Err(
              tool="",
              error=@app.ToolError(ValidationError, err.to_string()),
            ).to_json(),
          )
      }
      match @core.prepare_tool_call(ExternalCaller, req) {
        Err(err) =>
          JsonReply(
            status=err.code.http_status(),
            body=@app.ToolCallReply::Err(tool=req.tool, error=err).to_json(),
          )
        Ok(prepared) =>
          if prepared.command_name == "app_info" {
            JsonReply(
              status=200,
              body=@app.ToolCallReply::Ok(tool="app_info", result={
                "instance": info.instance.to_json(),
                "version": info.version.to_json(),
              }).to_json(),
            )
          } else if prepared.command_name == "read_document_text" {
            JsonReply(
              status=200,
              body=@app.ToolCallReply::Ok(tool="read_document_text", result={
                "text": "# Demo\n",
                "fingerprint": "fnv1a64:0123456789abcdef",
              }).to_json(),
            )
          } else {
            let res = @command.Launcher::call(
              self,
              info,
              prepared.command_name,
              prepared.wire_request,
            ) catch {
              Refused(msg) =>
                return JsonReply(
                  status=422,
                  body=@app.ToolCallReply::Err(
                    tool=prepared.command_name,
                    error=@app.ToolError(Refusal, msg),
                  ).to_json(),
                )
              other => raise other
            }
            JsonReply(
              status=200,
              body=@app.ToolCallReply::Ok(
                tool=prepared.command_name,
                result=res,
              ).to_json(),
            )
          }
      }
    }
    _ => OlderServerUnsupported
  }
}

///|
impl @command.Launcher for FakeLauncher with fn serve(
  self,
  name,
  choice,
  ready~,
  permit~,
  extension_host~,
) {
  ignore((permit, extension_host))
  self.check("serve \{name.to_string()} \{choice_text(choice)}")
  ready({ ..self.server, instance: name, })
  self.written_in_serve = self.written.length()
}

///|
impl @command.Launcher for FakeLauncher with fn open_browser(self, link) {
  self.calls.push("open \{link}")
  self.browser
}

///|
impl @command.Launcher for FakeLauncher with fn code(self, info, surface) {
  let kind = match surface {
    Browser => "browser"
    Desktop => "desktop"
  }
  self.check("code \{info.instance.to_string()} \{kind}")
  let code = @core.AccessCode("4829-1037") catch { _ => panic() }
  { code, expires_in_seconds: 300, }
}

///|
impl @command.Launcher for FakeLauncher with fn copy_to_clipboard(self, text) {
  self.calls.push("clipboard \{text}")
  self.clipboard
}

///|
impl @command.Launcher for FakeLauncher with fn stream_agent_session(
  self,
  info,
  session_id~,
  after~,
  turn_id~,
  on_event~,
) {
  ignore(turn_id)
  self.check("stream \{info.instance.to_string()} \{session_id} after=\{after}")
  for ev in self.agent_stream_events {
    if ev.sequence > after {
      on_event(ev)
    }
  }
}

///|
impl @command.Launcher for FakeLauncher with fn probe_agent_providers(
  self,
  _config,
) {
  self.agent_providers
}

///|
fn project(
  short : String,
  path : String,
  title? : String,
  caption? : String,
  parent? : String,
  backend~ : @app.BackendId = @app.BackendId::folder(),
  folder~ : @app.FolderState = Present,
  added~ : Int64 = 1L,
  opened? : Int64,
) -> @app.Project {
  let time = millis => @app.UnixMillis(millis) catch { _ => panic() }
  let name = path
    .split(if path.contains("\\") { "\\" } else { "/" })
    .last()
    .unwrap()
    .to_owned()
  let title_text = match title {
    Some(t) => t
    None => if name.is_empty() { path } else { name }
  }
  {
    id: pid(short),
    title: @app.ProjectTitle(title_text) catch {
      _ => panic()
    },
    caption: caption.map(c => @app.ProjectCaption(c) catch { _ => panic() }),
    name,
    registration: None,
    demo: false,
    parent,
    backend,
    path,
    folder,
    added: time(added),
    opened: opened.map(time),
  }
}

///|
fn info(
  name~ : String = "stable",
  port~ : Int32 = 3090,
  version~ : String = @contracts.version().to_string(),
) -> @command.ServerInfo {
  {
    instance: @app.InstanceName::InstanceName(name),
    version: @contracts.Version::Version(version),
    port: @core.Port(port),
  } catch {
    _ => panic()
  }
}

///|
fn launcher(
  server~ : @command.ServerInfo = info(),
  found~ : Array[@command.FoundInstance] = [],
  failure? : @command.LaunchFailure,
  refusal? : String,
  projects~ : Array[@app.Project] = [],
  workspaces~ : Map[String, @app.ProjectWorkspaces] = Map([]),
  sources~ : Map[String, @app.WorkspaceSources] = Map([]),
  browser~ : @command.BrowserOutcome = Opened,
  clipboard~ : @command.ClipboardOutcome = Copied,
  stopped~ : @command.StopOutcome = WasStopped,
  is_late~ : Bool = false,
  agent_providers~ : Array[@app.AgentProviderStatus] = [
    {
      id: "claude",
      display_name: "Claude Code",
      availability: Available(version="claude 2.1.339"),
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
  ],
  agent_actions~ : Array[@app.AgentActionDescriptorDto] = @core.builtin_agent_actions(),
  agent_sessions~ : Array[@app.AgentSessionSummaryDto] = [],
  agent_stream_events~ : Array[@app.AgentSessionEvent] = [],
  agent_apply_reply~ : @app.ApplyAgentProposalReply = Applied(
    session_id="as-fake-1",
    turn_id="turn-1",
    proposal_id="prop-turn-1",
    target_path="openspec/specs/auth/spec.md",
    applied_fingerprint="fnv1a:1234:42",
  ),
  work_result? : Result[Json, @command.LaunchFailure],
  decision_report? : @app.WorkspaceDecisionReport,
  planning_handler? : (String, Json) -> Result[Json, @command.LaunchFailure]?,
) -> FakeLauncher {
  {
    calls: [],
    server,
    found,
    failure,
    refusal,
    projects,
    workspaces,
    sources,
    browser,
    clipboard,
    stopped,
    is_late,
    written: [],
    written_in_serve: 0,
    agent_providers,
    agent_actions,
    agent_sessions,
    agent_stream_events,
    agent_apply_reply,
    work_result,
    decision_report,
    planning_handler,
  }
}

///|
fn FakeLauncher::host(
  self : FakeLauncher,
  working_dir~ : String = "/w",
  env_vars~ : Map[String, String] = Map([]),
  platform~ : @config.Platform = Linux,
) -> @command.Host {
  let host = host()
  {
    ..host,
    working_dir,
    env_vars,
    platform: Some(platform),
    launcher: self,
    write: fn(line) noraise { self.written.push(line) },
  }
}

///|
/// The version of this program, as each command prints it.
let own : String = @contracts.version().to_string()

///|
/// The name and the port of the instance of this build.
let channel : @app.InstanceName = @app.InstanceName::of_channel(
  @contracts.Channel::current(),
)

///|
let link : String = "http://127.0.0.1:3090/?access_token=secret"

///|
async test "web prints the link alone on standard output and opens it" {
  let fake = launcher()
  let outcome = @command.execute(["web"], fake.host())
  assert_eq(stdout(outcome), [link])
  assert_eq(stderr(outcome), [
    "Mission Control \{own} is running.",
    "Opened your browser. To stop Mission Control: mission-control stop",
  ])
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(fake.calls, [
    "start \{channel.to_string()} \{choice_text(@core.PortChoice::for_command(channel))}",
    "list_projects {}",
    "link",
    "open \{link}",
  ])
}

///|
async test "web with a folder adds it and opens it" {
  for
    item in [
      (".", "/code/docs"),
      ("../notes", "/code/notes"),
      ("/abs/x/", "/abs/x"),
    ] {
    let (folder, path) = item
    let fake = launcher()
    let outcome = @command.execute(
      ["web", folder],
      fake.host(working_dir="/code/docs"),
    )
    assert_eq(stdout(outcome), [link])
    assert_eq(fake.calls[1:].to_owned(), [
      "add_project {\"path\":\"\{path}\"}",
      "open_project \"urn:mc:proj:added-00000007\"",
      "link urn:mc:proj:added-00000007",
      "open \{link}",
    ])
  }
}

///|
async test "web opens the project of the current folder or the last one" {
  let projects = [
    project("code-00000001", "/code"),
    project("docs-00000002", "/code/docs"),
    project("other-00000003", "/other", opened=5L),
    project("older-00000004", "/older", opened=4L),
  ]
  for
    item in [
      ("/code/docs/a", "urn:mc:proj:docs-00000002"),
      ("/code/x", "urn:mc:proj:code-00000001"),
      ("/elsewhere", "urn:mc:proj:other-00000003"),
      ("", "urn:mc:proj:other-00000003"),
    ] {
    let (working_dir, id) = item
    let fake = launcher(projects~)
    let outcome = @command.execute(["web"], fake.host(working_dir~))
    assert_eq(outcome.exit.to_int(), 0)
    assert_eq(fake.calls[1:].to_owned(), [
      "list_projects {}",
      "open_project \"\{id}\"",
      "link",
      "open \{link}",
    ])
  }
}

///|
async test "web names a folder that the server refuses" {
  let fake = launcher(refusal="/code/nope does not exist")
  let outcome = @command.execute(["web", "/code/nope"], fake.host())
  assert_eq(stdout(outcome), [])
  assert_eq(stderr(outcome), ["mission-control: /code/nope does not exist"])
  assert_eq(outcome.exit.to_int(), 1)
}

///|
async test "a folder that is no path is a usage error" {
  let fake = launcher()
  let outcome = @command.execute(
    ["web", "C:docs"],
    fake.host(working_dir="C:\\code", platform=Windows),
  )
  assert_eq(outcome.exit.to_int(), 2)
  assert_true(stderr(outcome)[0].contains("'C:docs'"))
  assert_eq(fake.calls, [])
}

///|
async test "web can open no browser" {
  let stop = "To stop Mission Control: mission-control stop"
  let cases : Array[(Array[String], @command.BrowserOutcome, Array[String])] = [
    (["web", "--no-open"], Opened, [stop]),
    (
      ["web"],
      Skipped("an SSH session"),
      ["No browser opened, because this is an SSH session.", stop],
    ),
    (
      ["web"],
      NotOpened("xdg-open ended with 3"),
      [
        "The browser did not open: xdg-open ended with 3. Open the link in a browser.",
        stop,
      ],
    ),
  ]
  for item in cases {
    let (args, browser, lines) = item
    let fake = launcher(browser~)
    let outcome = @command.execute(args, fake.host())
    assert_eq(stdout(outcome), [link])
    assert_eq(stderr(outcome)[1:].to_owned(), lines)
    assert_eq(outcome.exit.to_int(), 0)
    assert_eq(
      fake.calls.iter().any(call => call.has_prefix("open ")),
      !args.contains("--no-open"),
    )
  }
}

///|
async test "the port option is for a new server" {
  let fake = launcher()
  let outcome = @command.execute(["web", "--port", "4000"], fake.host())
  assert_eq(outcome.exit.to_int(), 1)
  assert_eq(stdout(outcome), [])
  let text = stderr(outcome).join("\n")
  assert_true(text.contains("3090") && text.contains("4000"))
  assert_eq(fake.calls, ["start \{channel.to_string()} fixed 4000"])
  let same = launcher()
  let outcome = @command.execute(["web", "--port", "3090"], same.host())
  assert_eq(outcome.exit.to_int(), 0)
  let free = launcher()
  let outcome = @command.execute(["web", "--port", "0"], free.host())
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(free.calls[0], "start \{channel.to_string()} free")
}

///|
async test "a wrong value of an option names the value and starts nothing" {
  for item in [("--port", "70000"), ("--port", "x"), ("--instance", "../x")] {
    let fake = launcher()
    let outcome = @command.execute(["web", item.0, item.1], fake.host())
    assert_eq(outcome.exit.to_int(), 2)
    assert_true(stderr(outcome)[0].contains("'\{item.1}'"))
    assert_eq(fake.calls, [])
  }
}

///|
async test "the option wins over the variable, and the variable over the channel" {
  let nightly = Map([("MISSION_CONTROL_INSTANCE", "nightly")])
  let wrong = Map([("MISSION_CONTROL_INSTANCE", "../x")])
  let empty = Map([("MISSION_CONTROL_INSTANCE", "")])
  for
    item in [
      (nightly, ["stop"], "stop nightly"),
      (nightly, ["stop", "--instance", "insiders"], "stop insiders"),
      (wrong, ["stop", "--instance", "insiders"], "stop insiders"),
      (empty, ["stop"], "stop \{channel.to_string()}"),
    ] {
    let (env_vars, args, call) = item
    let fake = launcher()
    let outcome = @command.execute(args, fake.host(env_vars~))
    assert_eq(outcome.exit.to_int(), 0)
    assert_eq(fake.calls, [call])
  }
  for command in ["web", "desktop", "stop", "serve"] {
    let fake = launcher()
    let outcome = @command.execute([command], fake.host(env_vars=wrong))
    assert_eq(outcome.exit.to_int(), 2)
    assert_true(stderr(outcome)[0].contains("MISSION_CONTROL_INSTANCE"))
    assert_true(stderr(outcome)[0].contains("'../x'"))
    assert_eq(fake.calls, [])
  }
}

///|
async test "a command for another instance has the instance in its hints" {
  let fake = launcher()
  let outcome = @command.execute(
    ["web", "--instance", "review-42"],
    fake.host(),
  )
  assert_eq(
    stderr(outcome)[1],
    "Opened your browser. To stop Mission Control: mission-control stop --instance review-42",
  )
  // The variable is also there for the next command.
  let env_vars = Map([("MISSION_CONTROL_INSTANCE", "review-42")])
  let outcome = @command.execute(["web"], launcher().host(env_vars~))
  assert_eq(
    stderr(outcome)[1],
    "Opened your browser. To stop Mission Control: mission-control stop",
  )
}

///|
async test "web uses a server of another version and says both versions" {
  let fake = launcher(server=info(version="0.0.9"))
  let outcome = @command.execute(["web"], fake.host())
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(stdout(outcome), [link])
  assert_eq(
    stderr(outcome)[0],
    "0.0.9 is running. To use \{own}: mission-control stop, then mission-control web.",
  )
}

///|
async test "web says that it starts when this needs time" {
  let fake = launcher(is_late=true)
  @command.execute(["web"], fake.host()) |> ignore
  assert_eq(fake.written, [Stderr("Starting Mission Control...")])
}

///|
async test "each failure of a start has its text and exit code 1" {
  let reason = "The server ended during its start."
  let cases : Array[(@command.LaunchFailure, Array[String])] = [
    (
      PortInUse(@core.Port(3090)),
      [
        "mission-control: another program uses port 3090. To use a free port: mission-control web --port 0",
      ],
    ),
    (
      NotStarted(
        reason~,
        log=Some({ path: "/i/server.log", last_lines: ["one", "two"], }),
      ),
      [
        "mission-control: the server did not start. \{reason}",
        "The last lines of /i/server.log:",
        "  one",
        "  two",
      ],
    ),
    (
      NotStarted(reason~, log=Some({ path: "/i/server.log", last_lines: [], })),
      [
        "mission-control: the server did not start. \{reason}",
        "/i/server.log has no lines.",
      ],
    ),
    (
      NotReachable("The server did not answer."),
      ["mission-control: The server did not answer."],
    ),
    (
      NoRuntime("moonrun and moonx are not on the PATH."),
      [
        "mission-control: moonrun and moonx are not on the PATH. To run the server in this terminal: mission-control serve",
      ],
    ),
    (
      NoBaseFolder(MissingVariable("HOME")),
      ["mission-control: the environment variable HOME is not set"],
    ),
    (
      NoBaseFolder(NotAbsolute(variable="MISSION_CONTROL_HOME", value="a/b")),
      [
        "mission-control: the environment variable MISSION_CONTROL_HOME has the value 'a/b', which is not an absolute path",
      ],
    ),
  ]
  for item in cases {
    let (failure, lines) = item
    let outcome = @command.execute(["web"], launcher(failure~).host())
    assert_eq(stdout(outcome), [])
    assert_eq(stderr(outcome), lines)
    assert_eq(outcome.exit.to_int(), 1)
    let jsonl = @command.execute(
      ["web", "--format", "jsonl"],
      launcher(failure~).host(),
    )
    assert_eq(stderr(jsonl), lines)
    guard stdout(jsonl) is [line] &&
      @output.Line::parse(line).record() is Error(error) else {
      fail("no error record")
    }
    assert_eq("mission-control: \{error.message}", lines[0])
    assert_eq(
      error.path,
      match failure {
        NotStarted(log=Some(log), ..) => Some(log.path)
        _ => None
      },
    )
  }
}

///|
async test "web writes one record" {
  let fake = launcher()
  let outcome = @command.execute(
    ["web", "/code/docs", "--no-open", "--format", "jsonl"],
    fake.host(),
  )
  guard stdout(outcome) is [line] &&
    @output.Line::parse(line).record() is WebReady(ready) else {
    fail("no web.ready record")
  }
  assert_eq(ready, {
    instance: channel,
    version: @contracts.version(),
    address: @core.Port(3090).address(),
    link,
    project: Some(pid("added-00000007")),
  })
}

///|
async test "desktop starts the app and says how to stop the server" {
  let fake = launcher()
  let outcome = @command.execute(["desktop"], fake.host())
  assert_eq(fake.calls, ["desktop \{channel.to_string()}"])
  assert_eq(stdout(outcome), ["Started the desktop app."])
  assert_eq(stderr(outcome), [
    "Mission Control \{own} is running at http://127.0.0.1:3090.",
    "It continues when you close the window. To stop it: mission-control stop",
  ])
  assert_eq(outcome.exit.to_int(), 0)
}

///|
async test "desktop gives the app the instance and the complete folder" {
  let cases : Array[(@config.Platform, String, String, String)] = [
    (Linux, "/code/docs", ".", "/code/docs"),
    (Linux, "/code/docs", "../notes", "/code/notes"),
    (Windows, "C:\\code\\docs", "..\\notes", "C:\\code\\notes"),
  ]
  for item in cases {
    let (platform, working_dir, folder, path) = item
    let fake = launcher()
    let outcome = @command.execute(
      ["desktop", folder, "--instance", "dev"],
      fake.host(platform~, working_dir~),
    )
    assert_eq(outcome.exit.to_int(), 0)
    let json = Json::string(path).stringify()
    // The app opens the project also. The list has it when the command ends.
    assert_eq(fake.calls, [
      "desktop dev \{path}",
      "add_project {\"path\":\{json}}",
    ])
    assert_eq(
      stderr(outcome)[1],
      "It continues when you close the window. To stop it: mission-control stop --instance dev",
    )
  }
}

///|
async test "desktop uses the instance of the variable" {
  let fake = launcher()
  let env_vars = Map([("MISSION_CONTROL_INSTANCE", "nightly")])
  @command.execute(["desktop"], fake.host(env_vars~)) |> ignore
  assert_eq(fake.calls, ["desktop nightly"])
}

///|
async test "desktop writes one record" {
  for
    item in [
      (["desktop"], None),
      (["desktop", "/code/docs"], Some(pid("added-00000007"))),
    ] {
    let (args, project) = item
    let outcome = @command.execute(
      [..args, "--format", "jsonl"],
      launcher().host(),
    )
    guard stdout(outcome) is [line] &&
      @output.Line::parse(line).record() is DesktopStarted(started) else {
      fail("no desktop.started record")
    }
    assert_eq(started, {
      instance: channel,
      version: @contracts.version(),
      address: @core.Port(3090).address(),
      project,
    })
    assert_eq(outcome.exit.to_int(), 0)
  }
}

///|
async test "desktop without an app names the web command" {
  let cases : Array[(String?, Array[String], Array[String])] = [
    (
      None,
      ["desktop"],
      [
        "mission-control: the desktop app is not installed", "To install it: mission-control desktop install",
        "Use the same UI in your browser: mission-control web",
      ],
    ),
    (
      Some("/opt/nope"),
      ["desktop", "--instance", "dev"],
      [
        "mission-control: the desktop app is not installed", "MISSION_CONTROL_DESKTOP has the value '/opt/nope', and no app is there. It must be a complete path.",
        "To install it: mission-control desktop install", "Use the same UI in your browser: mission-control web --instance dev",
      ],
    ),
  ]
  for item in cases {
    let (asked, args, lines) = item
    let fake = launcher(failure=DesktopMissing(asked~))
    let outcome = @command.execute(args, fake.host())
    assert_eq(stdout(outcome), [])
    assert_eq(stderr(outcome), lines)
    assert_eq(outcome.exit.to_int(), 1)
    let outcome = @command.execute([..args, "--format", "jsonl"], fake.host())
    guard stdout(outcome) is [line] &&
      @output.Line::parse(line).record() is Error(error) else {
      fail("no error record")
    }
    assert_eq(error.message, "the desktop app is not installed")
    assert_eq(stderr(outcome), lines)
  }
}

///|
async test "each failure of desktop has its text and exit code 1" {
  let cases : Array[(@command.LaunchFailure, Array[String])] = [
    (
      NotStarted(
        reason="The server did not answer in 10 seconds.",
        log=Some({ path: "/i/server.log", last_lines: ["one", "two"], }),
      ),
      [
        "mission-control: the server did not start. The server did not answer in 10 seconds.",
        "The last lines of /i/server.log:", "  one", "  two",
      ],
    ),
    (
      DesktopNotStarted(path="/d/app", reason="Permission denied"),
      [
        "mission-control: the desktop app /d/app did not start: Permission denied",
      ],
    ),
    (
      Refused("/code/nope does not exist"),
      ["mission-control: /code/nope does not exist"],
    ),
  ]
  for item in cases {
    let (failure, lines) = item
    let fake = launcher(failure~)
    let outcome = @command.execute(["desktop", "/code/nope"], fake.host())
    assert_eq(stdout(outcome), [])
    assert_eq(stderr(outcome), lines)
    assert_eq(outcome.exit.to_int(), 1)
    assert_eq(fake.calls.length(), 1)
  }
}

///|
async test "desktop says that it starts when this needs time" {
  let fake = launcher(is_late=true)
  @command.execute(["desktop"], fake.host()) |> ignore
  assert_eq(fake.written, [Stderr("Starting Mission Control...")])
}

///|
async test "status shows each instance that runs" {
  let found : Array[@command.FoundInstance] = [
    Running(
      info(name="nightly", port=3092, version="0.6.0"),
      views=@output.Count(1),
    ),
    Running(info(version="0.5.10"), views=@output.Count(0)),
  ]
  let all = launcher(found~)
  let outcome = @command.execute(["status"], all.host())
  assert_eq(all.calls, ["running *"])
  assert_eq(stdout(outcome), [
    "nightly  0.6.0   http://127.0.0.1:3092  1 view", "stable   0.5.10  http://127.0.0.1:3090  0 views",
  ])
  assert_eq(outcome.exit.to_int(), 0)
  let one = launcher(found~)
  let outcome = @command.execute(
    ["status", "--instance", "nightly"],
    one.host(),
  )
  assert_eq(one.calls, ["running nightly"])
  assert_eq(stdout(outcome), ["nightly  0.6.0  http://127.0.0.1:3092  1 view"])
  let outcome = @command.execute(
    ["status", "--format", "jsonl"],
    launcher(found~).host(),
  )
  let records = stdout(outcome).map(line => @output.Line::parse(line).record())
  guard records is [ServerStatus(first), ServerStatus(second)] else {
    fail("no server.status records")
  }
  assert_eq(first.instance.to_string(), "nightly")
  assert_eq(second.views.to_int(), 0)
  assert_eq(second.address.to_string(), "http://127.0.0.1:3090")
}

///|
/// The variable selects the instance that a command uses. `status` shows all of them.
async test "status without the option shows all instances" {
  let fake = launcher()
  let env_vars = Map([("MISSION_CONTROL_INSTANCE", "nightly")])
  @command.execute(["status"], fake.host(env_vars~)) |> ignore
  assert_eq(fake.calls, ["running *"])
}

///|
async test "status says that nothing runs" {
  for args in [["status"], ["status", "--format", "jsonl"]] {
    let outcome = @command.execute(args, launcher().host())
    assert_eq(stdout(outcome), [])
    assert_eq(stderr(outcome), ["Mission Control is not running."])
    assert_eq(outcome.exit.to_int(), 0)
  }
}

///|
async test "status fails for a server that it cannot use, and shows the other ones" {
  let found : Array[@command.FoundInstance] = [
    NoAnswer(reason="The server of dev does not answer."),
    Running(info(), views=@output.Count(2)),
  ]
  let outcome = @command.execute(["status"], launcher(found~).host())
  assert_eq(stdout(outcome), ["stable  \{own}  http://127.0.0.1:3090  2 views"])
  assert_eq(stderr(outcome), [
    "mission-control: The server of dev does not answer.",
  ])
  assert_eq(outcome.exit.to_int(), 1)
  let outcome = @command.execute(
    ["status", "--format", "jsonl"],
    launcher(found~).host(),
  )
  guard stdout(outcome).map(line => @output.Line::parse(line).record())
    is [ServerStatus(_), Error(_)] else {
    fail("the error is not the last record")
  }
}

///|
async test "stop says what it did" {
  for
    item in [
      (@command.StopOutcome::WasStopped, "Mission Control stopped."),
      (WasNotRunning, "Mission Control is not running."),
    ] {
    let (stopped, text) = item
    let outcome = @command.execute(["stop"], launcher(stopped~).host())
    assert_eq(outcome.lines, [Stdout(text)])
    assert_eq(outcome.exit.to_int(), 0)
    let outcome = @command.execute(
      ["stop", "--format", "jsonl"],
      launcher(stopped~).host(),
    )
    guard stdout(outcome) is [line] &&
      @output.Line::parse(line).record() is ServerStopped(record) else {
      fail("no server.stopped record")
    }
    assert_eq(record, { instance: channel, was_running: stopped is WasStopped, })
    assert_eq(outcome.exit.to_int(), 0)
  }
}

///|
async test "stop fails for a server that it cannot use" {
  let failure = @command.LaunchFailure::NotReachable("It does not answer.")
  let outcome = @command.execute(["stop"], launcher(failure~).host())
  assert_eq(outcome.lines, [Stderr("mission-control: It does not answer.")])
  assert_eq(outcome.exit.to_int(), 1)
}

///|
async test "serve writes the link while the server runs" {
  let fake = launcher(projects=[project("w-00000002", "/w")])
  let outcome = @command.execute(["serve", "--port", "0"], fake.host())
  assert_eq(fake.written, [
    Stderr("Mission Control \{own} is running. To stop it, press Ctrl+C."),
    Stdout(link),
  ])
  assert_eq(fake.written_in_serve, 2)
  // After Ctrl+C the process can write nothing more.
  assert_eq(outcome, { lines: [], exit: @command.ExitCode::success(), })
  assert_eq(fake.calls, [
    "serve \{channel.to_string()} free",
    "list_projects {}",
    "open_project \"urn:mc:proj:w-00000002\"",
    "link",
  ])
  let fake = launcher()
  @command.execute(["serve", "--format", "jsonl"], fake.host()) |> ignore
  guard fake.written is [_, Stdout(line)] &&
    @output.Line::parse(line).record() is WebReady(_) else {
    fail("no web.ready record")
  }
}

///|
async test "serve in the background makes no link" {
  let fake = launcher()
  let env_vars = Map([("MISSION_CONTROL_BACKGROUND", "1")])
  @command.execute(["serve"], fake.host(env_vars~)) |> ignore
  assert_eq(fake.written, [
    Stderr("Mission Control \{own} is running at http://127.0.0.1:3090."),
  ])
  assert_eq(fake.calls.length(), 1)
}

///|
async test "serve continues when it cannot make a link" {
  let fake = launcher(refusal="The list is not saved")
  let outcome = @command.execute(["serve"], fake.host())
  assert_eq(fake.written[1:].to_owned(), [
    Stderr("mission-control: The list is not saved"),
  ])
  assert_eq(outcome.exit.to_int(), 0)
}

///|
async test "serve says that the instance already runs" {
  let failure = @command.LaunchFailure::AlreadyRunning(info())
  let outcome = @command.execute(["serve"], launcher(failure~).host())
  assert_eq(stderr(outcome), [
    "mission-control: the instance stable already runs at http://127.0.0.1:3090",
  ])
  assert_eq(outcome.exit.to_int(), 1)
  let failure = @command.LaunchFailure::PortInUse(@core.Port(3090))
  let outcome = @command.execute(["serve"], launcher(failure~).host())
  assert_eq(stderr(outcome), [
    "mission-control: another program uses port 3090. To use a free port: mission-control serve --port 0",
  ])
  let failure = @command.LaunchFailure::Ended("No connections.")
  let outcome = @command.execute(["serve"], launcher(failure~).host())
  assert_eq(stderr(outcome), [
    "mission-control: the server ended. No connections.",
  ])
  assert_eq(outcome.exit.to_int(), 1)
}

///|
async test "the launch commands and the kb commands run on Windows" {
  let cases = [["web"], ["desktop"], ["status"], ["stop"], ["serve"]]
  for args in cases {
    let fake = launcher()
    let outcome = @command.execute(
      args,
      fake.host(platform=Windows, working_dir="C:\\code"),
    )
    assert_eq(outcome.exit.to_int(), 0)
  }
  let fake = launcher()
  @command.execute(
    ["web", "docs"],
    fake.host(platform=Windows, working_dir="C:\\code"),
  )
  |> ignore
  assert_eq(fake.calls[1], "add_project {\"path\":\"C:\\\\code\\\\docs\"}")
  let outcome = @command.execute(
    ["kb", "validate"],
    launcher().host(platform=Windows, working_dir="C:\\code"),
  )
  assert_eq(stderr(outcome), [
    "mission-control: no OKF bundle is at or above 'C:\\code'",
  ])
}

///|
async test "the help of each launch command lists its options" {
  for
    item in [
      ("web", ["[FOLDER]", "--instance", "--port", "--no-open", "--format"]),
      ("token", ["--instance", "--no-copy", "--format"]),
      ("desktop", ["[FOLDER]", "--instance", "--format"]),
      ("status", ["--instance", "--format"]),
      ("stop", ["--instance", "--format"]),
      ("serve", ["--instance", "--port", "--format"]),
    ] {
    let (command, words) = item
    let fake = launcher()
    let outcome = @command.execute([command, "--help"], fake.host())
    let text = stdout(outcome).join("\n")
    for word in words {
      assert_true(text.contains(word))
    }
    assert_eq(fake.calls, [])
  }
}

///|
async test "token issues an access code, copies to clipboard by default, and supports --no-copy and jsonl" {
  let fake = launcher()
  let outcome = @command.execute(["token"], fake.host())
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(stdout(outcome), ["4829-1037"])
  assert_true(
    stderr(outcome)
    .iter()
    .any(line => line.contains("Copied access code to clipboard")),
  )
  let expected_start = "start \{channel.to_string()} \{choice_text(@core.PortChoice::for_command(channel))}"
  let expected_code = "code \{channel.to_string()} browser"
  assert_eq(fake.calls, [expected_start, expected_code, "clipboard 4829-1037"])

  let no_copy = launcher()
  let nc = @command.execute(
    ["token", "--no-copy", "--format", "jsonl"],
    no_copy.host(),
  )
  assert_eq(nc.exit.to_int(), 0)
  assert_eq(no_copy.calls, [expected_start, expected_code])
  let line = @output.Line::parse(stdout(nc)[0])
  guard line.record() is TokenIssued(rec) else {
    fail("expected TokenIssued JSONL record")
  }
  assert_eq(rec.code.to_text(), "4829-1037")
  assert_eq(rec.expires_in_seconds.to_int(), 300)
  assert_eq(rec.copied, false)

  let headless = launcher(clipboard=Skipped("an SSH session"))
  let sk = @command.execute(["token"], headless.host())
  assert_eq(sk.exit.to_int(), 0)
  assert_eq(stdout(sk), ["4829-1037"])
  assert_true(stderr(sk).iter().any(line => line.contains("an SSH session")))
}
