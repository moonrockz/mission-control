// Unit tests verifying pure Mermaid graph generation and SVG rendering (Task 7.2).

///|
fn mk_ws() -> @app.WorkspaceId {
  try! @app.WorkspaceId("urn:mc:ws:w-00000001")
}

///|
fn mk_comp(
  title : String,
  bundle_label : String,
  document_path : String,
  kind~ : String? = Some("service"),
  connections~ : ReadOnlyArray[@app.ResourceConnection] = [],
) -> @app.DeclaredComponent {
  {
    title,
    description: "",
    bundle_label,
    document_path,
    access: ReadWrite,
    document_fingerprint: Some("fp-comp"),
    kind,
    lifecycle: Some(Active),
    owner: Some("team"),
    version: None,
    versioning_strategy: None,
    repositories: [],
    source_paths: [],
    attributes: [],
    charter: Missing,
    requirements: [],
    connections,
    policy: None,
    problem_count: 0,
    declared_type: None,
  }
}

///|
fn mk_prod(
  title : String,
  bundle_label : String,
  document_path : String,
  kind~ : @app.ProductKind = Product,
  version~ : String? = None,
  suite~ : @app.ProductRef? = None,
  member_products~ : ReadOnlyArray[@app.ProductRef] = [],
  components~ : ReadOnlyArray[@app.DeclaredComponent] = [],
  connections~ : ReadOnlyArray[@app.ResourceConnection] = [],
) -> @app.DeclaredProduct {
  {
    kind,
    title,
    description: "",
    bundle_label,
    document_path,
    access: ReadWrite,
    document_fingerprint: Some("fp-prod"),
    lifecycle: Some(Active),
    owner: Some("team"),
    version,
    versioning_strategy: None,
    suite,
    member_products,
    tags: [],
    repositories: [],
    source_paths: [],
    attributes: [],
    charter: Missing,
    requirements: [],
    connections,
    components,
    shared_components: [],
    policy: None,
    problem_count: 0,
    declared_type: None,
  }
}

///|
test "landscape_graph_mermaid renders suite, nested products, components, and labeled connections to valid SVG" {
  let suite_ref : @app.ProductRef = {
    bundle_label: "kb/office",
    document_path: "/suite.md",
    title: "Microsoft Office",
  }
  let word_ref : @app.ProductRef = {
    bundle_label: "kb/office",
    document_path: "/word/product.md",
    title: "Word",
  }
  let ledger = mk_comp("Ledger", "kb/billing", "/ledger/component.md")
  let api = mk_comp("API", "kb/billing", "/api/component.md", connections=[
    {
      target_kind: Component,
      target_bundle: "kb/billing",
      target_path: "/ledger/component.md",
      target_title: "Ledger",
      relation: "calls",
      protocol: Some("gRPC"),
      description: Some("Writes journal entries"),
      from_depends_on: false,
    },
  ])
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [
      mk_prod(
        "Microsoft Office",
        "kb/office",
        "/suite.md",
        kind=Suite,
        version=Some("365"),
        member_products=[word_ref],
      ),
      mk_prod(
        "Word",
        "kb/office",
        "/word/product.md",
        version=Some("2024"),
        suite=Some(suite_ref),
      ),
      mk_prod("Billing", "kb/billing", "/product.md", version=Some("2.1.0"), components=[
        api, ledger,
      ]),
    ],
    standalone_components: [
      mk_comp("CLI Tool", "kb/cli", "/component.md", kind=Some("cli")),
    ],
    capabilities: [],
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: None,
    trashed_items: [],
    writable_bundles: ["kb/office", "kb/billing", "kb/cli"],
    findings: [],
    problems: [],
  }
  let src = @products.landscape_graph_mermaid(report)
  assert_true(src.contains("flowchart LR"))
  assert_true(src.contains("Microsoft Office (365)"))
  assert_true(src.contains("calls (gRPC)"))
  assert_true(src.contains("Standalone Components"))
  match @diagrams.render_fenced_diagram(Mermaid, src) {
    RenderedSvg(svg) => assert_true(svg.contains("<svg"))
    RenderFailed(errs) => {
      let msg = errs.join("; ")
      fail("Mermaid render failed: \{msg}")
    }
  }

  let prod_src = @products.product_graph_mermaid(report, report.products[2])
  assert_true(prod_src.contains("Billing (2.1.0)"))
  assert_true(prod_src.contains("calls (gRPC)"))
  match @diagrams.render_fenced_diagram(Mermaid, prod_src) {
    RenderedSvg(svg) => assert_true(svg.contains("<svg"))
    RenderFailed(errs) => {
      let msg = errs.join("; ")
      fail("Product Mermaid render failed: \{msg}")
    }
  }
}

///|
test "landscape_graph_mermaid terminates and renders cleanly on cyclic suites" {
  let a_ref : @app.ProductRef = {
    bundle_label: "kb/a",
    document_path: "/suite.md",
    title: "Suite A",
  }
  let b_ref : @app.ProductRef = {
    bundle_label: "kb/b",
    document_path: "/suite.md",
    title: "Suite B",
  }
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [
      mk_prod("Suite A", "kb/a", "/suite.md", kind=Suite, suite=Some(b_ref), member_products=[
        b_ref,
      ]),
      mk_prod("Suite B", "kb/b", "/suite.md", kind=Suite, suite=Some(a_ref), member_products=[
        a_ref,
      ]),
    ],
    standalone_components: [],
    capabilities: [],
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: None,
    trashed_items: [],
    writable_bundles: [],
    findings: [],
    problems: [],
  }
  let src = @products.landscape_graph_mermaid(report)
  assert_true(src.contains("includes"))
  match @diagrams.render_fenced_diagram(Mermaid, src) {
    RenderedSvg(svg) => assert_true(svg.contains("<svg"))
    RenderFailed(errs) => {
      let msg = errs.join("; ")
      fail("Cyclic suite Mermaid render failed: \{msg}")
    }
  }
}

///|
test "product_connections includes outgoing external connections of a suite's member products" {
  let suite_ref : @app.ProductRef = {
    bundle_label: "kb/office",
    document_path: "/suite.md",
    title: "Microsoft Office",
  }
  let word_ref : @app.ProductRef = {
    bundle_label: "kb/office",
    document_path: "/word/product.md",
    title: "Word",
  }
  let suite = mk_prod(
    "Microsoft Office",
    "kb/office",
    "/suite.md",
    kind=Suite,
    member_products=[word_ref],
  )
  let word = mk_prod(
    "Word",
    "kb/office",
    "/word/product.md",
    suite=Some(suite_ref),
    connections=[
      {
        target_kind: Product,
        target_bundle: "kb/auth",
        target_path: "/product.md",
        target_title: "Identity",
        relation: "authenticates_with",
        protocol: Some("OIDC"),
        description: Some("Single sign-on"),
        from_depends_on: false,
      },
    ],
  )
  let identity = mk_prod("Identity", "kb/auth", "/product.md")
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [identity, suite, word],
    standalone_components: [],
    capabilities: [],
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: None,
    trashed_items: [],
    writable_bundles: [],
    findings: [],
    problems: [],
  }
  let rows = @products.product_connections(report, suite)
  assert_eq(rows.length(), 1)
  assert_eq(rows[0].from_title, "Word")
  assert_eq(rows[0].to_title, "Identity")
  assert_eq(rows[0].protocol, Some("OIDC"))
}

///|
test "product_graph_mermaid registers focused product with components for incoming-only connections" {
  let ledger = mk_comp(
    "Ledger",
    "kb/billing",
    "/ledger/component.md",
    kind=Some("service"),
  )
  let billing = mk_prod("Billing", "kb/billing", "/product.md", components=[
    ledger,
  ])
  let portal = mk_prod("Customer Portal", "kb/portal", "/product.md", connections=[
    {
      target_kind: Product,
      target_bundle: "kb/billing",
      target_path: "/product.md",
      target_title: "Billing",
      relation: "submits_invoices",
      protocol: Some("HTTPS"),
      description: Some("Creates monthly invoices"),
      from_depends_on: false,
    },
  ])
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [billing, portal],
    standalone_components: [],
    capabilities: [],
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: None,
    trashed_items: [],
    writable_bundles: [],
    findings: [],
    problems: [],
  }
  let rows = @products.product_connections(report, billing)
  assert_eq(rows.length(), 1)
  assert_eq(rows[0].from_title, "Customer Portal")
  assert_eq(rows[0].to_title, "Billing")
  let src = @products.product_graph_mermaid(report, billing)
  assert_true(src.contains("focus[\"Billing\"]"))
  assert_true(src.contains("submits_invoices (HTTPS)"))
  assert_true(src.contains("-->|\"submits_invoices (HTTPS)\"| focus"))
  match @diagrams.render_fenced_diagram(Mermaid, src) {
    RenderedSvg(svg) => assert_true(svg.contains("<svg"))
    RenderFailed(errs) => {
      let msg = errs.join("; ")
      fail("Incoming-only focused product Mermaid render failed: \{msg}")
    }
  }
}
