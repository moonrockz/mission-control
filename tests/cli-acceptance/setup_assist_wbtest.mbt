///|
/// Exercise the CLI through the same JSON boundary as the real server.
priv struct SetupFixture {
  mut offer : @app.SetupAssistOffer
  mut cancel : Bool
  mut stale : Bool
  mut unavailable : Bool
  mut concurrent_catalog : @app.AssociationCatalog?
  requests : Array[@app.SetupAssistAction]
  actions : Array[@app.SetupAction]
  mut output : String
}

///|
fn SetupFixture::SetupFixture() -> SetupFixture {
  let (project, set, _) = acceptance_project()
  let ws = set.default_workspace()
  let source : @app.CatalogSource = {
    target: { project: project.id, workspace: ws.id, },
    bundle: "kb",
    document: "/products/moonbase/product.md",
  }
  let report : @app.SetupReport = {
    data: @app.SetupData::empty(),
    associations: { ..@app.AssociationCatalog::empty(), writable: true, },
    first_use: true,
    verified: None,
    creation: None,
    project: Some(project),
    workspace: Some(ws),
    notice: None,
    repo_setup: None,
    factory_preview: None,
    discovery: "README.md",
    catalog: [{ name: "Moonbase", source: Some(source), }],
    overviews: [
      {
        source,
        description: "Public knowledge and reusable resources for Moonrockz.",
        owner: Some("moonrockz"),
        components: [],
        github_repositories: [],
      },
    ],
  }
  {
    offer: {
      report,
      stamp: "current",
      providers: ["claude"],
      usage: Some(ApiKey),
      guided: false,
      host: "Linux",
      readme: [0],
      picks: ["product-0", "owner-0", "unknown", "product-0"],
      notice: None,
    },
    cancel: false,
    stale: false,
    unavailable: false,
    concurrent_catalog: None,
    requests: [],
    actions: [],
    output: "",
  }
}

///|
fn SetupFixture::call(
  self : SetupFixture,
  name : String,
  request : Json,
) -> Json raise @command.LaunchFailure {
  let report = self.offer.report
  if name == "guided_setup" {
    let req : @app.SetupRequest = @json.from_json(request) catch {
      _ => raise Refused("Invalid setup request")
    }
    if req.action is ConfirmLinks(_) && self.concurrent_catalog is Some(catalog) {
      self.concurrent_catalog = None
      self.offer = {
        ..self.offer,
        report: {
          ..report,
          associations: catalog,
          catalog: catalog.nodes.map(n => n.item),
        },
      }
      raise Refused("The catalog changed. Review the links again.")
    }
    if !(req.action is Status) {
      self.actions.push(req.action)
      let data = try {
        match req.action {
          ConfirmLinks(review) =>
            @core.confirm_associations(
              report.data,
              report.data,
              review.target,
              report.associations,
              review,
            )
          action => @core.apply_setup(report.data, action)
        }
      } catch {
        _ => raise Refused("Unexpected setup action")
      }
      self.offer = { ..self.offer, report: { ..report, data, }, }
    }
    return ToJson::to_json(self.offer.report)
  }
  let req : @app.SetupAssistRequest = @json.from_json(request) catch {
    _ => raise Refused("Invalid assist request")
  }
  guard req.project == report.project.map(p => p.id) &&
    req.workspace == report.workspace.map(w => w.id) else {
    raise Refused("Wrong setup context")
  }
  self.requests.push(req.action)
  match req.action {
    Suggest(_) if self.unavailable => raise Refused("PRIVATE_PROVIDER_ERROR")
    Suggest(_) => ToJson::to_json(self.offer)
    Recheck(_) if self.stale =>
      ToJson::to_json({ ..self.offer, stamp: "changed", picks: [], })
    _ => ToJson::to_json({ ..self.offer, picks: [], })
  }
}

///|
async fn SetupFixture::run(
  self : SetupFixture,
  answers : Array[String],
  args~ : Array[String] = ["setup"],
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
    setup_fixture=self,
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
  let result = @command.execute(args, host)
  output.append(stdout_lines(result))
  self.output = output.join("\n")
  @expect.expect(result.exit.to_int(), label=stderr_text(result)).to_equal(0)
}

///|
priv struct SetupWorld {
  cases : Array[Array[async (SetupFixture) -> Unit]]
  mut steps : Array[async (SetupFixture) -> Unit]
}

///|
impl @moonspec.World for SetupWorld with fn configure(self, setup) {
  setup.given0("a Moonbase setup session", () => {
    self.steps = []
    self.cases.push(self.steps)
  })
  setup.when0("I edit the component and defer the owner", () => {
    self.steps.push(f => {
      f.run(["8", "1", "3", "4", "Reader", "4", "2", "1", "2", "1", "1"])
    })
  })
  setup.then0("the reviewed draft reuses the Studio document", () => {
    self.steps.push(f => {
      @expect.expect_all(s => {
        for
          expected in [
            "Public knowledge and reusable resources for Moonrockz.", "kb/products/moonbase/product.md",
            "README.md links", "Component · Reader", "Owner type left open", "Your setup draft",
            "Save updates the Config DB only",
          ] {
          s.expect(f.output.contains(expected), label=expected).to_equal(true)
        }
        s
        .expect(f.requests, label="explicit request and freshness check")
        .to_equal([
          Inspect,
          Suggest(f.offer.initial_selection()),
          Recheck("current"),
        ])
      })
    })
  })
  setup.then0("the instance has received no setup writes", () => {
    self.steps.push(f => @expect.expect(f.actions).to_equal([]))
  })
  setup.when0("I apply both choices and confirm only the product link", () => {
    self.steps.push(f => {
      f.live_catalog()
      f.run([
        "8", "1", "3", "3", "4", "4", "Moonrockz", "1", "1", "1", "y", "1", "1",
        "1", "n",
      ])
      @expect.expect(
        f.output.contains("Review a new Organization · Moonrockz"),
      ).to_equal(true)
      f.run([], args=["setup", "--status"])
    })
  })
  setup.then0("the next status shows the link and no directory change", () => {
    self.steps.push(f => {
      let report = f.offer.report
      @expect.expect_all(s => {
        s
        .expect(f.actions, label="only explicit save")
        .to_equal([
          ConfirmLinks({
            ..report.review_links([report.catalog[0]]).unwrap(),
            before: [],
          }),
        ])
        s.expect(f.output.contains("No product linked yet.")).to_equal(false)
        s.expect(report.data.records.length()).to_equal(0)
        s
        .expect(f.requests.length(), label="status makes no agent request")
        .to_equal(3)
      })
    })
  })
  setup.when0("I dismiss the link and review the organization", () => {
    self.steps.push(f => {
      let owner : @app.Party = {
        kind: Organization,
        name: "Moonrockz",
        identifier: None,
      }
      let data = @core.apply_setup(
        f.offer.report.data,
        Record({ party: owner, relation: None, }),
      )
      f.offer = { ..f.offer, report: { ..f.offer.report, data, }, }
      f.run(["8", "1", "3", "1", "3", "4", "", "1", "1", "1", "1", "n"])
    })
  })
  setup.then0("I can reuse the matching directory record", () => {
    self.steps.push(f => {
      @expect.expect_all(s => {
        s.expect(f.output.contains("Review an existing record")).to_equal(true)
        s.expect(f.output.contains("Review a new Organization")).to_equal(false)
      })
    })
  })
}

///|
async test "Assist setup · Moonbase CLI acceptance scenarios" {
  let cases = []
  @moonspec.run_or_fail(
    () => SetupWorld::{ cases, steps: [], },
    @moonspec.RunOptions([File("cli-acceptance/features/setup-assist.feature")]),
  )
  @expect.expect(cases.length()).to_equal(3)
  for steps in cases {
    let f = SetupFixture()
    for step in steps {
      step(f)
    }
  }
}

///|
async test "Assist setup · no submission before consent, no skip on EOF, no stale apply or diagnostic disclosure" {
  for
    answers in [
      [],
      ["8"],
      ["8", ""],
      ["8", "3", "secret words", "1", ""],
      ["8", "1"],
      ["8", "1", "1"],
    ] {
    let f = SetupFixture()
    f.run(answers)
    @expect.expect_all(s => {
      s.expect(f.actions, label="cancel or EOF").to_equal([])
      s.expect(f.requests.iter().any(a => a is Recheck(_))).to_equal(false)
      if answers.get(1) != Some("1") {
        s.expect(f.requests.iter().any(a => a is Suggest(_))).to_equal(false)
      }
    })
  }
  let stale = SetupFixture()
  stale.stale = true
  stale.run(["8", "1", "1", "1"])
  let failed = SetupFixture()
  failed.unavailable = true
  failed.run(["8", "1"])
  @expect.expect_all(s => {
    s.expect(stale.actions).to_equal([])
    s.expect(stale.output.contains("Setup changed")).to_equal(true)
    s.expect(stale.output.contains("Your setup draft")).to_equal(false)
    s.expect(failed.actions).to_equal([])
    s
    .expect(failed.requests)
    .to_equal([
      Inspect,
      Suggest(failed.offer.initial_selection()),
      CancelSetupAssist("current"),
    ])
    s.expect(failed.output.contains("PRIVATE_PROVIDER_ERROR")).to_equal(false)
    s.expect(failed.output.contains("continue manually")).to_equal(true)
  })
}

///|
async test "Assist setup · choose sources, preserve deliberate clears on manual return" {
  let f = SetupFixture()
  let data = { ..f.offer.report.data, persona: Some("architect"), }
  f.offer = { ..f.offer, report: { ..f.offer.report, data, }, }
  // Exclude README, clear the proposed component, visit
  // the manual checklist, then try to review the same proposal.
  f.run(["9", "6", "1", "3", "4", "", "", "9", "1"])
  let choice = {
    ..f.offer.initial_selection().toggle("readme"),
    provider: "claude",
  }
  @expect.expect_all(s => {
    s.expect(f.requests).to_equal([Inspect, Suggest(choice)])
    s.expect(f.output.contains("Claude Code · Read-only")).to_equal(true)
    s
    .expect(
      f.output
      .split("Review setup suggestions")
      .drop(1)
      .any(part => part.contains("README.md links")),
    )
    .to_equal(false)
    s.expect(f.output.contains("Enter a component name")).to_equal(true)
    s.expect(f.actions).to_equal([])
    s.expect(f.offer.report.data.persona).to_equal(Some("architect"))
  })
}

///|
async test "Assist setup · missing and ambiguous catalogs differ from an empty Studio catalog" {
  let f = SetupFixture()
  let report = f.offer.report
  let overview = report.overviews[0]
  let other = {
    ..overview,
    source: { ..overview.source, document: "/second/product.md", },
  }
  let duplicate = { ..report.catalog[0], source: Some(other.source), }
  f.offer = {
    ..f.offer,
    readme: [],
    picks: ["product-0", "product-1"],
    report: {
      ..report,
      catalog: [report.catalog[0], duplicate],
      overviews: [overview, other],
    },
  }
  f.live_catalog()
  let review = f.offer.report.review_links([duplicate]).unwrap()
  f.run(["8", "1", "1", "4", "3", "1", "1", "1", "y"])
  @expect.expect_all(s => {
    s.expect(f.output.contains("Select a suggestion")).to_equal(true)
    s.expect(f.output.contains("kb/second/product.md")).to_equal(true)
    s
    .expect(f.output.contains("kb/products/moonbase/product.md"))
    .to_equal(true)
    s.expect(f.actions).to_equal([ConfirmLinks(review)])
  })
  let collision = SetupFixture()
  collision.offer = { ..collision.offer, picks: ["create"], }
  collision.run(["8", "4", "Moonbase", "1"])
  @expect.expect_all(s => {
    s.expect(collision.output.contains("already in the catalog")).to_equal(true)
    s.expect(collision.requests).to_equal([Inspect])
    s.expect(collision.actions).to_equal([])
  })
  let empty = { ..report, catalog: [], overviews: [], discovery: "", }
  let missing = SetupFixture()
  missing.offer = {
    ..missing.offer,
    readme: [],
    report: { ..empty, notice: Some("Unavailable catalog"), },
  }
  missing.run(["8", "1"])
  let fresh = SetupFixture()
  fresh.offer = { ..fresh.offer, readme: [], report: empty, picks: ["create"], }
  for replies in [[], [""], ["", ""], ["", "", "Description"]] {
    let eof = SetupFixture()
    eof.offer = fresh.offer
    eof.run(["8", "4", "Atlas", "1", "3", "3", "1", "1", "1", ..replies])
    assert_true(eof.output.contains("Bundle directory"))
    assert_true(eof.actions.is_empty())
  }
  fresh.run(["8", "4", "Atlas", "1", "3", "3", "1", "1"])
  @expect.expect_all(s => {
    s.expect(missing.output.contains("New product name")).to_equal(false)
    s.expect(missing.requests).to_equal([Inspect])
    s.expect(fresh.output.contains("Review Studio files")).to_equal(true)
    s.expect(fresh.output.contains("Your setup draft")).to_equal(true)
    s.expect(fresh.actions).to_equal([])
  })
}

///|
async test "Assist setup · a person without a repository can preview a persona, or continue without a provider" {
  let f = SetupFixture()
  let report = {
    ..f.offer.report,
    workspace: None,
    project: None,
    catalog: [],
    overviews: [],
    discovery: "",
  }
  f.offer = {
    ..f.offer,
    report,
    readme: [],
    picks: ["persona-architect", "product-0"],
  }
  f.run([
    "8", "3", "I design platform architecture", "1", "3", "3", "1", "1", "1", "y",
  ])
  let manual = SetupFixture()
  manual.offer = { ..manual.offer, providers: [], }
  manual.run(["8", "", ""])
  @expect.expect_all(s => {
    s.expect(f.actions).to_equal([Persona("architect")])
    s.expect(f.output.contains("Link the existing product")).to_equal(false)
    s.expect(f.output.contains("Save this default persona")).to_equal(true)
    s.expect(manual.output.contains("No read-only provider")).to_equal(true)
    s.expect(manual.requests).to_equal([Inspect])
    s.expect(manual.actions).to_equal([])
  })
}

///|
async test "Assist setup · existing profile, team, repository and factory open their own review without implicit action" {
  let f = SetupFixture()
  let person : @app.Party = {
    kind: Individual,
    name: "Devon",
    identifier: None,
  }
  let team : @app.Party = { kind: Team, name: "Rovers", identifier: None, }
  let data : @app.SetupData = {
    ..f.offer.report.data,
    account: Some({ person, identities: [{ login: "devon", id: "123", }], }),
    records: [
      { party: team, relation: None, },
      { party: person, relation: None, },
    ],
  }
  let factory : @app.RepoFactoryStatus = {
    factory: NotInstalled,
    agents: [],
    profile: None,
    openspec: NotInstalled,
    openspec_schema: None,
    gitattributes: NotInstalled,
  }
  f.offer = {
    ..f.offer,
    report: { ..f.offer.report, data, repo_setup: Some(factory), },
    picks: ["profile", "team-0", "repository", "factory"],
  }
  let eof = SetupFixture()
  eof.offer = { ..f.offer, picks: ["factory"], }
  eof.run(["8", "10", "1", "3", "3", "1", "1", "1", "", "1"])
  assert_true(eof.output.contains("OpenSpec schema"))
  assert_true(eof.actions.is_empty())
  f.run([
    "8", "7", "8", "9", "10", "1", "3", "3", "4", "3", "5", "3", "6", "3", "1", "1",
    "1", "n", "2", "", "3", "1", "n", "4",
  ])
  @expect.expect_all(s => {
    for
      expected in [
        "Use this registered repository", "My profile · @devon", "[ ] Devon belongs to Rovers",
        "Enter for claude",
      ] {
      s.expect(f.output.contains(expected), label=expected).to_equal(true)
    }
    s.expect(f.actions).to_equal([])
    s.expect(f.offer.report.data).to_equal(data)
  })
}

///|
impl @command.Launcher for AcceptanceLauncher with fn wait_for_setup(
  self,
  send,
  _,
) {
  let result = send()
  if self.setup_fixture is Some(f) && f.cancel {
    None
  } else {
    Some(result)
  }
}

///|
async test "Assist setup · asking again needs a new source offer and confirmation" {
  let f = SetupFixture()
  f.run(["8", "1", "2", "1", ""])
  let send = @app.SetupAssistAction::Suggest(f.offer.initial_selection())
  @expect.expect_all(s => {
    s.expect(f.requests).to_equal([Inspect, send, Inspect, send])
    s.expect(f.actions).to_equal([])
  })
}

///|
async test "Assist setup · a cancelled turn discards the answer and retires its offer" {
  let f = SetupFixture()
  f.cancel = true
  f.run(["8", "1", "9", ""])
  @expect.expect_all(s => {
    s
    .expect(f.requests)
    .to_equal([
      Inspect,
      Suggest(f.offer.initial_selection()),
      CancelSetupAssist("current"),
      Inspect,
    ])
    s.expect(f.actions).to_equal([])
    s.expect(f.output.contains("Review setup suggestions")).to_equal(false)
  })
}

///|
async test "Assist setup · Back from checklist review keeps both unsaved items" {
  let f = SetupFixture()
  f.run(["8", "1", "4", "4", "Moonrockz", "1", "1", "", "5", "1", "9"])
  @expect.expect_all(s => {
    s.expect(f.output.contains("Discard draft and finish")).to_equal(true)
    s.expect(f.output.split("Your setup draft").count()).to_equal(3)
    s.expect(f.output.contains("Look up Moonrockz")).to_equal(true)
    s.expect(f.output.contains("Link to Moonbase")).to_equal(true)
    s.expect(f.actions).to_equal([])
  })
}

///|
async test "Assist setup · guided subscription needs no server key and rejects revoked access before export" {
  let prefix = ["8", "Review subscription handoff", "yes"]
  let stale = SetupFixture()
  stale.offer = { ..stale.offer, usage: Some(Subscription), guided: true, }
  stale.stale = true
  stale.run(prefix)
  let fresh = SetupFixture()
  fresh.offer = {
    ..fresh.offer,
    providers: [],
    usage: Some(Subscription),
    guided: true,
  }
  fresh.run([..prefix, "return picks", "1", "1"])
  @expect.expect_all(s => {
    s.expect(stale.output.contains("instructions")).to_equal(false)
    s.expect(stale.requests).to_equal([Inspect, Recheck("current")])
    s.expect(fresh.output.contains("Your setup draft")).to_equal(true)
    s
    .expect(
      fresh.output.contains("External permissions and billing unverified"),
    )
    .to_equal(true)
    s
    .expect(fresh.requests)
    .to_equal([
      Inspect,
      Recheck("current"),
      Recheck("current"),
      Recheck("current"),
    ])
    s.expect(fresh.actions).to_equal([])
  })
}

///|
async test "Assist setup · existing Claude connection may require a trusted handoff" {
  let guided = SetupFixture()
  guided.offer = {
    ..guided.offer,
    providers: [],
    usage: Some(ExistingConnection),
    guided: true,
  }
  guided.run(["8", "Review handoff", "yes", "return picks", "1", "1"])
  let direct = SetupFixture()
  direct.offer = { ..direct.offer, usage: Some(ExistingConnection), }
  direct.run(["8", "Suggest answers"])
  @expect.expect_all(s => {
    s.expect(guided.output.contains("Your setup draft")).to_equal(true)
    s.expect(guided.output.contains("Subscription")).to_equal(false)
    s
    .expect(guided.output.contains("provider, region and model"))
    .to_equal(true)
    s.expect(guided.requests.iter().any(a => a is Suggest(_))).to_equal(false)
    s.expect(direct.requests.iter().any(a => a is Suggest(_))).to_equal(true)
    s.expect(direct.output.contains("instructions")).to_equal(false)
  })
}
