///|
fn validate(args : Array[String]) -> @request.ValidateRequest raise {
  guard @request.Request::parse(Kb(Validate), args) is Validate(r) else {
    fail("not validate")
  }
  r
}

///|
fn refusal(
  command : @contracts.Command,
  args : Array[String],
) -> @request.UsageError? {
  try @request.Request::parse(command, args) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
}

///|
test "kb validate defaults" {
  let r = validate([])
  assert_eq(r.targets, CurrentDir)
  assert_eq(r.format, Text)
  assert_false(r.strict)
  assert_true(r.related is None)
  assert_eq(r.select.length(), 0)
}

///|
test "kb validate options" {
  let r = validate([
    "docs", "--format", "jsonl", "--strict", "--use", "openspec", "--use=rules/x.yaml",
    "--select", "type=Decision", "--select=owner=platform", "--related=2", "--direction",
    "in", "--severity", "concept-missing-title=error", "--skip", "link-broken", "more",
  ])
  assert_eq(r.targets.to_paths(), ["docs", "more"])
  assert_eq(r.format, Jsonl)
  assert_true(r.strict)
  assert_eq(r.rules.uses.iter().collect(), [
    Builtin(OpenSpec),
    PackPath("rules/x.yaml"),
  ])
  assert_true(r.select[0] is TypeIs(_))
  assert_true(r.select[1] is FieldIs(_, "platform"))
  guard r.related is Some(related) else { fail("related") }
  assert_eq(related.depth.steps(), 2)
  assert_eq(related.direction, Incoming)
  assert_eq(r.rules.severities.length(), 1)
  assert_eq(r.rules.skips.map(n => n.to_string()), ["link-broken"])
}

///|
test "--related takes its depth only inline, and defaults to both directions" {
  let r = validate(["--related", "docs"])
  guard r.related is Some(related) else { fail("related") }
  assert_eq(related.depth.steps(), 1)
  assert_eq(related.direction, Both)
  assert_eq(r.targets.to_paths(), ["docs"])
}

///|
test "--stdin reads targets from standard input" {
  assert_eq(validate(["--stdin"]).targets, Stdin)
  assert_eq(
    refusal(Kb(Validate), ["--stdin", "docs"]),
    Some(Conflict("--stdin", "docs")),
  )
}

///|
test "usage errors" {
  let cases : Array[(Array[String], @request.UsageError)] = [
    (["--format", "xml"], InvalidValue("--format", "xml", "use text or jsonl")),
    (["--format"], MissingValue("--format")),
    (["--nope"], UnknownOption("--nope")),
    (
      ["--related=0"],
      InvalidValue("--related", "0", "a depth is a whole number from 1"),
    ),
    (
      ["--related=x"],
      InvalidValue("--related", "x", "a depth is a whole number from 1"),
    ),
    (
      ["--related", "--direction", "up"],
      InvalidValue("--direction", "up", "use both, out or in"),
    ),
    (["--direction", "in"], Needs("--direction", "--related")),
    (
      ["--severity", "concept-missing-title=loud"],
      InvalidValue("--severity", "loud", "use error, warn or info"),
    ),
    (
      ["--severity", "nolevel"],
      InvalidValue("--severity", "nolevel", "use KEY=VALUE"),
    ),
    (
      ["--skip", "Bad_Name"],
      InvalidValue("--skip", "Bad_Name", "a rule name is kebab case"),
    ),
    (
      ["--select", "bundle=a//b"],
      InvalidValue("--select", "bundle=a//b", "not a valid filter"),
    ),
    (
      ["--use", ""],
      InvalidValue("--use", "", "give a profile name or a rule pack path"),
    ),
  ]
  for case in cases {
    assert_eq(refusal(Kb(Validate), case.0), Some(case.1), msg=case.0.join(" "))
  }
}

///|
test "kb rules commands" {
  guard @request.Request::parse(Kb(Rules(List)), ["docs", "--format", "jsonl"])
    is RulesList(r) else {
    fail("list")
  }
  assert_eq(r.format, Jsonl)
  guard @request.Request::parse(Kb(Rules(Show)), ["link-broken", "docs"])
    is RulesShow(rule, shown) else {
    fail("show")
  }
  inspect(rule, content="link-broken")
  assert_eq(shown.targets.to_paths(), ["docs"])
  assert_eq(refusal(Kb(Rules(Show)), []), Some(MissingValue("rule")))
  assert_eq(
    @request.Request::parse(Kb(Rules(Check)), ["a.yaml", "b.yaml"]),
    RulesCheck(["a.yaml", "b.yaml"], Text),
  )
  assert_eq(
    @request.Request::parse(Kb(Rules(Test)), ["--format=jsonl"]),
    RulesTest([], Jsonl),
  )
  assert_eq(
    refusal(Kb(Rules(Check)), ["--strict"]),
    Some(UnknownOption("--strict")),
  )
}

///|
test "kb profiles and config commands" {
  assert_eq(@request.Request::parse(Kb(Profiles(List)), []), ProfilesList(Text))
  assert_eq(
    @request.Request::parse(Kb(Profiles(Show)), [
      "openspec", "--format", "jsonl",
    ]),
    ProfilesShow("openspec", Jsonl),
  )
  assert_eq(refusal(Kb(Profiles(Show)), []), Some(MissingValue("profile")))
  assert_eq(refusal(Kb(Profiles(List)), ["x"]), Some(UnexpectedArgument("x")))
  assert_eq(
    @request.Request::parse(Config(Show), ["--format", "jsonl"]),
    ConfigShow(Jsonl),
  )
  assert_eq(@request.Request::parse(Version, []), Version)
}

///|
test "usage messages" {
  inspect(
    @request.UsageError::InvalidValue("--format", "xml", "use text or jsonl").message(),
    content="'xml' is not a valid value of '--format': use text or jsonl",
  )
  inspect(
    @request.UsageError::Needs("--direction", "--related").message(),
    content="'--direction' needs '--related'",
  )
}

///|
test "--help after a command asks for the usage of the command" {
  assert_eq(
    @request.Request::parse(Kb(Validate), ["docs", "--help"]),
    CommandHelp(Kb(Validate)),
  )
  assert_eq(
    @request.Request::parse(Config(Show), ["-h"]),
    CommandHelp(Config(Show)),
  )
}

///|
fn web(args : Array[String]) -> @request.WebRequest raise {
  guard @request.Request::parse(Web, args) is Web(r) else { fail("not web") }
  r
}

///|
test "web needs no argument and opens the browser" {
  let r = web([])
  assert_eq(r, {
    folder: None,
    instance: None,
    port: None,
    browser: OpenBrowser,
    format: Text,
  })
}

///|
test "web takes a folder, an instance, a port and a browser option" {
  let r = web([
    "C:\\code\\docs", "--instance", "review-42", "--port=4000", "--no-open", "--format",
    "jsonl",
  ])
  assert_eq(r.folder.map(f => f.to_string()), Some("C:\\code\\docs"))
  assert_eq(r.instance.map(n => n.to_string()), Some("review-42"))
  assert_eq(r.port, Some(OnPort(@core.Port(4000))))
  assert_eq(r.browser, NoBrowser)
  assert_eq(r.format, Jsonl)
}

///|
test "port 0 is a free port, and each other number is a port from 1 to 65535" {
  assert_eq(web(["--port", "0"]).port, Some(AnyPort))
  assert_eq(web(["--port", "1"]).port, Some(OnPort(@core.Port(1))))
  assert_eq(web(["--port", "65535"]).port, Some(OnPort(@core.Port(65535))))
  for text in ["65536", "70000", "99999999999999999999", "-1", "x", "4.0", ""] {
    guard refusal(Web, ["--port", text])
      is Some(InvalidValue("--port", value, _) as error) else {
      fail("no refusal of \{text}")
    }
    assert_eq(value, text)
    assert_true(error.message().contains("'\{text}'"))
  }
}

///|
test "an instance name breaks its rule" {
  for
    command in (
      [
        Web,
        Desktop(Open),
        Desktop(Install),
        Desktop(Update),
        Status,
        Stop,
        Serve,
      ] : Array[@contracts.Command]) {
    for name in ["../x", "Stable", "a".repeat(33), ""] {
      guard refusal(command, ["--instance", name])
        is Some(InvalidValue("--instance", value, _)) else {
        fail("no refusal of \{name}")
      }
      assert_eq(value, name)
    }
  }
}

///|
test "desktop takes a folder, an instance and the format" {
  assert_eq(
    @request.Request::parse(Desktop(Open), []),
    Desktop({ folder: None, instance: None, format: Text, }),
  )
  let request = @request.Request::parse(Desktop(Open), [
    "--instance", "review-42", "C:\\code\\docs", "--format=jsonl",
  ])
  assert_eq(
    request,
    Desktop({
      folder: Some(@request.TargetPath("C:\\code\\docs")),
      instance: Some(@app.InstanceName("review-42")),
      format: Jsonl,
    }),
  )
  assert_eq(request.format(), Jsonl)
}

///|
test "desktop install takes an instance, a version, a folder and the format" {
  assert_eq(
    @request.Request::parse(Desktop(Install), []),
    DesktopInstall({
      instance: None,
      version: None,
      channel: None,
      from: None,
      steps: LogFileOnly,
      format: Text,
    }),
  )
  let request = @request.Request::parse(Desktop(Install), [
    "--version=0.6.0", "--from", "C:\\release", "--instance", "dev", "--format",
    "jsonl",
  ])
  assert_eq(
    request,
    DesktopInstall({
      instance: Some(@app.InstanceName("dev")),
      version: Some(@contracts.Version::Version("0.6.0")),
      channel: None,
      from: Some(@request.TargetPath("C:\\release")),
      steps: LogFileOnly,
      format: Jsonl,
    }),
  )
  assert_eq(request.format(), Jsonl)
  assert_eq(
    @request.Request::parse(Desktop(Install), ["--channel", "insiders"]),
    DesktopInstall({
      instance: None,
      version: None,
      channel: Some(FastTrack(Insiders)),
      from: None,
      steps: LogFileOnly,
      format: Text,
    }),
  )
  assert_eq(
    @request.Request::parse(Desktop(Install), ["--channel", "stable"]),
    DesktopInstall({
      instance: None,
      version: None,
      channel: Some(Stable),
      from: None,
      steps: LogFileOnly,
      format: Text,
    }),
  )
  assert_true(
    refusal(Desktop(Install), ["--channel", "stable", "--version", "0.19.0"])
    is Some(InvalidValue("--channel", "stable", _)),
  )
  assert_true(
    refusal(Desktop(Install), ["--channel", "stable", "--from", "/tmp/rel"])
    is Some(InvalidValue("--channel", "stable", _)),
  )
  assert_eq(
    @request.Request::parse(Desktop(Update), ["--instance", "dev"]),
    DesktopUpdate({
      instance: Some(@app.InstanceName("dev")),
      channel: None,
      steps: LogFileOnly,
      format: Text,
    }),
  )
  assert_eq(
    @request.Request::parse(Desktop(Update), ["--channel=dev"]),
    DesktopUpdate({
      instance: None,
      channel: Some(FastTrack(Dev)),
      steps: LogFileOnly,
      format: Text,
    }),
  )
  assert_eq(
    @request.Request::parse(Desktop(Update), ["--channel=stable"]),
    DesktopUpdate({
      instance: None,
      channel: Some(Stable),
      steps: LogFileOnly,
      format: Text,
    }),
  )
}

///|
test "both installations can show their steps" {
  assert_eq(
    @request.Request::parse(Desktop(Install), ["--verbose"]),
    DesktopInstall({
      instance: None,
      version: None,
      channel: None,
      from: None,
      steps: Verbose,
      format: Text,
    }),
  )
  assert_eq(
    @request.Request::parse(Desktop(Update), ["--verbose", "--format=jsonl"]),
    DesktopUpdate({
      instance: None,
      channel: None,
      steps: Verbose,
      format: Jsonl,
    }),
  )
  for command in [@contracts.Command::Desktop(Install), Desktop(Update)] {
    assert_eq(
      refusal(command, ["--verbose=yes"]),
      Some(UnexpectedArgument("--verbose=yes")),
    )
  }
}

///|
test "a version that is not a version is a wrong use" {
  for text in ["new", "v0.6.0", "0.6", ""] {
    guard refusal(Desktop(Install), ["--version", text])
      is Some(InvalidValue("--version", value, _)) else {
      fail("no refusal of \{text}")
    }
    assert_eq(value, text)
  }
}

///|
test "status, stop and serve take the instance and the format" {
  let args = ["--instance", "nightly", "--format", "jsonl"]
  let nightly = Some(@app.InstanceName::InstanceName("nightly"))
  assert_eq(
    @request.Request::parse(Status, args),
    Status({ instance: nightly, format: Jsonl, }),
  )
  assert_eq(
    @request.Request::parse(Stop, args),
    Stop({ instance: nightly, format: Jsonl, }),
  )
  assert_eq(
    @request.Request::parse(Serve, [..args, "--port", "0"]),
    Serve({ instance: nightly, port: Some(AnyPort), format: Jsonl, }),
  )
}

///|
test "each launch command refuses what it does not know" {
  let cases : Array[(@contracts.Command, Array[String], @request.UsageError)] = [
    (Web, ["a", "b"], UnexpectedArgument("b")),
    (Web, ["--browser"], UnknownOption("--browser")),
    (Web, ["--no-open=x"], UnexpectedArgument("--no-open=x")),
    (Web, ["--port"], MissingValue("--port")),
    (Desktop(Open), ["a", "b"], UnexpectedArgument("b")),
    (Desktop(Open), ["--port", "1"], UnknownOption("--port")),
    (Desktop(Open), ["--no-open"], UnknownOption("--no-open")),
    (Desktop(Install), ["a"], UnexpectedArgument("a")),
    (Desktop(Install), ["--version"], MissingValue("--version")),
    (Desktop(Install), ["--port", "1"], UnknownOption("--port")),
    (Desktop(Update), ["a"], UnexpectedArgument("a")),
    (Desktop(Update), ["--version", "0.6.0"], UnknownOption("--version")),
    (Desktop(Update), ["--from", "a"], UnknownOption("--from")),
    (Status, ["a"], UnexpectedArgument("a")),
    (Status, ["--port", "1"], UnknownOption("--port")),
    (Stop, ["--no-open"], UnknownOption("--no-open")),
    (Serve, ["a"], UnexpectedArgument("a")),
    (Serve, ["--no-open"], UnknownOption("--no-open")),
  ]
  for item in cases {
    assert_eq(refusal(item.0, item.1), Some(item.2))
  }
}

///|
test "the project commands take a project or a folder, the instance and the format" {
  let nightly : @request.InstanceRequest = {
    instance: Some(@app.InstanceName("nightly")),
    format: Jsonl,
  }
  let options = ["--instance", "nightly", "--format=jsonl"]
  let plain : @request.InstanceRequest = { instance: None, format: Text, }
  let cases : Array[(@contracts.Command, Array[String], @request.Request)] = [
    (
      Project(Add),
      ["C:\\code", ..options],
      ProjectAdd({
        folder: @request.TargetPath("C:\\code"),
        title: None,
        caption: None,
        instance: nightly,
      }),
    ),
    (
      Project(Add),
      [
        "/code/payments", "--title", "Payments Platform", "--caption=Billing services",
      ],
      ProjectAdd({
        folder: @request.TargetPath("/code/payments"),
        title: Some(@app.ProjectTitle("Payments Platform")),
        caption: Some(@app.ProjectCaption("Billing services")),
        instance: plain,
      }),
    ),
    (Project(Remove), [..options, "docs"], ProjectRemove("docs", nightly)),
    (Project(List), options, ProjectList(nightly)),
    (
      Project(Show),
      ["docs-a1b2c3d4"],
      ProjectShow(Some("docs-a1b2c3d4"), plain),
    ),
    (Project(Show), [], ProjectShow(None, plain)),
    (Workspace(List), options, WorkspaceList(None, nightly)),
    (
      Workspace(List),
      ["payments", ..options],
      WorkspaceList(Some("payments"), nightly),
    ),
    (Workspace(Show), [], WorkspaceShow(None, plain)),
    (
      Workspace(Show),
      ["payments/payments-billing-7c1f8a2b", ..options],
      WorkspaceShow(Some("payments/payments-billing-7c1f8a2b"), nightly),
    ),
    (Run(List), [], RunList(None, plain)),
    (Run(List), ["payments", ..options], RunList(Some("payments"), nightly)),
  ]
  for item in cases {
    let (command, args, expected) = item
    let request = @request.Request::parse(command, args)
    assert_eq(request, expected)
    assert_eq(
      request.format(),
      if args.iter().any(a => a == "--format=jsonl") {
        Jsonl
      } else {
        Text
      },
    )
  }
}

///|
test "each project and workspace command refuses what it does not know" {
  let cases : Array[(@contracts.Command, Array[String], @request.UsageError)] = [
    (Project(Add), [], MissingArgument("FOLDER")),
    (
      Project(Add),
      ["/a", "--title", ""],
      InvalidValue("--title", "", "a title must not be empty"),
    ),
    (
      Project(Add),
      ["/a", "--title", "   "],
      InvalidValue(
        "--title", "   ", "a title must not have leading or trailing spaces",
      ),
    ),
    (
      Project(Add),
      ["/a", "--caption", ""],
      InvalidValue("--caption", "", "a caption must not be empty"),
    ),
    (Project(Add), ["/a", "--title"], MissingValue("--title")),
    (Project(Add), ["/a", "--caption"], MissingValue("--caption")),
    (Project(Remove), ["--format", "jsonl"], MissingArgument("PROJECT")),
    (Project(Add), ["a", "b"], UnexpectedArgument("b")),
    (Project(Show), ["a", "b"], UnexpectedArgument("b")),
    (Project(List), ["a"], UnexpectedArgument("a")),
    (Project(List), ["--port", "1"], UnknownOption("--port")),
    (Project(Add), ["a", "--no-open"], UnknownOption("--no-open")),
    (Workspace(List), ["a", "b"], UnexpectedArgument("b")),
    (Workspace(Show), ["a", "b"], UnexpectedArgument("b")),
    (Workspace(List), ["--port", "1"], UnknownOption("--port")),
    (Workspace(Show), ["--no-open"], UnknownOption("--no-open")),
    (Run(List), ["a", "b"], UnexpectedArgument("b")),
    (Run(List), ["--port", "1"], UnknownOption("--port")),
  ]
  for item in cases {
    assert_eq(refusal(item.0, item.1), Some(item.2))
  }
  inspect(
    @request.UsageError::MissingArgument("FOLDER").message(),
    content="the argument FOLDER is missing",
  )
}

///|
test "agent start treats --help and -h after -- as literal prompt text" {
  guard @request.Request::parse(Agent(Start), ["--", "--help"])
    is AgentStart(req1) else {
    fail("expected AgentStart after --")
  }
  assert_eq(req1.prompt, "--help")
  guard @request.Request::parse(Agent(Start), ["--", "-h"]) is AgentStart(req2) else {
    fail("expected AgentStart after -- for -h")
  }
  assert_eq(req2.prompt, "-h")
  assert_true(
    @request.Request::parse(Agent(Start), ["--help"])
    is CommandHelp(Agent(Start)),
  )
}

///|
test "agent actions, authoring start flags, and agent apply parse cleanly" {
  let plain : @request.InstanceRequest = { instance: None, format: Text, }
  let jsonl : @request.InstanceRequest = { instance: None, format: Jsonl, }
  assert_eq(
    @request.Request::parse(Agent(Actions), [
      "--workspace", "/repo", "--format", "jsonl",
    ]),
    AgentActions({ workspace: Some("/repo"), instance: jsonl, }),
  )
  assert_eq(
    @request.Request::parse(Agent(Start), [
      "--action", "author-document", "--target", "doc:openspec/specs/auth/spec.md",
      "Fix EARS",
    ]),
    AgentStart({
      provider: None,
      workspace: None,
      mutation_policy: None,
      model: None,
      action: Some("author-document"),
      target: Some(DocumentPathSpec("openspec/specs/auth/spec.md")),
      prompt: "Fix EARS",
      instance: plain,
    }),
  )
  assert_eq(
    @request.Request::parse(Agent(Start), [
      "-a", "author-rego-rule", "-t", "rule:rules/check.rego", "Add check",
    ]),
    AgentStart({
      provider: None,
      workspace: None,
      mutation_policy: None,
      model: None,
      action: Some("author-rego-rule"),
      target: Some(RulePackSpec("rules/check.rego")),
      prompt: "Add check",
      instance: plain,
    }),
  )
  let finding_dto : @app.AgentActionTargetDto = FindingRef(
    workspace_id="ws-1",
    document_path="openspec/specs/auth/spec.md",
    document_fingerprint="fp-1",
    rule_id="openspec-requirement-not-ears",
    part_id_or_ordinal="req-1",
    occurrence_index=0,
  )
  assert_eq(
    @request.Request::parse(Agent(Start), [
      "--action",
      "resolve-findings",
      "--target",
      finding_dto.to_json().stringify(),
      "Resolve finding",
    ]),
    AgentStart({
      provider: None,
      workspace: None,
      mutation_policy: None,
      model: None,
      action: Some("resolve-findings"),
      target: Some(ExplicitDto(finding_dto)),
      prompt: "Resolve finding",
      instance: plain,
    }),
  )
  let form_ws : @app.WorkspaceRef = {
    project: @app.ProjectId("urn:mc:proj:cli-test"),
    workspace: @app.WorkspaceId("urn:mc:ws:cli-test"),
  }
  let form_dto : @app.AgentActionTargetDto = ProductForm({
    version: @app.product_form_target_version,
    workspace: form_ws,
    form_id: "cli-create-1",
    revision: 1L,
    mode: CreateForm(
      draft={
        kind: Product,
        bundle_dir: "kb/cli-demo",
        document_path: "/product.md",
        bootstrap_bundle: true,
        title: "CLI Demo",
        description: None,
        component_kind: None,
        version: None,
        versioning_strategy: None,
        lifecycle: None,
        owner: None,
        suite: None,
        member_products: [],
        parent_product: None,
        repositories: [],
        tags: [],
        charter: None,
        requirements: [],
        connections: [],
        depends_on: [],
        attributes: [],
      },
      placement={
        bundle_preset: Preset(PerResourceKb),
        bundle_dir: "kb/cli-demo",
        document_path: "/product.md",
        bootstrap_bundle: true,
        bundle_dir_touched: false,
        doc_path_touched: false,
        bootstrap_bundle_touched: false,
        parent_doc_path: None,
      },
    ),
    visible: {
      title: "CLI Demo",
      description: None,
      owner: None,
      version: None,
      versioning_strategy: None,
      lifecycle: None,
      component_kind: None,
      tags: [],
      repositories: [],
      charter: NoCharter,
      attributes: [],
      cleared_fields: [],
    },
    requested_fields: [Description],
  })
  assert_eq(
    @request.Request::parse(Agent(Start), [
      "--action",
      "assist-form",
      "--target",
      form_dto.to_json().stringify(),
      "Suggest description",
    ]),
    AgentStart({
      provider: None,
      workspace: None,
      mutation_policy: None,
      model: None,
      action: Some("assist-form"),
      target: Some(ExplicitDto(form_dto)),
      prompt: "Suggest description",
      instance: plain,
    }),
  )
  assert_eq(
    @request.Request::parse(Agent(Apply), [
      "as-1", "turn-1", "prop-turn-1", "--expected-fingerprint", "fnv1a:abc:12",
      "--format", "jsonl",
    ]),
    AgentApply({
      session_id: "as-1",
      turn_id: "turn-1",
      proposal_id: "prop-turn-1",
      expected_fingerprint: Some("fnv1a:abc:12"),
      instance: jsonl,
    }),
  )
  assert_eq(refusal(Agent(Apply), ["as-1"]), Some(MissingArgument("TURN_ID")))
  assert_eq(
    refusal(Agent(Apply), ["as-1", "turn-1"]),
    Some(MissingArgument("PROPOSAL_ID")),
  )
}

///|
test "workflow list, show, validate, and effective parse options and arguments" {
  let plain : @request.InstanceRequest = { instance: None, format: Text, }
  let jsonl : @request.InstanceRequest = { instance: None, format: Jsonl, }
  assert_eq(
    @request.Request::parse(Workflow(List), []),
    WorkflowList(None, plain),
  )
  assert_eq(
    @request.Request::parse(Workflow(List), ["payments", "--format", "jsonl"]),
    WorkflowList(Some("payments"), jsonl),
  )
  assert_eq(
    @request.Request::parse(Workflow(Show), ["product-lifecycle-v1"]),
    WorkflowShow({
      name: "product-lifecycle-v1",
      project: None,
      instance: plain,
    }),
  )
  assert_eq(
    @request.Request::parse(Workflow(Show), [
      "product-lifecycle-v1", "payments", "--format", "jsonl",
    ]),
    WorkflowShow({
      name: "product-lifecycle-v1",
      project: Some("payments"),
      instance: jsonl,
    }),
  )
  assert_eq(refusal(Workflow(Show), []), Some(MissingArgument("NAME")))
  assert_eq(
    @request.Request::parse(Workflow(Validate), ["--format", "jsonl"]),
    WorkflowValidate(None, jsonl),
  )
  assert_eq(
    @request.Request::parse(Workflow(Effective), [
      "payments", "--preset", "product-lifecycle-v1", "--format", "jsonl",
    ]),
    WorkflowEffective({
      project: Some("payments"),
      preset: Some("product-lifecycle-v1"),
      instance: jsonl,
    }),
  )
}

///|
test "intent status, adopt, materialize, and reconcile parse flags and reject invalid approve" {
  let plain : @request.InstanceRequest = { instance: None, format: Text, }
  let jsonl : @request.InstanceRequest = { instance: None, format: Jsonl, }
  assert_eq(
    @request.Request::parse(Intent(Status), ["--check", "--format", "jsonl"]),
    IntentStatus({ item: None, workspace: None, check: true, instance: jsonl, }),
  )
  assert_eq(
    @request.Request::parse(Intent(Adopt), [
      "openspec/changes/add-alerts", "--bundle", "kb/billing", "--framework", "openspec",
      "--dry-run",
    ]),
    IntentAdopt({
      framework_path: "openspec/changes/add-alerts",
      bundle: "kb/billing",
      framework: Some(@app.AdapterId::openspec()),
      workspace: None,
      source_workspace: None,
      intent_id: None,
      dry_run: true,
      instance: plain,
    }),
  )
  assert_eq(
    @request.Request::parse(Intent(Materialize), [
      "kb/billing/alerts.md", "--framework", "superpowers", "--slug", "billing-alerts",
      "--date", "2026-12-10", "--dry-run",
    ]),
    IntentMaterialize({
      product_intent: "kb/billing/alerts.md",
      framework: @app.AdapterId::superpowers(),
      slug: "billing-alerts",
      workspace: None,
      target_workspace: None,
      capability: None,
      date: Some("2026-12-10"),
      dry_run: true,
      instance: plain,
    }),
  )
  assert_eq(
    @request.Request::parse(Intent(Reconcile), [
      "kb/bookmarks/removal.md", "--resolve", "keep-product", "--check",
    ]),
    IntentReconcile({
      product_intent: "kb/bookmarks/removal.md",
      workspace: None,
      resolve: Some(KeepProductScope),
      approve: false,
      draft_digest: None,
      expected_product_digest: None,
      expected_framework_digest: None,
      check: true,
      instance: plain,
    }),
  )
  assert_eq(
    @request.Request::parse(Intent(Reconcile), [
      "kb/bookmarks/removal.md", "--approve", "--draft-digest", "fnv1a64:7b2e19c4081a3d55:412",
      "--expected-product-digest", "fnv1a64:0123456789abcdef:240", "--expected-framework-digest",
      "fnv1a64:fedcba9876543210:518", "--resolve", "keep-framework",
    ]),
    IntentReconcile({
      product_intent: "kb/bookmarks/removal.md",
      workspace: None,
      resolve: Some(KeepFramework),
      approve: true,
      draft_digest: Some("fnv1a64:7b2e19c4081a3d55:412"),
      expected_product_digest: Some("fnv1a64:0123456789abcdef:240"),
      expected_framework_digest: Some("fnv1a64:fedcba9876543210:518"),
      check: false,
      instance: plain,
    }),
  )
  assert_eq(
    refusal(Intent(Reconcile), ["kb/bookmarks/removal.md", "--approve"]),
    Some(Needs("--approve", "--draft-digest")),
  )
  assert_eq(
    refusal(Intent(Reconcile), [
      "kb/bookmarks/removal.md", "--approve", "--draft-digest", "fnv1a64:7b2e19c4081a3d55:412",
    ]),
    Some(Needs("--approve", "--expected-product-digest")),
  )
  assert_eq(
    refusal(Intent(Reconcile), [
      "kb/bookmarks/removal.md", "--approve", "--draft-digest", "fnv1a64:7b2e19c4081a3d55:412",
      "--expected-product-digest", "fnv1a64:0123456789abcdef:240",
    ]),
    Some(Needs("--approve", "--expected-framework-digest")),
  )
}

///|
test "Interactive issue planning and Claude preferences have no per-request billing flags" {
  let url = "https://github.com/example/calendar/issues/42"
  @expect.expect_all(s => {
    s
    .expect(
      @request.Request::parse(Work(Plan), [url])
      is Work({ operation: Plan(Inspect(_)), .. }),
    )
    .to_equal(true)
    s
    .expect(
      @request.Request::parse(Work(Plan), [])
      is Work({ operation: Plan(Saved), .. }),
    )
    .to_equal(true)
    s
    .expect(@request.Request::parse(Config(Claude), []) is ConfigClaude(_))
    .to_equal(true)
    for command in [@contracts.Command::Config(Claude), Work(Plan)] {
      for
        flag in [
          "--method", "--usage", "--api-key", "--subscription", "--apply", "--format",
        ] {
        s
        .expect(
          (Some(@request.Request::parse(command, [flag, "jsonl"])) catch {
            _ => None
          })
          is None,
          label=flag,
        )
        .to_equal(true)
      }
    }
    s
    .expect(
      (Some(
        @request.Request::parse(Work(Plan), [
          "https://github.com/example/calendar/pull/42",
        ]),
      ) catch {
        _ => None
      })
      is None,
    )
    .to_equal(true)
  })
}
