// Unit tests for Group 1 contracts: `DictionaryGraphOrigin`, dictionary UI
// config, and `list_products` wire types and comparators.

///|
test "DictionaryGraphOrigin round-trips and legacy JSON infers origin from graph id" {
  let origins : Array[@app.DictionaryGraphOrigin] = [
    Local,
    Mount,
    Bundle,
    Intrinsic,
  ]
  for origin in origins {
    let decoded : @app.DictionaryGraphOrigin = @json.from_json(origin.to_json())
    assert_eq(decoded, origin)
  }
  let raw_intrinsic =
    #|{"id":"urn:mc:dict:intrinsic","name":"Intrinsic","access":"ReadOnly","origin_path":"intrinsic","concept_count":8}
  let legacy_intrinsic : @app.WireDictionaryGraph = @json.from_json(
    @json.parse(raw_intrinsic),
  )
  assert_eq(legacy_intrinsic.origin, Intrinsic)
  let raw_local =
    #|{"id":"urn:mc:dict:local","name":"Local","access":"ReadWrite","origin_path":".mission-control/dictionary","concept_count":0}
  let legacy_local : @app.WireDictionaryGraph = @json.from_json(
    @json.parse(raw_local),
  )
  assert_eq(legacy_local.origin, Local)
  let raw_mount =
    #|{"id":"urn:mc:dict:mount:org","name":"org","access":"ReadOnly","origin_path":"/org","concept_count":1}
  let legacy_mount : @app.WireDictionaryGraph = @json.from_json(
    @json.parse(raw_mount),
  )
  assert_eq(legacy_mount.origin, Mount)
  let raw_bundle =
    #|{"id":"urn:mc:src:kb-1","name":"kb/finance","access":"ReadOnly","origin_path":"kb/finance","concept_count":1}
  let legacy_bundle : @app.WireDictionaryGraph = @json.from_json(
    @json.parse(raw_bundle),
  )
  assert_eq(legacy_bundle.origin, Bundle)
}

///|
test "SaveUiConfigRequest supports dictionary-only save and rejects empty save" {
  let dict_only : @app.SaveUiConfigRequest = {
    workspace: None,
    scope: User,
    nav_panel: None,
    panels: None,
    dictionary: Some({ show_intrinsic: Some(true), }),
  }
  let json_text = dict_only.to_json().stringify()
  assert_false(json_text.contains("nav_panel"))
  assert_false(json_text.contains("panels"))
  let decoded : @app.SaveUiConfigRequest = @json.from_json(
    @json.parse(json_text),
  )
  assert_eq(decoded, dict_only)
  let raw_empty =
    #|{"scope":"User"}
  let empty_ok : Bool = try {
    let _ : @app.SaveUiConfigRequest = @json.from_json(@json.parse(raw_empty))
    true
  } catch {
    _ => false
  }
  assert_false(empty_ok)
  let raw_legacy_ui =
    #|{"nav_panel":"LeftNav","source_kind":"Default","scopes":[],"problems":[]}
  let legacy_ui : @app.WorkspaceUiConfig = @json.from_json(
    @json.parse(raw_legacy_ui),
  )
  assert_eq(legacy_ui.dictionary, { show_intrinsic: false, })
  assert_eq(legacy_ui.dictionary_source_kind, Default)
  assert_eq(legacy_ui.dictionary_source_origin, None)
}

///|
test "WorkspaceProducts available and unavailable replies round-trip through JSON" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:01jf2k00000000000000000001")
  let comp : @app.DeclaredComponent = {
    title: "ledger",
    description: "Accounting ledger service",
    bundle_label: "kb/billing",
    document_path: "/ledger/component.md",
    access: ReadWrite,
    document_fingerprint: Some("fnv1a64:0123456789abcdef:42"),
    kind: Some("service"),
    version: Some("1.2.0"),
    versioning_strategy: Some(SemVer),
    lifecycle: Some(Active),
    owner: Some("finance-team"),
    repositories: ["https://github.com/org/billing"],
    source_paths: ["pkgs/ledger"],
    attributes: [{ key: "x-tier", value: "core", is_scalar: true, }],
    charter: Present({
      source: InlineSection,
      title: "ledger",
      preamble: "Maintains immutable ledger entries.",
      body: "Maintains immutable ledger entries.",
      why_it_exists: Some("Single source of truth for money movement."),
      who_it_serves: None,
      what_it_does_not_do: None,
    }),
    requirements: [
      {
        title: "Ledger v1",
        bundle_label: "kb/billing",
        document_path: "/ledger/reqs/v1.md",
        version: Some("1.0.0"),
        date: Some("2026-12-09"),
        status: Some("stable"),
        declared_type: None,
      },
    ],
    connections: [
      {
        target_title: "auth",
        target_bundle: "kb/auth",
        target_path: "/component.md",
        target_kind: Component,
        relation: "calls",
        protocol: Some("gRPC"),
        description: Some("Verifies service tokens"),
        from_depends_on: false,
      },
    ],
    policy: None,
    problem_count: 0,
    declared_type: None,
  }
  let prod : @app.DeclaredProduct = {
    kind: Suite,
    title: "Microsoft Office",
    description: "Productivity suite",
    bundle_label: "kb/office",
    document_path: "/suite.md",
    access: ReadOnly,
    document_fingerprint: Some("fnv1a64:fedcba9876543210:99"),
    version: Some("365"),
    versioning_strategy: Some(Custom("annual")),
    lifecycle: Some(Active),
    owner: Some("workplace-it"),
    repositories: [],
    source_paths: [],
    tags: ["office"],
    suite: None,
    member_products: [
      { title: "Word", bundle_label: "kb/office", document_path: "/word.md", },
    ],
    attributes: [
      { key: "x-license-tier", value: "enterprise", is_scalar: true, },
      { key: "x-subscription", value: "Office 365", is_scalar: true, },
    ],
    charter: Present({
      source: LinkedDocument(
        bundle_label="kb/office",
        document_path="/charter.md",
      ),
      title: "Office Charter",
      preamble: "Integrated office apps.",
      body: "Integrated office apps.",
      why_it_exists: None,
      who_it_serves: None,
      what_it_does_not_do: None,
    }),
    requirements: [],
    connections: [],
    components: [comp],
    shared_components: [],
    policy: None,
    problem_count: 1,
    declared_type: None,
  }
  let available : @app.WorkspaceProducts = Available({
    workspace: ws_id,
    products: [prod],
    standalone_components: [],
    capabilities: [],
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: Some(@app.PolicyApplicabilitySummary::baseline_default()),
    trashed_items: [],
    writable_bundles: ["kb/billing"],
    findings: [
      {
        rule: "charter-recommended-section",
        severity: Info,
        bundle_label: "kb/office",
        document_path: "/charter.md",
        message: "Charter omits recommended section `Why it exists`.",
      },
    ],
    problems: [],
  })
  let decoded_avail : @app.WorkspaceProducts = @json.from_json(
    @json.parse(available.to_json().stringify()),
  )
  assert_eq(decoded_avail, available)
  let unavailable : @app.WorkspaceProducts = Unavailable("workspace not found")
  let decoded_unavail : @app.WorkspaceProducts = @json.from_json(
    @json.parse(unavailable.to_json().stringify()),
  )
  assert_eq(decoded_unavail, unavailable)
  assert_true(@app.server_commands.contains("list_products"))
}

///|
test "ProductRequirementDoc::compare orders mixed SemVer and non-SemVer transitively" {
  let mk = (version : String?, date : String?) => {
    (
      {
        title: "Req",
        bundle_label: "kb/a",
        document_path: "/r.md",
        version,
        date,
        status: None,
        declared_type: None,
      } : @app.ProductRequirementDoc)
  }
  let v210 = mk(Some("2.10.0"), None)
  let v22 = mk(Some("2.2.0"), None)
  let v215 = mk(Some("2.15"), None)
  assert_true(v210.compare(v22) < 0)
  assert_true(v22.compare(v215) < 0)
  assert_true(v210.compare(v215) < 0)
  let valid_new = mk(None, Some("2026-12-09"))
  let valid_old = mk(None, Some("2026-11-01"))
  let invalid_date = mk(None, Some("Dec 2026"))
  assert_true(valid_new.compare(valid_old) < 0)
  assert_true(valid_old.compare(invalid_date) < 0)
  assert_true(valid_new.compare(invalid_date) < 0)
  // Calendar month lengths and leap years are validated consistently with ProductProfile.
  assert_true(@app.is_valid_iso_date("2024-02-29"))
  assert_false(@app.is_valid_iso_date("2026-02-29"))
  assert_false(@app.is_valid_iso_date("2026-04-31"))
  let jan_valid = mk(None, Some("2026-01-15"))
  let feb_invalid = mk(None, Some("2026-02-31"))
  assert_true(jan_valid.compare(feb_invalid) < 0)
}

///|
test "product wire DTOs reject negative problem_count and empty Custom values" {
  assert_eq(@app.VersioningStrategy::of_text("  "), None)
  assert_eq(@app.ProductLifecycle::of_text(""), None)
  let bad_strat : @app.VersioningStrategy? = Some(
    @json.from_json(@json.parse("{\"Custom\":\"   \"}")),
  ) catch {
    _ => None
  }
  assert_true(bad_strat is None)
  let bad_lc : @app.ProductLifecycle? = Some(
    @json.from_json(@json.parse("{\"Custom\":\"\"}")),
  ) catch {
    _ => None
  }
  assert_true(bad_lc is None)
  let bad_comp_json =
    #|{"title":"A","description":"","bundle_label":"kb/a","document_path":"/c.md","access":"read-write","repositories":[],"attributes":[],"charter":"Missing","requirements":[],"connections":[],"problem_count":-1}
  let bad_comp : @app.DeclaredComponent? = Some(
    @json.from_json(@json.parse(bad_comp_json)),
  ) catch {
    _ => None
  }
  assert_true(bad_comp is None)
}

///|
test "legacy ProductsReport JSON without authoring fields decodes with safe defaults" {
  let legacy_json =
    #|{"workspace":"urn:mc:ws:01jf2k00000000000000000001","products":[{"kind":"Product","title":"Billing","description":"","bundle_label":"kb/billing","document_path":"/product.md","access":"ReadWrite","repositories":[],"tags":[],"member_products":[],"attributes":[{"key":"x-tier","value":"core"}],"charter":{"Present":{"source":"InlineSection","title":"Billing","body":"Owns invoicing."}},"requirements":[],"connections":[{"target_title":"Auth","target_bundle":"kb/auth","target_path":"/product.md","target_kind":"Product","relation":"uses"}],"components":[],"problem_count":0}],"standalone_components":[],"findings":[],"problems":[]}
  let report : @app.ProductsReport = @json.from_json(@json.parse(legacy_json))
  assert_eq(report.archived_products.length(), 0)
  assert_eq(report.archived_components.length(), 0)
  assert_eq(report.trashed_items.length(), 0)
  assert_eq(report.writable_bundles.length(), 0)
  assert_eq(report.products[0].document_fingerprint, None)
  assert_eq(report.products[0].attributes[0].is_scalar, true)
  assert_eq(report.products[0].connections[0].from_depends_on, false)
  match report.products[0].charter {
    Present(ch) => assert_eq(ch.preamble, "Owns invoicing.")
    Missing => fail("expected charter")
  }
}

///|
test "product authoring and lifecycle RPC DTOs round-trip with constructor-wrapper union encoding" {
  let ws_ref : @app.WorkspaceRef = {
    project: @app.ProjectId("urn:mc:proj:01jf2k00000000000000000001"),
    workspace: @app.WorkspaceId("urn:mc:ws:01jf2k00000000000000000001"),
  }
  let create_req : @app.SaveProductResourceRequest = {
    workspace: ws_ref,
    mode: Create({
      kind: Product,
      bundle_dir: "kb/eventing-scala",
      document_path: "/product.md",
      bootstrap_bundle: true,
      title: "Eventing Scala",
      description: Some("Event sourcing runtime."),
      component_kind: None,
      version: Some("0.1.0"),
      versioning_strategy: Some(SemVer),
      lifecycle: Some(Experimental),
      owner: Some("scala-team"),
      suite: None,
      member_products: [],
      parent_product: None,
      repositories: [],
      tags: ["scala"],
      charter: Some(
        Inline(
          preamble="Core eventing runtime.",
          why_it_exists=Some("Deterministic deciders."),
          who_it_serves=None,
          what_it_does_not_do=None,
        ),
      ),
      requirements: [
        LinkExisting(bundle_label=None, path="/requirements/v0.md"),
        LinkExisting(bundle_label=Some("kb/shared"), path="/reqs/security.md"),
        ScaffoldNew(
          title="Core Runtime",
          path="requirements/core.md",
          version=Some("0.1.0"),
          date=Some("2026-12-11"),
          status=Some("draft"),
        ),
      ],
      connections: [
        {
          target: Resolved(bundle_label="kb/okf", document_path="/product.md"),
          relation: "uses",
          protocol: Some("API"),
          description: None,
        },
        {
          target: RawPath(raw="../legacy/product.md"),
          relation: "replaces",
          protocol: None,
          description: None,
        },
      ],
      depends_on: [],
      attributes: [{ key: "x-build", value: "sbt-2", is_scalar: true, }],
    }),
  }
  let create_str = create_req.to_json().stringify()
  assert_true(create_str.contains("\"Create\":{"))
  assert_true(create_str.contains("\"Inline\":{"))
  assert_true(create_str.contains("\"ScaffoldNew\":{"))
  let decoded_create : @app.SaveProductResourceRequest = @json.from_json(
    @json.parse(create_str),
  )
  assert_eq(decoded_create, create_req)
  let patch_req : @app.SaveProductResourceRequest = {
    workspace: ws_ref,
    mode: Update({
      ..@app.UpdateProductPatch::empty(
        bundle_label="kb/billing",
        document_path="/product.md",
        expected_fingerprint="fnv1a64:1111111111111111:10",
      ),
      version: Set("2.2.0"),
      owner: Clear,
      attributes_remove: ["x-old"],
    }),
  }
  let decoded_patch : @app.SaveProductResourceRequest = @json.from_json(
    @json.parse(patch_req.to_json().stringify()),
  )
  assert_eq(decoded_patch, patch_req)
  let child : @app.ChildTargetSnapshot = {
    bundle_label: "kb/billing",
    document_path: "/components/api.md",
    title: "API",
    document_fingerprint: "fnv1a64:2222222222222222:20",
  }
  let arch_req : @app.ArchiveProductResourceRequest = {
    workspace: ws_ref,
    bundle_label: "kb/billing",
    document_path: "/product.md",
    expected_fingerprint: "fnv1a64:1111111111111111:10",
    note: Some("Retired"),
    children: Cascade(expected_children=[child]),
  }
  let decoded_arch : @app.ArchiveProductResourceRequest = @json.from_json(
    @json.parse(arch_req.to_json().stringify()),
  )
  assert_eq(decoded_arch, arch_req)
  let restore_req : @app.RestoreProductResourceRequest = {
    workspace: ws_ref,
    target: FromTrash(entry_id="01jf2k00000000000000000001"),
  }
  let decoded_restore : @app.RestoreProductResourceRequest = @json.from_json(
    @json.parse(restore_req.to_json().stringify()),
  )
  assert_eq(decoded_restore, restore_req)
  let purge_req : @app.PurgeProductTrashRequest = {
    workspace: ws_ref,
    target: All(expected_entry_ids=["01jf2k00000000000000000001"]),
  }
  let decoded_purge : @app.PurgeProductTrashRequest = @json.from_json(
    @json.parse(purge_req.to_json().stringify()),
  )
  assert_eq(decoded_purge, purge_req)
  let replies : Array[@app.ProductMutationReply] = [
    BlockedByActiveChildren(children=[child]),
    ChildSetChanged(current_children=[child]),
    FingerprintConflict(
      current_fingerprint="fnv1a64:3333333333333333:30",
      message="File changed on disk",
    ),
    Refused(code=BundleIndexMissingVersion, message="Non-OKF index.md"),
  ]
  for reply in replies {
    let decoded : @app.ProductMutationReply = @json.from_json(
      @json.parse(reply.to_json().stringify()),
    )
    assert_eq(decoded, reply)
  }
  for
    name in [
      "preview_product_draft", "save_product_resource", "archive_product_resource",
      "restore_product_resource", "bin_product_resource", "purge_product_trash",
    ] {
    assert_true(@app.server_commands.contains(name))
  }
}

///|
test "canonical bundle placement defaults consistently across empty, workspace, and sibling repos" {
  // Zero bundles: defaults to canonical workspace bundle `kb` with subfolder paths.
  let p0 = @app.default_product_placement(
    kind=Product,
    title="Billing Platform",
    writable_bundles=[],
  )
  assert_eq(p0.bundle_dir, "kb")
  assert_eq(p0.document_path, "/products/billing-platform/product.md")
  assert_eq(p0.bootstrap_bundle, true)
  assert_eq(p0.bundle_follows_slug, false)

  // Once `kb` exists, 2nd product stays in `kb` without bootstrapping.
  let p1 = @app.default_product_placement(kind=Product, title="Payments", writable_bundles=[
    "kb",
  ])
  assert_eq(p1.bundle_dir, "kb")
  assert_eq(p1.document_path, "/products/payments/product.md")
  assert_eq(p1.bootstrap_bundle, false)

  // Sibling `kb/<name>` layout defaults a new top-level product to a new sibling
  // bundle `kb/<slug>` instead of nesting inside `kb/billing`.
  let p_sib = @app.default_product_placement(kind=Product, title="Payments", writable_bundles=[
    "kb/billing",
  ])
  assert_eq(p_sib.bundle_dir, "kb/payments")
  assert_eq(p_sib.document_path, "/product.md")
  assert_eq(p_sib.bootstrap_bundle, true)
  assert_eq(p_sib.bundle_follows_slug, true)

  // Component under a product placed at `/products/billing/product.md` nests cleanly.
  let c_sub = @app.default_product_placement(
    kind=Component,
    title="Invoice API",
    writable_bundles=["kb"],
    explicit_bundle=Some("kb"),
    parent_doc_path=Some("/products/billing/product.md"),
  )
  assert_eq(c_sub.bundle_dir, "kb")
  assert_eq(c_sub.document_path, "/products/billing/components/invoice-api.md")
  assert_eq(c_sub.bootstrap_bundle, false)

  // Canonical presets produce expected bundle paths.
  assert_eq(
    @app.CanonicalBundlePreset::WorkspaceKb.bundle_dir(slug="demo"),
    "kb",
  )
  assert_eq(
    @app.CanonicalBundlePreset::PerResourceKb.bundle_dir(slug="demo"),
    "kb/demo",
  )
  assert_eq(
    @app.CanonicalBundlePreset::DocsKb.bundle_dir(slug="demo"),
    "docs/kb",
  )

  // Legacy RequirementDraft LinkExisting without bundle_label decodes as None.
  let legacy_req : @app.RequirementDraft = @json.from_json(
    @json.parse("{\"LinkExisting\":{\"path\":\"/reqs/v1.md\"}}"),
  )
  assert_eq(legacy_req, LinkExisting(bundle_label=None, path="/reqs/v1.md"))
}

///|
/// A report with one resource of each kind that can have a declared type, and
/// `declared` as the type of each of them.
fn report_of_typed_resources(
  declared : @app.DeclaredType?,
) -> @app.ProductsReport raise {
  let requirements : Array[@app.ProductRequirementDoc] = [
    {
      title: "v1",
      bundle_label: "kb",
      document_path: "/v1.md",
      version: None,
      date: None,
      status: None,
      declared_type: declared,
    },
  ]
  let component : @app.DeclaredComponent = {
    title: "Pipeline",
    description: "",
    bundle_label: "kb",
    document_path: "/pipeline.md",
    access: ReadWrite,
    document_fingerprint: None,
    kind: Some("service"),
    version: None,
    versioning_strategy: None,
    lifecycle: None,
    owner: None,
    repositories: [],
    source_paths: [],
    attributes: [],
    charter: Missing,
    requirements: ReadOnlyArray::from_array(requirements),
    connections: [],
    policy: None,
    problem_count: 0,
    declared_type: declared,
  }
  {
    workspace: @app.WorkspaceId("urn:mc:ws:01jf2k00000000000000000001"),
    products: [
      {
        kind: Suite,
        title: "Office",
        description: "",
        bundle_label: "kb",
        document_path: "/suite.md",
        access: ReadWrite,
        document_fingerprint: None,
        version: None,
        versioning_strategy: None,
        lifecycle: None,
        owner: None,
        repositories: [],
        source_paths: [],
        tags: [],
        suite: None,
        member_products: [],
        attributes: [],
        charter: Missing,
        requirements: [],
        connections: [],
        components: [component],
        shared_components: [],
        policy: None,
        problem_count: 0,
        declared_type: declared,
      },
    ],
    standalone_components: [component],
    capabilities: [
      {
        title: "Approve",
        description: "",
        bundle_label: "kb",
        document_path: "/approve.md",
        access: ReadWrite,
        availability: None,
        components: [],
        source_paths: [],
        linked_documents: [],
        attributes: [],
        policy: None,
        problem_count: 0,
        declared_type: declared,
      },
    ],
    archived_products: [
      {
        kind: Suite,
        title: "Old office",
        description: "",
        bundle_label: "kb",
        document_path: "/old.md",
        access: ReadWrite,
        document_fingerprint: "fp",
        version: None,
        versioning_strategy: None,
        lifecycle: None,
        owner: None,
        component_kind: None,
        archived_at: None,
        archived_note: None,
        suite: None,
        member_products: [],
        attributes: [],
        charter: Missing,
        requirements: [],
        connections: [],
        declared_type: declared,
      },
    ],
    archived_components: [],
    archived_capabilities: [
      {
        title: "Export",
        description: "",
        bundle_label: "kb",
        document_path: "/export.md",
        access: ReadWrite,
        availability: None,
        archived_at: None,
        archived_note: None,
        declared_type: declared,
      },
    ],
    baseline_policy: None,
    trashed_items: [],
    writable_bundles: [],
    findings: [],
    problems: [],
  }
}

///|
test "Each resource keeps its declared type in JSON, and a built-in type writes no field" {
  let declared : @app.DeclaredType = {
    iri: "https://acme.example/terms#EnterpriseSuite",
    label: "Enterprise Suite",
  }
  let typed = report_of_typed_resources(Some(declared))
  let text = typed.to_json().stringify()
  // The suite, the component in two places with its requirements document, the
  // capability and the two archived resources.
  let field = "\"declared_type\":{\"iri\":\"https://acme.example/terms#EnterpriseSuite\",\"label\":\"Enterprise Suite\"}"
  assert_eq(text.split(field).count(), 9)
  assert_true(text.contains("\"kind\":\"Suite\""))
  assert_true(text.contains("\"kind\":\"service\""))
  let decoded : @app.ProductsReport = @json.from_json(@json.parse(text))
  assert_eq(decoded, typed)
  // Without a declared type the bytes are those of the replies before the
  // field, and those replies have no declared type.
  let plain = report_of_typed_resources(None)
  let before = text.replace_all(old=",\{field}", new="")
  assert_eq(plain.to_json().stringify(), before)
  let old : @app.ProductsReport = @json.from_json(@json.parse(before))
  assert_eq(old, plain)
}
