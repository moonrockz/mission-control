// Unit tests for built-in OKF `ProductProfile` covering every scenario of
// `openspec/changes/add-product-vocabulary-and-products-view/specs/okf/product/spec.md`.

///|
fn make_knowledge(files : Array[(String, String)]) -> @okf.Knowledge raise {
  let set = @okf.DocumentSet::of_texts(files)
  let profile : &@okf.Profile = @product.ProductProfile()
  @okf.discover(set, profiles=[profile])
}

///|
fn validate_with_product(
  files : Array[(String, String)],
) -> (@okf.Knowledge, @okf.Report) raise {
  let knowledge = make_knowledge(files)
  let profile : &@okf.Profile = @product.ProductProfile()
  let report = @okf.validate(
    knowledge,
    [@okf.okf_v03_conformance(), @okf.advisory()],
    @okf.FixedClock::at("2026-12-09"),
    profiles=[profile],
  )
  (knowledge, report)
}

///|
fn findings_of(
  report : @okf.Report,
  severity : @okf.Severity,
) -> Array[@okf.Finding] {
  report.findings().iter().filter(f => f.severity == severity).collect()
}

///|
fn root_index(title : String) -> String {
  "---\nokf_version: \"0.3\"\ntitle: \{title}\n---\n\n# \{title}\n"
}

///|
fn rule_names(report : @okf.Report) -> Array[(String, @okf.Severity)] {
  report.findings().iter().map(f => (f.rule.to_string(), f.severity)).collect()
}

///|
fn product_and_link_warnings(report : @okf.Report) -> Array[@okf.Finding] {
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
  let profile : &@okf.Profile = @product.ProductProfile()
  let graph = @okf.Graph::build(knowledge, profiles=[profile])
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
