// State unit tests for the `Products` strip view (Task 7.1).

///|
fn test_ws(n : Int32, path : String, name : String) -> @app.Workspace {
  {
    id: try! @app.WorkspaceId("urn:mc:ws:w-0000000\{n}"),
    name: try! @app.WorkspaceName(name),
    path,
    backend: @app.BackendId::git(),
    folder: Present,
    position: Unversioned,
    opened: None,
  }
}

///|
fn test_product(
  title : String,
  bundle_label : String,
  document_path : String,
  kind~ : @app.ProductKind = Product,
) -> @app.DeclaredProduct {
  {
    kind,
    title,
    description: "",
    bundle_label,
    document_path,
    access: ReadWrite,
    lifecycle: Some(Active),
    owner: Some("platform"),
    version: Some("1.0.0"),
    versioning_strategy: Some(SemVer),
    suite: None,
    member_products: [],
    tags: [],
    repositories: [],
    attributes: [],
    charter: Missing,
    requirements: [],
    connections: [],
    components: [],
    problem_count: 0,
  }
}

///|
fn test_standalone_component(
  title : String,
  bundle_label : String,
  document_path : String,
) -> @app.DeclaredComponent {
  {
    title,
    description: "",
    bundle_label,
    document_path,
    access: ReadWrite,
    kind: Some("service"),
    lifecycle: Some(Active),
    owner: Some("payments"),
    version: None,
    versioning_strategy: None,
    repositories: [],
    attributes: [],
    charter: Missing,
    requirements: [],
    connections: [],
    problem_count: 1,
  }
}

///|
test "switching to Products strip requests list_products and workspace switch reloads for new workspace" {
  let view = connected_view()
  let w1 = test_ws(1, "/code/research", "main")
  let w2 = test_ws(2, "/code/research-2", "feat")
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([w1, w2], default_id=w1.id)),
    ),
  )
  // Initially not on Products strip -> no list_products call yet.
  assert_eq(view.model.active_products_load(), Idle)

  // Switching to Products strip triggers list_products for w1.
  let (m1, fx1) = step(view.model, ActionChosen(SelectStripItem(Products)))
  assert_eq(m1.strip, Products)
  assert_eq(m1.products_load(w1.id), Loading)
  assert_true(
    fx1
    .iter()
    .any(e => {
      e is Call(ReadWorkspaceProducts({ project, workspace, })) &&
      project == id(1) &&
      workspace == w1.id
    }),
  )

  // Switching workspace while on Products strip keeps Products strip and loads w2.
  let (m2, fx2) = step(
    m1,
    ActionChosen(OpenWorkspace(project(1, "/code/research"), w2)),
  )
  assert_eq(m2.strip, Products)
  assert_eq(m2.products_load(w2.id), Loading)
  assert_true(
    fx2
    .iter()
    .any(e => {
      e is Call(ReadWorkspaceProducts({ project, workspace, })) &&
      project == id(1) &&
      workspace == w2.id
    }),
  )
}

///|
test "Products selection survives bundle order changes, switches Overview/Graph, and handles standalone & failure" {
  let view = connected_view()
  let w1 = test_ws(1, "/code/research", "main")
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  )
  view.send(ActionChosen(SelectStripItem(Products)))

  let billing = test_product("Billing", "kb/billing", "/product.md")
  let auth = test_product("Auth", "kb/auth", "/product.md")
  let cli = test_standalone_component(
    "Standalone CLI", "kb/cli", "/component.md",
  )

  let report1 : @app.ProductsReport = {
    workspace: w1.id,
    products: [auth, billing],
    standalone_components: [cli],
    findings: [],
    problems: [],
  }
  view.send(ProductsListed(w1.id, Available(report1)))
  assert_eq(view.model.products_selection, LandscapeGraph)

  // Select Billing by stable (bundle_label, document_path).
  view.send(
    ProductsSelectionChosen(SelectedProduct("kb/billing", "/product.md")),
  )
  assert_eq(view.model.selected_product().map(p => p.title), Some("Billing"))

  // Switch Overview -> Graph -> Overview.
  assert_eq(view.model.product_detail_tab, Overview)
  view.send(ProductDetailTabChosen(Graph))
  assert_eq(view.model.product_detail_tab, Graph)
  view.send(ProductDetailTabChosen(Overview))
  assert_eq(view.model.product_detail_tab, Overview)

  // Refresh returns products in a different order -> Billing stays selected!
  let report2 : @app.ProductsReport = {
    workspace: w1.id,
    products: [billing, auth],
    standalone_components: [cli],
    findings: [],
    problems: [],
  }
  view.send(ProductsListed(w1.id, Available(report2)))
  assert_eq(
    view.model.products_selection,
    SelectedProduct("kb/billing", "/product.md"),
  )
  assert_eq(view.model.selected_product().map(p => p.title), Some("Billing"))

  // Select standalone component.
  view.send(
    ProductsSelectionChosen(
      SelectedStandaloneComponent("kb/cli", "/component.md"),
    ),
  )
  assert_eq(
    view.model.selected_standalone_component().map(c => c.title),
    Some("Standalone CLI"),
  )

  // Refresh removes that component -> falls back cleanly to LandscapeGraph.
  let report3 : @app.ProductsReport = {
    workspace: w1.id,
    products: [billing],
    standalone_components: [],
    findings: [],
    problems: [],
  }
  view.send(ProductsListed(w1.id, Available(report3)))
  assert_eq(view.model.products_selection, LandscapeGraph)

  // Transport failure stores Failed(reason).
  view.send(ProductsFailed(w1.id, "hub offline"))
  assert_eq(view.model.active_products_load(), Failed("hub offline"))
  assert_eq(view.model.active_products_report(), None)
}
