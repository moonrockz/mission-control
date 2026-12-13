// Four-target property-based laws for FORM-2 server-derived field eligibility
// (task 1.2) and shared create-form placement resolution (task 1.3, P2 gate).

///|
fn fa_ws_ref(slug : String) -> @app.WorkspaceRef {
  let pid = @app.ProjectId("urn:mc:proj:\{slug}") catch { _ => panic() }
  let wid = @app.WorkspaceId("urn:mc:ws:\{slug}") catch { _ => panic() }
  { project: pid, workspace: wid, }
}

///|
fn fa_create_draft(
  kind~ : @app.ProductResourceKind,
  title~ : String,
  bundle_dir~ : String,
  document_path~ : String,
  bootstrap_bundle~ : Bool,
  description~ : String? = None,
  owner~ : String? = None,
  version~ : String? = None,
  versioning_strategy~ : @app.VersioningStrategy? = None,
  lifecycle~ : @app.ProductLifecycle? = None,
  component_kind~ : String? = None,
  tags~ : ReadOnlyArray[String] = [],
  repositories~ : ReadOnlyArray[String] = [],
  charter~ : @app.CharterDraft? = None,
  attributes~ : ReadOnlyArray[@app.ResourceAttribute] = [],
) -> @app.CreateProductDraft {
  {
    kind,
    bundle_dir,
    document_path,
    bootstrap_bundle,
    title,
    description,
    component_kind,
    version,
    versioning_strategy,
    lifecycle,
    owner,
    suite: None,
    member_products: [],
    parent_product: None,
    repositories,
    tags,
    charter,
    requirements: [],
    connections: [],
    depends_on: [],
    attributes,
  }
}

///|
fn fa_value_for_field(
  field : @app.ProductFormFieldId,
  suffix : String,
) -> @app.ProductFormFieldValue {
  match field {
    Title => TextValue("Proposed Title \{suffix}")
    Description => TextValue("Proposed description \{suffix}")
    Owner => TextValue("team-\{suffix}")
    Version => TextValue("3.1.0")
    VersioningStrategy => VersioningStrategyValue(CalVer)
    Lifecycle => LifecycleValue(Deprecated)
    ComponentKind => TextValue("worker")
    Tags => StringListValue(["tag-\{suffix}", "verified"])
    Repositories => StringListValue(["https://example.test/\{suffix}"])
    CharterPreamble => TextValue("Preamble \{suffix}")
    CharterWhy => TextValue("Why \{suffix}")
    CharterWho => TextValue("Who \{suffix}")
    CharterNot => TextValue("Not \{suffix}")
    CustomAttribute(_) => TextValue("attr-\{suffix}")
  }
}

///|
test "law: FORM-2 locked fields survive arbitrary suggestion sets across Product, Suite, and Component" {
  @expect.for_all(count=60, max_size=24, seed=2026121312, (seed : UInt32) => {
    let kind : @app.ProductResourceKind = match seed % 3U {
      0U => Product
      1U => Suite
      _ => Component
    }
    let has_default_vs = seed / 3U % 2U == 0U
    let has_default_lc = seed / 6U % 2U == 0U
    let cleared_desc = seed / 12U % 2U == 0U
    let request_owner = seed / 24U % 2U == 0U
    let inline_charter = seed / 48U % 2U == 0U
    let slug = "s\{(seed % 997U).to_string()}"
    let draft = fa_create_draft(
      kind~,
      title="Existing \{slug}",
      bundle_dir="kb",
      document_path="/products/existing-\{slug}.md",
      bootstrap_bundle=false,
      description=None,
      owner=Some("stored-owner"),
      version=Some("1.2.3"),
      versioning_strategy=if has_default_vs { Some(SemVer) } else { None },
      lifecycle=if has_default_lc { Some(Active) } else { None },
      component_kind=if kind == Component { Some("service") } else { None },
      tags=if kind == Component { [] } else { [] },
      repositories=[],
      charter=if inline_charter {
        Some(
          Inline(
            preamble="Keep preamble",
            why_it_exists=None,
            who_it_serves=Some("Ops"),
            what_it_does_not_do=None,
          ),
        )
      } else {
        Some(Linked(path="/charters/a.md", create_if_missing=false))
      },
      attributes=[
        { key: "x-tier", value: "gold", is_scalar: true, },
        { key: "x-matrix", value: "{\"k\":1}", is_scalar: false, },
      ],
    )
    let cleared : Array[@app.ProductFormFieldId] = if cleared_desc {
      [Description]
    } else {
      []
    }
    let requested : Array[@app.ProductFormFieldId] = if request_owner {
      [Owner]
    } else {
      []
    }
    let target : @app.ProductFormTarget = {
      version: @app.product_form_target_version,
      workspace: fa_ws_ref(slug),
      form_id: "form-\{slug}",
      revision: 1L,
      mode: CreateForm(draft~, placement={
        bundle_preset: Preset(WorkspaceKb),
        bundle_dir: "kb",
        document_path: "/products/existing-\{slug}.md",
        bootstrap_bundle: false,
        bundle_dir_touched: true,
        doc_path_touched: false,
        bootstrap_bundle_touched: false,
        parent_doc_path: None,
      }),
      visible: {
        title: "Existing \{slug}",
        description: None,
        owner: Some("stored-owner"),
        version: Some("1.2.3"),
        versioning_strategy: if has_default_vs {
          Some(SemVer)
        } else {
          None
        },
        lifecycle: if has_default_lc {
          Some(Active)
        } else {
          None
        },
        component_kind: if kind == Component {
          Some("service")
        } else {
          None
        },
        tags: [],
        repositories: [],
        charter: if inline_charter {
          InlineCharter(
            preamble="Keep preamble",
            why_it_exists=None,
            who_it_serves=Some("Ops"),
            what_it_does_not_do=None,
          )
        } else {
          LinkedCharter(path="/charters/a.md", create_if_missing=false)
        },
        attributes: [
          { key: "x-tier", value: "gold", is_scalar: true, },
          { key: "x-region", value: "", is_scalar: true, },
          { key: "x-dup", value: "", is_scalar: true, },
          { key: "X-DUP", value: "", is_scalar: true, },
          { key: "x-matrix", value: "{\"k\":1}", is_scalar: false, },
        ],
        cleared_fields: ReadOnlyArray::from_array(cleared),
      },
      requested_fields: ReadOnlyArray::from_array(requested),
    }
    let elig = @server_core.compute_product_form_eligibility(
      target,
      stored=None,
      writable_bundles=["kb"],
    )
    // Verify eligibility invariants:
    // - Populated fields (Title, Version, x-tier, CharterPreamble/Who) stay locked.
    // - Populated defaults stay locked.
    // - Deliberately cleared Description stays locked.
    // - Requested Owner is eligible iff requested.
    // - Complex attribute x-matrix and duplicate x-dup are never supported/eligible.
    // - Wrong-kind fields (Tags on Component, ComponentKind on Product/Suite) never appear.
    let valid_sugs : Array[@app.ProductFormModelSuggestion] = []
    for f in elig.eligible_fields {
      valid_sugs.push({
        field: f,
        value: fa_value_for_field(f, slug),
        rationale: "Grounded.",
        source_ids: ["src-1"],
      })
    }
    let overlay = @server_core.verify_and_overlay_form_suggestions(
      elig,
      { suggestions: ReadOnlyArray::from_array(valid_sugs), note: None, },
      allowed_source_ids=["src-1"],
      writable_bundles=["kb"],
    )
    // Mixing any locked or unsupported field into an otherwise valid answer MUST reject the whole answer.
    let hostile_sugs = valid_sugs.copy()
    hostile_sugs.push({
      field: Version,
      value: TextValue("9.9.9"),
      rationale: "override locked version",
      source_ids: ["src-1"],
    })
    let hostile_rejected = try {
      ignore(
        @server_core.verify_and_overlay_form_suggestions(
          elig,
          { suggestions: ReadOnlyArray::from_array(hostile_sugs), note: None, },
          allowed_source_ids=["src-1"],
          writable_bundles=["kb"],
        ),
      )
      false
    } catch {
      IneligibleField(Version) => true
      _ => false
    }
    // Fabricated source ID rejects the entire answer.
    let fab_rejected = if valid_sugs.is_empty() {
      true
    } else {
      let bad = [{ ..valid_sugs[0], source_ids: ["src-fabricated"], }]
      try {
        ignore(
          @server_core.verify_and_overlay_form_suggestions(
            elig,
            { suggestions: ReadOnlyArray::from_array(bad), note: None, },
            allowed_source_ids=["src-1"],
            writable_bundles=["kb"],
          ),
        )
        false
      } catch {
        FabricatedSourceId(..) => true
        _ => false
      }
    }
    @expect.expect_all(s => {
      s.expect(elig.locked_fields.contains(Title)).to_be_true()
      s.expect(elig.locked_fields.contains(Version)).to_be_true()
      s
      .expect(elig.locked_fields.contains(CustomAttribute(key="x-tier")))
      .to_be_true()
      s
      .expect(elig.eligible_fields.contains(CustomAttribute(key="x-region")))
      .to_be_true()
      s
      .expect(elig.supported_fields.contains(CustomAttribute(key="x-dup")))
      .to_be_false()
      s
      .expect(elig.supported_fields.contains(CustomAttribute(key="x-matrix")))
      .to_be_false()
      s.expect(elig.eligible_fields.contains(Owner)).to_equal(request_owner)
      s
      .expect(elig.eligible_fields.contains(Description))
      .to_equal(!cleared_desc)
      s
      .expect(elig.eligible_fields.contains(VersioningStrategy))
      .to_equal(!has_default_vs)
      s
      .expect(elig.eligible_fields.contains(Lifecycle))
      .to_equal(!has_default_lc)
      if kind == Component {
        s.expect(elig.supported_fields.contains(Tags)).to_be_false()
        s.expect(elig.supported_fields.contains(ComponentKind)).to_be_true()
        s.expect(elig.locked_fields.contains(ComponentKind)).to_be_true()
      } else {
        s.expect(elig.supported_fields.contains(Tags)).to_be_true()
        s.expect(elig.supported_fields.contains(ComponentKind)).to_be_false()
      }
      if inline_charter {
        s.expect(elig.eligible_fields.contains(CharterWhy)).to_be_true()
        s.expect(elig.locked_fields.contains(CharterPreamble)).to_be_true()
        s.expect(elig.locked_fields.contains(CharterWho)).to_be_true()
      } else {
        s.expect(elig.supported_fields.contains(CharterWhy)).to_be_false()
      }
      // Locked values survived untouched in candidate overlay.
      s.expect(overlay.candidate_effective.title).to_equal("Existing \{slug}")
      s.expect(overlay.candidate_effective.version).to_equal(Some("1.2.3"))
      s.expect(hostile_rejected).to_be_true()
      s.expect(fab_rejected).to_be_true()
    })
  })
}

///|
test "FORM-2 sparse component edit: stored owner requested, cleared description locked, typed version preserved, spoof rejected" {
  let fp = "fnv1a64:deadbeef00000001:420"
  let stored : @server_core.StoredProductFormBaseline = {
    kind: Component,
    bundle_label: "kb",
    document_path: "/components/ingest.md",
    access: ReadWrite,
    fingerprint: fp,
    title: "Ingest Worker",
    description: Some("Old stored description"),
    owner: Some("legacy-team"),
    version: Some("1.0.0"),
    versioning_strategy: None,
    lifecycle: Some(Active),
    component_kind: Some("worker"),
    tags: [],
    repositories: [],
    charter: NoCharter,
    attributes: [
      { key: "x-tier", value: "silver", is_scalar: true, },
      { key: "x-blob", value: "{\"nested\":true}", is_scalar: false, },
    ],
  }
  let base_patch = @app.UpdateProductPatch::empty(
    bundle_label="kb",
    document_path="/components/ingest.md",
    expected_fingerprint=fp,
  )
  // Sparse patch: omits stored owner (Keep), clears description (Clear), types new version (Set("2.0.0")).
  let patch : @app.UpdateProductPatch = {
    ..base_patch,
    description: Clear,
    version: Set("2.0.0"),
  }
  let target : @app.ProductFormTarget = {
    version: @app.product_form_target_version,
    workspace: fa_ws_ref("ingest"),
    form_id: "edit-ingest",
    revision: 3L,
    mode: UpdateForm(kind=Component, patch~),
    visible: {
      title: "Ingest Worker",
      description: None,
      owner: Some("legacy-team"),
      version: Some("2.0.0"),
      versioning_strategy: None,
      lifecycle: Some(Active),
      component_kind: Some("worker"),
      tags: [],
      repositories: [],
      charter: NoCharter,
      attributes: [
        { key: "x-tier", value: "silver", is_scalar: true, },
        { key: "x-blob", value: "{\"nested\":true}", is_scalar: false, },
      ],
      cleared_fields: [],
    },
    requested_fields: [Owner],
  }
  let elig = @server_core.compute_product_form_eligibility(
    target,
    stored=Some(stored),
    writable_bundles=["kb"],
  )
  // Overlay owner + versioning_strategy + repositories only; keep version "2.0.0" and description Clear!
  let overlay = @server_core.verify_and_overlay_form_suggestions(
    elig,
    {
      suggestions: [
        {
          field: Owner,
          value: TextValue("data-platform"),
          rationale: "CODEOWNERS lists data-platform.",
          source_ids: ["src-codeowners"],
        },
        {
          field: VersioningStrategy,
          value: VersioningStrategyValue(SemVer),
          rationale: "Tags follow SemVer.",
          source_ids: [],
        },
      ],
      note: None,
    },
    allowed_source_ids=["src-codeowners"],
    writable_bundles=["kb"],
  )
  guard overlay.candidate_save_mode is Update(out_patch) else {
    fail("expected Update save mode")
  }
  // Spoof attempt: client claims stored owner is None while patch keeps it.
  let spoofed_target : @app.ProductFormTarget = {
    ..target,
    visible: { ..target.visible, owner: None, },
  }
  let spoof_rejected = try {
    ignore(
      @server_core.compute_product_form_eligibility(
        spoofed_target,
        stored=Some(stored),
        writable_bundles=["kb"],
      ),
    )
    false
  } catch {
    InconsistentVisibleSnapshot(field="owner", ..) => true
    _ => false
  }
  // Requesting unsupported Tags on Component or complex attribute x-blob fails.
  let bad_req_tags = try {
    ignore(
      @server_core.compute_product_form_eligibility(
        { ..target, requested_fields: [Tags], },
        stored=Some(stored),
        writable_bundles=["kb"],
      ),
    )
    false
  } catch {
    UnsupportedRequestedField(field=Tags, ..) => true
    _ => false
  }
  let bad_req_complex = try {
    ignore(
      @server_core.compute_product_form_eligibility(
        { ..target, requested_fields: [CustomAttribute(key="x-blob")], },
        stored=Some(stored),
        writable_bundles=["kb"],
      ),
    )
    false
  } catch {
    UnsupportedRequestedField(field=CustomAttribute(key="x-blob"), ..) => true
    _ => false
  }
  @expect.expect_all(s => {
    s.expect(elig.eligible_fields.contains(Owner)).to_be_true()
    s.expect(elig.eligible_fields.contains(VersioningStrategy)).to_be_true()
    s.expect(elig.eligible_fields.contains(Repositories)).to_be_true()
    s.expect(elig.locked_fields.contains(Description)).to_be_true()
    s.expect(elig.locked_fields.contains(Version)).to_be_true()
    s.expect(elig.locked_fields.contains(Lifecycle)).to_be_true()
    s.expect(elig.cleared_fields.contains(Description)).to_be_true()
    s.expect(out_patch.owner).to_equal(Set("data-platform"))
    s.expect(out_patch.versioning_strategy).to_equal(Set(SemVer))
    s.expect(out_patch.description).to_equal(Clear)
    s.expect(out_patch.version).to_equal(Set("2.0.0"))
    s.expect(out_patch.lifecycle).to_equal(Keep)
    s.expect(out_patch.expected_fingerprint).to_equal(fp)
    s.expect(overlay.placement_impact).to_equal(None)
    s.expect(overlay.suggestions[0].grounded).to_be_true()
    s.expect(overlay.suggestions[1].grounded).to_be_false()
    s.expect(spoof_rejected).to_be_true()
    s.expect(bad_req_tags).to_be_true()
    s.expect(bad_req_complex).to_be_true()
  })
}

///|
test "task 1.3 P2 gate: shared create placement handles existing/new bundles, bootstrap transitions, overrides, and title deselection" {
  let writable : ReadOnlyArray[String] = ["kb/alpha", "kb"]
  // 1. PerResourceKb automatic placement: moving from existing kb/alpha to new kb/beta
  //    switches bootstrap false -> true and /products/alpha.md -> /product.md;
  //    deselecting the title restores exact original placement.
  let auto_placement : @app.ProductFormPlacementState = {
    bundle_preset: Preset(PerResourceKb),
    bundle_dir: "kb/alpha",
    document_path: "/products/alpha/product.md",
    bootstrap_bundle: false,
    bundle_dir_touched: false,
    doc_path_touched: false,
    bootstrap_bundle_touched: false,
    parent_doc_path: None,
  }
  let orig_res = @app.resolve_product_create_placement(
    kind=Product,
    title="Alpha",
    placement=auto_placement,
    writable_bundles=writable,
  )
  let beta_res = @app.resolve_product_create_placement(
    kind=Product,
    title="Beta",
    placement=auto_placement,
    writable_bundles=writable,
  )
  let restored_res = @app.resolve_product_create_placement(
    kind=Product,
    title="Alpha",
    placement=auto_placement,
    writable_bundles=writable,
  )
  guard orig_res is Ok(orig) && beta_res is Ok(beta) && restored_res is Ok(rest) else {
    fail("expected valid automatic placements")
  }
  // 2. Manual bootstrap_bundle = false (bootstrap_bundle_touched = true):
  //    valid on existing kb/alpha, REJECTED on missing kb/beta!
  let manual_no_boot : @app.ProductFormPlacementState = {
    ..auto_placement,
    bootstrap_bundle: false,
    bootstrap_bundle_touched: true,
  }
  let manual_alpha = @app.resolve_product_create_placement(
    kind=Product,
    title="Alpha",
    placement=manual_no_boot,
    writable_bundles=writable,
  )
  let manual_beta = @app.resolve_product_create_placement(
    kind=Product,
    title="Beta",
    placement=manual_no_boot,
    writable_bundles=writable,
  )
  // 3. Explicit bundle override (bundle_dir_touched = true) freezes bundle_dir
  //    while untouched doc_path still follows the title.
  let fixed_bundle : @app.ProductFormPlacementState = {
    bundle_preset: CustomBundlePath,
    bundle_dir: "kb/alpha",
    document_path: "/products/alpha/product.md",
    bootstrap_bundle: false,
    bundle_dir_touched: true,
    doc_path_touched: false,
    bootstrap_bundle_touched: false,
    parent_doc_path: None,
  }
  let fixed_bundle_beta = @app.resolve_product_create_placement(
    kind=Product,
    title="Beta",
    placement=fixed_bundle,
    writable_bundles=writable,
  )
  // 4. Manual document path (doc_path_touched = true) freezes document_path
  //    while PerResourceKb still derives bundle_dir and bootstrap_bundle.
  let manual_path : @app.ProductFormPlacementState = {
    bundle_preset: Preset(PerResourceKb),
    bundle_dir: "kb/alpha",
    document_path: "/custom/spec.md",
    bootstrap_bundle: false,
    bundle_dir_touched: false,
    doc_path_touched: true,
    bootstrap_bundle_touched: false,
    parent_doc_path: None,
  }
  let manual_path_beta = @app.resolve_product_create_placement(
    kind=Product,
    title="Beta",
    placement=manual_path,
    writable_bundles=writable,
  )
  // 5. End-to-end FORM-2 title suggestion overlay produces exact placement_impact
  //    for both original and proposed preconditions, and rejects invalid retained bootstrap.
  let create_target : @app.ProductFormTarget = {
    version: @app.product_form_target_version,
    workspace: fa_ws_ref("place"),
    form_id: "create-place",
    revision: 0L,
    mode: CreateForm(
      draft=fa_create_draft(
        kind=Product,
        title="Alpha",
        bundle_dir="kb/alpha",
        document_path="/products/alpha/product.md",
        bootstrap_bundle=false,
      ),
      placement=auto_placement,
    ),
    visible: {
      title: "Alpha",
      description: None,
      owner: None,
      version: None,
      versioning_strategy: None,
      lifecycle: None,
      component_kind: None,
      tags: [],
      repositories: [],
      charter: NoCharter,
      attributes: [],
      cleared_fields: [],
    },
    requested_fields: [Title],
  }
  let elig = @server_core.compute_product_form_eligibility(
    create_target,
    stored=None,
    writable_bundles=writable,
  )
  let overlay = @server_core.verify_and_overlay_form_suggestions(
    elig,
    {
      suggestions: [
        {
          field: Title,
          value: TextValue("Beta"),
          rationale: "Matches README heading.",
          source_ids: ["src-readme"],
        },
      ],
      note: None,
    },
    allowed_source_ids=["src-readme"],
    writable_bundles=writable,
    document_exists_at=(b, d) => {
      b == "kb/alpha" && d == "/products/alpha/product.md"
    },
  )
  guard overlay.candidate_save_mode is Create(out_draft) else {
    fail("expected Create save mode")
  }
  guard overlay.placement_impact is Some(impact) else {
    fail("expected placement_impact when Title is suggested")
  }
  // Invalid retained bootstrap_bundle=false rejects the title candidate!
  let elig_no_boot = @server_core.compute_product_form_eligibility(
    {
      ..create_target,
      mode: CreateForm(
        draft=fa_create_draft(
          kind=Product,
          title="Alpha",
          bundle_dir="kb/alpha",
          document_path="/products/alpha/product.md",
          bootstrap_bundle=false,
        ),
        placement=manual_no_boot,
      ),
    },
    stored=None,
    writable_bundles=writable,
  )
  let invalid_boot_rejected = try {
    ignore(
      @server_core.verify_and_overlay_form_suggestions(
        elig_no_boot,
        {
          suggestions: [
            {
              field: Title,
              value: TextValue("Beta"),
              rationale: "Matches README.",
              source_ids: ["src-readme"],
            },
          ],
          note: None,
        },
        allowed_source_ids=["src-readme"],
        writable_bundles=writable,
      ),
    )
    false
  } catch {
    InvalidDerivedPlacement(
      BootstrapRequiredForMissingBundle(bundle_dir="kb/beta"),
    ) => true
    _ => false
  }
  @expect.expect_all(s => {
    // 1. Existing -> New -> Deselected restore
    s.expect(orig.bundle_dir).to_equal("kb/alpha")
    s.expect(orig.bootstrap_bundle).to_be_false()
    s.expect(orig.document_path).to_equal("/products/alpha/product.md")
    s.expect(beta.bundle_dir).to_equal("kb/beta")
    s.expect(beta.bootstrap_bundle).to_be_true()
    s.expect(beta.document_path).to_equal("/product.md")
    s.expect(rest).to_equal(orig)
    // 2. Manual bootstrap_bundle = false
    s.expect(manual_alpha is Ok(_)).to_be_true()
    s
    .expect(manual_beta)
    .to_equal(Err(BootstrapRequiredForMissingBundle(bundle_dir="kb/beta")))
    // 3. Explicit custom bundle override
    s
    .expect(fixed_bundle_beta)
    .to_equal(
      Ok({
        bundle_dir: "kb/alpha",
        document_path: "/products/beta/product.md",
        bootstrap_bundle: false,
        bundle_exists: true,
        derived_bundle: false,
        derived_bootstrap: false,
        derived_path: true,
      }),
    )
    // 4. Manual document path override
    s
    .expect(manual_path_beta)
    .to_equal(
      Ok({
        bundle_dir: "kb/beta",
        document_path: "/custom/spec.md",
        bootstrap_bundle: true,
        bundle_exists: false,
        derived_bundle: true,
        derived_bootstrap: true,
        derived_path: false,
      }),
    )
    // 5. FORM-2 title overlay + impact preconditions + rejection
    s.expect(out_draft.bundle_dir).to_equal("kb/beta")
    s.expect(out_draft.bootstrap_bundle).to_be_true()
    s.expect(out_draft.document_path).to_equal("/product.md")
    s.expect(impact.changes_destination).to_be_true()
    s
    .expect(impact.original_precondition)
    .to_equal(
      CreateDestination(
        bundle_dir="kb/alpha",
        document_path="/products/alpha/product.md",
        bootstrap_bundle=false,
        bundle_exists=true,
        document_exists=true,
      ),
    )
    s
    .expect(impact.proposed_precondition)
    .to_equal(
      CreateDestination(
        bundle_dir="kb/beta",
        document_path="/product.md",
        bootstrap_bundle=true,
        bundle_exists=false,
        document_exists=false,
      ),
    )
    s.expect(invalid_boot_rejected).to_be_true()
  })
}

///|
test "law: blank Studio InlineCharter matches None create draft and Keep+NoCharter update draft" {
  // CreateForm: Studio defaults to Inline mode with all 4 boxes blank, so
  // draft.charter is None while visible.charter is InlineCharter("", None, None, None).
  let create_target : @app.ProductFormTarget = {
    version: @app.product_form_target_version,
    workspace: fa_ws_ref("blank-charter"),
    form_id: "form-create",
    revision: 1L,
    mode: CreateForm(
      draft=fa_create_draft(
        kind=Product,
        title="Checkout",
        bundle_dir="kb/checkout",
        document_path="/product.md",
        bootstrap_bundle=true,
        versioning_strategy=Some(SemVer),
        lifecycle=Some(Active),
        charter=None,
      ),
      placement={
        bundle_preset: Preset(WorkspaceKb),
        bundle_dir: "kb/checkout",
        document_path: "/product.md",
        bootstrap_bundle: true,
        bundle_dir_touched: false,
        doc_path_touched: false,
        bootstrap_bundle_touched: false,
        parent_doc_path: None,
      },
    ),
    visible: {
      title: "Checkout",
      description: None,
      owner: None,
      version: None,
      versioning_strategy: Some(SemVer),
      lifecycle: Some(Active),
      component_kind: None,
      tags: [],
      repositories: [],
      charter: InlineCharter(
        preamble="",
        why_it_exists=None,
        who_it_serves=None,
        what_it_does_not_do=None,
      ),
      attributes: [],
      cleared_fields: [],
    },
    requested_fields: [],
  }
  let create_elig = @server_core.compute_product_form_eligibility(
    create_target,
    stored=None,
    writable_bundles=["kb"],
  )
  let create_overlay = @server_core.verify_and_overlay_form_suggestions(
    create_elig,
    {
      suggestions: [
        {
          field: CharterPreamble,
          value: TextValue("Handles checkout flows."),
          rationale: "Grounded.",
          source_ids: ["src-1"],
        },
      ],
      note: None,
    },
    allowed_source_ids=["src-1"],
    writable_bundles=["kb"],
  )
  // UpdateForm: stored resource has NoCharter, user switched Studio to empty
  // Inline mode (patch.charter is Keep).
  let fp = "fnv1a64:deadbeef00000002:120"
  let update_stored : @server_core.StoredProductFormBaseline = {
    kind: Product,
    bundle_label: "kb/billing",
    document_path: "/product.md",
    access: ReadWrite,
    fingerprint: fp,
    title: "Billing",
    description: Some("Invoicing"),
    owner: None,
    version: None,
    versioning_strategy: None,
    lifecycle: None,
    component_kind: None,
    tags: [],
    repositories: [],
    charter: NoCharter,
    attributes: [],
  }
  let update_target : @app.ProductFormTarget = {
    version: @app.product_form_target_version,
    workspace: fa_ws_ref("blank-charter"),
    form_id: "form-update",
    revision: 2L,
    mode: UpdateForm(
      kind=Product,
      patch=@app.UpdateProductPatch::empty(
        bundle_label="kb/billing",
        document_path="/product.md",
        expected_fingerprint=fp,
      ),
    ),
    visible: {
      title: "Billing",
      description: Some("Invoicing"),
      owner: None,
      version: None,
      versioning_strategy: None,
      lifecycle: None,
      component_kind: None,
      tags: [],
      repositories: [],
      charter: InlineCharter(
        preamble="",
        why_it_exists=None,
        who_it_serves=None,
        what_it_does_not_do=None,
      ),
      attributes: [],
      cleared_fields: [],
    },
    requested_fields: [],
  }
  let update_elig = @server_core.compute_product_form_eligibility(
    update_target,
    stored=Some(update_stored),
    writable_bundles=["kb/billing"],
  )
  let update_overlay = @server_core.verify_and_overlay_form_suggestions(
    update_elig,
    {
      suggestions: [
        {
          field: CharterWhy,
          value: TextValue("Ensures accurate invoices."),
          rationale: "Grounded.",
          source_ids: ["src-1"],
        },
      ],
      note: None,
    },
    allowed_source_ids=["src-1"],
    writable_bundles=["kb/billing"],
  )
  @expect.expect_all(s => {
    s.expect(create_elig.eligible_fields.contains(CharterPreamble)).to_be_true()
    s.expect(create_elig.eligible_fields.contains(CharterWhy)).to_be_true()
    s.expect(create_elig.eligible_fields.contains(CharterWho)).to_be_true()
    s.expect(create_elig.eligible_fields.contains(CharterNot)).to_be_true()
    s.expect(update_elig.eligible_fields.contains(CharterPreamble)).to_be_true()
    s.expect(update_elig.eligible_fields.contains(CharterWhy)).to_be_true()
    s.expect(update_elig.eligible_fields.contains(CharterWho)).to_be_true()
    s.expect(update_elig.eligible_fields.contains(CharterNot)).to_be_true()
    let create_charter_ok = match create_overlay.candidate_save_mode {
      Create(draft) =>
        match draft.charter {
          Some(Inline(preamble="Handles checkout flows.", ..)) => true
          _ => false
        }
      _ => false
    }
    let update_charter_ok = match update_overlay.candidate_save_mode {
      Update(patch) =>
        match patch.charter {
          Set(Inline(why_it_exists=Some("Ensures accurate invoices."), ..)) =>
            true
          _ => false
        }
      _ => false
    }
    s.expect(create_charter_ok).to_be_true()
    s.expect(update_charter_ok).to_be_true()
  })
}

///|
test "regression: stored complex attribute stays locked across upsert/remove, case-variant clear stays locked, and cleared inline charter edit succeeds" {
  let fp = "fnv1a64:deadbeef00000009:200"
  let stored : @server_core.StoredProductFormBaseline = {
    kind: Product,
    bundle_label: "kb/billing",
    document_path: "/product.md",
    access: ReadWrite,
    fingerprint: fp,
    title: "Billing",
    description: Some("Invoicing"),
    owner: None,
    version: None,
    versioning_strategy: None,
    lifecycle: None,
    component_kind: None,
    tags: [],
    repositories: [],
    charter: InlineCharter(
      preamble="Stored preamble.",
      why_it_exists=Some("Stored why."),
      who_it_serves=None,
      what_it_does_not_do=None,
    ),
    attributes: [
      { key: "x-config", value: "{\"tier\":1}", is_scalar: false, },
      { key: "x-tier", value: "", is_scalar: true, },
    ],
  }
  let base_patch = @app.UpdateProductPatch::empty(
    bundle_label="kb/billing",
    document_path="/product.md",
    expected_fingerprint=fp,
  )
  // 1. Client tries to convert stored complex `x-config` to blank scalar via
  //    `attributes_upsert`, clears inline charter (`patch.charter = Clear`)
  //    while staying in Inline mode, and passes case-variant `x-Tier` in
  //    `cleared_fields`.
  let target_upsert : @app.ProductFormTarget = {
    version: @app.product_form_target_version,
    workspace: fa_ws_ref("complex-guard"),
    form_id: "edit-complex",
    revision: 1L,
    mode: UpdateForm(kind=Product, patch={
      ..base_patch,
      charter: Clear,
      attributes_upsert: [{ key: "x-config", value: "", is_scalar: true, }],
    }),
    visible: {
      title: "Billing",
      description: Some("Invoicing"),
      owner: None,
      version: None,
      versioning_strategy: None,
      lifecycle: None,
      component_kind: None,
      tags: [],
      repositories: [],
      charter: InlineCharter(
        preamble="",
        why_it_exists=None,
        who_it_serves=None,
        what_it_does_not_do=None,
      ),
      attributes: [
        { key: "x-config", value: "", is_scalar: true, },
        { key: "x-tier", value: "", is_scalar: true, },
      ],
      cleared_fields: [CustomAttribute(key="x-Tier")],
    },
    requested_fields: [],
  }
  let elig = @server_core.compute_product_form_eligibility(
    target_upsert,
    stored=Some(stored),
    writable_bundles=["kb/billing"],
  )
  // 2. Requesting `x-config` after `attributes_remove` MUST fail as unsupported.
  let remove_req_rejected = try {
    ignore(
      @server_core.compute_product_form_eligibility(
        {
          ..target_upsert,
          mode: UpdateForm(kind=Product, patch={
            ..base_patch,
            charter: Clear,
            attributes_remove: ["x-config"],
          }),
          requested_fields: [CustomAttribute(key="x-config")],
        },
        stored=Some(stored),
        writable_bundles=["kb/billing"],
      ),
    )
    false
  } catch {
    UnsupportedRequestedField(field=CustomAttribute(key="x-config"), ..) => true
    _ => false
  }
  @expect.expect_all(s => {
    // Stored complex `x-config` NEVER enters supported or eligible fields!
    s
    .expect(elig.supported_fields.contains(CustomAttribute(key="x-config")))
    .to_be_false()
    s
    .expect(elig.eligible_fields.contains(CustomAttribute(key="x-config")))
    .to_be_false()
    // Case-variant cleared `x-Tier` locks `x-tier`!
    s
    .expect(elig.eligible_fields.contains(CustomAttribute(key="x-tier")))
    .to_be_false()
    s
    .expect(elig.locked_fields.contains(CustomAttribute(key="x-tier")))
    .to_be_true()
    // Cleared stored inline charter subfields stay locked, blank subfields stay eligible!
    s.expect(elig.eligible_fields.contains(CharterPreamble)).to_be_false()
    s.expect(elig.eligible_fields.contains(CharterWhy)).to_be_false()
    s.expect(elig.eligible_fields.contains(CharterWho)).to_be_true()
    s.expect(elig.eligible_fields.contains(CharterNot)).to_be_true()
    s.expect(remove_req_rejected).to_be_true()
  })
}
