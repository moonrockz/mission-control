// View tests for `apps/web/products` covering every scenario of
// `specs/app/products/spec.md` (Task 7.3).

///|
fn products_test_model(reply : @app.WorkspaceProducts) -> @state.Model raise {
  let project_id = @app.ProjectId("urn:mc:proj:p-00000001")
  let project : @app.Project = {
    id: project_id,
    title: @app.ProjectTitle("Workspace"),
    caption: None,
    name: "workspace",
    parent: None,
    backend: @app.BackendId::folder(),
    path: "/code/workspace",
    folder: Present,
    added: @app.UnixMillis(1000L),
    opened: None,
  }
  let ws : @app.Workspace = {
    id: @app.WorkspaceId("urn:mc:ws:w-00000001"),
    name: @app.WorkspaceName("main"),
    path: "/code/workspace",
    position: Unversioned,
    backend: @app.BackendId::folder(),
    folder: Present,
    opened: None,
  }
  let mut m = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      ProjectsListed([project]),
      HashChanged(ProjectRoute(project_id)),
      WorkspacesListed(
        project_id,
        Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
      ),
      ActionChosen(SelectStripItem(Products)),
      ProductsListed(ws.id, reply),
    ] {
    m = @state.step(m, msg).0
  }
  m
}

///|
test "Products view renders Landscape Graph SVG and accessible Connections table" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ledger = mk_comp("Ledger", "kb/billing", "/ledger/component.md")
  let api = mk_comp("API", "kb/billing", "/api/component.md", connections=[
    {
      target_kind: Component,
      target_bundle: "kb/billing",
      target_path: "/ledger/component.md",
      target_title: "Ledger",
      relation: "calls",
      protocol: Some("gRPC"),
      description: Some("Writes ledger records"),
    },
  ])
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [
      mk_prod("Billing", "kb/billing", "/product.md", version=Some("2.1.0"), components=[
        api, ledger,
      ]),
    ],
    standalone_components: [],
    findings: [],
    problems: [],
  }
  let m = products_test_model(Available(report))
  let html = @products.view(m, emit).render_to_string()
  assert_true(html.contains("Landscape Graph"))
  assert_true(html.contains("<svg"))
  assert_true(html.contains("Connections (1)"))
  assert_true(html.contains("gRPC"))
  assert_true(html.contains("Writes ledger records"))
}

///|
test "Products view renders product suite Overview with custom attributes, charter, member products, requirements, and switches to Graph tab" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let word_ref : @app.ProductRef = {
    bundle_label: "kb/office",
    document_path: "/word/product.md",
    title: "Word",
  }
  let suite : @app.DeclaredProduct = {
    kind: Suite,
    title: "Microsoft Office",
    description: "Integrated productivity suite.",
    bundle_label: "kb/office",
    document_path: "/suite.md",
    access: ReadWrite,
    lifecycle: Some(Active),
    owner: Some("workplace-it"),
    version: Some("365"),
    versioning_strategy: Some(Custom("rolling")),
    suite: None,
    member_products: [word_ref],
    tags: [],
    repositories: [],
    attributes: [
      { key: "x-license-tier", value: "enterprise", },
      { key: "x-subscription", value: "Office 365", },
    ],
    charter: Present({
      source: InlineSection,
      title: "Charter",
      body: "Deliver productivity apps across platforms.",
      why_it_exists: Some("Unified authoring."),
      who_it_serves: Some("Knowledge workers."),
      what_it_does_not_do: None,
    }),
    requirements: [
      {
        bundle_label: "kb/office",
        document_path: "/reqs/v2.md",
        title: "Suite Sync Spec",
        version: Some("2.1.0"),
        date: Some("2026-12-09"),
        status: Some("active"),
      },
    ],
    connections: [],
    components: [],
    problem_count: 0,
  }
  let word = mk_prod(
    "Word",
    "kb/office",
    "/word/product.md",
    version=Some("2024"),
  )
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [suite, word],
    standalone_components: [],
    findings: [],
    problems: [],
  }
  let m0 = products_test_model(Available(report))
  let m1 = @state.step(
      m0,
      ProductsSelectionChosen(SelectedProduct("kb/office", "/suite.md")),
    ).0
  let overview_html = @products.view(m1, emit).render_to_string()
  assert_true(overview_html.contains("Microsoft Office"))
  assert_true(overview_html.contains("Suite"))
  assert_true(overview_html.contains("365"))
  assert_true(overview_html.contains("x-subscription=Office 365"))
  assert_true(overview_html.contains("x-license-tier=enterprise"))
  assert_true(
    overview_html.contains("Deliver productivity apps across platforms."),
  )
  assert_true(overview_html.contains("Member Products (1)"))
  assert_true(overview_html.contains("Word"))
  assert_true(overview_html.contains("Suite Sync Spec"))

  let m2 = @state.step(m1, ProductDetailTabChosen(Graph)).0
  let graph_html = @products.view(m2, emit).render_to_string()
  assert_true(graph_html.contains("Component Interaction Graph"))
  assert_true(graph_html.contains("<svg"))
}

///|
test "Products view renders empty state naming type: Product and ## Charter" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [],
    standalone_components: [],
    findings: [],
    problems: [],
  }
  let m = products_test_model(Available(report))
  let html = @products.view(m, emit).render_to_string()
  assert_true(html.contains("No products are declared"))
  assert_true(html.contains("type: Product"))
  assert_true(html.contains("## Charter"))
}

///|
test "Products view renders Warning findings with mc-pill-warn and scopes cross-bundle linked Charter findings" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let prod : @app.DeclaredProduct = {
    ..mk_prod("Billing", "kb/billing", "/product.md"),
    charter: Present({
      source: LinkedDocument(
        bundle_label="kb/shared",
        document_path="/charter.md",
      ),
      title: "Billing Charter",
      body: "Billing purpose.",
      why_it_exists: None,
      who_it_serves: None,
      what_it_does_not_do: None,
    }),
    problem_count: 1,
  }
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [prod],
    standalone_components: [],
    findings: [
      {
        rule: "version-strategy-mismatch",
        severity: Warning,
        bundle_label: "kb/billing",
        document_path: "/product.md",
        message: "Version does not match semver.",
      },
      {
        rule: "charter-recommended-section",
        severity: Info,
        bundle_label: "kb/shared",
        document_path: "/charter.md",
        message: "Shared charter omits Why it exists.",
      },
      {
        rule: "charter-recommended-section",
        severity: Info,
        bundle_label: "kb/billing",
        document_path: "/charter.md",
        message: "Unrelated local charter finding.",
      },
    ],
    problems: [],
  }
  let m0 = products_test_model(Available(report))
  let m1 = @state.step(
      m0,
      ProductsSelectionChosen(SelectedProduct("kb/billing", "/product.md")),
    ).0
  let html = @products.view(m1, emit).render_to_string()
  assert_true(html.contains("Linked · kb/shared:/charter.md"))
  assert_true(html.contains("Validation Findings (2)"))
  assert_true(html.contains("class=\"mc-pill-warn\">warning<"))
  assert_true(html.contains("Shared charter omits Why it exists."))
  assert_false(html.contains("Unrelated local charter finding."))
}
