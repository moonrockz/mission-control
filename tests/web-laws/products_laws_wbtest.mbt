// Property-based laws for pure Mermaid graph generation in `apps/web/products`
// (Task 7.2): deterministic output and clean `@diagrams.render_fenced_diagram`
// SVG rendering across arbitrary titles, punctuation, protocols, and cycles.

///|
fn[T] pick_item(seed : Int32, pool : ReadOnlyArray[T]) -> T {
  let n = pool.length()
  let idx = (seed.abs() % n + n) % n
  pool[idx]
}

///|
let adversarial_titles : ReadOnlyArray[String] = [
  "Billing", "Billing [v2] \"Core\" | API", "Suite; A -> B <xml> #hash", "Multi\nLine\tTitle {braces}",
  "Back\\slash `ticks` (parens)", "   ", "Payments — 2026.12", "Edge---Case & Co.",
]

///|
let adversarial_relations : ReadOnlyArray[String] = [
  "calls", "depends_on", "publishes | events", "reads \"rows\"; writes", "   ",
]

///|
let adversarial_protocols : ReadOnlyArray[String?] = [
  None,
  Some("gRPC"),
  Some("HTTP/2 [JSON]"),
  Some("Kafka | Avro; \"v1\""),
  Some("  "),
]

///|
fn build_law_report(
  t1 : String,
  t2 : String,
  t3 : String,
  rel : String,
  proto : String?,
  cyclic : Bool,
) -> @app.ProductsReport {
  let ws = try! @app.WorkspaceId("urn:mc:ws:w-00000001")
  let p1_ref : @app.ProductRef = {
    bundle_label: "kb/one",
    document_path: "/suite.md",
    title: t1,
  }
  let p2_ref : @app.ProductRef = {
    bundle_label: "kb/two",
    document_path: "/product.md",
    title: t2,
  }
  let comp : @app.DeclaredComponent = {
    title: t3,
    description: "",
    bundle_label: "kb/two",
    document_path: "/comp.md",
    access: ReadWrite,
    document_fingerprint: None,
    kind: Some("service"),
    lifecycle: Some(Active),
    owner: None,
    version: None,
    versioning_strategy: None,
    repositories: [],
    source_paths: [],
    attributes: [],
    charter: Missing,
    requirements: [],
    connections: [
      {
        target_kind: Product,
        target_bundle: "kb/one",
        target_path: "/suite.md",
        target_title: t1,
        relation: rel,
        protocol: proto,
        description: None,
        from_depends_on: false,
      },
    ],
    policy: None,
    problem_count: 0,
    declared_type: None,
  }
  let prod1 : @app.DeclaredProduct = {
    kind: Suite,
    title: t1,
    description: "",
    bundle_label: "kb/one",
    document_path: "/suite.md",
    access: ReadWrite,
    document_fingerprint: None,
    lifecycle: Some(Active),
    owner: None,
    version: Some("1.0.0"),
    versioning_strategy: Some(SemVer),
    suite: if cyclic {
      Some(p2_ref)
    } else {
      None
    },
    member_products: [p2_ref],
    tags: [],
    repositories: [],
    source_paths: [],
    attributes: [],
    charter: Missing,
    requirements: [],
    connections: [],
    components: [],
    shared_components: [],
    policy: None,
    problem_count: 0,
    declared_type: None,
  }
  let prod2 : @app.DeclaredProduct = {
    kind: if cyclic {
      Suite
    } else {
      Product
    },
    title: t2,
    description: "",
    bundle_label: "kb/two",
    document_path: "/product.md",
    access: ReadWrite,
    document_fingerprint: None,
    lifecycle: Some(Active),
    owner: None,
    version: Some("2.0.0"),
    versioning_strategy: Some(SemVer),
    suite: Some(p1_ref),
    member_products: if cyclic {
      [p1_ref]
    } else {
      []
    },
    tags: [],
    repositories: [],
    source_paths: [],
    attributes: [],
    charter: Missing,
    requirements: [],
    connections: [],
    components: [comp],
    shared_components: [],
    policy: None,
    problem_count: 0,
    declared_type: None,
  }
  {
    workspace: ws,
    products: [prod1, prod2],
    standalone_components: [],
    capabilities: [],
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: None,
    trashed_items: [],
    writable_bundles: ["kb/one", "kb/two"],
    findings: [],
    problems: [],
  }
}

///|
test "law: landscape_graph_mermaid and product_graph_mermaid are deterministic and render cleanly to SVG across arbitrary titles and cycles" {
  @expect.for_all(count=40U, max_size=32U, seed=0x5052_4F44_5745_4201UL, (
    case : (Int32, Int32, Int32, Int32, Int32, Bool),
  ) => {
    let (s1, s2, s3, sr, sp, cyclic) = case
    let report = build_law_report(
      pick_item(s1, adversarial_titles),
      pick_item(s2, adversarial_titles),
      pick_item(s3, adversarial_titles),
      pick_item(sr, adversarial_relations),
      pick_item(sp, adversarial_protocols),
      cyclic,
    )
    let m1 = @products.landscape_graph_mermaid(report)
    let m2 = @products.landscape_graph_mermaid(report)
    @expect.expect(m1).to_equal(m2)
    match @diagrams.render_fenced_diagram(Mermaid, m1) {
      RenderedSvg(svg) => @expect.expect(svg.contains("<svg")).to_equal(true)
      RenderFailed(errs) => {
        let msg = errs.join("; ")
        fail("landscape_graph_mermaid failed to render: \{msg}\nsource:\n\{m1}")
      }
    }
    let pm1 = @products.product_graph_mermaid(report, report.products[1])
    let pm2 = @products.product_graph_mermaid(report, report.products[1])
    @expect.expect(pm1).to_equal(pm2)
    match @diagrams.render_fenced_diagram(Mermaid, pm1) {
      RenderedSvg(svg) => @expect.expect(svg.contains("<svg")).to_equal(true)
      RenderFailed(errs) => {
        let msg = errs.join("; ")
        fail("product_graph_mermaid failed to render: \{msg}\nsource:\n\{pm1}")
      }
    }
  })
}
