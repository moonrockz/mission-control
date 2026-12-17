///|
fn moonbase_offer() -> @app.SetupAssistOffer raise {
  let project = research()
  let ws = sample_workspace(
    main_ws_id(),
    "moonbase",
    "/private/checkout",
    Unversioned,
    None,
  )
  let source : @app.CatalogSource = {
    target: { project: project.id, workspace: ws.id, },
    bundle: "kb",
    document: "/products/moonbase/product.md",
  }
  let product : @app.SetupProduct = { name: "Moonbase", source: Some(source), }
  let overview : @app.ProductOverview = {
    source,
    description: "Public knowledge and reusable resources for Moonrockz.",
    owner: Some("moonrockz"),
    components: [],
    github_repositories: [],
  }
  {
    stamp: "revision",
    guided: false,
    usage: Some(ApiKey),
    host: "Linux",
    providers: ["claude"],
    readme: [0],
    picks: ["product-0", "owner-0", "product-0", "invented"],
    notice: None,
    report: {
      associations: { ..@app.AssociationCatalog::empty(), writable: true, },
      first_use: false,
      verified: None,
      creation: None,
      discovery: "Git checkout · README.md",
      project: Some(project),
      workspace: Some(ws),
      data: @app.SetupData::empty(),
      catalog: [product],
      overviews: [overview],
      notice: None,
      repo_setup: None,
      factory_preview: None,
    },
  }
}

///|
test "setup advice resolves the selected Studio charter and asks about an untyped owner" {
  let offer = moonbase_offer()
  let input = offer.initial_selection()
  let rows = offer.review(input)
  @expect.expect(rows.length()).to_equal(2)
  let report = offer.report
  let choices = ReadOnlyArray::from_array(rows)
  let checked = @app.review_setup_advice(report, choices)
  let name : @app.Party = {
    kind: Team,
    name: "Moonrockz",
    identifier: Some("design"),
  }
  let existing = {
    ..report,
    data: { ..report.data, records: [{ party: name, relation: None, }], },
  }
  let owner = {
    ..rows[1],
    selected: true,
    choice: @app.SetupChoice::Owner(Some(Team), "moonrockz"),
  }
  let component = {
    ..rows[0],
    choice: @app.SetupChoice::Link(report.catalog[0], Some("")),
  }
  let packet = ToJson::to_json(offer.candidates(input)).stringify()
  @expect.expect_all(s => {
    s.expect(rows[0].evidence).to_equal("kb/products/moonbase/product.md")
    s.expect(rows[0].detail.contains("README.md")).to_equal(true)
    s.expect(rows[1].choice).to_equal(Owner(None, "moonrockz"))
    s.expect(checked).to_equal(Ok([rows[0]]))
    s.expect(owner.matching_parties(existing)).to_equal([name])
    s.expect(@app.review_setup_advice(report, [owner])).to_equal(Ok([owner]))
    s
    .expect(@app.review_setup_advice(report, [component]) is Err(_))
    .to_equal(true)
    s
    .expect(@app.review_setup_advice(report, [rows[0], rows[0]]) is Err(_))
    .to_equal(true)
    s
    .expect(
      offer.review(input.toggle("readme"))[0].detail.contains("README.md"),
    )
    .to_equal(false)
    s.expect(offer.review(input.toggle("product-0")).is_empty()).to_equal(true)
    s.expect(packet.to_lower().contains("moon")).to_equal(false)
    s.expect(packet.contains("private")).to_equal(false)
    s.expect(report.data).to_equal(@app.SetupData::empty())
  })
}

///|
test "setup assistance distinguishes a missing source from an empty catalog" {
  let offer = moonbase_offer()
  let empty = {
    ..offer,
    report: { ..offer.report, catalog: [], overviews: [], },
    readme: [],
    picks: ["create"],
  }
  let unavailable = {
    ..empty,
    report: { ..empty.report, notice: Some("Catalog unavailable"), },
  }
  let no_repo = {
    ..empty,
    report: { ..empty.report, project: None, workspace: None, },
  }
  let input = { ..empty.initial_selection(), title: "Atlas", }
  let other = {
    ..offer.report.catalog[0],
    source: Some({ ..offer.report.overviews[0].source, document: "/other.md", }),
  }
  let two = {
    ..offer,
    report: {
      ..offer.report,
      catalog: [offer.report.catalog[0], other],
      overviews: [
        offer.report.overviews[0],
        { ..offer.report.overviews[0], source: other.source.unwrap(), },
      ],
    },
    picks: ["product-0", "product-1"],
    readme: [],
  }
  @expect.expect_all(s => {
    s.expect(offer.can_create()).to_equal(true)
    let elsewhere = {
      ..empty,
      report: {
        ..empty.report,
        data: {
          ..empty.report.data,
          products: [
            { product: other, project: Some(docs_id()), component: None, },
          ],
        },
      },
    }
    s
    .expect(elsewhere.review(input)[0].choice)
    .to_equal(DraftProduct("Atlas", None))
    s
    .expect(elsewhere.review({ ..input, title: "MOONBASE", }).is_empty())
    .to_equal(true)
    s
    .expect({ ..offer, picks: ["create"], }.review(input)[0].choice)
    .to_equal(DraftProduct("Atlas", None))
    s
    .expect(two.review({ ..input, title: "Moonbase", }).is_empty())
    .to_equal(true)
    s
    .expect(empty.review(input)[0].choice)
    .to_equal(DraftProduct("Atlas", None))
    s.expect(unavailable.review(input).is_empty()).to_equal(true)
    s.expect(no_repo.review(input).is_empty()).to_equal(true)
    s
    .expect(two.review(two.initial_selection()).iter().any(r => r.selected))
    .to_equal(false)
    s
    .expect(
      offer.review({ ..offer.initial_selection(), stamp: "old", }).is_empty(),
    )
    .to_equal(true)
  })
}

///|
test "setup assistance confines account, team and factory options to local review" {
  let offer = moonbase_offer()
  let person : @app.Party = {
    kind: Individual,
    name: "Alex",
    identifier: None,
  }
  let team : @app.Party = { kind: Team, name: "Navigation", identifier: None, }
  let identity : @app.GitHubIdentity = { login: "private-login", id: "123", }
  let data = {
    ..offer.report.data,
    account: Some({ person: Some(person), identities: [identity], }),
    records: [{ party: team, relation: None, }],
  }
  let report = {
    ..offer.report,
    data,
    repo_setup: Some({
      factory: NotInstalled,
      agents: [],
      profile: None,
      openspec: NotInstalled,
      openspec_schema: None,
      gitattributes: NotInstalled,
    }),
  }
  let available = {
    ..offer,
    report,
    picks: ["team-0", "profile", "repository", "factory", "persona-architect"],
  }
  let input = {
    ..available.initial_selection(),
    sources: ["teams", "profile", "repository", "factory"],
    work: "I design system architecture.",
  }
  let rows = available.review(input)
  let packet = ToJson::to_json(available.candidates(input)).stringify()
  @expect.expect_all(s => {
    s
    .expect(rows[0].preview(report).contains("/private/checkout"))
    .to_equal(true)
    s.expect(rows[0].preview(report).contains("/code/research")).to_equal(false)
    s
    .expect(rows.map(r => r.step()))
    .to_equal(["repository", "profile", "teams", "factory", "persona"])
    s.expect(rows.iter().any(r => r.selected)).to_equal(false)
    s
    .expect(
      packet.contains("private-login") ||
      packet.contains("Navigation") ||
      packet.contains("Alex"),
    )
    .to_equal(false)
    s.expect(available.review({ ..input, work: "", }).length()).to_equal(4)
    s.expect(available.review(input.toggle("teams")).length()).to_equal(4)
    s
    .expect(available.review({ ..input, provider: "untrusted", }).is_empty())
    .to_equal(true)
    for
      text in [
        "key=hidden",
        "bearer hidden",
        "ghp_hidden",
        "/private/file",
        "a@b.c",
        "line\nbreak",
        "sk-example",
        "a".repeat(501),
      ] {
      s
      .expect({ ..input, work: text, }.problem(available) is Some(_))
      .to_equal(true)
    }
  })
}

///|
test "setup disclosure and the provider agree at the candidate limit" {
  let base = moonbase_offer()
  let catalog = ReadOnlyArray::from_array(
    Array::make(129, base.report.catalog[0]),
  )
  let offer = { ..base, report: { ..base.report, catalog, }, }
  let all = offer.initial_selection()
  let selected = all.toggle("product-128")
  let view = selected.disclosure(offer)
  @expect.expect_all(s => {
    s.expect(all.problem(offer) is Some(_)).to_equal(true)
    s.expect(view.problem).to_equal(None)
    s.expect(view.candidates.length()).to_equal(256)
    s.expect(view.candidates).to_equal(offer.candidates(selected))
    s.expect(view.sources).to_equal(offer.sources())
  })
}

///|
test "setup manual disclosure never qualifies the API or accepts stale or unselected advice" {
  let offer = { ..moonbase_offer(), providers: [], }
  let selection = offer.initial_selection()
  let stale = { ..selection, stamp: "older", }
  let sensitive = { ..selection, work: "token=secret", }
  let packet = selection.manual_disclosure(offer)
  @expect.expect_all(s => {
    s.expect(selection.problem(offer) is Some(_)).to_be_true()
    s.expect(offer.review(selection).is_empty()).to_be_true()
    s.expect(packet.problem is None).to_be_true()
    s
    .expect(packet.candidates.map(c => c.id))
    .to_equal(["product-0", "owner-0"])
    s.expect(offer.manual_review(selection).length()).to_equal(2)
    s
    .expect(offer.manual_review(selection.toggle("product-0")).is_empty())
    .to_be_true()
    for rejected in [stale, sensitive] {
      s
      .expect(rejected.manual_disclosure(offer).problem is Some(_))
      .to_be_true()
      s.expect(offer.manual_review(rejected).is_empty()).to_be_true()
    }
  })
}

///|
test "Assist offers distinct Suite and Component links even with an existing Product and an Organization of the same name" {
  let base = moonbase_offer()
  let report = base.report
  let source = report.overviews[0].source
  let product = report.catalog[0]
  let suite_source = { ..source, document: "/suite.md", }
  let component_source = { ..source, document: "/reader.md", }
  let suite : @app.SetupProduct = {
    name: "Moonbase",
    source: Some(suite_source),
  }
  let component : @app.SetupProduct = {
    name: "Reader",
    source: Some(component_source),
  }
  let org : @app.Party = {
    kind: Organization,
    name: "Moonbase",
    identifier: None,
  }
  let node : @app.AssociationNode = {
    item: product,
    kind: Product,
    targets: [],
    problems: [],
    revision: "private",
  }
  let data = {
    ..report.data,
    records: [{ party: org, relation: None, }],
    products: [
      { product, project: Some(source.target.project), component: None, },
    ],
  }
  let live = {
    ..report,
    data,
    catalog: [product, suite, component],
    overviews: [
      report.overviews[0],
      { ..report.overviews[0], source: suite_source, owner: None, },
      { ..report.overviews[0], source: component_source, owner: None, },
    ],
    associations: {
      writable: false,
      unavailable: [],
      nodes: [
        node,
        { ..node, item: suite, kind: Suite, targets: [product], },
        { ..node, item: component, kind: Component, targets: [suite], },
      ],
    },
  }
  let offer = {
    ..base,
    report: live,
    readme: [1],
    picks: ["product-0", "product-1", "product-2"],
  }
  let input = offer.initial_selection()
  let rows = offer.review(input)
  guard rows is [a, b] else { fail("Expected two unsaved links") }
  let selected : ReadOnlyArray[@app.SetupAdvice] = [
    { ..a, selected: true, },
    { ..b, selected: true, },
  ]
  let guided = {
    ..offer,
    guided: true,
    usage: Some(Subscription),
    providers: [],
  }
  let packet = @app.setup_handoff(guided, input, "draft")
  let reply : Json = {
    "stamp": Json::string(handoff_stamp(packet)),
    "picks": ["product-1", "product-2"],
  }
  let answer = @app.setup_return(guided, input, "draft", reply.stringify())
  @expect.expect_all(s => {
    s.expect(offer.can_create()).to_be_false()
    s.expect(rows.iter().any(row => row.selected)).to_be_false()
    s.expect(a.choice).to_equal(Link(suite, None))
    s.expect(a.evidence).to_equal("kb/suite.md")
    s.expect(a.detail.contains("Product Suite")).to_be_true()
    s.expect(a.detail.contains("README.md")).to_be_true()
    s.expect(b.choice).to_equal(Link(component, None))
    s.expect(b.preview(live).contains("kb/suite.md")).to_be_true()
    s.expect(offer.review(input.toggle("product-1"))).to_equal([b])
    s.expect(answer.manual_review(input)).to_equal(rows)
    s.expect(@app.review_setup_advice(live, selected)).to_equal(Ok(selected))
    s
    .expect(
      @app.review_setup_advice(live, [selected[0], selected[0]]) is Err(_),
    )
    .to_be_true()
    s
    .expect(b.edit(Link(component, Some("Reader"))).problem(live) is Some(_))
    .to_be_true()
    for
      hidden in [
        "Moonbase", "Reader", "private", "suite.md", "reader.md", "moonrockz",
      ] {
      s.expect(packet.contains(hidden)).to_be_false()
    }
    s.expect(report.data).to_equal(@app.SetupData::empty())
    s.expect(offer.report.data).to_equal(data)
  })
}
