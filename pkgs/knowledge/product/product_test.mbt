// Unit tests for built-in OKF `ProductProfile` covering every scenario of
// `openspec/changes/add-product-vocabulary-and-products-view/specs/okf/product/spec.md`.

///|
fn make_knowledge(files : Array[(String, String)]) -> @okf.Knowledge raise {
  let set = @okf.DocumentSet::of_texts(files)
  let profile : &@knowledge.Profile = @product.ProductProfile()
  @knowledge.discover(set, profiles=[profile])
}

///|
fn validate_with_product(
  files : Array[(String, String)],
) -> (@okf.Knowledge, @knowledge.Report) raise {
  let knowledge = make_knowledge(files)
  let profile : &@knowledge.Profile = @product.ProductProfile()
  let report = @knowledge.validate(
    knowledge,
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    @okf.FixedClock::at("2026-12-09"),
    profiles=[profile],
  )
  (knowledge, report)
}

///|
fn findings_of(
  report : @knowledge.Report,
  severity : @knowledge.Severity,
) -> Array[@knowledge.Finding] {
  report.findings().iter().filter(f => f.severity == severity).collect()
}

///|
fn root_index(title : String) -> String {
  "---\nokf_version: \"0.3\"\ntitle: \{title}\n---\n\n# \{title}\n"
}

///|
fn rule_names(
  report : @knowledge.Report,
) -> Array[(String, @knowledge.Severity)] {
  report.findings().iter().map(f => (f.rule.to_string(), f.severity)).collect()
}

///|
fn product_and_link_warnings(
  report : @knowledge.Report,
) -> Array[@knowledge.Finding] {
  report
  .findings()
  .iter()
  .filter(f => {
    f.severity == Warning &&
    f.rule.to_string() != "concept-not-indexed" &&
    f.rule.to_string() != "concept-missing-description"
  })
  .collect()
}

///|
test "ProductProfile vocabulary accepts product suite, component, requirements, and x-* keys" {
  let (_, report) = validate_with_product([
    ("kb/office/index.md", root_index("Office")),
    (
      "kb/office/suite.md", "---\ntype: Product Suite\ntitle: Microsoft Office\nversion: \"365\"\nversioning_strategy: custom\nlifecycle: active\nowner: workplace-it\nproducts: [/word.md]\nconnections:\n  - target: /word.md\n    relation: includes\nrequirements: [/reqs.md]\nx-license-tier: enterprise\n---\n\n# Microsoft Office\n\n## Charter\n\n### Why it exists\nSuite reason.\n\n### Who it serves\nUsers.\n\n### What it does not do\nHardware.\n",
    ),
    (
      "kb/office/word.md", "---\ntype: Product\ntitle: Word\nsuite: /suite.md\n---\n\n# Word\n\n## Charter\n\n### Why it exists\nDocuments.\n\n### Who it serves\nWriters.\n\n### What it does not do\nSpreadsheets.\n",
    ),
    (
      "kb/office/comp.md", "---\ntype: Component\ntitle: Renderer\nproduct: /word.md\nkind: library\nversion: \"1.2.0\"\nversioning_strategy: semver\ndepends_on: [/word.md]\nconnections:\n  - target: /word.md\n    relation: supports\nrequirements: [/reqs.md]\n---\n\n# Renderer\n\n## Charter\n\n### Why it exists\nRenders docs.\n\n### Who it serves\nWord.\n\n### What it does not do\nNetworking.\n",
    ),
    (
      "kb/office/reqs.md", "---\ntype: Requirements\ntitle: Office Reqs\ncomponent: /comp.md\nversion: \"1.2.0\"\nversioning_strategy: semver\ndate: \"2026-12-09\"\n---\n\n# Requirements\n",
    ),
  ])
  let unknown = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "frontmatter-unknown-key")
    .collect()
  assert_eq(unknown, [])
  assert_eq(findings_of(report, Error).length(), 0)
  assert_eq(product_and_link_warnings(report), [])
}

///|
test "Folder and bundle containment resolves whole-bundle, subfolder, and nested suite ownership" {
  let knowledge = make_knowledge([
    ("kb/whole/index.md", root_index("Whole")),
    (
      "kb/whole/product.md", "---\ntype: Product\ntitle: Whole Product\n---\n\n## Charter\n\nProvides core value.\n",
    ),
    (
      "kb/whole/components/server.md", "---\ntype: Component\ntitle: Server\n---\n\n## Charter\n\nServes requests.\n",
    ),
    (
      "kb/whole/requirements/2026-12-09.md", "---\ntype: Requirements\ntitle: Dec 2026\ndate: \"2026-12-09\"\n---\n\n# Reqs\n",
    ),
    ("kb/sub/index.md", root_index("Sub")),
    (
      "kb/sub/billing/product.md", "---\ntype: Product\ntitle: Billing\n---\n\n## Charter\n\nHandles billing.\n",
    ),
    (
      "kb/sub/billing/ledger/component.md", "---\ntype: Component\ntitle: Ledger\n---\n\n## Charter\n\nStores entries.\n",
    ),
    (
      "kb/sub/billing/ledger/reqs/v1.md", "---\ntype: Requirements\ntitle: Ledger v1\nversion: \"1.0.0\"\n---\n\n# Reqs\n",
    ),
    ("kb/suite/index.md", root_index("Suite")),
    (
      "kb/suite/suite.md", "---\ntype: Product Suite\ntitle: Suite\n---\n\n## Charter\n\nTop suite.\n",
    ),
    (
      "kb/suite/word/product.md", "---\ntype: Product\ntitle: Word\n---\n\n## Charter\n\nWord app.\n",
    ),
  ])
  let whole = knowledge.bundles()[2]
  let server_doc = whole
    .document(@okf.BundlePath("/components/server.md"))
    .unwrap()
  let req_doc = whole
    .document(@okf.BundlePath("/requirements/2026-12-09.md"))
    .unwrap()
  assert_eq(
    @product.resolve_enclosing_product(whole, server_doc),
    Some(@okf.DocKey::{
      bundle: whole.label(),
      path: @okf.BundlePath("/product.md"),
    }),
  )
  assert_eq(
    @product.resolve_enclosing_product(whole, req_doc),
    Some(@okf.DocKey::{
      bundle: whole.label(),
      path: @okf.BundlePath("/product.md"),
    }),
  )
  let sub = knowledge.bundles()[0]
  let ledger_doc = sub
    .document(@okf.BundlePath("/billing/ledger/component.md"))
    .unwrap()
  let ledger_req = sub
    .document(@okf.BundlePath("/billing/ledger/reqs/v1.md"))
    .unwrap()
  assert_eq(
    @product.resolve_enclosing_product(sub, ledger_doc),
    Some(@okf.DocKey::{
      bundle: sub.label(),
      path: @okf.BundlePath("/billing/product.md"),
    }),
  )
  assert_eq(
    @product.resolve_enclosing_component(sub, ledger_req),
    Some(@okf.DocKey::{
      bundle: sub.label(),
      path: @okf.BundlePath("/billing/ledger/component.md"),
    }),
  )
  let suite_bundle = knowledge.bundles()[1]
  let word_doc = suite_bundle
    .document(@okf.BundlePath("/word/product.md"))
    .unwrap()
  assert_eq(
    @product.resolve_enclosing_suite(suite_bundle, word_doc),
    Some(@okf.DocKey::{
      bundle: suite_bundle.label(),
      path: @okf.BundlePath("/suite.md"),
    }),
  )
}

///|
test "Mixed product and component in the same folder refuse implicit ownership and charter binding" {
  let (knowledge, report) = validate_with_product([
    ("kb/mixed/index.md", root_index("Mixed")),
    ("kb/mixed/product.md", "---\ntype: Product\ntitle: Core\n---\n\n# Core\n"),
    (
      "kb/mixed/server.md", "---\ntype: Component\ntitle: Server\n---\n\n# Server\n",
    ),
    (
      "kb/mixed/req.md", "---\ntype: Requirements\ntitle: Shared Req\n---\n\n# Shared\n",
    ),
    (
      "kb/mixed/charter.md", "---\ntype: Charter\ntitle: Ambiguous Charter\n---\n\nSome charter text.\n",
    ),
  ])
  let bundle = knowledge.bundles()[0]
  let prod = bundle.document(@okf.BundlePath("/product.md")).unwrap()
  let comp = bundle.document(@okf.BundlePath("/server.md")).unwrap()
  let req = bundle.document(@okf.BundlePath("/req.md")).unwrap()
  assert_eq(@product.folder_owner_of(bundle, []), Ambiguous)
  assert_eq(@product.resolve_enclosing_product(bundle, req), None)
  assert_eq(@product.resolve_enclosing_component(bundle, req), None)
  assert_eq(@product.resolve_charter(knowledge, bundle, prod), Missing)
  assert_eq(@product.resolve_charter(knowledge, bundle, comp), Missing)
  let names = rule_names(report)
  assert_true(names.contains(("product-missing-charter", Error)))
  assert_true(names.contains(("component-missing-charter", Error)))
  assert_true(names.contains(("component-missing-product", Warning)))
}

///|
test "Portable relative and cross-bundle PathRef links resolve without warnings" {
  let (knowledge, report) = validate_with_product([
    ("kb/platform/index.md", root_index("Platform")),
    (
      "kb/platform/product.md", "---\ntype: Product\ntitle: Platform\n---\n\n## Charter\n\n### Why it exists\nCore.\n\n### Who it serves\nAll.\n\n### What it does not do\nUI.\n",
    ),
    ("kb/payments/index.md", root_index("Payments")),
    (
      "kb/payments/billing/api/component.md", "---\ntype: Component\ntitle: API\nproduct: ../../../platform/product.md\nconnections:\n  - target: ../ledger/component.md\n    relation: calls\n    protocol: gRPC\n---\n\n## Charter\n\n### Why it exists\nAPI.\n\n### Who it serves\nClients.\n\n### What it does not do\nStorage.\n",
    ),
    (
      "kb/payments/billing/ledger/component.md", "---\ntype: Component\ntitle: Ledger\nproduct: ../../../platform/product.md\n---\n\n## Charter\n\n### Why it exists\nLedger.\n\n### Who it serves\nAPI.\n\n### What it does not do\nAuth.\n",
    ),
  ])
  assert_eq(findings_of(report, Error), [])
  assert_eq(product_and_link_warnings(report), [])
  let payments = knowledge
    .bundles()
    .iter()
    .find_first(b => b.name() == "payments")
    .unwrap()
  let api = payments
    .document(@okf.BundlePath("/billing/api/component.md"))
    .unwrap()
  let resolved_ledger = @product.resolve_path_ref(
    knowledge, payments, api, "../ledger/component.md",
  )
  assert_true(resolved_ledger is Some(_))
  assert_eq(
    resolved_ledger.unwrap().1.path(),
    @okf.BundlePath("/billing/ledger/component.md"),
  )
  let resolved_platform = @product.resolve_path_ref(
    knowledge, payments, api, "../../../platform/product.md",
  )
  assert_true(resolved_platform is Some(_))
  assert_eq(resolved_platform.unwrap().0.name(), "platform")
  assert_eq(resolved_platform.unwrap().1.path(), @okf.BundlePath("/product.md"))
}

///|
test "Charter rules enforce explicit, inline, sole-sibling, broken, empty, and recommended sections" {
  let (_, report) = validate_with_product([
    ("kb/charters/index.md", root_index("Charters")),
    (
      "kb/charters/broken/product.md", "---\ntype: Product\ntitle: Broken Link\ncharter: /missing-charter.md\n---\n\n# Broken\n",
    ),
    (
      "kb/charters/sibling/product.md", "---\ntype: Product\ntitle: Sibling Owner\n---\n\n# Sibling\n",
    ),
    (
      "kb/charters/sibling/charter.md", "---\ntype: Charter\ntitle: Sibling Charter\n---\n\nConcise single paragraph.\n",
    ),
    (
      "kb/charters/empty/charter.md", "---\ntype: Charter\ntitle: Empty Charter\n---\n\n# Empty Charter\n",
    ),
    (
      "kb/charters/standalone/comp.md", "---\ntype: Component\ntitle: Standalone Comp\n---\n\n## Charter\n\n### Why it exists\nReason.\n\n### Who it serves\nUsers.\n\n### What it does not do\nNone.\n",
    ),
  ])
  // Broken charter link names target path at Error severity.
  assert_true(
    findings_of(report, Error)
    .iter()
    .any(f => {
      f.rule.to_string() == "product-missing-charter" &&
      f.message.contains("/missing-charter.md")
    }),
  )
  // Sole sibling charter passes with zero product-missing-charter errors,
  // and emits 3 Info notices for the 3 omitted recommended sections.
  assert_false(
    findings_of(report, Error)
    .iter()
    .any(f => f.subject.path_text() == Some("/sibling/product.md")),
  )
  let sibling_infos = report
    .findings()
    .iter()
    .filter(f => {
      f.rule.to_string() == "charter-recommended-section" &&
      f.severity == Info &&
      f.subject.path_text() == Some("/sibling/charter.md")
    })
    .collect()
  assert_eq(sibling_infos.length(), 3)
  // Empty standalone Charter emits charter-empty at Error.
  assert_true(
    findings_of(report, Error)
    .iter()
    .any(f => {
      f.rule.to_string() == "charter-empty" &&
      f.subject.path_text() == Some("/empty/charter.md")
    }),
  )
  // Standalone component with complete inline charter emits warning only
  // (`component-missing-product`), zero errors, zero charter advisories.
  assert_false(
    findings_of(report, Error)
    .iter()
    .any(f => f.subject.path_text() == Some("/standalone/comp.md")),
  )
  assert_true(
    findings_of(report, Warning)
    .iter()
    .any(f => {
      f.rule.to_string() == "component-missing-product" &&
      f.subject.path_text() == Some("/standalone/comp.md")
    }),
  )
  assert_false(
    report
    .findings()
    .iter()
    .any(f => {
      f.rule.to_string() == "charter-recommended-section" &&
      f.subject.path_text() == Some("/standalone/comp.md")
    }),
  )
}

///|
test "Versioning strategy, requirements dates, broken links, suite cycles, and connections" {
  let (_, report) = validate_with_product([
    ("kb/checks/index.md", root_index("Checks")),
    (
      "kb/checks/a.md", "---\ntype: Product\ntitle: A\nversioning_strategy: semver\nversion: spring-release\nsuite: /b.md\nrequirements: [/missing-req.md]\ndepends_on: [/charter.md]\nconnections:\n  - target: /missing-comp.md\n    relation: calls\n---\n\n## Charter\n\nA charter.\n",
    ),
    (
      "kb/checks/b.md", "---\ntype: Product Suite\ntitle: B\nsuite: /a.md\n---\n\n## Charter\n\nB charter.\n",
    ),
    (
      "kb/checks/charter.md", "---\ntype: Charter\ntitle: C\n---\n\nNot connectable.\n",
    ),
    (
      "kb/checks/bad-req.md", "---\ntype: Requirements\ntitle: Bad Date\ndate: Dec 2026\n---\n\n# Req\n",
    ),
    (
      "kb/checks/good-date-req.md", "---\ntype: Requirements\ntitle: Good Date\ndate: \"2026-12-09\"\n---\n\n# Req\n",
    ),
    (
      "kb/checks/good-ver-req.md", "---\ntype: Requirements\ntitle: Unconstrained Version\nversion: \"365\"\n---\n\n# Req\n",
    ),
  ])
  let warnings = product_and_link_warnings(report)
  assert_true(
    warnings
    .iter()
    .any(f => {
      f.rule.to_string() == "version-strategy-mismatch" &&
      f.message.contains("spring-release")
    }),
  )
  assert_true(
    warnings
    .iter()
    .any(f => {
      f.rule.to_string() == "product-invalid-requirement" &&
      f.message.contains("/missing-req.md")
    }),
  )
  assert_true(
    warnings
    .iter()
    .any(f => {
      f.rule.to_string() == "product-invalid-suite" &&
      f.message.contains("cycle")
    }),
  )
  assert_true(
    warnings
    .iter()
    .any(f => {
      f.rule.to_string() == "connection-invalid-target" &&
      f.message.contains("/charter.md")
    }),
  )
  assert_true(
    warnings
    .iter()
    .any(f => {
      f.rule.to_string() == "connection-invalid-target" &&
      f.message.contains("/missing-comp.md")
    }),
  )
  assert_true(
    warnings
    .iter()
    .any(f => {
      f.rule.to_string() == "requirements-invalid-date" &&
      f.subject.path_text() == Some("/bad-req.md")
    }),
  )
  assert_false(
    warnings.iter().any(f => f.subject.path_text() == Some("/good-date-req.md")),
  )
  assert_false(
    warnings.iter().any(f => f.subject.path_text() == Some("/good-ver-req.md")),
  )
}

///|
test "ProductProfile relations populate link graph backlinks for suite, charter, requirements, and connections" {
  let knowledge = make_knowledge([
    ("kb/graph/index.md", root_index("Graph")),
    (
      "kb/graph/suite.md", "---\ntype: Product Suite\ntitle: Suite\nproducts: [/word.md]\n---\n\n## Charter\n\nSuite.\n",
    ),
    (
      "kb/graph/word.md", "---\ntype: Product\ntitle: Word\n---\n\n## Charter\n\nWord.\n",
    ),
    (
      "kb/graph/web.md", "---\ntype: Component\ntitle: Web\nproduct: /word.md\nconnections:\n  - target: /server.md\n    relation: calls\n---\n\n## Charter\n\nWeb.\n",
    ),
    (
      "kb/graph/server.md", "---\ntype: Component\ntitle: Server\nproduct: /word.md\n---\n\n## Charter\n\nServer.\n",
    ),
  ])
  let profile : &@knowledge.Profile = @product.ProductProfile()
  let graph = @knowledge.build_graph(knowledge, profiles=[profile])
  let bundle = knowledge.bundles()[0]
  let word_key = @okf.DocKey::{
    bundle: bundle.label(),
    path: @okf.BundlePath("/word.md"),
  }
  let server_key = @okf.DocKey::{
    bundle: bundle.label(),
    path: @okf.BundlePath("/server.md"),
  }
  let suite_key = @okf.DocKey::{
    bundle: bundle.label(),
    path: @okf.BundlePath("/suite.md"),
  }
  let web_key = @okf.DocKey::{
    bundle: bundle.label(),
    path: @okf.BundlePath("/web.md"),
  }
  assert_true(graph.backlinks(word_key).iter().any(e => e.from == suite_key))
  assert_true(graph.backlinks(server_key).iter().any(e => e.from == web_key))
}

///|
test "is_valid_calver rejects malformed prerelease and build suffixes" {
  assert_true(@product.is_valid_calver("2026.01"))
  assert_true(@product.is_valid_calver("2026.12.3-rc.1+build.42"))
  assert_false(@product.is_valid_calver("2026.01-"))
  assert_false(@product.is_valid_calver("2026.01+"))
  assert_false(@product.is_valid_calver("2026.01+!!!"))
  assert_false(@product.is_valid_calver("2026.01-rc..1"))
}

///|
test "archived vocabulary, exclusion from active rules and containment, and invalid archive date" {
  let (knowledge, report) = validate_with_product([
    ("billing/index.md", root_index("Billing")),
    (
      "billing/product.md", "---\ntype: Product\ntitle: Billing\narchived: true\narchived_at: \"2026-12-11\"\narchived_note: Retired\n---\n\n# Billing\n",
    ),
    (
      "billing/bad-date.md", "---\ntype: Product\ntitle: BadDate\narchived: true\narchived_at: \"yesterday\"\n---\n\n# BadDate\n",
    ),
    (
      "billing/components/api.md", "---\ntype: Component\ntitle: API\nconnections:\n  - target: /product.md\n    relation: calls\n---\n\n# API\n\n## Charter\n\nHandles API requests.\n\n### Why it exists\n\nServe API traffic.\n\n### Who it serves\n\nClients.\n\n### What it does not do\n\nNo batch billing.\n",
    ),
  ])
  let rules_for = (doc_path : String) => {
    report
    .findings()
    .iter()
    .filter(f => {
      let rule = f.rule.to_string()
      rule != "concept-not-indexed" &&
      rule != "concept-missing-description" &&
      (match f.subject {
        InBundle(_, p) => p.to_string() == doc_path
        _ => false
      })
    })
    .map(f => f.rule.to_string())
    .collect()
  }
  // Archived product has no unknown-key or missing-charter findings.
  assert_eq(rules_for("/product.md"), [])
  // Archived product with bad archived_at emits product-invalid-archive-date only.
  assert_eq(rules_for("/bad-date.md"), ["product-invalid-archive-date"])
  // Active component in folder of archived product is NOT bound to archived product
  // and warns on its connection to the archived product.
  let api_rules = rules_for("/components/api.md")
  assert_true(api_rules.contains("component-missing-product"))
  assert_true(api_rules.contains("connection-invalid-target"))
  // Verify ExtractedCharter.preamble excludes subsection headings/content.
  let bundle = knowledge.bundles()[0]
  let api_doc = bundle.document(@okf.BundlePath("/components/api.md")).unwrap()
  let ch = @product.extract_inline_charter(api_doc).unwrap()
  assert_eq(ch.preamble, "Handles API requests.")
  assert_eq(ch.why_it_exists, Some("Serve API traffic."))
  assert_eq(ch.who_it_serves, Some("Clients."))
  assert_eq(ch.what_it_does_not_do, Some("No batch billing."))
}

///|
test "patch_product_document with Clear charter removes inline ## Charter and preserves neighbors" {
  let src = "---\ntype: Product\ntitle: Billing\ncharter: /old-charter.md\n---\n\n# Billing\n\n## Charter\n\nOwns invoicing.\n\n### Why it exists\n\nCollect revenue.\n\n## Architecture\n\nEvent-driven.\n"
  let patch = { ..@product.ProductDocPatch::empty(), charter: Clear, }
  let res = @product.patch_product_document(src, patch)
  assert_true(res.changed)
  assert_false(res.text.contains("charter:"))
  assert_false(res.text.contains("## Charter"))
  assert_false(res.text.contains("Owns invoicing."))
  assert_true(res.text.contains("## Architecture"))
  assert_true(res.text.contains("Event-driven."))
  let (knowledge, _) = validate_with_product([
    ("billing/index.md", root_index("Billing")),
    ("billing/product.md", res.text),
  ])
  let bundle = knowledge.bundles()[0]
  let doc = bundle.document(@okf.BundlePath("/product.md")).unwrap()
  assert_true(@product.extract_inline_charter(doc) is None)
  let resolved = @product.resolve_charter(knowledge, bundle, doc)
  assert_true(resolved is Missing)

  // Clearing ## Charter preserves a neighboring Setext-headed section byte-identically.
  let setext_src = "---\ntype: Product\ntitle: Billing\n---\n\n# Billing\n\n## Charter\n\nOwns invoicing.\n\nArchitecture\n------------\n\nEvent-driven.\n"
  let setext_res = @product.patch_product_document(setext_src, patch)
  assert_true(setext_res.changed)
  assert_eq(
    setext_res.text,
    "---\ntype: Product\ntitle: Billing\n---\n\n# Billing\n\nArchitecture\n------------\n\nEvent-driven.\n",
  )
}

///|
test "Capability documents, trial x-* adapter precedence, provenance sources isolation, and link graph" {
  let (knowledge, report) = validate_with_product([
    ("kb/mc/index.md", root_index("Mission Control")),
    (
      "kb/mc/suite.md", "---\ntype: Product Suite\ntitle: Mission Control Suite\nproducts: [/mc/product.md]\n---\n\n## Charter\n\n### Why it exists\nCoordinate work.\n\n### Who it serves\nTeams.\n\n### What it does not do\nReplace git.\n",
    ),
    (
      "kb/mc/mc/product.md", "---\ntype: Product\ntitle: Mission Control\nsuite: /suite.md\n---\n\n## Charter\n\n### Why it exists\nDesktop and web.\n\n### Who it serves\nEngineers.\n\n### What it does not do\nBuild.\n",
    ),
    (
      "kb/mc/shared/policy.md", "---\ntype: Component\ntitle: Policy engine\nproduct: /suite.md\nkind: library\nsource_paths: [pkgs/rego]\nx-source: [legacy/rego]\nsources:\n  - resource: https://example.org/spec\n---\n\n## Charter\n\n### Why it exists\nEvaluate rules.\n\n### Who it serves\nAuthors.\n\n### What it does not do\nCollect facts.\n",
    ),
    (
      "kb/mc/shared/prov-only.md", "---\ntype: Component\ntitle: Provenance Only\nproduct: /suite.md\nkind: library\nsources:\n  - resource: https://example.org/prov\n---\n\n## Charter\n\n### Why it exists\nTest provenance.\n\n### Who it serves\nTests.\n\n### What it does not do\nOwn source.\n",
    ),
    (
      "kb/mc/shared/retired.md", "---\ntype: Component\ntitle: Retired\nproduct: /suite.md\narchived: true\n---\n\n# Retired\n",
    ),
    (
      "kb/mc/capabilities/review.md", "---\ntype: Capability\ntitle: Review a change\nx-availability: available\nx-components: [/shared/policy.md]\n---\n\n# Review a change\n",
    ),
    (
      "kb/mc/capabilities/canonical.md", "---\ntype: Product Capability\ntitle: Canonical Precedence\navailability: proposed\nx-availability: available\ncomponents: [/shared/policy.md]\nx-components: [/shared/prov-only.md]\n---\n\n# Canonical Precedence\n",
    ),
    (
      "kb/mc/capabilities/broken.md", "---\ntype: Capability\ntitle: Broken\ncomponents: [/missing.md, /shared/retired.md, /mc/product.md]\n---\n\n# Broken\n",
    ),
    (
      "kb/mc/capabilities/archived.md", "---\ntype: Capability\ntitle: Old Capability\narchived: true\ncomponents: [/missing.md]\n---\n\n# Old Capability\n",
    ),
  ])
  let unknown = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "frontmatter-unknown-key")
    .collect()
  assert_eq(unknown, [])
  assert_eq(findings_of(report, Error), [])
  let cap_warnings = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "capability-invalid-component")
    .collect()
  // Only `/capabilities/broken.md` warns (3 invalid targets); archived and valid ones emit 0.
  assert_eq(cap_warnings.length(), 3)
  assert_true(
    cap_warnings
    .iter()
    .all(f => f.subject.path_text() == Some("/capabilities/broken.md")),
  )
  // Valid migrated doc with `source_paths` and OKF `sources` has zero findings.
  let policy_findings = report
    .findings()
    .iter()
    .filter(f => {
      f.subject.path_text() == Some("/shared/policy.md") &&
      f.rule.to_string() != "concept-not-indexed" &&
      f.rule.to_string() != "concept-missing-description"
    })
    .collect()
  assert_eq(policy_findings, [])

  let bundle = knowledge.bundles()[0]
  let policy_doc = bundle
    .document(@okf.BundlePath("/shared/policy.md"))
    .unwrap()
  let prov_only = bundle
    .document(@okf.BundlePath("/shared/prov-only.md"))
    .unwrap()
  let review_cap = bundle
    .document(@okf.BundlePath("/capabilities/review.md"))
    .unwrap()
  let canon_cap = bundle
    .document(@okf.BundlePath("/capabilities/canonical.md"))
    .unwrap()
  let archived_cap = bundle
    .document(@okf.BundlePath("/capabilities/archived.md"))
    .unwrap()

  // Canonical `source_paths` overrides `x-source`; OKF provenance `sources` declares zero source paths.
  assert_eq(@product.declared_source_paths(policy_doc), ["pkgs/rego"])
  assert_eq(@product.declared_source_paths(prov_only), [])
  // Trial x-* capability keys decode cleanly; canonical overrides trial x-*.
  assert_eq(@product.doc_type(review_cap), Some(Capability))
  assert_eq(@product.capability_availability(review_cap), Some(Available))
  assert_eq(@product.capability_component_refs(review_cap), [
    "/shared/policy.md",
  ])
  assert_eq(@product.doc_type(canon_cap), Some(Capability))
  assert_eq(@product.capability_availability(canon_cap), Some(Proposed))
  assert_eq(@product.capability_component_refs(canon_cap), ["/shared/policy.md"])
  assert_true(@product.is_archived(archived_cap))

  // Link graph records `capability_component` backlinks for active capabilities only.
  let profile : &@knowledge.Profile = @product.ProductProfile()
  let graph = @knowledge.build_graph(knowledge, profiles=[profile])
  let policy_key = @okf.DocKey::{
    bundle: bundle.label(),
    path: @okf.BundlePath("/shared/policy.md"),
  }
  let review_key = @okf.DocKey::{
    bundle: bundle.label(),
    path: @okf.BundlePath("/capabilities/review.md"),
  }
  let archived_key = @okf.DocKey::{
    bundle: bundle.label(),
    path: @okf.BundlePath("/capabilities/archived.md"),
  }
  assert_true(graph.backlinks(policy_key).iter().any(e => e.from == review_key))
  assert_false(
    graph.backlinks(policy_key).iter().any(e => e.from == archived_key),
  )
}

///|
test "Reserved ProductProfile keys guard availability and new fields while preserving untouched x-* keys" {
  assert_true(@product.is_reserved_product_attribute_key("availability"))
  assert_true(@product.is_reserved_product_attribute_key("components"))
  assert_true(@product.is_reserved_product_attribute_key("source_paths"))
  assert_true(@product.is_reserved_product_attribute_key("risk_policy"))
  assert_true(@product.is_reserved_product_attribute_key("risk_classification"))
  assert_false(@product.is_reserved_product_attribute_key("x-availability"))
  assert_false(@product.is_reserved_product_attribute_key("x-source"))
  let blocked = try {
    let _ = @product.validate_custom_attribute_key("availability")
    false
  } catch {
    @product.ReservedAttributeKey(_) => true
    _ => false
  }
  assert_true(blocked)
  // Patching a component preserves untouched trial x-* fields byte-for-byte.
  let src = "---\ntype: Component\ntitle: Policy engine\nx-source: [pkgs/rego]\nx-risk-classification:\n  status: proposed\n  scheme: mission-control-impact-v1\n  category: shared\n---\n\n# Policy engine\n"
  let patch = { ..@product.ProductDocPatch::empty(), owner: Set("platform"), }
  let res = @product.patch_product_document(src, patch)
  assert_true(res.changed)
  assert_true(res.text.contains("x-source: [pkgs/rego]"))
  assert_true(
    res.text.contains(
      "x-risk-classification:\n  status: proposed\n  scheme: mission-control-impact-v1\n  category: shared",
    ),
  )
}

///|
test "Exact trial suite.md and shared/policy.md policy frontmatter decodes to tier 2 Proposed" {
  let suite_md =
    #|---
    #|type: Product Suite
    #|title: Mission Control Suite
    #|description: Bring product decisions, delivery work and verification evidence together.
    #|status: draft
    #|lifecycle: active
    #|products: [/mission-control/product.md, /tools/product.md]
    #|x-risk-policy:
    #|  status: proposed
    #|  scheme: mission-control-impact-v1
    #|  minimum-assurance:
    #|    local: 1
    #|    shared: 2
    #|    critical: 3
    #|repository: https://github.com/moonrockz/mission-control
    #|---
    #|
    #|# Mission Control Suite
    #|
    #|## Charter
    #|
    #|### Why it exists
    #|Trace decisions.
    #|
    #|### Who it serves
    #|Teams.
    #|
    #|### What it does not do
    #|Host git.
    #|
  let policy_md =
    #|---
    #|type: Component
    #|title: Policy engine
    #|description: Evaluate Rego policies against supplied facts.
    #|status: draft
    #|lifecycle: active
    #|product: /suite.md
    #|kind: library
    #|repository: https://github.com/moonrockz/mission-control
    #|x-source: [pkgs/rego]
    #|x-risk-classification:
    #|  status: proposed
    #|  scheme: mission-control-impact-v1
    #|  category: shared
    #|  reason: Changes to policy evaluation can affect several products and workflows.
    #|---
    #|
    #|# Policy engine
    #|
    #|## Charter
    #|
    #|### Why it exists
    #|Evaluate rules.
    #|
    #|### Who it serves
    #|Authors.
    #|
    #|### What it does not do
    #|Collect facts.
    #|
  let (knowledge, report) = validate_with_product([
    ("kb/mission-control/index.md", root_index("Mission Control")),
    ("kb/mission-control/suite.md", suite_md),
    ("kb/mission-control/shared/policy.md", policy_md),
  ])
  assert_eq(findings_of(report, Error), [])
  let bundle = knowledge.bundles()[0]
  let suite_doc = bundle.document(@okf.BundlePath("/suite.md")).unwrap()
  let policy_doc = bundle
    .document(@okf.BundlePath("/shared/policy.md"))
    .unwrap()
  let suite_rules = @product.parse_risk_policy_rules(
    suite_doc,
    authority=SuiteAuthority("/suite.md"),
    base_selector={
      ..@product.PolicySelector::any(),
      suite: Some("/suite.md"),
    },
    id_prefix="suite",
  )
  assert_eq(suite_rules.length(), 3)
  let cls = @product.parse_risk_classification(
    policy_doc,
    authority=ComponentAuthority("/shared/policy.md"),
  ).unwrap()
  assert_eq(cls.scheme.to_string(), "mission-control-impact-v1")
  assert_eq(cls.category.to_string(), "shared")
  assert_eq(cls.status, Proposed)

  let baseline_rule : @product.PolicyRule = {
    id: "baseline:default",
    scheme: @product.SchemeId::default_scheme(),
    status: Active,
    authority: OrganizationBaseline,
    selector: @product.PolicySelector::any(),
    minimum: SeparateActors,
    obligations: [],
    requires_classification: false,
    rationale: None,
  }
  let all_rules : Array[@product.PolicyRule] = [baseline_rule]
  for r in suite_rules {
    all_rules.push(r)
  }
  let eval = @product.evaluate_policy(ReadOnlyArray::from_array(all_rules), {
    suite: Some("/suite.md"),
    product: None,
    component: Some("/shared/policy.md"),
    capability: None,
    source_paths: @product.declared_source_paths(policy_doc),
    activity: None,
    classifications: [cls],
  })
  assert_eq(eval.effective_minimum, SeparateActors)
  assert_eq(eval.proposed_minimum, Some(IndependentReview))
  assert_false(eval.unknown_classification)
  assert_eq(eval.conflicts, [])
  assert_true(
    eval.matched_rules
    .iter()
    .any(r => {
      r.status == Proposed &&
      r.minimum == IndependentReview &&
      r.authority == SuiteAuthority("/suite.md")
    }),
  )
}

///|
test "Policy evaluation catches weakening across overlapping scopes, contradictions, and missing classification" {
  let scheme = @product.SchemeId("impact-v1")
  let quorum = @product.ConditionId("quorum")
  let shared = @product.RiskCategory("shared")
  let critical = @product.RiskCategory("critical")
  let suite_rule : @product.PolicyRule = {
    id: "suite:floor",
    scheme,
    status: Active,
    authority: SuiteAuthority("/suite.md"),
    selector: { ..@product.PolicySelector::any(), suite: Some("/suite.md"), },
    minimum: IndependentReview,
    obligations: [Require(quorum)],
    requires_classification: true,
    rationale: Some("Suite baseline"),
  }
  let weak_component_rule : @product.PolicyRule = {
    id: "comp:weaken",
    scheme,
    status: Active,
    authority: ComponentAuthority("/shared/policy.md"),
    selector: {
      ..@product.PolicySelector::any(),
      component: Some("/shared/policy.md"),
    },
    minimum: SeparateActors,
    obligations: [Prohibit(quorum)],
    requires_classification: false,
    rationale: None,
  }
  // Missing classification -> MissingRequired + unknown_classification = true
  let eval_missing = @product.evaluate_policy(
    [suite_rule, weak_component_rule],
    {
      suite: Some("/suite.md"),
      product: None,
      component: Some("/shared/policy.md"),
      capability: None,
      source_paths: ["pkgs/rego"],
      activity: None,
      classifications: [],
    },
  )
  assert_eq(eval_missing.effective_minimum, IndependentReview)
  assert_true(eval_missing.unknown_classification)
  assert_true(eval_missing.classification is MissingRequired(..))
  assert_true(
    eval_missing.conflicts.iter().any(c => c is WeakeningAttempted(..)),
  )
  assert_true(
    eval_missing.conflicts.iter().any(c => c is ObligationContradiction(..)),
  )

  // Contradictory active categories for same scheme -> CategoryContradiction
  let eval_cat_conflict = @product.evaluate_policy([suite_rule], {
    suite: Some("/suite.md"),
    product: None,
    component: Some("/shared/policy.md"),
    capability: None,
    source_paths: ["pkgs/rego"],
    activity: None,
    classifications: [
      {
        scheme,
        category: shared,
        status: Active,
        reason: None,
        authority: ProductAuthority("/p.md"),
      },
      {
        scheme,
        category: critical,
        status: Active,
        reason: None,
        authority: ComponentAuthority("/shared/policy.md"),
      },
    ],
  })
  assert_false(eval_cat_conflict.unknown_classification)
  assert_true(
    eval_cat_conflict.conflicts.iter().any(c => c is CategoryContradiction(..)),
  )
}

///|
test "parse_risk_policy_rules preserves category-specific mandatory conditions for scalar, mapped, and omitted minimums" {
  let make_doc = (body : String) => {
    @okf.Document(
      @okf.BundlePath("/suite.md"),
      @okf.StorePath("demo/suite.md"),
      body,
    )
  }
  let shared_cls : @product.DeclaredRiskClassification = {
    scheme: @product.SchemeId::default_scheme(),
    category: @product.RiskCategory("shared"),
    status: Active,
    reason: None,
    authority: ComponentAuthority("/c.md"),
  }
  let local_cls : @product.DeclaredRiskClassification = {
    scheme: @product.SchemeId::default_scheme(),
    category: @product.RiskCategory("local"),
    status: Active,
    reason: None,
    authority: ComponentAuthority("/c.md"),
  }
  let quorum = @product.PolicyObligation::of_text("quorum")

  // 1. Scalar minimum + category-keyed mandatory-conditions
  let scalar_doc = make_doc(
    (
      #|---
      #|type: Product Suite
      #|title: Demo
      #|risk_policy:
      #|  minimum-assurance: 2
      #|  mandatory-conditions:
      #|    shared: [quorum]
      #|---
    ),
  )
  let scalar_rules = @product.parse_risk_policy_rules(
    scalar_doc,
    authority=SuiteAuthority("/suite.md"),
  )
  let eval_scalar_shared = @product.evaluate_policy(scalar_rules, {
    suite: None,
    product: None,
    component: None,
    capability: None,
    source_paths: [],
    activity: None,
    classifications: [shared_cls],
  })
  assert_eq(eval_scalar_shared.effective_minimum, IndependentReview)
  assert_true(eval_scalar_shared.obligations.contains(quorum))
  let eval_scalar_local = @product.evaluate_policy(scalar_rules, {
    suite: None,
    product: None,
    component: None,
    capability: None,
    source_paths: [],
    activity: None,
    classifications: [local_cls],
  })
  assert_eq(eval_scalar_local.effective_minimum, IndependentReview)
  assert_false(eval_scalar_local.obligations.contains(quorum))

  // 2. Omitted minimum + category-keyed mandatory-conditions
  let omitted_doc = make_doc(
    (
      #|---
      #|type: Product Suite
      #|title: Demo
      #|risk_policy:
      #|  mandatory-conditions:
      #|    shared: [quorum]
      #|---
    ),
  )
  let omitted_rules = @product.parse_risk_policy_rules(
    omitted_doc,
    authority=SuiteAuthority("/suite.md"),
  )
  let eval_omitted_shared = @product.evaluate_policy(omitted_rules, {
    suite: None,
    product: None,
    component: None,
    capability: None,
    source_paths: [],
    activity: None,
    classifications: [shared_cls],
  })
  assert_eq(eval_omitted_shared.effective_minimum, SeparateActors)
  assert_true(eval_omitted_shared.obligations.contains(quorum))

  // 3. Partial mapped minimum (local only) + category-keyed mandatory-conditions for shared
  let partial_map_doc = make_doc(
    (
      #|---
      #|type: Product Suite
      #|title: Demo
      #|risk_policy:
      #|  minimum-assurance:
      #|    local: 1
      #|  mandatory-conditions:
      #|    shared: [quorum]
      #|---
    ),
  )
  let partial_rules = @product.parse_risk_policy_rules(
    partial_map_doc,
    authority=SuiteAuthority("/suite.md"),
  )
  let eval_partial_shared = @product.evaluate_policy(partial_rules, {
    suite: None,
    product: None,
    component: None,
    capability: None,
    source_paths: [],
    activity: None,
    classifications: [shared_cls],
  })
  assert_true(eval_partial_shared.obligations.contains(quorum))
}

///|
test "evaluate_policy_across_targets only reports WeakeningAttempted when rules overlap on the same target" {
  let scheme = @product.SchemeId("impact-v1")
  let prod_a_tier3 : @product.PolicyRule = {
    id: "product-a:floor",
    scheme,
    status: Active,
    authority: ProductAuthority("/product-a.md"),
    selector: {
      ..@product.PolicySelector::any(),
      product: Some("/product-a.md"),
    },
    minimum: IndependentHumanApproval,
    obligations: [],
    requires_classification: false,
    rationale: Some("Product A requires tier 3"),
  }
  let comp_b_tier1 : @product.PolicyRule = {
    id: "comp-b:floor",
    scheme,
    status: Active,
    authority: ComponentAuthority("/comp-b.md"),
    selector: {
      ..@product.PolicySelector::any(),
      component: Some("/comp-b.md"),
    },
    minimum: SeparateActors,
    obligations: [],
    requires_classification: false,
    rationale: Some("Component B requires tier 1"),
  }
  let target_a : @product.PolicyTarget = {
    suite: None,
    product: Some("/product-a.md"),
    component: Some("/comp-a.md"),
    capability: Some("/cap.md"),
    source_paths: [],
    activity: None,
    classifications: [],
  }
  let target_b : @product.PolicyTarget = {
    suite: None,
    product: Some("/product-b.md"),
    component: Some("/comp-b.md"),
    capability: Some("/cap.md"),
    source_paths: [],
    activity: None,
    classifications: [],
  }
  // Product A (tier 3) applies only to target_a; Component B (tier 1) applies
  // only to target_b -> no overlap, so no WeakeningAttempted conflict.
  let disjoint = @product.evaluate_policy_across_targets(
    [prod_a_tier3, comp_b_tier1],
    [target_a, target_b],
  )
  assert_eq(disjoint.effective_minimum, IndependentHumanApproval)
  assert_eq(disjoint.conflicts, [])

  // Now add a tier-1 rule on Component A, which overlaps with Product A on target_a.
  let comp_a_weaken : @product.PolicyRule = {
    id: "comp-a:weaken",
    scheme,
    status: Active,
    authority: ComponentAuthority("/comp-a.md"),
    selector: {
      ..@product.PolicySelector::any(),
      component: Some("/comp-a.md"),
    },
    minimum: SeparateActors,
    obligations: [],
    requires_classification: false,
    rationale: None,
  }
  let overlapping = @product.evaluate_policy_across_targets(
    [prod_a_tier3, comp_b_tier1, comp_a_weaken],
    [target_a, target_b],
  )
  assert_eq(overlapping.effective_minimum, IndependentHumanApproval)
  assert_eq(overlapping.conflicts.length(), 1)
  assert_true(
    overlapping.conflicts[0] is WeakeningAttempted(rule_id="comp-a:weaken", ..),
  )
}
