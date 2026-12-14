// Acceptance tests for `okf/editing` section/mapping-list primitives and
// `okf/product` authoring, portable PathRef links, reserved-key guard, and
// archive exclusion (Task 1.3).

///|
test "okf/product authoring creates valid cross-bundle product, component, charter, and requirements" {
  let okf_idx = @product.new_bundle_index_text("OKF Core")
  let okf_prod = @product.new_product_document_text({
    kind: Product,
    title: "OKF Core",
    description: Some("Open Knowledge Format runtime."),
    component_kind: None,
    version: Some("0.3.0"),
    versioning_strategy: Some("semver"),
    lifecycle: Some("active"),
    owner: Some("knowledge-team"),
    suite: None,
    member_products: [],
    parent_product: None,
    repositories: [],
    tags: [],
    charter: Some(Linked(path="/charter.md")),
    requirements: [],
    connections: [],
    depends_on: [],
    attributes: [{ key: "x-runtime", value: "multi-target", }],
  })
  let okf_charter = @product.new_charter_document_text(
    "OKF Core Charter",
    preamble="Defines deterministic OKF knowledge bundles.",
    why_it_exists="One canonical parser across CLI, server, and browser.",
    who_it_serves="Bundle authors.",
    what_it_does_not_do="Not a triplestore.",
  )
  let mc_idx = @product.new_bundle_index_text("Mission Control")
  let req_doc = @product.new_requirements_document_text(
    "Products Authoring",
    version="0.2.0",
    date="2026-12-11",
    status="draft",
    owner=ProductOwner("/product.md"),
  )
  let cross_ref = @product.compute_portable_ref(
    source_bundle="kb/mission-control",
    source_doc_path="/components/cli.md",
    target_bundle="kb/okf",
    target_doc_path="/product.md",
  )
  @expect.expect(cross_ref).to_equal("../../okf/product.md")
  let mc_prod = @product.new_product_document_text({
    kind: Product,
    title: "Mission Control",
    description: Some("Local workbench."),
    component_kind: None,
    version: Some("0.15.0"),
    versioning_strategy: Some("semver"),
    lifecycle: Some("active"),
    owner: Some("platform-team"),
    suite: None,
    member_products: [],
    parent_product: None,
    repositories: [],
    tags: [],
    charter: Some(
      Inline(
        preamble="Unified local control plane.",
        why_it_exists=Some("Surface drift early."),
        who_it_serves=Some("Developers."),
        what_it_does_not_do=Some("No SaaS."),
      ),
    ),
    requirements: ["/requirements/authoring.md"],
    connections: [],
    depends_on: [],
    attributes: [{ key: "x-repo", value: "moonrockz/mission-control", }],
  })
  let mc_cli = @product.new_product_document_text({
    kind: Component,
    title: "CLI",
    description: Some("CLI and local server."),
    component_kind: Some("cli"),
    version: Some("0.15.0"),
    versioning_strategy: Some("semver"),
    lifecycle: Some("active"),
    owner: Some("platform-team"),
    suite: None,
    member_products: [],
    parent_product: Some("/product.md"),
    repositories: [],
    tags: [],
    charter: Some(
      Inline(
        preamble="Owns CLI commands.",
        why_it_exists=Some("Offline workflow."),
        who_it_serves=Some("Engineers and agents."),
        what_it_does_not_do=Some("No remote exposure."),
      ),
    ),
    requirements: [],
    connections: [
      {
        target: cross_ref,
        relation: "uses",
        protocol: Some("MoonBit API"),
        description: Some("Reads OKF bundles"),
      },
    ],
    depends_on: [],
    attributes: [],
  })
  let set = @okf.DocumentSet::of_texts([
    ("kb/okf/index.md", okf_idx),
    ("kb/okf/product.md", okf_prod),
    ("kb/okf/charter.md", okf_charter),
    ("kb/mission-control/index.md", mc_idx),
    ("kb/mission-control/product.md", mc_prod),
    ("kb/mission-control/requirements/authoring.md", req_doc),
    ("kb/mission-control/components/cli.md", mc_cli),
  ])
  let profile : &@knowledge.Profile = @product.ProductProfile()
  let knowledge = @knowledge.discover(set, profiles=[profile])
  let report = @knowledge.validate(
    knowledge,
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    @okf.FixedClock::at("2026-12-11"),
    profiles=[profile],
  )
  let product_errors_or_warnings = report
    .findings()
    .iter()
    .filter(f => {
      let r = f.rule.to_string()
      (f.severity == Error || f.severity == Warning) &&
      r != "concept-not-indexed" &&
      r != "concept-missing-description"
    })
    .collect()
  @expect.expect(product_errors_or_warnings).to_equal([])
}

///|
test "okf/product authoring rejects reserved custom attribute keys case-insensitively" {
  for
    bad in ["owner", "Type", "ARCHIVED", "archived_at", "okf_version", "status"] {
    let rejected = try @product.validate_custom_attribute_key(bad) catch {
      ReservedAttributeKey(_) => true
      _ => false
    } noraise {
      _ => false
    }
    @expect.expect(rejected, label="reserved key \{bad}").to_equal(true)
  }
  let ok = @product.validate_custom_attribute_key("x-runtime")
  @expect.expect(ok.to_string()).to_equal("x-runtime")
}
