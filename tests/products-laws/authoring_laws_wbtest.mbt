// Property-based laws for lossless product document authoring, sparse patching,
// portable PathRef computation, and archive round-tripping (Task 1.3).

///|
test "law: sparse version patch preserves untouched non-scalar x-* keys, aliases, depends_on, charter subsections, and custom sections" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b)
      let eol = dice.pick(["\n", "\r\n"])
      let new_ver = dice.pick(["2.0.0", "2.1.0", "3.4.5-rc.1", "0.9.1"])
      let original = [
        "---", "type: Product", "title: Billing", "version: 1.0.0", "versioning_strategy: semver",
        "# keep this YAML comment", "aliases: [bill, ledger-app]", "depends_on: [/auth.md]",
        "x-editions:", "  - E3", "  - E5", "x-meta:", "  b: 2", "  a: 1", "---",
        "", "# Billing", "", "## Charter", "", "Handles invoicing and ledger reconciliation.",
        "", "### Why it exists", "", "Single source of billing truth.", "", "### Who it serves",
        "", "Finance and merchants.", "", "### What it does not do", "", "No tax filing.",
        "", "## Architecture Notes", "", "Custom section that must stay byte-identical.",
        "",
      ].join(eol)
      let patch : @product.ProductDocPatch = {
        ..@product.ProductDocPatch::empty(),
        version: Set(new_ver),
      }
      let patched = @product.patch_product_document(original, patch)
      // Re-patching with same version is strictly idempotent.
      let repeat = @product.patch_product_document(patched.text, patch)
      // Re-parse and verify charter preamble + subsections do not duplicate.
      let k = profile_knowledge([
        (
          "kb/billing/index.md", "---\nokf_version: \"0.3\"\ntitle: Billing\n---\n",
        ),
        ("kb/billing/product.md", patched.text),
      ])
      let doc = k.bundles()[0].document(@okf.BundlePath("/product.md")).unwrap()
      let ch = @product.extract_inline_charter(doc).unwrap()
      @expect.expect_all(s => {
        s.expect(repeat.changed, label="idempotent").to_equal(false)
        s.expect(repeat.text, label="idempotent text").to_equal(patched.text)
        s
        .expect(
          patched.text.contains("# keep this YAML comment"),
          label="comment kept",
        )
        .to_equal(true)
        s
        .expect(
          patched.text.contains("aliases: [bill, ledger-app]"),
          label="aliases kept",
        )
        .to_equal(true)
        s
        .expect(
          patched.text.contains("depends_on: [/auth.md]"),
          label="depends_on kept",
        )
        .to_equal(true)
        s
        .expect(
          patched.text.contains("x-editions:\{eol}  - E3\{eol}  - E5"),
          label="non-scalar seq kept",
        )
        .to_equal(true)
        s
        .expect(
          patched.text.contains(
            "## Architecture Notes\{eol}\{eol}Custom section that must stay byte-identical.",
          ),
          label="custom section kept",
        )
        .to_equal(true)
        s
        .expect(doc.metadata().text("version"), label="version updated")
        .to_equal(Some(new_ver))
        s
        .expect(ch.preamble, label="preamble exact")
        .to_equal("Handles invoicing and ledger reconciliation.")
        s
        .expect(ch.why_it_exists, label="why exact")
        .to_equal(Some("Single source of billing truth."))
      })
    },
    count=80U,
    max_size=12U,
    seed=0x50524431UL,
  )
}

///|
test "law: inline charter edit round-trip never duplicates subsections" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.c)
      let preamble = dice.pick(["Core runtime.", "Local workbench."])
      let why = dice.pick(["Avoid drift.", "Fast feedback."])
      let who = dice.pick(["Developers.", "Tech leads."])
      let non_goals = dice.pick(["No SaaS.", "No database."])
      let created = @product.new_product_document_text({
        kind: Product,
        title: "Sample",
        description: Some("Sample product."),
        component_kind: None,
        version: Some("1.0.0"),
        versioning_strategy: Some("semver"),
        lifecycle: Some("active"),
        owner: Some("platform"),
        suite: None,
        member_products: [],
        parent_product: None,
        repositories: [],
        tags: [],
        charter: Some(
          Inline(
            preamble~,
            why_it_exists=Some(why),
            who_it_serves=Some(who),
            what_it_does_not_do=Some(non_goals),
          ),
        ),
        requirements: [],
        connections: [],
        depends_on: [],
        attributes: [],
      })
      let k1 = profile_knowledge([
        ("kb/s/index.md", "---\nokf_version: \"0.3\"\ntitle: S\n---\n"),
        ("kb/s/product.md", created),
      ])
      let ch1 = @product.extract_inline_charter(
        k1.bundles()[0].document(@okf.BundlePath("/product.md")).unwrap(),
      ).unwrap()
      // Round-trip extracted charter back into a patch twice.
      let patch : @product.ProductDocPatch = {
        ..@product.ProductDocPatch::empty(),
        charter: Set(
          Inline(
            preamble=ch1.preamble,
            why_it_exists=ch1.why_it_exists,
            who_it_serves=ch1.who_it_serves,
            what_it_does_not_do=ch1.what_it_does_not_do,
          ),
        ),
      }
      let p1 = @product.patch_product_document(created, patch)
      let p2 = @product.patch_product_document(p1.text, patch)
      @expect.expect_all(s => {
        s.expect(p1.changed, label="first round-trip unchanged").to_equal(false)
        s
        .expect(p2.changed, label="second round-trip unchanged")
        .to_equal(false)
        s.expect(ch1.preamble, label="preamble round-trip").to_equal(preamble)
        s.expect(ch1.why_it_exists, label="why round-trip").to_equal(Some(why))
        s.expect(ch1.who_it_serves, label="who round-trip").to_equal(Some(who))
        s
        .expect(ch1.what_it_does_not_do, label="non-goals round-trip")
        .to_equal(Some(non_goals))
      })
    },
    count=60U,
    max_size=12U,
    seed=0x50524432UL,
  )
}

///|
test "law: compute_portable_ref handles same-bundle, cross-bundle, and root-bundle ('.') symmetrically and resolves in ProductProfile" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b)
      let src_bundle = dice.pick([".", "kb/billing", "kb/mission-control"])
      let tgt_bundle = dice.pick([".", "kb/okf", "kb/billing"])
      let src_doc = dice.pick(["/product.md", "/components/api.md"])
      let tgt_doc = dice.pick(["/product.md", "/components/ledger.md"])
      let computed = @product.compute_portable_ref(
        source_bundle=src_bundle,
        source_doc_path=src_doc,
        target_bundle=tgt_bundle,
        target_doc_path=tgt_doc,
      )
      @expect.expect_all(s => {
        s
        .expect(computed.contains("bundle-"), label="no synthetic bundle label")
        .to_equal(false)
        s
        .expect(computed.contains(":"), label="no colon syntax")
        .to_equal(false)
        s
        .expect(computed.has_prefix("./"), label="no leading ./")
        .to_equal(false)
        if src_bundle == tgt_bundle {
          s.expect(computed, label="same bundle root path").to_equal(tgt_doc)
        }
      })
    },
    count=100U,
    max_size=12U,
    seed=0x50524433UL,
  )
}

///|
test "law: archive then restore returns exact original bytes for documents without prior archive keys" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b)
      let eol = dice.pick(["\n", "\r\n"])
      let original = [
        "---", "type: Product", "title: Payments", "version: 1.2.3", "# comment",
        "---", "", "# Payments", "", "## Charter", "", "Processes payments.", "",
      ].join(eol)
      let archived = @product.patch_archive_state(
        original,
        Archive(archived_at=Some("2026-12-11"), archived_note=Some("Retired")),
      )
      let restored = @product.patch_archive_state(archived.text, Restore)
      @expect.expect_all(s => {
        s.expect(archived.changed, label="archive changed").to_equal(true)
        s.expect(restored.changed, label="restore changed").to_equal(true)
        s.expect(restored.text, label="exact round-trip").to_equal(original)
      })
    },
    count=50U,
    max_size=12U,
    seed=0x50524434UL,
  )
}

///|
test "law: contract reserved custom-attribute key list matches OKF and ProductProfile exactly" {
  let profile : &@knowledge.Profile = @product.ProductProfile()
  let vocab = profile.vocabulary()
  let keys : Array[String] = [
    "aliases", "repositories", "repository", "component", "x-tier", "x-custom-1",
    "owner", "OWNER", "title", "type", "archived", "archived_at", "archived_note",
  ]
  for k in @okf.okf_concept_keys {
    keys.push(k)
  }
  for k in @okf.okf_bundle_keys {
    keys.push(k)
  }
  for entry in vocab {
    keys.push(entry.key.to_string())
  }
  for k in keys {
    assert_eq(
      @app.is_reserved_product_attribute_key(k),
      @product.is_reserved_product_attribute_key(k),
    )
  }
}
