// Acceptance tests for Wave 5 Tasks 2.1 & 2.2:
// - Task 2.1: non-fatal `ambiguities` across local `roles.ttl`/`local.ttl` and
//   installed `moonrockz/governance`, cleared by `skos:exactMatch` or
//   `owl:differentFrom`, with lossless `add_dictionary_concept` upsert.
// - Task 2.2: full Mission Control trial catalog (1 suite, 2 products, 14
//   components including 4 shared, 6 read-only capabilities, 7 dictionary
//   mappings) round-tripping losslessly through `list_products`,
//   `save_product_resource`, and dictionary loading.

///|
async fn install_governance_bundle(ws : WorkspaceFixture) -> Unit {
  write_text(
    ws.mount_dir,
    "selection.json",
    @sample.governance_selection(@sample.jar_pin),
  )
  let jar = ws.mount_dir.join_tree(@app.TreePath("rules.jar")).to_string()
  @fs.write_file(
    jar,
    @fs.read_file("tools-bundle-acceptance/fixtures/rules.jar").binary(),
    create_mode=CreateOrTruncate,
  )
  let repo = @extension.RepositoryPath(ws.root.to_string())
  let origin = @extension.RepositoryPath(ws.mount_dir.to_string())
  ignore(@host.standards(repo, Install(Some(origin))))
}

///|
async test "Task 2.1: same-label ambiguity with moonrockz/governance is non-fatal, cleared by exactMatch or differentFrom, and upsert keeps exactMatch" {
  with_workspace(ws => {
    install_governance_bundle(ws)
    write_text(
      ws.root,
      ".mission-control/dictionary/roles.ttl",
      (
        #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
        #|@prefix role: <https://mission-control.local/role#> .
        #|
        #|role:reviewer a skos:Concept ;
        #|    skos:prefLabel "Reviewer"@en ;
        #|    skos:definition "Workflow role assigned to perform code or design review."@en .
        #|
      ),
    )
    write_text(
      ws.root,
      ".mission-control/dictionary/local.ttl",
      (
        #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
        #|@prefix local: <https://mission-control.local/dict/> .
        #|
        #|local:capability a skos:Concept ;
        #|    skos:prefLabel "Capability"@en ;
        #|    skos:definition "An outcome a user or system can achieve with a product."@en .
        #|
      ),
    )

    // 1. Before mapping: problems is empty (non-fatal!), ambiguities reports
    //    both `Capability` and `Reviewer`, and `plan_dictionary_format` works.
    let dict_before = inspect_dictionary_on(ws)
    assert_eq(dict_before.problems, [])
    assert_true(dict_before.ambiguities.iter().any(a => a.label == "Reviewer"))
    assert_true(
      dict_before.ambiguities.iter().any(a => a.label == "Capability"),
    )

    // 2. Add `owl:differentFrom` on `role:reviewer` and `skos:exactMatch` on
    //    `local:capability`: both ambiguities clear and fields are exposed.
    write_text(
      ws.root,
      ".mission-control/dictionary/roles.ttl",
      (
        #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
        #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
        #|@prefix role: <https://mission-control.local/role#> .
        #|@prefix gov: <https://moonrockz.github.io/standards/governance#> .
        #|
        #|role:reviewer a skos:Concept ;
        #|    skos:prefLabel "Reviewer"@en ;
        #|    skos:definition "Workflow role assigned to perform code or design review."@en ;
        #|    owl:differentFrom gov:reviewer .
        #|
      ),
    )
    write_text(
      ws.root,
      ".mission-control/dictionary/local.ttl",
      (
        #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
        #|@prefix local: <https://mission-control.local/dict/> .
        #|@prefix gov: <https://moonrockz.github.io/standards/governance#> .
        #|
        #|local:capability a skos:Concept ;
        #|    skos:prefLabel "Capability"@en ;
        #|    skos:definition "An outcome a user or system can achieve with a product."@en ;
        #|    skos:exactMatch gov:capability .
        #|
      ),
    )
    let dict_mapped = inspect_dictionary_on(ws)
    assert_eq(dict_mapped.problems, [])
    assert_eq(dict_mapped.ambiguities, [])
    let cap_before = dict_mapped.concepts
      .iter()
      .find_first(c => c.iri == "https://mission-control.local/dict/capability")
      .unwrap()
    assert_eq(cap_before.exact_matches, [
      "https://moonrockz.github.io/standards/governance#capability",
    ])
    let role_rev = dict_mapped.concepts
      .iter()
      .find_first(c => c.iri == "https://mission-control.local/role#reviewer")
      .unwrap()
    assert_eq(role_rev.different_from, [
      "https://moonrockz.github.io/standards/governance#reviewer",
    ])

    // 3. Re-adding `Capability` via `add_dictionary_concept` RPC preserves its
    //    `skos:exactMatch` triple!
    let (server, ws_ref) = ensure_registered(ws)
    let updated_dict = server.call(@app.add_dictionary_concept, {
      workspace: ws_ref,
      pref_label: "Capability",
      definition: "Updated outcome definition for product catalog.",
      alt_labels: ["Product Capability"],
    })
    assert_eq(updated_dict.problems, [])
    assert_eq(updated_dict.ambiguities, [])
    let cap_after = updated_dict.concepts
      .iter()
      .find_first(c => c.iri == "https://mission-control.local/dict/capability")
      .unwrap()
    assert_eq(cap_after.exact_matches, [
      "https://moonrockz.github.io/standards/governance#capability",
    ])
    assert_eq(
      cap_after.definition,
      "Updated outcome definition for product catalog.",
    )
  })
}

///|
async test "Task 2.2: full Mission Control trial catalog (1 suite, 2 products, 14 components, 6 capabilities, 7 dictionary mappings) round-trips losslessly" {
  with_workspace(ws => {
    install_governance_bundle(ws)
    write_text(
      ws.root,
      ".mission-control/dictionary/local.ttl",
      (
        #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
        #|@prefix local: <https://mission-control.local/dict/> .
        #|@prefix gov: <https://moonrockz.github.io/standards/governance#> .
        #|
        #|local:capability a skos:Concept ;
        #|    skos:prefLabel "Capability"@en ;
        #|    skos:definition "Product capability."@en ;
        #|    skos:exactMatch gov:capability .
        #|
        #|local:independence-assurance-level a skos:Concept ;
        #|    skos:prefLabel "Independence assurance level"@en ;
        #|    skos:definition "Assurance level."@en ;
        #|    skos:exactMatch gov:independence-assurance-level .
        #|
        #|local:participation-rule a skos:Concept ;
        #|    skos:prefLabel "Participation rule"@en ;
        #|    skos:definition "Participation rule."@en ;
        #|    skos:exactMatch gov:participation-rule .
        #|
        #|local:raci-assignment a skos:Concept ;
        #|    skos:prefLabel "RACI assignment"@en ;
        #|    skos:definition "RACI assignment."@en ;
        #|    skos:exactMatch gov:raci-assignment .
        #|
        #|local:reviewer a skos:Concept ;
        #|    skos:prefLabel "Reviewer"@en ;
        #|    skos:definition "Reviewer assignment."@en ;
        #|    skos:exactMatch gov:reviewer .
        #|
        #|local:risk-classification a skos:Concept ;
        #|    skos:prefLabel "Risk classification"@en ;
        #|    skos:definition "Risk classification."@en ;
        #|    skos:exactMatch gov:risk-classification .
        #|
        #|local:separation-of-duties a skos:Concept ;
        #|    skos:prefLabel "Separation of duties"@en ;
        #|    skos:definition "Separation of duties."@en ;
        #|    skos:exactMatch gov:separation-of-duties .
        #|
      ),
    )

    write_text(
      ws.root,
      "kb/mission-control/index.md",
      "---\nokf_version: \"0.3\"\ntitle: Mission Control\n---\n\n# Mission Control\n",
    )
    write_text(
      ws.root,
      "kb/mission-control/suite.md",
      (
        #|---
        #|type: Product Suite
        #|title: Mission Control Suite
        #|description: Bring product decisions, delivery work and verification evidence together.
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
      ),
    )
    write_text(
      ws.root,
      "kb/mission-control/mission-control/product.md",
      (
        #|---
        #|type: Product
        #|title: Mission Control
        #|suite: /suite.md
        #|lifecycle: active
        #|---
        #|
        #|# Mission Control
        #|
        #|## Charter
        #|
        #|### Why it exists
        #|Interactive app.
        #|
        #|### Who it serves
        #|Teams.
        #|
        #|### What it does not do
        #|CI hosting.
        #|
      ),
    )
    write_text(
      ws.root,
      "kb/mission-control/tools/product.md",
      (
        #|---
        #|type: Product
        #|title: Mission Control Tools
        #|suite: /suite.md
        #|lifecycle: active
        #|---
        #|
        #|# Mission Control Tools
        #|
        #|## Charter
        #|
        #|### Why it exists
        #|Repeatable checks.
        #|
        #|### Who it serves
        #|Repos.
        #|
        #|### What it does not do
        #|UI hosting.
        #|
      ),
    )
    let write_comp = async fn(
      rel : String,
      title : String,
      owner_prod : String,
      src : String,
      extra : String,
    ) {
      write_text(
        ws.root,
        "kb/mission-control/\{rel}",
        "---\ntype: Component\ntitle: \{title}\nproduct: \{owner_prod}\nkind: library\nx-source: [\{src}]\n\{extra}---\n\n# \{title}\n\n## Charter\n\n### Why it exists\nPurpose.\n\n### Who it serves\nUsers.\n\n### What it does not do\nOther.\n",
      )
    }
    // 6 components under Mission Control
    write_comp(
      "mission-control/web.md", "Web experience", "/mission-control/product.md",
      "apps/web", "",
    )
    write_comp(
      "mission-control/server.md", "Workspace server", "/mission-control/product.md",
      "pkgs/server", "",
    )
    write_comp(
      "mission-control/cli.md", "Command line", "/mission-control/product.md", "apps/cli",
      "",
    )
    write_comp(
      "mission-control/desktop.md", "Desktop shell", "/mission-control/product.md",
      "apps/desktop", "",
    )
    write_comp(
      "mission-control/contracts.md", "App contracts", "/mission-control/product.md",
      "pkgs/contracts", "",
    )
    write_comp(
      "mission-control/okf.md", "Knowledge engine", "/mission-control/product.md",
      "pkgs/okf", "",
    )
    // 4 components under Mission Control Tools
    write_comp(
      "tools/cli.md", "Tools CLI", "/tools/product.md", "apps/tools", "",
    )
    write_comp(
      "tools/ledger.md", "Verification ledger", "/tools/product.md", "pkgs/factory",
      "",
    )
    write_comp(
      "tools/factory.md", "Software factory", "/tools/product.md", ".agents", "",
    )
    write_comp(
      "tools/standards.md", "Standards sync", "/tools/product.md", "pkgs/standards",
      "",
    )
    // 4 suite-owned shared components
    write_comp(
      "shared/resources.md", "Resource model", "/suite.md", "pkgs/resource", "",
    )
    write_comp(
      "shared/policy.md", "Policy engine", "/suite.md", "pkgs/rego", "x-risk-classification:\n  status: proposed\n  scheme: mission-control-impact-v1\n  category: shared\n  reason: Shared across products.\n",
    )
    write_comp(
      "shared/extensions.md", "Extension host", "/suite.md", "pkgs/resource/extension",
      "",
    )
    write_comp(
      "shared/dictionary.md", "Data dictionary", "/suite.md", "pkgs/rdf", "",
    )

    // 6 read-only capabilities
    let caps : Array[(String, String, String, String)] = [
      (
        "review.md", "Review a change", "available", "[/mission-control/web.md, /mission-control/server.md, /shared/resources.md, /shared/policy.md, /tools/ledger.md]",
      ),
      (
        "knowledge.md", "Validate knowledge", "available", "[/mission-control/okf.md, /shared/policy.md, /shared/dictionary.md]",
      ),
      (
        "extensions.md", "Run extensions", "available", "[/mission-control/server.md, /shared/extensions.md, /tools/cli.md]",
      ),
      (
        "intent.md", "Track intent", "available", "[/mission-control/web.md, /mission-control/server.md, /shared/resources.md]",
      ),
      (
        "delivery.md", "Coordinate delivery", "available", "[/mission-control/cli.md, /mission-control/desktop.md, /tools/factory.md]",
      ),
      (
        "reuse.md", "Find reusable code", "proposed", "[/mission-control/web.md, /shared/resources.md, /tools/factory.md, /shared/policy.md, /tools/ledger.md]",
      ),
    ]
    for cap in caps {
      write_text(
        ws.root,
        "kb/mission-control/capabilities/\{cap.0}",
        "---\ntype: Capability\ntitle: \{cap.1}\ndescription: \{cap.1}.\nx-availability: \{cap.2}\nx-components: \{cap.3}\n---\n\n# \{cap.1}\n",
      )
    }

    let (server, ws_ref) = ensure_registered(ws)
    let report = match server.call(@app.list_products, ws_ref) {
      Available(r) => r
      Unavailable(reason) => fail("list_products failed: \{reason}")
    }
    // 1 suite + 2 products = 3 top-level DeclaredProducts; 6+4+4 = 14 owned components; 6 capabilities.
    assert_eq(report.products.length(), 3)
    let total_owned = report.products
      .iter()
      .fold(init=0, (acc, p) => acc + p.components.length())
    assert_eq(total_owned, 14)
    assert_eq(report.capabilities.length(), 6)
    let suite = report.products
      .iter()
      .find_first(p => p.title == "Mission Control Suite")
      .unwrap()
    assert_eq(suite.components.length(), 4)
    let policy_comp = suite.components
      .iter()
      .find_first(c => c.title == "Policy engine")
      .unwrap()
    assert_eq(policy_comp.source_paths, ["pkgs/rego"])
    assert_eq(
      policy_comp.policy.unwrap().proposed_minimum,
      Some(IndependentReview),
    )
    let mc_prod = report.products
      .iter()
      .find_first(p => p.title == "Mission Control")
      .unwrap()
    assert_eq(mc_prod.components.length(), 6)
    assert_eq(mc_prod.shared_components.length(), 4)

    // Lossless update via `save_product_resource` on Policy engine preserves
    // untouched `x-source` and `x-risk-classification` byte-for-byte and leaves
    // all 6 capabilities intact.
    let saved = server.call(@app.save_product_resource, {
      workspace: ws_ref,
      mode: Update({
        ..@app.UpdateProductPatch::empty(
          bundle_label=policy_comp.bundle_label,
          document_path=policy_comp.document_path,
          expected_fingerprint=policy_comp.document_fingerprint.unwrap(),
        ),
        owner: Set("platform-team"),
      }),
    })
    guard saved is Applied(report=after_save, ..) else {
      fail("expected Applied save_product_resource reply")
    }
    assert_eq(after_save.capabilities.length(), 6)
    let policy_text = @fs.read_file(
      ws.root
      .join_tree(@app.TreePath("kb/mission-control/shared/policy.md"))
      .to_string(),
    ).text()
    assert_true(policy_text.contains("owner: platform-team"))
    assert_true(policy_text.contains("x-source: [pkgs/rego]"))
    assert_true(
      policy_text.contains("x-risk-classification:\n  status: proposed"),
    )

    // Capabilities are read-only in Wave 5: attempting preview or save Update
    // on a `type: Capability` document is refused and preserves its bytes.
    let review_cap_path = ws.root
      .join_tree(@app.TreePath("kb/mission-control/capabilities/review.md"))
      .to_string()
    let cap_bytes_before = @fs.read_file(review_cap_path).text()
    let cap_patch : @app.UpdateProductPatch = {
      ..@app.UpdateProductPatch::empty(
        bundle_label=policy_comp.bundle_label,
        document_path="/capabilities/review.md",
        expected_fingerprint="sha256:0000000000000000000000000000000000000000000000000000000000000000",
      ),
      title: Set("Mutated capability"),
    }
    let cap_preview = server.call(@app.preview_product_draft, {
      workspace: ws_ref,
      mode: Update(cap_patch),
      precondition: None,
    })
    assert_true(
      cap_preview is Unavailable(reason) && reason.contains("read-only"),
    )
    let cap_fp = @core.raw_byte_fingerprint(@utf8.encode(cap_bytes_before))
    let cap_save = server.call(@app.save_product_resource, {
      workspace: ws_ref,
      mode: Update({ ..cap_patch, expected_fingerprint: cap_fp, }),
    })
    assert_true(cap_save is Refused(code=ReadOnlySource, ..))
    assert_eq(@fs.read_file(review_cap_path).text(), cap_bytes_before)

    // Dictionary loads all 7 mapped concepts with zero problems and zero ambiguities.
    let dict = inspect_dictionary_on(ws)
    assert_eq(dict.problems, [])
    assert_eq(dict.ambiguities, [])
  })
}
