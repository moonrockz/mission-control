///|
test "People keeps the selected section and the reload action across a failed directory read" {
  let view = connected_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  guard view.model.setup.report is Some(report) else {
    fail("expected the initial setup report")
  }
  let (loading, _) = step(view.model, ActionChosen(SelectStripItem(People)))
  let epoch = loading.setup.epoch
  let (teams, _) = step(loading, SetupChanged(Browse(Teams)))
  assert_eq(teams.setup.people, Teams)
  assert_true(teams.setup.pending)
  let (failed, _) = step(
    teams,
    SetupChanged(Loaded(epoch, Status, Err("Directory unavailable"))),
  )
  let (roles, _) = step(failed, SetupChanged(Browse(Roles)))
  assert_eq(roles.setup.people, Roles)
  assert_eq(roles.setup.problem, Some("Directory unavailable"))
  let (retry, _) = step(roles, SetupChanged(Save(Status, None)))
  assert_true(retry.setup.pending)
  assert_eq(retry.setup.epoch, epoch + 1)
  assert_eq(retry.setup.problem, None)
  let (loaded, _) = step(
    retry,
    SetupChanged(Loaded(retry.setup.epoch, Status, Ok(report))),
  )
  assert_eq(loaded.setup.people, Roles)
  assert_false(loaded.setup.pending)
  assert_true(loaded.setup.report is Some(_))
}

///|
test "setup submits all edits even if the next render has not run" {
  let draft = Setup::initial().draft
  let report : @app.SetupReport = {
    data: @app.SetupData::empty(),
    first_use: false,
    verified: None,
    creation: None,
    project: None,
    workspace: None,
    notice: None,
    overviews: [],
    catalog: [],
    repo_setup: None,
    factory_preview: None,
    associations: @app.AssociationCatalog::empty(),
    discovery: "",
  }
  let catalog = draft.edit(Product("Observatory"))
  let preview = catalog.creation()
  assert_eq(preview.draft.title, "Observatory")
  let selected : @app.SetupProduct = { name: "Observatory", source: None, }
  let product : @app.ProductLink = {
    product: selected,
    component: Some("Lens"),
    project: None,
  }
  let linked = { ..report, data: { ..report.data, products: [product], }, }
  let owner = draft.edit(Name("Research"))
  let options = linked.data.relationships(owner.person())
  let reviewed = { ..owner, toggled: ReadOnlyArray::from_array(options), }
  guard reviewed.submission(People, linked) is Directory(edit) else {
    fail("expected reviewed changes")
  }
  assert_eq(edit.add[0].summary(), "Research owns Observatory")
}

///|
test "editing a new directory key drops toggles for the old party" {
  let draft = Setup::initial().draft.edit(Name("Research"))
  let person : @app.Party = { kind: Individual, name: "Sam", identifier: None, }
  let linked = {
    ..draft,
    toggled: [{ party: person, relation: Some(MemberOf(draft.person())), }],
  }
  assert_true(linked.edit(Name("Design")).toggled.is_empty())
  assert_true(linked.edit(Identifier("east")).toggled.is_empty())
}

///|
test "deferring setup without a repository keeps guidance for a later checkout" {
  let report : @app.SetupReport = {
    data: {
      ..@app.SetupData::empty(),
      skipped: [{ project: None, step: "later", }],
    },
    first_use: false,
    creation: None,
    verified: None,
    project: Some(project(1, "/code/research")),
    workspace: None,
    overviews: [],
    catalog: [],
    repo_setup: None,
    factory_preview: None,
    associations: @app.AssociationCatalog::empty(),
    notice: None,
    discovery: "",
  }
  let setup = { ..Setup::initial(), report: Some(report), }
  assert_false(setup.skipped(ReviewSetup))
  assert_true(
    Setup::skipped(
      { ..setup, report: Some({ ..report, project: None, }), },
      ReviewSetup,
    ),
  )
}

///|
test "a delayed setup catalog cannot replace a newer Studio draft or register another checkout" {
  let view = connected_view()
  let ws = test_ws(1, "/code/research", "main")
  let source : @app.CatalogSource = {
    target: { project: id(1), workspace: ws.id, },
    bundle: "kb",
    document: "/product.md",
  }
  view.send(SetupChanged(Studio(source)))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([ws], default_id=ws.id)),
    ),
  )
  view.send(
    ProductsAction(
      StartCreate(
        kind=Product,
        suite=None,
        parent_product=None,
        default_bundle=None,
      ),
    ),
  )
  view.send(ProductsAction(SetDraftTitle("Newer")))
  let prior = view.model.products_authoring.draft
  assert_true(prior is Some(_))
  view.send(
    ProductsListed(
      ws.id,
      Available(
        empty_report(ws.id, products=[
          test_product("Previous", "kb", "/product.md"),
        ]),
      ),
    ),
  )
  assert_eq(view.model.products_authoring.draft, prior)
  assert_eq(view.model.setup.studio, None)
  view.send(SetupChanged(Begin(Repository)))
  view.send(SetupChanged(Edit(Path("/another"))))
  view.send(SetupChanged(Submit(Repository, Some(Catalog))))
  assert_true(view.model.setup.problem is Some(_))
  assert_eq(view.model.products_authoring.draft, prior)
}

///|
test "Studio waits for the source workspace when the catalog arrives first" {
  let view = connected_view()
  let ws = test_ws(1, "/code/research", "main")
  let source : @app.CatalogSource = {
    target: { project: id(1), workspace: ws.id, },
    bundle: "kb",
    document: "/product.md",
  }
  view.send(SetupChanged(Studio(source)))
  view.send(
    ProductsListed(
      ws.id,
      Available(
        empty_report(ws.id, products=[
          test_product("Previous", "kb", "/product.md"),
        ]),
      ),
    ),
  )
  assert_eq(view.model.products_authoring.draft, None)
  assert_eq(view.model.setup.studio, Some(source))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([ws], default_id=ws.id)),
    ),
  )
  assert_eq(view.model.active_workspace_ref(), Some(source.target))
  assert_true(view.model.products_authoring.draft is Some(_))
  assert_eq(view.model.setup.studio, None)
}

///|
test "factory setup draft toggles agents in canonical order and binds apply to reviewed preview" {
  let ws = test_ws(1, "/code/demo", "main")
  let target : @app.WorkspaceRef = { project: id(1), workspace: ws.id, }
  let draft = Setup::initial().draft
    .edit(ToggleAgent(Cursor))
    .edit(FactoryProfile(Scala3SbtKyo))
    .edit(OpenSpecSchema(Some(MoonrockzDesign)))
    .edit(RunOpenSpecInit(true))
  assert_eq(draft.factory_agents, [Claude, Codex, Cursor])
  let report : @app.SetupReport = {
    data: @app.SetupData::empty(),
    first_use: false,
    verified: None,
    creation: None,
    project: None,
    workspace: None,
    notice: None,
    overviews: [],
    catalog: [],
    repo_setup: None,
    factory_preview: None,
    associations: @app.AssociationCatalog::empty(),
    discovery: "",
  }
  guard draft.submission(Factory, report) is PreviewFactorySetup(sel) else {
    fail("expected PreviewFactorySetup before Confirm phase")
  }
  assert_eq(sel.agents, [Claude, Codex, Cursor])
  assert_eq(sel.profile, Scala3SbtKyo)
  assert_eq(sel.openspec_schema, Some(MoonrockzDesign))
  assert_true(sel.run_openspec_init)

  let previewed_report = {
    ..report,
    factory_preview: Some({
      target,
      selection: sel,
      changes: [{ path: ".config/factory.lock.json", kind: AddFile, }],
      refusals: [],
      notes: [],
      digest: "deadbeef",
    }),
  }
  let confirm_draft = { ..draft, phase: Confirm, }
  guard confirm_draft.submission(Factory, previewed_report)
    is ApplyFactorySetup(apply) else {
    fail("expected ApplyFactorySetup in Confirm phase")
  }
  assert_eq(apply.target, target)
  assert_eq(apply.preview_digest, "deadbeef")

  // Clearing OpenSpec schema resets run_openspec_init.
  let cleared = draft.edit(OpenSpecSchema(None))
  assert_false(cleared.run_openspec_init)
}

///|
test "Go(Factory) preserves repo-seeded selections and Persona advances to Factory when repo is open" {
  let proj = project(1, "/tmp/scala-app")
  let workspace = test_ws(1, "/tmp/scala-app", "main")
  let repo_setup : @app.RepoFactoryStatus = {
    factory: Healthy("moonrockz/mission-control 0.17.0"),
    agents: [Cursor],
    profile: Some(Scala3SbtKyo),
    openspec: Healthy("moonrockz/mission-control 0.17.0"),
    openspec_schema: Some(HtmlDesign),
    gitattributes: Healthy("LF rules configured"),
  }
  let report : @app.SetupReport = {
    data: @app.SetupData::empty(),
    first_use: false,
    verified: None,
    creation: None,
    project: Some(proj),
    workspace: Some(workspace),
    notice: Some("Skipped OpenSpec core skill generation."),
    overviews: [],
    catalog: [],
    repo_setup: Some(repo_setup),
    factory_preview: None,
    associations: @app.AssociationCatalog::empty(),
    discovery: "Git repository",
  }
  let view = connected_view()
  view.send(SetupChanged(Resume))
  let seq = view.model.setup.epoch
  view.send(SetupChanged(Loaded(seq, @app.SetupAction::Status, Ok(report))))
  view.send(SetupChanged(Go(Factory)))
  assert_eq(view.model.setup.draft.factory_agents, [Cursor])
  assert_eq(view.model.setup.draft.factory_profile, Scala3SbtKyo)
  assert_eq(view.model.setup.draft.openspec_schema, Some(HtmlDesign))

  // When a project is open and Factory is not installed/skipped, saving Persona advances to Factory.
  let uninit_report = {
    ..report,
    repo_setup: Some({
      factory: NotInstalled,
      agents: [],
      profile: None,
      openspec: NotInstalled,
      openspec_schema: None,
      gitattributes: NotInstalled,
    }),
  }
  let view2 = connected_view()
  view2.send(SetupChanged(Resume))
  let seq1 = view2.model.setup.epoch
  view2.send(
    SetupChanged(Loaded(seq1, @app.SetupAction::Status, Ok(uninit_report))),
  )
  view2.send(
    SetupChanged(Save(@app.SetupAction::Persona("architect"), Some(Teams))),
  )
  let seq2 = view2.model.setup.epoch
  view2.send(
    SetupChanged(
      Loaded(seq2, @app.SetupAction::Persona("architect"), Ok(uninit_report)),
    ),
  )
  assert_eq(view2.model.setup.screen, Some(Factory))

  // Wire union codecs encode exact constructor names.
  assert_eq(
    ToJson::to_json(@app.FactoryAgentId::Claude),
    Json::string("Claude"),
  )
  assert_eq(
    ToJson::to_json(@app.FactoryProfileId::Scala3SbtKyo),
    Json::string("Scala3SbtKyo"),
  )
  assert_eq(
    ToJson::to_json(@app.OpenSpecSchemaId::MoonrockzDesign),
    Json::string("MoonrockzDesign"),
  )
  let agent_rt : @app.FactoryAgentId = @json.from_json(Json::string("Cursor"))
  let prof_rt : @app.FactoryProfileId = @json.from_json(
    Json::string("Scala3SbtKyo"),
  )
  let schema_rt : @app.OpenSpecSchemaId = @json.from_json(
    Json::string("HtmlDesign"),
  )
  assert_eq(agent_rt, Cursor)
  assert_eq(prof_rt, Scala3SbtKyo)
  assert_eq(schema_rt, HtmlDesign)
}

///|
test "an unavailable saved source can be removed without binding to another workspace" {
  let fixture = assist_fixture()
  let r = fixture.report
  let original = r.catalog[0]
  let source = original.source.unwrap()
  let hidden = {
    ..source,
    target: {
      ..source.target,
      workspace: test_ws(2, "/code/other", "main").id,
    },
  }
  let stale : @app.SetupProduct = {
    name: "Unavailable source",
    source: Some(hidden),
  }
  let report = {
    ..r,
    data: {
      ..r.data,
      products: [
        { project: r.project.map(p => p.id), product: stale, component: None, },
      ],
    },
    associations: {
      nodes: [
        {
          item: original,
          kind: Product,
          targets: [],
          problems: [],
          revision: "1",
        },
      ],
      writable: false,
      unavailable: [hidden],
    },
  }
  let view = assist_view({ ..fixture, report, })
  view.send(SetupChanged(Go(Catalog)))
  let state = view.model.setup
  @expect.expect_all(s => {
    s.expect(state.saved(Catalog)).to_equal(None)
    s.expect(state.next_step()).to_equal(Catalog)
    s.expect(state.draft.association.page).to_equal(SavedLinks)
    s.expect(state.draft.association.contains(original)).to_be_false()
  })
  view.send(SetupChanged(Association(EditLinks)))
  view.send(SetupChanged(Association(Toggle(stale))))
  view.send(SetupChanged(Association(ReviewSelection)))
  guard view.model.setup.draft.association.page is ReviewLinks(review) else {
    fail("Expected removal review")
  }
  @expect.expect_all(s => {
    s.expect(review.before).to_equal(report.links())
    s.expect(review.selected.is_empty()).to_be_true()
    s
    .expect(view.waiting().contains(@app.wire_name("guided_setup")))
    .to_be_false()
  })
  view.send(SetupChanged(Association(Discard)))
  view.send(SetupChanged(Go(Catalog)))
  assert_eq(view.model.setup.draft.association.links, [stale])
}

///|
test "Assist setup refuses a changed relationship with the same source and count" {
  let fixture = assist_fixture()
  let item = fixture.report.catalog[0]
  let source = item.source.unwrap()
  let alpha = { ..item, source: Some({ ..source, document: "/a.md", }), }
  let beta = { ..item, source: Some({ ..source, document: "/b.md", }), }
  let make = fn(parent : @app.SetupProduct) {
    let nodes : ReadOnlyArray[@app.AssociationNode] = [
      { item, kind: Component, targets: [parent], problems: [], revision: "1", },
      { item: alpha, kind: Product, targets: [], problems: [], revision: "1", },
      { item: beta, kind: Product, targets: [], problems: [], revision: "1", },
    ]
    {
      ..fixture,
      report: {
        ..fixture.report,
        associations: { nodes, writable: true, unavailable: [], },
      },
    }
  }
  let view = assist_view(make(alpha))
  view.assist(Open)
  view.reply("setup_assist", make(beta))
  assert_true(view.model.setup.panel is Unavailable(_))
  assert_true(view.model.setup.staged.is_empty())
  assert_false(view.waiting().contains(@app.wire_name("setup_assist")))
}
