// End-to-end acceptance tests for Wave 5 Task 1.3:
// - Single-owner components + separate `shared_components` references
// - Cascade archive of a member product leaves suite-owned shared components active
// - Multi-product repositories, multi-repository products, standalone libraries
// - Catalog-free workspace baseline policy via `[policy.baseline]`
// - Active and archived capabilities + component custom attributes & `source_paths`

///|
async test "cascade archive of member product leaves suite-owned shared component active and projects capabilities" {
  with_workspace(ws => {
    write_text(
      ws.root,
      "kb/demo/index.md",
      "---\nokf_version: \"0.3\"\ntitle: Demo\n---\n\n# Demo\n",
    )
    write_text(
      ws.root,
      "kb/demo/suite.md",
      (
        #|---
        #|type: Product Suite
        #|title: Demo Suite
        #|products: [/alpha/product.md, /beta/product.md]
        #|x-risk-policy:
        #|  status: proposed
        #|  scheme: demo-impact-v1
        #|  minimum-assurance:
        #|    local: 1
        #|    shared: 2
        #|    critical: 3
        #|---
        #|
        #|# Demo Suite
        #|
        #|## Charter
        #|
        #|Suite charter.
        #|
      ),
    )
    write_text(
      ws.root,
      "kb/demo/alpha/product.md",
      (
        #|---
        #|type: Product
        #|title: Alpha
        #|suite: /suite.md
        #|repository:
        #|  - https://github.com/org/alpha-web
        #|  - https://github.com/org/alpha-api
        #|source_paths: [apps/alpha]
        #|---
        #|
        #|# Alpha
        #|
        #|## Charter
        #|
        #|Alpha charter.
        #|
      ),
    )
    write_text(
      ws.root,
      "kb/demo/alpha/ui.md",
      (
        #|---
        #|type: Component
        #|title: Alpha UI
        #|product: /alpha/product.md
        #|kind: ui
        #|source_paths: [apps/alpha/ui]
        #|x-owner-team: frontend
        #|---
        #|
        #|# Alpha UI
        #|
        #|## Charter
        #|
        #|UI charter.
        #|
      ),
    )
    write_text(
      ws.root,
      "kb/demo/beta/product.md",
      (
        #|---
        #|type: Product
        #|title: Beta
        #|suite: /suite.md
        #|repository: https://github.com/org/alpha-web
        #|---
        #|
        #|# Beta
        #|
        #|## Charter
        #|
        #|Beta charter.
        #|
      ),
    )
    write_text(
      ws.root,
      "kb/demo/shared/policy.md",
      (
        #|---
        #|type: Component
        #|title: Policy Engine
        #|product: /suite.md
        #|kind: library
        #|x-source: [pkgs/rego]
        #|x-risk-classification:
        #|  status: proposed
        #|  scheme: demo-impact-v1
        #|  category: shared
        #|  reason: Shared across Alpha and Beta.
        #|---
        #|
        #|# Policy Engine
        #|
        #|## Charter
        #|
        #|Policy engine charter.
        #|
      ),
    )
    write_text(
      ws.root,
      "kb/standalone/index.md",
      "---\nokf_version: \"0.3\"\ntitle: Standalone\n---\n\n# Standalone\n",
    )
    write_text(
      ws.root,
      "kb/standalone/lib.md",
      (
        #|---
        #|type: Component
        #|title: Standalone Util
        #|kind: library
        #|source_paths: [pkgs/util]
        #|---
        #|
        #|# Standalone Util
        #|
        #|## Charter
        #|
        #|Utility library.
        #|
      ),
    )
    write_text(
      ws.root,
      "kb/demo/capabilities/review.md",
      (
        #|---
        #|type: Capability
        #|title: Review a change
        #|description: Trace change evidence.
        #|x-availability: available
        #|x-components: [/alpha/ui.md, /shared/policy.md]
        #|---
        #|
        #|# Review a change
        #|
      ),
    )
    write_text(
      ws.root,
      "kb/demo/capabilities/old.md",
      (
        #|---
        #|type: Capability
        #|title: Legacy Flow
        #|archived: true
        #|archived_at: "2026-12-01"
        #|---
        #|
        #|# Legacy Flow
        #|
      ),
    )

    let (server, ws_ref) = ensure_registered(ws)
    let report = match server.call(@app.list_products, ws_ref) {
      Available(r) => r
      Unavailable(reason) => fail("list_products failed: \{reason}")
    }
    // Single-owner invariant: Policy Engine appears ONLY under Demo Suite.components,
    // and in Alpha.shared_components (never in Alpha.components).
    let suite = report.products
      .iter()
      .find_first(p => p.title == "Demo Suite")
      .unwrap()
    let alpha = report.products
      .iter()
      .find_first(p => p.title == "Alpha")
      .unwrap()
    assert_eq(suite.components.length(), 1)
    assert_eq(suite.components[0].title, "Policy Engine")
    assert_eq(suite.components[0].source_paths, ["pkgs/rego"])
    assert_eq(
      suite.components[0].policy.unwrap().proposed_minimum,
      Some(IndependentReview),
    )
    assert_eq(alpha.components.length(), 1)
    assert_eq(alpha.components[0].title, "Alpha UI")
    assert_eq(alpha.components[0].source_paths, ["apps/alpha/ui"])
    assert_true(
      alpha.components[0].attributes
      .iter()
      .any(a => a.key == "x-owner-team" && a.value == "frontend"),
    )
    assert_eq(alpha.repositories.length(), 2)
    assert_eq(alpha.shared_components.length(), 1)
    assert_eq(alpha.shared_components[0].title, "Policy Engine")
    assert_eq(report.standalone_components.length(), 1)
    assert_eq(report.standalone_components[0].title, "Standalone Util")

    // Active and archived capabilities projected separately.
    assert_eq(report.capabilities.length(), 1)
    assert_eq(report.capabilities[0].title, "Review a change")
    assert_eq(report.capabilities[0].availability, Some(Available))
    assert_eq(report.capabilities[0].components.length(), 2)
    assert_eq(report.capabilities[0].source_paths, [
      "apps/alpha/ui", "pkgs/rego",
    ])
    assert_eq(
      report.capabilities[0].policy.unwrap().proposed_minimum,
      Some(IndependentReview),
    )
    assert_eq(report.archived_capabilities.length(), 1)
    assert_eq(report.archived_capabilities[0].title, "Legacy Flow")

    // Cascade archive Alpha on disk: Alpha and Alpha UI archive, while Policy
    // Engine remains active under Demo Suite!
    let alpha_desc = @core.active_descendants_of(
      report,
      alpha.bundle_label,
      alpha.document_path,
    )
    assert_eq(alpha_desc.length(), 1)
    assert_eq(alpha_desc[0].title, "Alpha UI")
    let archived = server.call(@app.archive_product_resource, {
      workspace: ws_ref,
      bundle_label: alpha.bundle_label,
      document_path: alpha.document_path,
      expected_fingerprint: alpha.document_fingerprint.unwrap(),
      note: Some("Retired Alpha"),
      children: Cascade(expected_children=alpha_desc),
    })
    guard archived is Applied(report=after_report, ..) else {
      fail("expected Applied archive reply, got \{@debug.to_string(archived)}")
    }
    let suite_after = after_report.products
      .iter()
      .find_first(p => p.title == "Demo Suite")
      .unwrap()
    assert_eq(suite_after.components.length(), 1)
    assert_eq(suite_after.components[0].title, "Policy Engine")
    assert_false(
      after_report.archived_components
      .iter()
      .any(c => c.title == "Policy Engine"),
    )
    assert_true(
      after_report.archived_components.iter().any(c => c.title == "Alpha UI"),
    )
  })
}

///|
async test "catalog-free workspace still evaluates configured [policy.baseline]" {
  with_workspace(ws => {
    write_text(
      ws.root,
      "mission-control.toml",
      (
        #|[policy.baseline]
        #|scheme = "org-default"
        #|minimum_assurance = "independent-review"
        #|mandatory_conditions = ["quorum"]
        #|
      ),
    )
    let report = match inspect_products_on(ws) {
      Available(r) => r
      Unavailable(reason) => fail("inspect_products_on failed: \{reason}")
    }
    assert_eq(report.products, [])
    assert_eq(report.standalone_components, [])
    assert_eq(report.capabilities, [])
    let baseline = report.baseline_policy.unwrap()
    assert_eq(baseline.effective_minimum, IndependentReview)
    assert_eq(baseline.obligations, [Require("quorum")])
  })
}
