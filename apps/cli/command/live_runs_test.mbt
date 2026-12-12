// End-to-end CLI command tests for `openspec/changes/add-live-workflow-runs/specs/cli/run/spec.md`:
// `run list` (overlay + live-only container + degraded store), `run start`,
// `run advance`, `run record-step`, `run show`, and `run audit` in text & JSONL.

///|
priv struct LiveRunCliLauncher {
  calls : Array[(String, Json)]
  projects : Array[@app.Project]
  replies : Map[String, Json]
  refusals : Map[String, String]
}

///|
fn live_run_launcher(
  projects : Array[@app.Project],
  replies~ : Map[String, Json] = Map([]),
  refusals~ : Map[String, String] = Map([]),
) -> LiveRunCliLauncher {
  { calls: [], projects, replies, refusals, }
}

///|
fn LiveRunCliLauncher::info(self : LiveRunCliLauncher) -> @command.ServerInfo {
  ignore(self)
  {
    instance: @app.InstanceName("default") catch {
      _ => panic()
    },
    port: @core.Port(43210) catch {
      _ => panic()
    },
    version: @contracts.version(),
  }
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn start(
  self,
  name,
  _,
  late~,
) {
  ignore(late)
  { ..self.info(), instance: name, }
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn start_desktop(
  self,
  name,
  folder~,
  late~,
) {
  ignore((folder, late))
  { ..self.info(), instance: name, }
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn running(self, _) {
  ignore(self)
  []
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn link(self, _, _, _) {
  ignore(self)
  "http://127.0.0.1:43210"
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn call(
  self,
  _,
  name,
  request,
) {
  self.calls.push((name, request))
  if self.refusals.get(name) is Some(msg) {
    raise Refused(msg)
  }
  if name == "list_projects" {
    return ToJson::to_json(self.projects)
  }
  match self.replies.get(name) {
    Some(reply) => reply
    None => raise Refused("unexpected command \{name}")
  }
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn stop(self, _) {
  ignore(self)
  @command.StopOutcome::WasStopped
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn post_tool_json(_, _, _, _) {
  raise NotReachable("no tool")
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn post_hosted_tool_json(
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
impl @command.Launcher for LiveRunCliLauncher with fn serve(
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
impl @command.Launcher for LiveRunCliLauncher with fn open_browser(self, _) {
  ignore(self)
  @command.BrowserOutcome::Opened
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn code(self, _, _) {
  ignore(self)
  {
    code: @core.AccessCode("1234-5678") catch {
      _ => panic()
    },
    expires_in_seconds: 60,
  }
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn copy_to_clipboard(self, _) {
  ignore(self)
  @command.ClipboardOutcome::Copied
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn probe_agent_providers(
  self,
  _,
) {
  ignore(self)
  []
}

///|
impl @command.Launcher for LiveRunCliLauncher with fn stream_agent_session(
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
fn LiveRunCliLauncher::host(self : LiveRunCliLauncher) -> @command.Host {
  let base = launcher(projects=self.projects).host(working_dir="/code/payments")
  { ..base, launcher: self as &@command.Launcher, }
}

///|
fn lr_cli_project() -> @app.Project {
  project("payments-01234567", "/code/payments")
}

///|
fn lr_cli_summary(
  proj : @app.ProjectId,
  run_id : String,
  level : @app.LiveRunLevel,
  stage : String,
  status : @app.LiveRunStatus,
  branch? : String,
  work_item? : String,
  last_model_audit? : @app.WireModelAuditSummary,
  open_blocked_count~ : Int32 = 0,
) -> @app.LiveRunSummary {
  let br = branch.map(b => @app.LineName(b) catch { _ => panic() })
  let wi = work_item.map(w => @app.WorkItemRef(w) catch { _ => panic() })
  let binding = @app.LiveRunBinding(level~, branch?=br, work_item?=wi) catch {
    _ => panic()
  }
  let ts = @app.UnixMillis(1_796_810_040_000L) catch { _ => panic() }
  {
    project: proj,
    run_id: @app.LiveRunId(run_id) catch {
      _ => panic()
    },
    binding,
    workflow: @app.WireWorkflowName("standard-flow") catch {
      _ => panic()
    },
    workflow_digest: @app.WorkflowDigest(
      "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    ) catch {
      _ => panic()
    },
    stage: @app.WireStageId(stage) catch {
      _ => panic()
    },
    step: None,
    status,
    version: 1L,
    open_blocked_count,
    audit_count: 1,
    last_model_audit,
    created_at: ts,
    updated_at: ts,
  }
}

///|
async test "run list shows live overlay columns, live-only container run, and JSONL records" {
  let proj = lr_cli_project()
  let ts = @app.UnixMillis(1_796_810_040_000L)
  let branch_live = lr_cli_summary(
    proj.id,
    "lr-change-3",
    Change,
    "implement",
    Active,
    branch="feat/live-runs",
  )
  let camp_live = lr_cli_summary(
    proj.id,
    "lr-campaign-1",
    Campaign,
    "propose",
    Active,
    work_item="issue:117",
  )
  let branch_run = @app.Run(
    name=@app.RunName("feat/live-runs"),
    kind=Change,
    branch=Some(@app.LineName("feat/live-runs")),
    changes=[],
    size=Some(
      @app.RunSize(
        commits=1,
        requirement_lines=0,
        delivery_lines=10,
        commits_after_delivery=0,
        requirement_lines_after_delivery=0,
      ),
    ),
    last_commit_at=ts,
    pull_request=None,
    health=OnPlan,
  ).with_live(
    Some({
      run_id: branch_live.run_id,
      parent_run_id: None,
      level: Change,
      workflow: branch_live.workflow,
      stage: branch_live.stage,
      step: None,
      status: Active,
      open_blocked_count: 0,
      audit_count: 1,
      last_model_audit: None,
    }),
  )
  let report = @app.RunsReport::RunsReport(
    base=@app.LineName("origin/main"),
    base_updated_at=ts,
    base_time_source=Reflog,
    pull_requests=Known(GhCli),
    open_pull_requests=[],
    recent_merges=[],
    runs=[branch_run],
    parked=[],
    live_runs=Known([branch_live, camp_live]),
  )
  let fake = live_run_launcher([proj], replies={
    "list_runs": @app.ProjectRuns::Available(report).to_json(),
  })
  // Text output includes WORKFLOW, STAGE, LIVE columns and prints container campaign after derived runs
  let text_out = @command.execute(["run", "list"], fake.host())
  assert_eq(text_out.exit.to_int(), 0)
  let out_lines = stdout(text_out)
  assert_eq(out_lines.length(), 3)
  assert_true(out_lines[0].contains("WORKFLOW"))
  assert_true(out_lines[0].contains("STAGE"))
  assert_true(out_lines[0].contains("LIVE"))
  assert_true(out_lines[1].contains("feat/live-runs"))
  assert_true(out_lines[1].contains("standard-flow"))
  assert_true(out_lines[1].contains("implement"))
  assert_true(out_lines[2].contains("lr-campaign-1"))

  // JSONL output emits delivery.run (with live overlay) and then unmatched delivery.live_run
  let jsonl_out = @command.execute(
    ["run", "list", "--format", "jsonl"],
    fake.host(),
  )
  assert_eq(jsonl_out.exit.to_int(), 0)
  let recs = records(jsonl_out)
  assert_eq(recs.length(), 2)
  assert_true(recs[0] is DeliveryRun({ run: { live: Some(_), .. }, .. }))
  assert_true(recs[1] is DeliveryLiveRun(_))
}

///|
async test "run list degrades gracefully when live run store is unavailable" {
  let proj = lr_cli_project()
  let ts = @app.UnixMillis(1_796_810_040_000L)
  let branch_run = @app.Run(
    name=@app.RunName("feat/live-runs"),
    kind=Branch,
    branch=Some(@app.LineName("feat/live-runs")),
    changes=[],
    size=Some(
      @app.RunSize(
        commits=1,
        requirement_lines=0,
        delivery_lines=5,
        commits_after_delivery=0,
        requirement_lines_after_delivery=0,
      ),
    ),
    last_commit_at=ts,
    pull_request=None,
    health=OnPlan,
  )
  let report = @app.RunsReport::RunsReport(
    base=@app.LineName("origin/main"),
    base_updated_at=ts,
    base_time_source=Reflog,
    pull_requests=Known(GhCli),
    open_pull_requests=[],
    recent_merges=[],
    runs=[branch_run],
    parked=[],
    live_runs=Unavailable("UnsupportedEventSchemaVersion: found 2"),
  )
  let fake = live_run_launcher([proj], replies={
    "list_runs": @app.ProjectRuns::Available(report).to_json(),
  })
  let out = @command.execute(["run", "list"], fake.host())
  assert_eq(out.exit.to_int(), 0)
  assert_true(stdout(out).iter().any(l => l.contains("feat/live-runs")))
  assert_true(
    stderr(out).iter().any(l => l.contains("UnsupportedEventSchemaVersion")),
  )
}

///|
async test "run start, advance, record-step, show, and audit commands work in text and JSONL" {
  let proj = lr_cli_project()
  let ts = @app.UnixMillis(1_796_810_040_000L)
  let selected_audit : @app.WireModelAuditSummary = {
    provider: Some("claude"),
    model: Some("claude-sonnet-4.6"),
    family: Some("claude"),
    version: Some("4.6"),
    outcome: Selected,
    blocked_reason: None,
    recorded_at: ts,
  }
  let child_summary = lr_cli_summary(
    proj.id,
    "lr-change-3",
    Change,
    "propose",
    Active,
    branch="feat/live-runs",
    last_model_audit=selected_audit,
  )
  let camp_summary = lr_cli_summary(
    proj.id,
    "lr-campaign-1",
    Campaign,
    "deliver",
    Active,
    work_item="issue:117",
  )
  let detail : @app.LiveRunDetail = {
    summary: camp_summary,
    policy: Some({
      default_model: None,
      allow: [],
      exclude: [@app.WireModelMatcher(id="*-preview*")],
      different_family_from: [],
      different_model_from: [],
      rego_source: None,
    }),
    open_blocked_items: [],
    resolved_blocked_items: [],
    children: [{ summary: child_summary, children: [], }],
    workflow_drifted: false,
  }
  let blocked_detail : @app.LiveRunDetail = {
    summary: lr_cli_summary(
      proj.id,
      "lr-change-3",
      Change,
      "review",
      Blocked,
      branch="feat/live-runs",
      open_blocked_count=1,
    ),
    policy: None,
    open_blocked_items: [
      {
        action_item_id: @app.ActionItemId("blk-1"),
        stage: @app.WireStageId("review"),
        step: @app.WireStepId("check"),
        actor: None,
        blocking_source: "ModelPolicy",
        reason: "DefaultUnavailable",
        summary: "codex/gpt-5.4 is unavailable",
        suggested_actions: ["Make codex/gpt-5.4 available"],
        audit_json: Json::object({}),
        opened_at: ts,
        resolved_at: None,
        resolution: None,
      },
    ],
    resolved_blocked_items: [],
    children: [],
    workflow_drifted: false,
  }
  let audit_report : @app.RunAuditReport = {
    project: proj.id,
    run_id: @app.LiveRunId("lr-change-3"),
    version: 3L,
    entries: [
      {
        sequence: 1L,
        recorded_at: ts,
        detail: RunStarted(
          binding=child_summary.binding,
          workflow=child_summary.workflow,
          workflow_digest=child_summary.workflow_digest,
          stage=child_summary.stage,
          step=None,
          policy=None,
        ),
      },
      {
        sequence: 2L,
        recorded_at: ts,
        detail: StepExecutionRecorded(
          stage=@app.WireStageId("propose"),
          step=@app.WireStepId("design"),
          actor=Some(@app.ActorRef("role:architect")),
          outcome=Succeeded,
          detail=None,
          audit=selected_audit,
          audit_json=Json::object({}),
        ),
      },
      {
        sequence: 3L,
        recorded_at: ts,
        detail: StepBlocked(
          action_item_id=@app.ActionItemId("blk-1"),
          stage=@app.WireStageId("review"),
          step=@app.WireStepId("check"),
          actor=None,
          blocking_source="ModelPolicy",
          reason="DefaultUnavailable",
          summary="codex/gpt-5.4 is unavailable",
          suggested_actions=["Make codex/gpt-5.4 available"],
          audit_json=Json::object({}),
        ),
      },
    ],
  }
  let fake = live_run_launcher([proj], replies={
    "start_live_run": detail.to_json(),
    "advance_live_run": detail.to_json(),
    "record_run_step": blocked_detail.to_json(),
    "show_live_run": detail.to_json(),
    "list_run_audit": audit_report.to_json(),
  })

  // Missing target on Campaign exits with 1
  let bad_camp = @command.execute(
    [
      "run", "start", "--workflow", "standard-flow", "--stage", "propose", "--level",
      "campaign",
    ],
    fake.host(),
  )
  assert_eq(bad_camp.exit.to_int(), 1)
  assert_true(
    stderr(bad_camp).iter().any(l => l.contains("Campaign run requires")),
  )

  // run start succeeds
  let start_out = @command.execute(
    [
      "run", "start", "--workflow", "standard-flow", "--stage", "propose", "--level",
      "campaign", "--work-item", "issue:117", "--exclude-model", "*-preview*",
    ],
    fake.host(),
  )
  assert_eq(start_out.exit.to_int(), 0)
  assert_true(stdout(start_out).join("\n").contains("lr-campaign-1"))

  // run advance with gate
  let adv_out = @command.execute(
    [
      "run", "advance", "lr-campaign-1", "--stage", "deliver", "--gate-satisfied",
      "ready",
    ],
    fake.host(),
  )
  assert_eq(adv_out.exit.to_int(), 0)
  assert_true(stdout(adv_out).join("\n").contains("deliver"))

  // run record-step prints Blocked with suggested actions and exits 0
  let step_out = @command.execute(
    [
      "run", "record-step", "lr-change-3", "--stage", "review", "--step", "check",
      "--available-model", "claude/claude-sonnet-4.6",
    ],
    fake.host(),
  )
  assert_eq(step_out.exit.to_int(), 0)
  let step_text = stdout(step_out).join("\n")
  assert_true(step_text.contains("Blocked"))
  assert_true(step_text.contains("DefaultUnavailable"))
  assert_true(step_text.contains("Make codex/gpt-5.4 available"))

  // run show renders child hierarchy
  let show_out = @command.execute(["run", "show", "lr-campaign-1"], fake.host())
  assert_eq(show_out.exit.to_int(), 0)
  let show_text = stdout(show_out).join("\n")
  assert_true(show_text.contains("Children:"))
  assert_true(show_text.contains("lr-change-3"))

  // run audit in JSONL emits 3 delivery.run_audit records in ascending order
  let audit_out = @command.execute(
    ["run", "audit", "lr-change-3", "--format", "jsonl"],
    fake.host(),
  )
  assert_eq(audit_out.exit.to_int(), 0)
  let audit_recs = records(audit_out)
  assert_eq(audit_recs.length(), 3)
  assert_true(audit_recs.iter().all(r => r is DeliveryRunAudit(_)))

  // Unknown run on show returns exit 1
  let missing_fake = live_run_launcher([proj], refusals={
    "show_live_run": "Live run 'lr-missing' does not exist.",
  })
  let missing_out = @command.execute(
    ["run", "show", "lr-missing"],
    missing_fake.host(),
  )
  assert_eq(missing_out.exit.to_int(), 1)
  assert_true(stderr(missing_out).iter().any(l => l.contains("does not exist")))
}
