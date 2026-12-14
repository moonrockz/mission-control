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
    discovery: "",
  }
  let catalog = draft
    .edit(Product("Observatory"))
    .edit(ComponentMode(true))
    .edit(Component("Lens"))
  guard catalog.submission(Catalog, report) is PreviewCreation(preview) else {
    fail("expected Studio preview")
  }
  assert_eq(preview.draft.title, "Observatory")
  let selected : @app.SetupProduct = { name: "Observatory", source: None, }
  guard catalog.edit(Existing(Some(selected))).submission(Catalog, report)
    is Product(product) else {
    fail("expected a product")
  }
  assert_eq(product.product.name, "Observatory")
  assert_eq(product.component, Some("Lens"))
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
