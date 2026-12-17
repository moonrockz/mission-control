// View tests for `apps/web/products` covering every scenario of
// `specs/app/products/spec.md` (Task 7.3).

///|
fn products_test_model(reply : @app.WorkspaceProducts) -> @state.Model raise {
  let project_id = @app.ProjectId("urn:mc:proj:p-00000001")
  let project : @app.Project = {
    id: project_id,
    title: @app.ProjectTitle("Workspace"),
    caption: None,
    name: "workspace",
    demo: false,
    registration: None,
    parent: None,
    backend: @app.BackendId::folder(),
    path: "/code/workspace",
    folder: Present,
    added: @app.UnixMillis(1000L),
    opened: None,
  }
  let ws : @app.Workspace = {
    id: @app.WorkspaceId("urn:mc:ws:w-00000001"),
    name: @app.WorkspaceName("main"),
    path: "/code/workspace",
    position: Unversioned,
    backend: @app.BackendId::folder(),
    folder: Present,
    opened: None,
  }
  let mut m = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      ProjectsListed([project]),
      HashChanged(ProjectRoute(project_id)),
      WorkspacesListed(
        project_id,
        Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
      ),
      ActionChosen(SelectStripItem(Products)),
      ProductsListed(ws.id, reply),
    ] {
    m = @state.step(m, msg).0
  }
  m
}

///|
test "Products view renders Landscape Graph SVG and accessible Connections table" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ledger = mk_comp("Ledger", "kb/billing", "/ledger/component.md")
  let api = mk_comp("API", "kb/billing", "/api/component.md", connections=[
    {
      target_kind: Component,
      target_bundle: "kb/billing",
      target_path: "/ledger/component.md",
      target_title: "Ledger",
      relation: "calls",
      protocol: Some("gRPC"),
      description: Some("Writes ledger records"),
      from_depends_on: false,
    },
  ])
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [
      mk_prod("Billing", "kb/billing", "/product.md", version=Some("2.1.0"), components=[
        api, ledger,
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
  let m = products_test_model(Available(report))
  let html = @products.view(m, emit).render_to_string()
  assert_true(html.contains("Landscape Graph"))
  assert_true(html.contains("<svg"))
  assert_true(html.contains("Connections (1)"))
  assert_true(html.contains("gRPC"))
  assert_true(html.contains("Writes ledger records"))
}

///|
test "Products view renders product suite Overview with custom attributes, charter, member products, requirements, and switches to Graph tab" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let word_ref : @app.ProductRef = {
    bundle_label: "kb/office",
    document_path: "/word/product.md",
    title: "Word",
  }
  let suite : @app.DeclaredProduct = {
    kind: Suite,
    title: "Microsoft Office",
    description: "Integrated productivity suite.",
    bundle_label: "kb/office",
    document_path: "/suite.md",
    access: ReadWrite,
    document_fingerprint: Some("fp-office"),
    lifecycle: Some(Active),
    owner: Some("workplace-it"),
    version: Some("365"),
    versioning_strategy: Some(Custom("rolling")),
    suite: None,
    member_products: [word_ref],
    tags: [],
    repositories: [],
    source_paths: [],
    attributes: [
      { key: "x-license-tier", value: "enterprise", is_scalar: true, },
      { key: "x-subscription", value: "Office 365", is_scalar: true, },
    ],
    charter: Present({
      source: InlineSection,
      title: "Charter",
      preamble: "Deliver productivity apps across platforms.",
      body: "Deliver productivity apps across platforms.",
      why_it_exists: Some("Unified authoring."),
      who_it_serves: Some("Knowledge workers."),
      what_it_does_not_do: None,
    }),
    requirements: [
      {
        bundle_label: "kb/office",
        document_path: "/reqs/v2.md",
        title: "Suite Sync Spec",
        version: Some("2.1.0"),
        date: Some("2026-12-09"),
        status: Some("active"),
        declared_type: None,
      },
    ],
    connections: [],
    components: [],
    shared_components: [],
    policy: None,
    problem_count: 0,
    declared_type: None,
  }
  let word = mk_prod(
    "Word",
    "kb/office",
    "/word/product.md",
    version=Some("2024"),
  )
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [suite, word],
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
  let m0 = products_test_model(Available(report))
  let m1 = @state.step(
      m0,
      ProductsSelectionChosen(SelectedProduct("kb/office", "/suite.md")),
    ).0
  let overview_html = @products.view(m1, emit).render_to_string()
  assert_true(overview_html.contains("Microsoft Office"))
  assert_true(overview_html.contains("Suite"))
  assert_true(overview_html.contains("365"))
  assert_true(overview_html.contains("x-subscription=Office 365"))
  assert_true(overview_html.contains("x-license-tier=enterprise"))
  assert_true(
    overview_html.contains("Deliver productivity apps across platforms."),
  )
  assert_true(overview_html.contains("Member Products (1)"))
  assert_true(overview_html.contains("+ New member product"))
  assert_true(overview_html.contains("Word"))
  assert_true(overview_html.contains("Suite Sync Spec"))

  let m2 = @state.step(m1, ProductDetailTabChosen(Graph)).0
  let graph_html = @products.view(m2, emit).render_to_string()
  assert_true(graph_html.contains("Component Interaction Graph"))
  assert_true(graph_html.contains("<svg"))
}

///|
test "Products view renders empty state naming type: Product and ## Charter" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [],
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
  let m = products_test_model(Available(report))
  let html = @products.view(m, emit).render_to_string()
  assert_true(html.contains("No products are declared"))
  assert_true(html.contains("Create product"))
  assert_true(html.contains("Create product suite"))
  assert_true(html.contains("Create component"))
  assert_true(html.contains("type: Product"))
  assert_true(html.contains("## Charter"))
}

///|
test "Products view renders Warning findings with mc-pill-warn and scopes cross-bundle linked Charter findings" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let prod : @app.DeclaredProduct = {
    ..mk_prod("Billing", "kb/billing", "/product.md"),
    charter: Present({
      source: LinkedDocument(
        bundle_label="kb/shared",
        document_path="/charter.md",
      ),
      title: "Billing Charter",
      preamble: "Billing purpose.",
      body: "Billing purpose.",
      why_it_exists: None,
      who_it_serves: None,
      what_it_does_not_do: None,
    }),
    problem_count: 1,
  }
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [prod],
    standalone_components: [],
    capabilities: [],
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: None,
    trashed_items: [],
    writable_bundles: ["kb/billing"],
    findings: [
      {
        rule: "version-strategy-mismatch",
        severity: Warning,
        bundle_label: "kb/billing",
        document_path: "/product.md",
        message: "Version does not match semver.",
      },
      {
        rule: "charter-recommended-section",
        severity: Info,
        bundle_label: "kb/shared",
        document_path: "/charter.md",
        message: "Shared charter omits Why it exists.",
      },
      {
        rule: "charter-recommended-section",
        severity: Info,
        bundle_label: "kb/billing",
        document_path: "/charter.md",
        message: "Unrelated local charter finding.",
      },
    ],
    problems: [],
  }
  let m0 = products_test_model(Available(report))
  let m1 = @state.step(
      m0,
      ProductsSelectionChosen(SelectedProduct("kb/billing", "/product.md")),
    ).0
  let html = @products.view(m1, emit).render_to_string()
  assert_true(html.contains("Linked · kb/shared:/charter.md"))
  assert_true(html.contains("Validation Findings (2)"))
  assert_true(html.contains("class=\"mc-pill-warn\">warning<"))
  assert_true(html.contains("Shared charter omits Why it exists."))
  assert_false(html.contains("Unrelated local charter finding."))
}

///|
test "Products studio renders Form and OKF Markdown preview, flags reserved attribute key, and shows Archive, Recycle Bin, and active-children prompt" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let billing = mk_prod("Billing", "kb/billing", "/product.md")
  let archived_comp : @app.ArchivedProductResource = {
    kind: Component,
    title: "Legacy Cron",
    description: "Old batch worker.",
    bundle_label: "kb/billing",
    document_path: "/components/legacy.md",
    access: ReadWrite,
    document_fingerprint: "fp-arch",
    version: Some("0.9.0"),
    versioning_strategy: Some(SemVer),
    lifecycle: Some(Deprecated),
    owner: Some("finance"),
    component_kind: Some("worker"),
    archived_at: Some("2026-12-10"),
    archived_note: Some("Replaced by event worker"),
    suite: None,
    member_products: [],
    attributes: [],
    charter: Missing,
    requirements: [],
    connections: [],
    declared_type: None,
  }
  let trash_entry : @app.TrashedProductEntry = {
    id: "01JTRASH000000000000000001",
    kind: Product,
    title: "Spike",
    bundle_label: "kb/spike",
    document_path: "/product.md",
    was_archived: false,
    trashed_at: "2026-12-11T10:00:00Z",
    files: [{ original_path: "kb/spike/product.md", fingerprint: "fp-s", }],
  }
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [billing],
    standalone_components: [],
    capabilities: [],
    archived_products: [],
    archived_components: [archived_comp],
    archived_capabilities: [],
    baseline_policy: None,
    trashed_items: [trash_entry],
    writable_bundles: ["kb/billing"],
    findings: [],
    problems: [],
  }
  let m0 = products_test_model(Available(report))

  // Open studio and add reserved key "owner" -> flags collision and disables save.
  let m1 = @state.step(
      m0,
      ProductsAction(
        StartCreate(
          kind=Product,
          suite=None,
          parent_product=None,
          default_bundle=None,
        ),
      ),
    ).0
  let m2 = @state.step(m1, ProductsAction(SetDraftTitle("Payments"))).0
  let m3 = @state.step(m2, ProductsAction(AddDraftAttribute)).0
  let m4 = @state.step(m3, ProductsAction(UpdateDraftAttributeKey(0, "owner"))).0
  let studio_html = @products.view(m4, emit).render_to_string()
  assert_true(studio_html.contains("OKF Markdown"))
  assert_true(studio_html.contains("Existing bundles"))
  assert_true(studio_html.contains("Canonical locations"))
  assert_true(studio_html.contains("Custom path"))
  assert_true(studio_html.contains("docs/kb"))
  assert_true(studio_html.contains("kb/billing"))
  assert_true(studio_html.contains("reserved by OKF or ProductProfile"))
  assert_true(studio_html.contains("disabled"))

  // Zero-bundle workspace renders the grouped bundle picker defaulting to `kb` with canonical options and Custom path.
  let empty_report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [],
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
  let m_empty = @state.step(
      products_test_model(Available(empty_report)),
      ProductsAction(
        StartCreate(
          kind=Product,
          suite=None,
          parent_product=None,
          default_bundle=None,
        ),
      ),
    ).0
  let empty_studio_html = @products.view(m_empty, emit).render_to_string()
  assert_true(empty_studio_html.contains("Canonical locations"))
  assert_true(empty_studio_html.contains("kb/product"))
  assert_true(empty_studio_html.contains("docs/kb"))
  assert_true(empty_studio_html.contains("Custom path"))
  assert_true(empty_studio_html.contains("/products/product/product.md"))
  assert_false(empty_studio_html.contains("id=\"mc-studio-bundle-dir\""))

  // Selecting Custom path reveals the free-text bundle directory input.
  let m_custom = @state.step(m_empty, ProductsAction(OpenCustomBundlePath)).0
  let custom_studio_html = @products.view(m_custom, emit).render_to_string()
  assert_true(custom_studio_html.contains("id=\"mc-studio-bundle-dir\""))

  // Toggle to OKF Markdown preview tab and supply preview reply.
  let m5 = @state.step(m4, ProductsAction(SelectStudioTab(OkfMarkdown))).0
  let m6 = @state.step(
      m5,
      ProductPreviewReplied(
        mk_ws(),
        1,
        Available(
          markdown="---\ntype: Product\ntitle: Payments\n---\n",
          target_bundle="kb/billing",
          target_path="/payments.md",
          findings=[],
          additional_files=[],
        ),
      ),
    ).0
  let preview_html = @products.view(m6, emit).render_to_string()
  assert_true(preview_html.contains("ProductProfile validation passed"))
  assert_true(preview_html.contains("kb/billing:/payments.md"))

  // Archive view lists archived component and provides Restore to active & Move to bin.
  let m_arch = @state.step(m0, ProductsSelectionChosen(ArchiveList)).0
  let arch_html = @products.view(m_arch, emit).render_to_string()
  assert_true(arch_html.contains("Legacy Cron"))
  assert_true(arch_html.contains("Restore to active"))
  assert_true(arch_html.contains("Move to bin"))

  // Recycle bin view shows two-step confirmation for permanent delete.
  let m_bin = @state.step(m0, ProductsSelectionChosen(RecycleBin)).0
  let bin_html = @products.view(m_bin, emit).render_to_string()
  assert_true(bin_html.contains("Spike"))
  assert_true(bin_html.contains("Delete permanently"))
  assert_false(bin_html.contains("Delete file"))
  let m_confirm = @state.step(
      m_bin,
      ProductsAction(PromptPurgeSingle(entry_id=trash_entry.id)),
    ).0
  let confirm_html = @products.view(m_confirm, emit).render_to_string()
  assert_true(confirm_html.contains("Delete file"))

  // Active-children prompt renders Archive together / Keep children active / Cancel.
  let m_sel = @state.step(
      m0,
      ProductsSelectionChosen(SelectedProduct("kb/billing", "/product.md")),
    ).0
  let m_req = @state.step(
      m_sel,
      ProductsAction(
        RequestArchive(
          bundle_label="kb/billing",
          document_path="/product.md",
          title="Billing",
          expected_fingerprint="fp-prod",
          note=None,
        ),
      ),
    ).0
  let m_blocked = @state.step(
      m_req,
      ProductMutationReplied(
        mk_ws(),
        BlockedByActiveChildren(children=[
          {
            bundle_label: "kb/billing",
            document_path: "/components/api.md",
            title: "Billing API",
            document_fingerprint: "fp-api",
          },
        ]),
      ),
    ).0
  let blocked_html = @products.view(m_blocked, emit).render_to_string()
  assert_true(blocked_html.contains("Billing API"))
  assert_true(blocked_html.contains("Archive together"))
  assert_true(blocked_html.contains("Keep children active"))

  // Custom lifecycle value (e.g. "beta") renders a selected "Custom: beta" option in studio.
  let beta_prod : @app.DeclaredProduct = {
    ..billing,
    lifecycle: Some(Custom("beta")),
  }
  let beta_report : @app.ProductsReport = { ..report, products: [beta_prod], }
  let m_beta0 = products_test_model(Available(beta_report))
  let m_beta1 = @state.step(
      m_beta0,
      ProductsAction(
        StartEditProduct(
          bundle_label="kb/billing",
          document_path="/product.md",
          focus_charter=false,
        ),
      ),
    ).0
  let beta_html = @products.view(m_beta1, emit).render_to_string()
  assert_true(beta_html.contains("Custom: beta"))
}

///|
test "Products Studio Assist form renders disclosure, inline review cards, grounded/ungrounded badges, and placement confirmation" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = mk_ws()
  let proj = try! @app.ProjectId("urn:mc:proj:p-00000001")
  let empty : @app.ProductsReport = {
    capabilities: [],
    archived_capabilities: [],
    baseline_policy: None,
    workspace: ws,
    products: [],
    standalone_components: [],
    archived_products: [],
    archived_components: [],
    trashed_items: [],
    writable_bundles: [],
    findings: [],
    problems: [],
  }
  let m0 = products_test_model(Available(empty))
  let m1 = @state.step(
      m0,
      ProductsAction(
        StartCreate(
          kind=Product,
          suite=None,
          parent_product=None,
          default_bundle=None,
        ),
      ),
    ).0
  let m2 = @state.step(
      m1,
      ProductsAction(SelectDraftBundlePreset(PerResourceKb)),
    ).0
  let m3 = @state.step(m2, ProductsAction(SetDraftTitle("Alpha"))).0
  let m4 = @state.step(m3, FormAssistAction(ToggleAssistPanel)).0
  let m5 = @state.step(
      m4,
      FormAssistProvidersLoaded(1, [
        {
          id: "claude",
          display_name: "Claude Code",
          availability: Available(version="1.0.0"),
          declared_capabilities: {
            stream_granularity: TokenDeltas,
            can_resume: true,
            structured_output: true,
            allowed_mutations: [ReadOnly],
          },
          effective_allowed_mutations: [ReadOnly],
          is_default: true,
          is_preferred: true,
          models: [{ id: "claude-sonnet", efforts: [Low, Medium, High], }],
          default_efforts: [Low, Medium, High],
        },
      ]),
    ).0
  let compose_html = @products.view(m5, emit).render_to_string()
  assert_true(compose_html.contains("id=\"mc-studio-assist-btn\""))
  assert_true(compose_html.contains("id=\"mc-studio-assist-panel\""))
  assert_true(compose_html.contains("Zero workspace files are modified"))
  assert_true(compose_html.contains("Claude Code"))

  let m6 = @state.step(m5, FormAssistAction(ToggleRequestedField(Title))).0
  let m7 = @state.step(m6, FormAssistAction(SubmitAssistForm)).0
  let cid = m7.products_authoring.assist.pending_start_request_id().unwrap()
  let m8 = @state.step(
      m7,
      AgentStartSucceeded(cid, {
        session_id: "sess-ui-1",
        turn_id: "turn-1",
        start_sequence: 2L,
      }),
    ).0
  let orig_dest : @app.ProductDestinationExpectation = CreateDestination(
    bundle_dir="kb/alpha",
    document_path="/product.md",
    bootstrap_bundle=true,
    bundle_exists=false,
    document_exists=false,
  )
  let prop_dest : @app.ProductDestinationExpectation = CreateDestination(
    bundle_dir="kb/beta",
    document_path="/product.md",
    bootstrap_bundle=true,
    bundle_exists=false,
    document_exists=false,
  )
  let outcome : @app.ProductFormAssistOutcome = {
    version: @app.product_form_outcome_version,
    workspace: { project: proj, workspace: ws, },
    form_id: m8.products_authoring.active_form_id,
    revision: m8.products_authoring.draft_revision,
    binding: {
      project: proj,
      workspace: ws,
      registered_root: "/repo",
      physical_root: "/repo",
      repo_identity: "/repo",
      branch: None,
      head_tip: None,
      workspace_generation: 0L,
    },
    expected_fingerprint: None,
    default_destination: orig_dest,
    sources: [
      {
        id: "src-1",
        label: "README.md",
        category: "repo_doc",
        excerpt_truncated: false,
      },
    ],
    omissions: [
      {
        category: "mount",
        omitted_count: 3,
        reason: "candidate limit reached",
      },
    ],
    status: SuggestionsReady(
      suggestions=[
        {
          field: Title,
          value: TextValue("Beta"),
          rationale: "From README heading.",
          source_ids: ["src-1"],
          grounded: true,
        },
        {
          field: Description,
          value: TextValue("Grounded summary."),
          rationale: "From README.",
          source_ids: [],
          grounded: false,
        },
      ],
      findings=[],
      placement_impact=Some({
        original_bundle_dir: "kb/alpha",
        original_document_path: "/product.md",
        original_bootstrap_bundle: true,
        proposed_bundle_dir: "kb/beta",
        proposed_document_path: "/product.md",
        proposed_bootstrap_bundle: true,
        changes_destination: true,
        original_precondition: orig_dest,
        proposed_precondition: prop_dest,
      }),
    ),
  }
  let m9 = @state.step(
      m8,
      AgentSessionEventReceived({
        session_id: "sess-ui-1",
        sequence: 5L,
        turn_id: Some("turn-1"),
        payload: TurnCompleted(
          turn_id="turn-1",
          answer="2 verified suggestion(s) ready.",
          structured_output=Some(outcome.to_json()),
          usage=None,
        ),
      }),
    ).0
  let review_html = @products.view(m9, emit).render_to_string()
  assert_true(review_html.contains("data-assist-suggestion-field=\"title\""))
  assert_true(
    review_html.contains("data-assist-suggestion-field=\"description\""),
  )
  assert_true(review_html.contains("README.md"))
  assert_true(review_html.contains("Ungrounded"))
  assert_true(review_html.contains("Confirm destination placement change"))
  assert_true(review_html.contains("id=\"mc-assist-apply-selected\""))
  // Expand Sources & omissions and verify `omitted_count` is rendered.
  let m10 = @state.step(m9, FormAssistAction(ToggleAssistSources)).0
  let sources_html = @products.view(m10, emit).render_to_string()
  assert_true(sources_html.contains("mount (3): candidate limit reached"))
  // Trigger SubsetPreviewFailed and verify `id="mc-assist-status"` is unique (not duplicated).
  let (m_sub, fx_sub) = @state.step(
    @state.step(m9, FormAssistAction(ToggleSuggestionSelected(Title))).0,
    FormAssistAction(ApplySelectedSuggestions),
  )
  let mut seq = 0
  for eff in fx_sub {
    if eff is Call(PreviewProductAssistSubset(s, _)) {
      seq = s
    }
  }
  let m_err = @state.step(
      m_sub,
      ProductAssistSubsetPreviewReplied(mk_ws(), seq, Unavailable("conflict")),
    ).0
  let err_html = @products.view(m_err, emit).render_to_string()
  assert_true(err_html.contains("id=\"mc-assist-preview-error\""))
  assert_eq(err_html.split("id=\"mc-assist-status\"").collect().length(), 2)
}

///|
test "Products renders Capabilities view, Policy & Applicability card, Shared components, and Back focus return" {
  let policy : @app.PolicyApplicabilitySummary = {
    effective_minimum: SeparateActors,
    proposed_minimum: Some(IndependentReview),
    obligations: [Require("quorum")],
    proposed_obligations: [],
    classification: Classified(
      scheme="demo-impact-v1",
      category="shared",
      status=Proposed,
      reason=Some("Shared across products"),
      provenance=Declared,
    ),
    unknown_classification: false,
    matched_rules: [
      {
        rule_id: "suite-shared",
        scheme: "demo-impact-v1",
        status: Proposed,
        authority: "Suite: Demo Suite",
        minimum: IndependentReview,
        obligations: [Require("quorum")],
        rationale: Some("Shared modules require independent review"),
      },
    ],
    conflicts: [],
  }
  let cap : @app.DeclaredCapability = {
    title: "Find reusable code",
    description: "Help engineers locate shared capabilities before reimplementing.",
    bundle_label: "kb",
    document_path: "/capabilities/reuse.md",
    access: ReadWrite,
    availability: Some(Proposed),
    components: [
      {
        title: "Policy Engine",
        bundle_label: "kb",
        document_path: "/shared/policy.md",
      },
    ],
    source_paths: ["pkgs/okf/product"],
    linked_documents: [
      { title: "Reuse PRD", bundle_label: "kb", document_path: "/docs/prd.md", },
    ],
    attributes: [],
    policy: Some(policy),
    problem_count: 0,
    declared_type: None,
  }
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [],
    standalone_components: [],
    capabilities: [cap],
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: Some(policy),
    trashed_items: [],
    writable_bundles: ["kb"],
    findings: [],
    problems: [],
  }
  let pid = @app.ProjectId("urn:mc:proj:p-00000001")
  let m0 = products_test_model(Available(report))
  let m1 = @state.step(
      m0,
      TodayOpenWorkCapability(pid, mk_ws(), "DEMO-42", "/capabilities/reuse.md"),
    ).0
  let emit : @cmd.Emit[@state.Msg] = _ => @cmd.none
  let html = @products.view(m1, emit).render_to_string()
  assert_true(html.contains("Back · DEMO-42 in focus"))
  assert_true(html.contains("Find reusable code"))
  assert_true(html.contains("proposed"))
  assert_true(html.contains("Policy Engine"))
  assert_true(html.contains("pkgs/okf/product"))
  assert_true(html.contains("Open Reuse PRD"))
  assert_true(html.contains("Policy &amp; Applicability"))
  assert_true(html.contains("Proposed: Independent review (Tier 2)"))
  assert_true(html.contains("Suite: Demo Suite"))
}

///|
test "Studio Assist form renders Custom model option, shared provider brand marks, and updated disclosure" {
  let emit : @cmd.Emit[@state.Msg] = _ => @cmd.none
  let empty : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [],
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
  let m0 = products_test_model(Available(empty))
  let m1 = @state.step(
      m0,
      ProductsAction(
        StartCreate(
          kind=Product,
          suite=None,
          parent_product=None,
          default_bundle=None,
        ),
      ),
    ).0
  let m2 = @state.step(m1, FormAssistAction(ToggleAssistPanel)).0
  let m3 = @state.step(
      m2,
      FormAssistProvidersLoaded(1, [
        {
          id: "claude",
          display_name: "Claude Code",
          availability: Available(version="2.0.0"),
          declared_capabilities: {
            stream_granularity: TokenDeltas,
            can_resume: true,
            structured_output: true,
            allowed_mutations: [ReadOnly],
          },
          effective_allowed_mutations: [ReadOnly],
          is_default: true,
          is_preferred: true,
          models: [{ id: "claude-sonnet-4-6", efforts: [Low, High], }],
          default_efforts: [Low, Medium, High],
        },
        {
          id: "codex",
          display_name: "Codex",
          availability: Available(version="1.0.0"),
          declared_capabilities: {
            stream_granularity: TokenDeltas,
            can_resume: true,
            structured_output: true,
            allowed_mutations: [ReadOnly],
          },
          effective_allowed_mutations: [ReadOnly],
          is_default: false,
          is_preferred: false,
          models: [{ id: "gpt-5.4", efforts: [Medium], }],
          default_efforts: [Medium],
        },
      ]),
    ).0
  let html = @products.view(m3, emit).render_to_string()
  assert_true(html.contains("data-agent-brand=\"claude\""))
  assert_true(html.contains("value=\"__custom__\""))
  assert_true(html.contains("Custom…"))
  assert_true(html.contains("Sonnet 4.6"))
  assert_true(html.contains("short mode/identity label"))
  assert_true(
    html.contains(
      "verified suggestion outcome (including any Title placement impact)",
    ),
  )
  assert_false(html.contains("id=\"mc-assist-custom-model\""))

  // Choosing Custom… shows the custom model input and disables submit while blank; selecting Codex swaps brand mark.
  let m4 = @state.step(m3, FormAssistAction(ChooseAssistModel("", true))).0
  let custom_html = @products.view(m4, emit).render_to_string()
  assert_true(custom_html.contains("id=\"mc-assist-custom-model\""))
  assert_false(custom_html.contains("id=\"mc-assist-effort\""))
  let m5 = @state.step(m4, FormAssistAction(SelectAssistProvider("codex"))).0
  let codex_html = @products.view(m5, emit).render_to_string()
  assert_true(codex_html.contains("data-agent-brand=\"codex\""))
  assert_true(codex_html.contains("GPT-5.4"))
}

///|
test "Products shows the declared type of a suite, its component, its requirements, a capability and an archived suite" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let declared = (name : String, label : String) => {
    Some(
      ({ iri: "https://acme.example/terms#\{name}", label, } : @app.DeclaredType),
    )
  }
  let suite_type = declared("EnterpriseSuite", "Enterprise Suite")
  let base = mk_prod("Office", "kb", "/suite.md")
  let pipeline = {
    ..mk_comp("Feed", "kb", "/feed.md"),
    kind: Some("service"),
    declared_type: declared("DataPipeline", "Data Pipeline"),
  }
  let suite : @app.DeclaredProduct = {
    ..base,
    kind: Suite,
    declared_type: suite_type,
    components: [pipeline],
    requirements: [
      {
        title: "Terms",
        bundle_label: "kb",
        document_path: "/terms.md",
        version: None,
        date: None,
        status: None,
        declared_type: declared("Contract", "Contract Terms"),
      },
    ],
  }
  let report : @app.ProductsReport = {
    workspace: mk_ws(),
    products: [suite, mk_prod("Word", "kb", "/word.md")],
    standalone_components: [
      { ..pipeline, title: "Import", document_path: "/import.md", },
    ],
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
        declared_type: declared("Regulated", "Regulated Capability"),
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
        declared_type: suite_type,
      },
    ],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: None,
    trashed_items: [],
    writable_bundles: ["kb"],
    findings: [],
    problems: [],
  }
  let model = products_test_model(Available(report))
  let show = (selection : @state.ProductsSelection) => {
    @products.view(
      @state.step(model, ProductsSelectionChosen(selection)).0,
      emit,
    ).render_to_string()
  }
  // The declared type comes first, and the built-in type after it.
  let suite_pills = "class=\"mc-pill-brand\">Enterprise Suite</span><span class=\"mc-chip-tag\">Suite</span>"
  let suite_html = show(SelectedProduct("kb", "/suite.md"))
  assert_true(suite_html.contains(suite_pills))
  assert_true(
    suite_html.contains("title=\"https://acme.example/terms#EnterpriseSuite\""),
  )
  assert_true(suite_html.contains(">Data Pipeline</span>"))
  assert_true(suite_html.contains(">service</span>"))
  assert_true(suite_html.contains(">Contract Terms</span>"))
  // A resource of a built-in type shows only that type.
  let word_html = show(SelectedProduct("kb", "/word.md"))
  assert_true(
    word_html.contains("<span class=\"mc-pill-brand\">Product</span>"),
  )
  let import_html = show(SelectedStandaloneComponent("kb", "/import.md"))
  assert_true(
    import_html.contains(
      ">Data Pipeline</span><span class=\"mc-chip-tag\">Standalone Component</span>",
    ),
  )
  assert_true(import_html.contains(">service</span>"))
  // The archive and the form have the full name of the built-in type.
  let full_pills = "class=\"mc-pill-brand\">Enterprise Suite</span><span class=\"mc-chip-tag\">Product Suite</span>"
  assert_true(show(ArchiveList).contains(full_pills))
  assert_true(show(ArchivedDetail("kb", "/old.md")).contains(full_pills))
  let capability = @state.step(
      model,
      ActionChosen(SetProductsMode(Capabilities)),
    ).0
  let capability_html = @products.view(
    @state.step(
      capability,
      ProductsSelectionChosen(SelectedCapability("kb", "/approve.md")),
    ).0,
    emit,
  ).render_to_string()
  assert_true(
    capability_html.contains(
      ">Regulated Capability</span><span class=\"mc-chip-tag\">Capability</span>",
    ),
  )
  // The form to edit the suite names the same type.
  let edit = @state.step(
      @state.step(
        model,
        ProductsSelectionChosen(SelectedProduct("kb", "/suite.md")),
      ).0,
      ProductsAction(
        StartEditProduct(
          bundle_label="kb",
          document_path="/suite.md",
          focus_charter=false,
        ),
      ),
    ).0
  assert_true(
    @products.view(edit, emit).render_to_string().contains(full_pills),
  )
}
