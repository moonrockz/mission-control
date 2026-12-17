///|
fn assist_fixture() -> @app.SetupAssistOffer raise {
  let p = project(1, "/code/moonbase")
  let w = test_ws(1, p.path, "main")
  let source : @app.CatalogSource = {
    target: { project: p.id, workspace: w.id, },
    bundle: "kb",
    document: "/products/moonbase/product.md",
  }
  {
    report: {
      first_use: false,
      project: Some(p),
      workspace: Some(w),
      data: @app.SetupData::empty(),
      discovery: "Git checkout · README.md",
      catalog: [{ name: "Moonbase", source: Some(source), }],
      overviews: [
        {
          source,
          description: "Public knowledge and reusable resources for Moonrockz.",
          owner: Some("moonrockz"),
          github_repositories: [],
          components: [],
        },
      ],
      repo_setup: None,
      notice: None,
      factory_preview: None,
      associations: { ..@app.AssociationCatalog::empty(), writable: true, },
      creation: None,
      verified: None,
    },
    stamp: "fresh",
    guided: false,
    usage: Some(ApiKey),
    host: "Linux",
    providers: ["codex", "claude"],
    readme: [0],
    picks: ["product-0", "owner-0"],
    notice: None,
  }
}

///|
fn assist_view(offer : @app.SetupAssistOffer) -> TestView raise {
  let view = connected_view()
  view.send(SetupChanged(Begin(Catalog)))
  view.model = {
    ..view.model,
    setup: { ..view.model.setup, report: Some(offer.report), },
  }
  view
}

///|
fn TestView::assist(self : TestView, event : SetupAssistEvent) -> Unit {
  self.send(SetupChanged(Assist(event)))
}

///|
test "Assist setup requires consent and ignores late, cancelled and changed replies" {
  let offer = assist_fixture()
  let view = assist_view(offer)
  view.assist(Open)
  let inspect = view.take("setup_assist")
  let req : @app.SetupAssistRequest = @json.from_json(
    @json.parse(inspect.request),
  )
  assert_eq(req.action, Inspect)
  (inspect.success)(ToJson::to_json(offer).stringify())
  view.assist(Source("readme"))
  view.assist(Provider("claude"))
  view.assist(Work("secret token"))
  view.assist(Ask)
  assert_true(view.model.setup.panel is Sources(_))
  assert_false(view.waiting().contains(@app.wire_name("setup_assist")))
  view.assist(Work("I design systems"))
  view.assist(Ask)
  let turn = view.take("setup_assist")
  let request : @app.SetupAssistRequest = @json.from_json(
    @json.parse(turn.request),
  )
  guard request.action is Suggest(input) else { fail("expected user request") }
  @expect.expect_all(s => {
    s.expect(input.sources).to_equal(["product-0"])
    s.expect(input.provider).to_equal("claude")
    s
    .expect(
      view.model.shortcut_msg(DismissOverlay)
      is Some(SetupChanged(Assist(Back))),
    )
    .to_equal(true)
  })
  view.assist(Back)
  let cancelled = view.take("setup_assist")
  let cancel : @app.SetupAssistRequest = @json.from_json(
    @json.parse(cancelled.request),
  )
  assert_eq(cancel.action, CancelSetupAssist(offer.stamp))
  view.assist(Open)
  view.reply("setup_assist", { ..offer, stamp: "retry", })
  view.assist(Ask)
  (cancelled.success)(ToJson::to_json(offer).stringify())
  (turn.success)(ToJson::to_json(offer).stringify())
  assert_true(view.model.setup.panel is Asking(_))
  view.reply("setup_assist", { ..offer, stamp: "stale", })
  guard view.model.setup.panel is Unavailable(Some(previous)) else {
    fail("Expected a fresh review before retry")
  }
  assert_eq(previous.work, input.work)
  assert_eq(previous.sources, input.sources)
  view.assist(Open)
  view.reply("setup_assist", { ..offer, stamp: "fresh", })
  guard view.model.setup.panel is Sources(next) else {
    fail("Expected sources")
  }
  assert_eq(next.input.stamp, "fresh")
  assert_eq(next.input.work, input.work)
  assert_false(view.waiting().contains(@app.wire_name("setup_assist")))
  view.assist(Continue)
  assert_eq(view.model.setup.panel, Closed)
  assert_true(view.model.setup.staged.is_empty())
}

///|
test "Assist setup checks the selected inputs and returns to the normal save gate" {
  let offer = assist_fixture()
  let product = offer.report.catalog[0]
  let view = assist_view(offer)
  view.assist(Open)
  view.reply("setup_assist", offer)
  view.assist(Ask)
  view.reply("setup_assist", offer)
  view.assist(Change(0, Link(product, Some(""))))
  view.assist(ReviewDraft)
  assert_true(view.model.setup.panel is Suggestions(_))
  view.assist(Change(0, Link(product, None)))
  view.assist(Change(1, Owner(Some(Team), "Research")))
  view.assist(Continue)
  assert_true(view.model.setup.panel is Manual(_))
  view.assist(Back)
  view.assist(ReviewDraft)
  view.assist(Back)
  view.assist(ReviewDraft)
  view.assist(Apply)
  let check = view.take("setup_assist")
  let req : @app.SetupAssistRequest = @json.from_json(
    @json.parse(check.request),
  )
  assert_eq(req.action, Recheck("fresh"))
  assert_true(view.model.setup.staged.is_empty())
  (check.success)(ToJson::to_json(offer).stringify())
  assert_true(view.model.setup.panel is Applied(_))
  view.assist(Editor(People))
  @expect.expect_all(s => {
    s.expect(view.model.setup.draft.name).to_equal("Research")
    s.expect(view.model.setup.draft.kind).to_equal(Team)
    s.expect(view.model.setup.draft.phase).to_equal(Create)
    s.expect(view.model.setup.draft.toggled.length()).to_equal(0)
  })
  view.send(SetupChanged(Go(Catalog)))
  view.send(SetupChanged(Association(ReviewSelection)))
  assert_true(view.model.setup.draft.association.page is ReviewLinks(_))
  assert_false(view.waiting().contains(@app.wire_name("guided_setup")))
  view.send(SetupChanged(Association(SaveLinks)))
  let save = view.take("guided_setup")
  let saved : @app.SetupRequest = @json.from_json(@json.parse(save.request))
  guard saved.action is ConfirmLinks(review) else {
    fail("Expected reviewed associations")
  }
  assert_eq(review.selected, [product])
  assert_eq(review.catalog, offer.report.associations)
  (save.success)(ToJson::to_json(offer.report).stringify())
  view.send(SetupChanged(Go(People)))
  assert_eq(view.model.setup.draft.name, "Research")
}

///|
test "Manual clears survive Assist setup and owner-only application" {
  let offer = assist_fixture()
  let view = assist_view(offer)
  view.send(SetupChanged(Association(StartCreation)))
  view.send(SetupChanged(Edit(Product("First answer"))))
  view.send(SetupChanged(Edit(Product(""))))
  view.send(SetupChanged(Edit(Description("Preserve this answer"))))
  view.send(SetupChanged(Go(People)))
  view.assist(Open)
  view.reply("setup_assist", offer)
  view.assist(Ask)
  view.reply("setup_assist", offer)
  guard view.model.setup.panel is Suggestions(review) else {
    fail("missing suggestions")
  }
  assert_eq(review.rows.length(), 1)
  assert_eq(review.rows[0].choice, Owner(None, "moonrockz"))
  view.assist(Change(0, Owner(Some(Organization), "")))
  view.assist(ReviewDraft)
  assert_true(view.model.setup.panel is Suggestions(_))
  view.assist(Change(0, Owner(Some(Organization), "Moonrockz")))
  view.assist(ReviewDraft)
  view.assist(Apply)
  view.reply("setup_assist", offer)
  view.assist(Continue)
  assert_eq(view.model.setup.draft.kind, Organization)
  view.send(SetupChanged(Go(Catalog)))
  @expect.expect_all(s => {
    s.expect(view.model.setup.draft.association.page).to_equal(CreateDocument)
    s.expect(view.model.setup.draft.product).to_equal("")
    s
    .expect(view.model.setup.draft.description)
    .to_equal("Preserve this answer")
    s.expect(view.model.setup.draft.association.links.is_empty()).to_equal(true)
  })
}

///|
test "An empty instance can ask about work, dismiss advice and leave without saving" {
  let fixture = assist_fixture()
  let offer = {
    ..fixture,
    report: {
      ..fixture.report,
      project: None,
      workspace: None,
      first_use: true,
      catalog: [],
      overviews: [],
      discovery: "",
    },
    readme: [],
    picks: ["persona-architect"],
  }
  let view = assist_view(offer)
  view.send(SetupChanged(Go(Profile)))
  view.assist(Open)
  view.reply("setup_assist", offer)
  view.assist(Work("I design systems"))
  view.assist(Ask)
  view.reply("setup_assist", offer)
  view.assist(Include(0))
  view.assist(Dismiss(0))
  view.assist(ReviewDraft)
  guard view.model.setup.panel is Suggestions(session) else {
    fail("expected no selections")
  }
  assert_true(session.rows.is_empty())
  view.assist(Continue)
  view.send(SetupChanged(Close))
  assert_true(view.model.setup.screen is None)
  assert_false(view.waiting().contains(@app.wire_name("guided_setup")))
}

///|
test "Assist setup routes optional advice to its editor without changing the account or installing wrappers" {
  let fixture = assist_fixture()
  let person : @app.Party = { name: "Sam", kind: Individual, identifier: None, }
  let team : @app.Party = { name: "Research", kind: Team, identifier: None, }
  let data = {
    ..fixture.report.data,
    account: Some({
      person: Some(person),
      identities: [{ id: "84", login: "sam", }],
    }),
    records: [
      { party: person, relation: None, },
      { party: team, relation: None, },
    ],
  }
  let report = {
    ..fixture.report,
    data,
    workspace: Some(test_ws(2, "/code/side", "feature")),
    catalog: [],
    overviews: [],
    discovery: "Git checkout",
    repo_setup: Some({
      factory: NotInstalled,
      agents: [],
      profile: None,
      openspec: NotInstalled,
      openspec_schema: None,
      gitattributes: NotInstalled,
    }),
  }
  let offer = {
    ..fixture,
    report,
    readme: [],
    picks: [
      "create", "repository", "profile", "team-0", "factory", "persona-architect",
    ],
  }
  let view = assist_view(offer)
  view.assist(Open)
  view.reply("setup_assist", offer)
  for source in offer.sources() {
    view.assist(Source(source.id))
  }
  view.assist(Title("Observatory"))
  view.assist(Work("I design software systems"))
  view.assist(Ask)
  view.reply("setup_assist", offer)
  guard view.model.setup.panel is Suggestions(review) else {
    fail("expected a review")
  }
  assert_eq(review.rows.length(), 6)
  for i, row in review.rows {
    if !row.selected {
      view.assist(Include(i))
    }
  }
  view.assist(ReviewDraft)
  view.assist(Apply)
  view.reply("setup_assist", offer)
  view.assist(Editor(Profile))
  assert_eq(view.model.setup.draft.github, Methods)
  view.send(SetupChanged(Go(Teams)))
  assert_true(view.model.setup.draft.toggled.is_empty())
  view.send(SetupChanged(Go(Role)))
  assert_eq(view.model.setup.draft.role, Architect)
  view.send(SetupChanged(Go(Repository)))
  assert_eq(view.model.setup.draft.path, "/code/side")
  assert_eq(
    view.model.setup.draft.submission(Repository, report),
    Register("/code/side"),
  )
  view.send(SetupChanged(Go(Factory)))
  assert_eq(view.model.setup.draft.factory_agents, [Codex])
  view.send(SetupChanged(Go(Catalog)))
  assert_eq(view.model.setup.draft.product, "Observatory")
  assert_eq(view.model.setup.draft.association.page, CreateDocument)
  view.send(SetupChanged(Go(ReviewSetup)))
  assert_eq(view.model.setup.report, Some(report))
  assert_false(view.waiting().contains(@app.wire_name("guided_setup")))
  view.send(SetupChanged(Go(Profile)))
  view.send(SetupChanged(GitHub(Confirm(existing=false, remember=false))))
  let (refresh, _) = step(
    view.model,
    SetupChanged(
      GitHubReply(view.model.setup.epoch, Some(Finished("Disconnected"))),
    ),
  )
  let refreshed = { ..report, data: { ..data, account: None, }, }
  view.model = refresh
  view.send(SetupChanged(Loaded(refresh.setup.epoch, Status, Ok(refreshed))))
  assert_false(
    view.model.setup.staged.iter().any(r => advice_step(r) is (Profile | Teams)),
  )
  view.send(SetupChanged(Go(Catalog)))
  assert_eq(view.model.setup.draft.product, "Observatory")
  let changed = {
    ..refreshed,
    workspace: Some(test_ws(3, "/code/other", "other")),
  }
  let (switching, _) = step(
    view.model,
    SetupChanged(Save(Status, Some(Profile))),
  )
  view.model = switching
  view.send(SetupChanged(Loaded(switching.setup.epoch, Status, Ok(changed))))
  assert_true(view.model.setup.staged.is_empty())
}

///|
test "Assist setup restores the matched Organization and returns to the directory" {
  let fixture = assist_fixture()
  let party : @app.Party = {
    kind: Organization,
    name: "moonrockz",
    identifier: None,
  }
  let data = { ..fixture.report.data, records: [{ party, relation: None, }], }
  let offer = {
    ..fixture,
    report: { ..fixture.report, data, },
    picks: ["owner-0"],
  }
  let view = assist_view(offer)
  view.assist(Open)
  view.reply("setup_assist", offer)
  view.assist(Ask)
  view.reply("setup_assist", offer)
  view.assist(Change(0, Owner(Some(Organization), party.name)))
  view.assist(ReviewDraft)
  view.assist(Apply)
  view.reply("setup_assist", offer)
  view.assist(Editor(People))
  assert_eq(view.model.setup.draft.phase, Inspect)
  assert_eq(view.model.setup.draft.kind, Organization)
  assert_eq(view.model.setup.draft.selected, Some(party))
  view.send(SetupChanged(Phase(Find)))
  assert_eq(view.model.setup.draft.phase, Find)
  view.send(SetupChanged(ViewRecord(party)))
  view.send(SetupChanged(Phase(Find)))
  assert_eq(view.model.setup.draft.phase, Find)
}
