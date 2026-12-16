///|
priv enum IssueResponse {
  Current
  Cancelled
  Stale
  Missing
  Failed
  Limited
  Invented
  Question
  UnavailableAssignments
  ChangedAssignment
  ChangedSources
}

///|
priv struct IssueFixture {
  mut usage : @app.ClaudeMethod?
  mut assistance : @app.ClaudeMethod?
  guided : Bool
  preferences : Array[@app.ClaudePreferenceAction]
  id : @app.WorkItemRef
  row : @app.IssuePlanRow
  actions : Array[@app.IssuePlanAction]
  mut output : String
  response : IssueResponse
}

///|
let issue_url = "https://github.com/example/calendar/issues/42"

///|
fn IssueFixture::assignments(
  self : IssueFixture,
  workspace : @app.WorkspaceId,
) -> Json {
  let item : @app.WorkItem = {
    id: "example/calendar#42",
    title: "Assigned reminder",
    summary: "",
    kind: Issue,
    status: "open",
    source_kind: GitHub,
    external_id: "example/calendar#42",
    url: Some(issue_url),
    assignee: Some("Ada"),
    activity: Some("issue-assignment"),
    revision: None,
    updated_at: None,
    read_only: false,
    github_node: Some(
      if self.response is ChangedAssignment {
        "I_99"
      } else {
        "I_42"
      },
    ),
    linked_sources: [],
    product_path: None,
    capability_path: None,
    component_path: None,
    linked_documents: [],
    policy: None,
  }
  let report : @app.WorkspaceWorkReport = {
    workspace,
    configured: true,
    actor: Authenticated(login="ada", sources=[GitHub]),
    sources: [
      {
        kind: GitHub,
        label: "GitHub",
        status: if self.response is UnavailableAssignments {
          Unavailable(reason="Disconnected")
        } else {
          Available(item_count=1)
        },
      },
    ],
    items: [{ ..item, title: "Unassigned", assignee: None, }, item, item],
    problems: [],
  }
  report.to_json()
}

///|
async test "Today only joins verified assigned issue identities and preserves a private follow on outage" {
  let current = IssueFixture()
  current.run(["2", "Follow privately on Today", ""], args=["work", "plan"])
  let offline = IssueFixture(response=UnavailableAssignments)
  let followed = { ..offline, row: { ..offline.row, followed: true, }, }
  followed.run(["2", "Stop following", ""], args=["work", "plan"])
  let changed = IssueFixture(response=ChangedAssignment)
  changed.run(["2", "2", ""], args=["work", "plan"])
  @expect.expect_all(s => {
    s.expect(current.output.contains("Unassigned")).to_equal(false)
    s.expect(current.output.contains("Plan · Tracked")).to_equal(false)
    s.expect(current.output.contains("3. Today · Assigned")).to_equal(false)
    s.expect(current.actions.contains(Follow(current.id, true))).to_equal(true)
    s.expect(followed.output.contains("Today · Assigned")).to_equal(false)
    s
    .expect(followed.output.contains("GitHub assignments unavailable"))
    .to_equal(true)
    s.expect(followed.output.contains("Today · Following")).to_equal(true)
    s
    .expect(followed.actions.contains(Follow(followed.id, false)))
    .to_equal(true)
    s.expect(changed.actions.contains(Inspect(issue_url))).to_equal(true)
    s.expect(changed.output.contains("different issue")).to_equal(true)
    s
    .expect(changed.actions.iter().any(a => a is (Track(_, _) | Open(_))))
    .to_equal(false)
  })
}

///|
fn IssueFixture::IssueFixture(
  response~ : IssueResponse = Current,
  usage~ : @app.ClaudeMethod? = Some(ApiKey),
  guided? : Bool,
) -> IssueFixture raise {
  let (project, set, _) = acceptance_project()
  let id = @core.IssueKey(
    { project: project.id, workspace: set.default_id(), },
    "I_42",
  ).work_item()
  {
    usage,
    assistance: None,
    guided: guided.unwrap_or(usage is Some(Subscription)),
    preferences: [],
    id,
    row: {
      pending: false,
      reviewed: false,
      comparison: "compared-inputs",
      work: {
        id: Some(id),
        source: Issue({
          node_id: "I_42",
          url: issue_url,
          title: "Calendar reminder",
          state: "open",
        }),
        observed_at: @app.UnixMillis(42L),
        promotion: None,
        delivery: None,
      },
      followed: false,
      slug: None,
      proposal: None,
      purpose: "",
      scope: "",
      product: None,
      drift: false,
      tasks_done: 0,
      tasks_total: 0,
      pull_request: None,
      ready: false,
      handed_off: false,
      notice: None,
    },
    actions: [],
    output: "",
    response,
  }
}

///|
fn IssueFixture::call(
  self : IssueFixture,
  request : Json,
) -> Json raise @command.LaunchFailure {
  let req : @app.IssuePlanRequest = @json.from_json(request) catch {
    _ => raise Refused("Invalid issue request")
  }
  let (project, set, _) = acceptance_project()
  guard req.target.project == project.id &&
    req.target.workspace == set.default_id() else {
    raise Refused("Wrong workspace")
  }
  self.actions.push(req.action)
  let base : @app.IssuePlanReply = {
    usage: self.usage,
    guided: self.guided,
    host: "Linux",
    rows: [self.row],
    candidates: ["reminders"],
    bundles: ["kb/calendar"],
    preview: None,
    stamp: "current",
    sources: [],
    suggestions: [],
    notice: None,
  }
  let reply = match req.action {
    Open(_) if self.response is ChangedSources && self.actions.length() > 1 =>
      {
        ..base,
        rows: [
          {
            ..self.row,
            proposal: Some("Proposal expands exclusions"),
            comparison: "refreshed-inputs",
          },
        ],
      }
    Inspect(_) =>
      { ..base, rows: [{ ..self.row, work: { ..self.row.work, id: None, }, }], }
    Preview(_, _) => { ..base, preview: Some("Exact proposal preview"), }
    Sources(_, _) if self.response is Missing =>
      { ..base, notice: Some("No provider available"), }
    Sources(_, _) =>
      { ..base, sources: [{ reference: "S1", text: "Calendar reminder", }], }
    Suggest(_, _, _) if self.response is Failed =>
      raise Refused("PRIVATE_PROVIDER_ERROR")
    Suggest(_, _, _) if self.response is Limited =>
      raise Refused(
        "Claude Code reported a rate limit. Try again later. You can continue manually.",
      )
    Suggest(_, _, _) if self.response is Question =>
      {
        ..base,
        suggestions: [
          {
            field: "questions",
            text: "What about recurring events?",
            evidence: "S1",
          },
        ],
      }
    Suggest(_, { decision: Scope, .. }, _) =>
      {
        ..base,
        suggestions: [
          { field: "scope", text: "One event only", evidence: "S1", },
        ],
      }
    Suggest(_, { decision, .. }, _) if !(decision is Draft) =>
      {
        ..base,
        suggestions: [
          {
            field: if decision is Related {
              "related"
            } else {
              "explanation"
            },
            text: "Supported explanation",
            evidence: "S1",
          },
        ],
      }
    Suggest(_, _, _) =>
      {
        ..base,
        suggestions: [
          { field: "why", text: "Proposed reason", evidence: "S1", },
          {
            field: "changes",
            text: "Suggested scope",
            evidence: if self.response is Invented {
              "S2"
            } else {
              "S1"
            },
          },
        ],
      }
    Recheck(_, _, _) if self.response is Stale => { ..base, stamp: "changed", }
    _ => base
  }
  ToJson::to_json(reply)
}

///|
impl @command.Launcher for AcceptanceLauncher with fn wait_for_issue(
  self,
  send,
  _,
) {
  let reply = send()
  if self.issue_fixture is Some(f) && f.response is Cancelled {
    None
  } else {
    Some(reply)
  }
}

///|
async fn IssueFixture::run(
  self : IssueFixture,
  answers : Array[String],
  url~ : Bool = false,
  args? : Array[String],
) -> Unit {
  let (base, _, _) = host_of(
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
      args: [],
      machine: Machine::linux(),
    },
    issue_fixture=self,
  )
  let output = []
  let lines = answers.iter()
  let host : @command.Host = {
    ..base,
    read_stdin_line: Some(fn() {
      lines.next().map(line => Line(return_for_packet(line, output)))
    }),
    write: fn(out) noraise {
      match out {
        Stdout(text) | Stderr(text) | StdoutText(text) | StderrText(text) =>
          output.push(text)
      }
    },
  }
  let result = @command.execute(
    args.unwrap_or([
      "work",
      "plan",
      if url {
        issue_url
      } else {
        self.id.to_string()
      },
    ]),
    host,
  )
  self.output = output.join("\n")
  @expect.expect(result.exit.to_int(), label=stderr_text(result)).to_equal(0)
}

///|
priv struct IssueWorld {
  cases : Array[Array[async (IssueFixture) -> Unit]]
  mut steps : Array[async (IssueFixture) -> Unit]
}

///|
impl @moonspec.World for IssueWorld with fn configure(self, setup) {
  setup.given0("a Calendar issue in one workspace", () => {
    self.steps = []
    self.cases.push(self.steps)
  })
  setup.when0("I track it and preview a new proposal without saving", () => {
    self.steps.push(f => {
      f.run(
        [
          "2", "New change", "reminders", "Why", "Manual reason", "What changes",
          "Manual scope", "Preview before saving", "",
        ],
        url=true,
      )
    })
  })
  setup.then0("only the verified issue is saved", () => {
    self.steps.push(f => {
      @expect.expect_all(s => {
        s
        .expect(f.actions)
        .to_equal([
          Inspect(issue_url),
          Track(issue_url, "I_42"),
          Open(f.id),
          Preview(
            f.id,
            CreateProposal({
              slug: "reminders",
              why: "Manual reason",
              changes: "Manual scope",
              examples: "",
              questions: "",
            }),
          ),
        ])
        s.expect(f.output.contains("Exact proposal preview")).to_equal(true)
      })
    })
  })
  setup.when0("I link a proposal after reading its preview", () => {
    self.steps.push(f => f.run(["Link existing", "reminders", "yes"]))
  })
  setup.then0("the link uses the reviewed proposal stamp", () => {
    self.steps.push(f => {
      @expect.expect(f.actions).to_equal([
        Open(f.id),
        Preview(f.id, Link("reminders")),
        Confirm(f.id, Link("reminders"), "current"),
        Open(f.id),
      ])
    })
  })
  setup.when0("I request title-only suggestions and edit just the scope", () => {
    self.steps.push(f => {
      f.run([
        "New change", "reminders", "Why", "Manual reason", "Draft with AI", "", "yes",
        "", "Edit and use", "Edited scope", "yes", "Preview before saving",
      ])
    })
  })
  setup.then0("the preview keeps my rationale and my edit without saving", () => {
    self.steps.push(f => {
      let selection : @app.IssueContext = {
        decision: Draft,
        candidate: "",
        excerpt: "",
      }
      @expect.expect_all(s => {
        s
        .expect(f.actions)
        .to_equal([
          Open(f.id),
          Sources(f.id, selection),
          Suggest(f.id, selection, "current"),
          Recheck(f.id, selection, "current"),
          Preview(
            f.id,
            CreateProposal({
              slug: "reminders",
              why: "Manual reason",
              changes: "Edited scope",
              examples: "",
              questions: "",
            }),
          ),
        ])
        s.expect(f.output.contains("S1 · Calendar reminder")).to_equal(true)
        s.expect(f.output.contains("Evidence · S1")).to_equal(true)
      })
    })
  })
}

///|
async test "Issue planning · confirm only the reviewed selection" {
  let cases = []
  @moonspec.run_or_fail(
    () => IssueWorld::{ cases, steps: [], },
    @moonspec.RunOptions([File("cli-acceptance/features/issue-plan.feature")]),
  )
  @expect.expect(cases.length()).to_equal(3)
  for steps in cases {
    let f = IssueFixture()
    for step in steps {
      step(f)
    }
  }
}

///|
async test "Issue planning · consent, cancellation, unavailable provider and stale comparisons keep manual edits" {
  for mode in [Current, Missing, Failed, Cancelled, Stale, Invented] {
    let f = IssueFixture(response=mode)
    let answers = [
      "New change", "reminders", "Why", "Manual reason", "Draft with AI", "",
    ]
    match mode {
      Current => answers.append([""])
      Stale => answers.append(["yes", "Use", "Use", "yes"])
      Missing => ()
      _ => answers.append(["yes"])
    }
    answers.push("Preview before saving")
    f.run(answers)
    @expect.expect_all(s => {
      s
      .expect(f.actions.iter().any(a => a is Suggest(_, _, _)))
      .to_equal(!(mode is (Current | Missing)))
      s
      .expect(f.actions.iter().any(a => a is Cancel(_)))
      .to_equal(mode is (Failed | Cancelled))
      s.expect(f.actions.iter().any(a => a is Confirm(_, _, _))).to_equal(false)
      s
      .expect(
        f.actions.contains(
          Preview(
            f.id,
            CreateProposal({
              slug: "reminders",
              why: "Manual reason",
              changes: "",
              examples: "",
              questions: "",
            }),
          ),
        ),
      )
      .to_equal(true)
      s.expect(f.output.contains("PRIVATE_PROVIDER_ERROR")).to_equal(false)
      s.expect(f.output.contains("Suggested scope")).to_equal(mode is Stale)
    })
  }
}

///|
/// Respond to the actual printed packet, including the generated local stamp.
fn return_for_packet(line : String, output : Array[String]) -> String {
  if line != "return picks" && line != "return suggestions" {
    return line
  }
  for text in output {
    if (@json.parse(text) catch { _ => Json::null() })
      is { "stamp": String(stamp), "instructions": String(_), .. } {
      let response : Json = if line == "return picks" {
        { "stamp": Json::string(stamp), "picks": ["product-0"] }
      } else {
        {
          "stamp": Json::string(stamp),
          "suggestions": [
            { "field": "changes", "text": "Bound scope", "evidence": "S1" },
          ],
        }
      }
      return response.stringify()
    }
  }
  "Missing packet"
}

///|
async test "Subscription issue handoff rechecks export, return and apply without sending the draft" {
  let prefix = [
    "New change", "reminders", "Why", "Manual reason", "Draft with AI", "", "yes",
  ]
  let stale = IssueFixture(response=Stale, usage=Some(Subscription))
  stale.run([..prefix, "Preview before saving"])
  let fresh = IssueFixture(usage=Some(Subscription))
  fresh.run(
    [..prefix, "return suggestions", "Use", "yes", "Preview before saving"],
  )
  let rejected = IssueFixture(usage=Some(Subscription))
  rejected.run([..prefix, "{}", "Preview before saving"])
  @expect.expect_all(s => {
    for f in [stale, fresh, rejected] {
      s
      .expect(
        f.actions.iter().any(a => a is (Suggest(_, _, _) | Confirm(_, _, _))),
      )
      .to_equal(false)
      s.expect(f.output.contains("claude auth status --text")).to_equal(false)
      s
      .expect(
        f.output
        .split("\n")
        .any(text => {
          text.contains("instructions") && text.contains("Manual reason")
        }),
      )
      .to_equal(false)
    }
    s.expect(stale.output.contains("instructions")).to_equal(false)
    s
    .expect(stale.output.contains("Sources or permissions changed"))
    .to_equal(true)
    s.expect(rejected.output.contains("does not match")).to_equal(true)
    s
    .expect(fresh.actions.filter(a => a is Recheck(_, _, _)).length())
    .to_equal(3)
    s
    .expect(
      fresh.actions.contains(
        Preview(
          fresh.id,
          CreateProposal({
            slug: "reminders",
            why: "Manual reason",
            changes: "Bound scope",
            examples: "",
            questions: "",
          }),
        ),
      ),
    )
    .to_equal(true)
  })
}

///|
fn IssueFixture::preferences_call(
  self : IssueFixture,
  request : Json,
) -> Json raise @command.LaunchFailure {
  let action : @app.ClaudePreferenceAction = @json.from_json(request) catch {
    _ => raise Refused("Invalid preference command")
  }
  self.preferences.push(action)
  match action {
    SaveMethod(usage, "current") => self.assistance = Some(usage)
    ClearMethod("current") => self.assistance = None
    SaveDefault(usage, "current") => self.usage = Some(usage)
    ResetDefault("current") => self.usage = None
    CheckAccount | CheckMethod(_) | ReadPreferences => ()
    _ => raise Refused("Stale revision.")
  }
  let report : @app.ClaudePreferences = {
    account_default: self.usage,
    override_method: self.assistance,
    account_profile_id: self.usage.map(_ => "opaque-default-id"),
    assist_profile_id: self.assistance.map(_ => "opaque-assist-id"),
    usage: if self.assistance is None {
      self.usage
    } else {
      self.assistance
    },
    guided: self.guided,
    host: "WSL",
    revision: "current",
    notice: "Local check",
    available: true,
  }
  ToJson::to_json(report)
}

///|
async test "Claude Preferences · only an explicit save changes the method and a check never sends" {
  let f = IssueFixture(usage=None)
  f.run(
    [
      "1", "1", "", "1", "2", "save", "2", "6", "1", "save", "1", "3", "save", "2",
      "8", "7", "yes", "4", "yes",
    ],
    args=["config", "claude"],
  )
  @expect.expect_all(s => {
    s.expect(f.actions).to_equal([])
    s
    .expect(f.preferences)
    .to_equal([
      ReadPreferences,
      SaveDefault(ApiKey, "current"),
      CheckMethod(ApiKey),
      SaveMethod(Subscription, "current"),
      SaveDefault(ExistingConnection, "current"),
      CheckAccount,
      CheckMethod(Subscription),
      ClearMethod("current"),
      ResetDefault("current"),
    ])
    s.expect(f.output.contains("My account · WSL")).to_equal(true)
    s.expect(f.output.contains("opaque-default-id")).to_equal(false)
    s.expect(f.output.contains("opaque-assist-id")).to_equal(false)
    s
    .expect(f.output.contains("New Agents and Studio requests only"))
    .to_equal(true)
    s
    .expect(f.output.contains("Use existing Claude Code connection"))
    .to_equal(true)
    s.expect(f.output.contains("claude auth status --text")).to_equal(true)
    s
    .expect(f.output.contains("Checked locally. No request sent."))
    .to_equal(true)
    s.expect(f.usage).to_equal(None)
    s.expect(f.assistance).to_equal(None)
    s
    .expect(f.output.contains("Assistance override · Use account default"))
    .to_equal(true)
    s
    .expect(f.output.contains("Assistance override · Subscription"))
    .to_equal(true)
  })
}

///|
async test "Claude Preferences · review, change and discard diagnostic codes locally" {
  let f = IssueFixture()
  f.run(["5", "3", "4", "edit", "6", "5", "", "5", "PRIVATE_TEXT"], args=[
    "config", "claude",
  ])
  @expect.expect_all(s => {
    s.expect(f.preferences).to_equal([ReadPreferences])
    s.expect(f.output.contains("Stage · agent_followup")).to_equal(true)
    s.expect(f.output.contains("Observed · timed_out")).to_equal(true)
    s.expect(f.output.contains("Stage · guided_handoff")).to_equal(true)
    s.expect(f.output.contains("Observed · invalid_response")).to_equal(true)
    s.expect(f.output.contains("PRIVATE_TEXT")).to_equal(false)
    s.expect(f.actions).to_equal([])
  })
}

///|
async test "Existing connection uses only the reviewed route for the current issue" {
  let prefix = ["New change", "reminders", "Draft with AI", "", "yes"]
  let direct = IssueFixture(usage=Some(ExistingConnection))
  direct.run([..prefix, "Use", "Use", "yes", "Preview before saving"])
  let guided = IssueFixture(usage=Some(ExistingConnection), guided=true)
  guided.run(
    [..prefix, "return suggestions", "Use", "yes", "Preview before saving"],
  )
  let mismatch = IssueFixture(usage=Some(Subscription), guided=false)
  mismatch.run(prefix)
  @expect.expect_all(s => {
    s
    .expect(direct.actions.iter().any(a => a is Suggest(_, _, _)))
    .to_equal(true)
    s.expect(direct.output.contains("instructions")).to_equal(false)
    s
    .expect(guided.output.contains("provider, region and model"))
    .to_equal(true)
    s.expect(guided.output.contains("Subscription")).to_equal(false)
    s.expect(guided.output.contains("Bound scope")).to_equal(true)
    for f in [mismatch, guided] {
      s.expect(f.actions.iter().any(a => a is Suggest(_, _, _))).to_equal(false)
    }
    s
    .expect(mismatch.output.contains("mission-control config claude"))
    .to_equal(true)
  })
}

///|
async test "Issue planning keeps recovery actionable and preserves a draft after a limit" {
  let f = IssueFixture(response=Limited)
  f.run([
    "New change", "reminders", "Why", "Manual reason", "Draft with AI", "", "yes",
    "Preview before saving",
  ])
  @expect.expect_all(s => {
    s.expect(f.output.contains("rate limit")).to_equal(true)
    s.expect(f.output.contains("mission-control config claude")).to_equal(true)
    s.expect(f.output.contains("Manual reason")).to_equal(true)
    s.expect(f.actions.filter(a => a is Suggest(_, _, _)).length()).to_equal(1)
    s.expect(f.preferences).to_equal([])
  })
}

///|
async test "Unconfigured activities point at preferences and preserve manual work" {
  let issue = IssueFixture(usage=None)
  issue.run([
    "New change", "reminders", "Why", "Manual reason", "Draft with AI", "", "Preview before saving",
  ])
  let setup = SetupFixture()
  setup.offer = { ..setup.offer, usage: None, }
  setup.run(["8"])
  @expect.expect_all(s => {
    s.expect(setup.requests).to_equal([Inspect])
    for output in [issue.output, setup.output] {
      s.expect(output.contains("mission-control config claude")).to_equal(true)
      s.expect(output.contains("Check configuration")).to_equal(false)
      s.expect(output.contains("claude auth status")).to_equal(false)
    }
    s
    .expect(
      issue.actions.iter().any(a => a is (Suggest(_, _, _) | Confirm(_, _, _))),
    )
    .to_equal(false)
    s
    .expect(
      issue.actions.contains(
        Preview(
          issue.id,
          CreateProposal({
            slug: "reminders",
            why: "Manual reason",
            changes: "",
            examples: "",
            questions: "",
          }),
        ),
      ),
    )
    .to_equal(true)
  })
}

///|
async test "One reviewed scope answer changes the unsaved preview only" {
  let f = IssueFixture(response=Question)
  f.run([
    "New change", "reminders", "What changes", "Keep reminders", "Draft with AI",
    "yes", "A selected excerpt", "yes", "Use", "Exclude recurring events", "yes",
    "yes", "Preview before saving",
  ])
  @expect.expect_all(s => {
    s
    .expect(
      f.output.contains(
        "What changes would become\nKeep reminders\nExclude recurring events",
      ),
    )
    .to_equal(true)
    s
    .expect(
      f.actions.contains(
        Suggest(
          f.id,
          { decision: Draft, candidate: "", excerpt: "A selected excerpt", },
          "current",
        ),
      ),
    )
    .to_equal(true)
    s
    .expect(
      f.actions.contains(
        Preview(
          f.id,
          CreateProposal({
            slug: "reminders",
            why: "",
            changes: "Keep reminders\nExclude recurring events",
            examples: "",
            questions: "",
          }),
        ),
      ),
    )
    .to_equal(true)
    s.expect(f.actions.iter().any(a => a is Confirm(_, _, _))).to_equal(false)
  })
}

///|
async test "Issue planning · resume the reserved proposal without offering a different change" {
  let base = IssueFixture()
  let retry = {
    ..base,
    row: { ..base.row, pending: true, slug: Some("reminders"), },
  }
  retry.run([
    "Retry interrupted proposal", "Why", "Remember", "What changes", "Restore alert",
    "Preview before saving", "yes",
  ])
  @expect.expect_all(s => {
    s.expect(retry.output.contains("Link existing")).to_equal(false)
    s.expect(retry.output.contains("Import to Knowledge")).to_equal(false)
    s.expect(retry.output.contains("1. Change slug")).to_equal(false)
    s
    .expect(
      retry.actions.contains(
        Confirm(
          base.id,
          CreateProposal({
            slug: "reminders",
            why: "Remember",
            changes: "Restore alert",
            examples: "",
            questions: "",
          }),
          "current",
        ),
      ),
    )
    .to_equal(true)
  })
}

///|
async test "Issue planning · inspect evidence for each decision and never let an explanation change facts" {
  let base = IssueFixture()
  let proposal : @app.IssuePlanRow = {
    ..base.row,
    slug: Some("reminders"),
    proposal: Some("Keep reminders"),
    purpose: "Remember events",
    scope: "Existing exclusions",
  }
  let draft : @app.IssuePlanRow = {
    ..proposal,
    reviewed: true,
    product: Some("Product content"),
    work: {
      ..proposal.work,
      promotion: Some({
        discovery: @app.WireDiscoveryId("discovery-42"),
        path: "kb/calendar/reminders.md",
        digest: "current",
        preview: None,
        complete: true,
        current_revision: Some(3),
      }),
    },
  }
  let delivered : @app.IssuePlanRow = {
    ..draft,
    ready: true,
    handed_off: true,
    work: {
      ..draft.work,
      delivery: Some({
        revision: 3,
        slug: "reminders",
        stream: "reminders",
        published: true,
        outcome: "Merged",
        verification: "Pending",
        merge: Some("merge-revision"),
        checks: [
          {
            name: "test",
            result: "passed",
            revision: Some("branch-revision"),
            evidence: Some("branch-only"),
          },
        ],
      }),
    },
  }
  let related = IssueFixture()
  related.run(["Find related work", "reminders", "yes", ""])
  let scope = { ..IssueFixture(), row: proposal, }
  scope.run([
    "Import to Knowledge", "kb/calendar", "Producer reference", "pm:maya", "Check scope",
    "", "yes", "Use", "yes", "Preview before saving", "yes",
  ])
  let drift = { ..IssueFixture(), row: { ..draft, drift: true, }, }
  drift.run([
    "Compare versions", "Explain changes", "yes", "Compare versions", "",
  ])
  let proof = { ..IssueFixture(), row: delivered, }
  let reconcile = {
    ..IssueFixture(response=ChangedSources),
    row: { ..draft, drift: true, },
  }
  reconcile.run([
    "Compare versions", "Reconcile", "Scope", "Keep exclusions", "Producer reference",
    "pm:maya", "Refresh comparison", "yes", "Preview before saving", "yes",
  ])
  proof.run(["What needs me?", "yes", "Explain checks", "yes"])
  let ready = { ..IssueFixture(), row: draft, }
  ready.run([
    "Request handoff review", "pm:maya", "yes", "Mark reviewed Draft Ready", "pm:maya",
    "yes",
  ])
  let handoff = { ..IssueFixture(), row: { ..draft, ready: true, }, }
  handoff.run([
    "Hand off the reviewed revision", "pm:maya", "review:example", "test, regression",
    "yes",
  ])
  @expect.expect_all(s => {
    for f in [related, drift, proof] {
      s.expect(f.output.contains("Supported explanation")).to_equal(true)
      s
      .expect(f.actions.iter().any(a => a is (Confirm(_, _, _) | Follow(_, _))))
      .to_equal(false)
    }
    s
    .expect(
      related.actions.contains(
        Suggest(
          base.id,
          { decision: Related, candidate: "reminders", excerpt: "", },
          "current",
        ),
      ),
    )
    .to_equal(true)
    s
    .expect(
      scope.actions.contains(
        Confirm(
          base.id,
          Import({
            comparison: "compared-inputs",
            bundle: "kb/calendar",
            purpose: "Remember events",
            scope: "One event only",
            producer: "pm:maya",
          }),
          "current",
        ),
      ),
    )
    .to_equal(true)
    s.expect(drift.output.contains("Existing exclusions")).to_equal(true)
    s
    .expect(reconcile.output.contains("Proposal expands exclusions"))
    .to_equal(true)
    s
    .expect(
      reconcile.actions.contains(
        Confirm(
          base.id,
          Reconcile({
            comparison: "refreshed-inputs",
            bundle: "kb/calendar",
            purpose: "Remember events",
            scope: "Keep exclusions",
            producer: "pm:maya",
          }),
          "current",
        ),
      ),
    )
    .to_equal(true)
    s.expect(proof.output.contains("branch-revision")).to_equal(true)
    s.expect(proof.output.contains("Pending")).to_equal(true)
    s
    .expect(
      ready.actions.contains(Confirm(base.id, Review("pm:maya"), "current")),
    )
    .to_equal(true)
    s
    .expect(
      ready.actions.contains(Confirm(base.id, MarkReady("pm:maya"), "current")),
    )
    .to_equal(true)
    s
    .expect(
      handoff.actions.contains(
        Confirm(
          base.id,
          Handoff({
            revision: 3,
            producer: "pm:maya",
            evidence: "review:example",
            checks: ["test", "regression"],
          }),
          "current",
        ),
      ),
    )
    .to_equal(true)
  })
}
