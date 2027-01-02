// State unit tests for the `Products` strip view, in-place authoring studio,
// Git-committed Archive, and local Recycle Bin (Tasks 7.1 / 5.2).

///|
fn test_ws(n : Int32, path : String, name : String) -> @app.Workspace {
  {
    id: try! @app.WorkspaceId("urn:mc:ws:w-0000000\{n}"),
    name: try! @app.WorkspaceName(name),
    path,
    backend: @app.BackendId::git(),
    folder: Present,
    position: Unversioned,
    opened: None,
  }
}

///|
fn test_product(
  title : String,
  bundle_label : String,
  document_path : String,
  kind~ : @app.ProductKind = Product,
  fingerprint~ : String = "fp-default",
  attributes~ : ReadOnlyArray[@app.ResourceAttribute] = [],
) -> @app.DeclaredProduct {
  {
    kind,
    title,
    description: "",
    bundle_label,
    document_path,
    access: ReadWrite,
    document_fingerprint: Some(fingerprint),
    lifecycle: Some(Active),
    owner: Some("platform"),
    version: Some("1.0.0"),
    versioning_strategy: Some(SemVer),
    suite: None,
    member_products: [],
    tags: [],
    repositories: [],
    source_paths: [],
    attributes,
    charter: Missing,
    requirements: [],
    connections: [],
    components: [],
    shared_components: [],
    policy: None,
    problem_count: 0,
    declared_type: None,
  }
}

///|
fn test_standalone_component(
  title : String,
  bundle_label : String,
  document_path : String,
) -> @app.DeclaredComponent {
  {
    title,
    description: "",
    bundle_label,
    document_path,
    access: ReadWrite,
    document_fingerprint: Some("fp-comp"),
    kind: Some("service"),
    lifecycle: Some(Active),
    owner: Some("payments"),
    version: None,
    versioning_strategy: None,
    repositories: [],
    source_paths: [],
    attributes: [],
    charter: Missing,
    requirements: [],
    connections: [],
    policy: None,
    problem_count: 1,
    declared_type: None,
  }
}

///|
fn empty_report(
  workspace : @app.WorkspaceId,
  products~ : ReadOnlyArray[@app.DeclaredProduct] = [],
  standalone_components~ : ReadOnlyArray[@app.DeclaredComponent] = [],
  capabilities~ : ReadOnlyArray[@app.DeclaredCapability] = [],
  archived_products~ : ReadOnlyArray[@app.ArchivedProductResource] = [],
  archived_components~ : ReadOnlyArray[@app.ArchivedProductResource] = [],
  archived_capabilities~ : ReadOnlyArray[@app.ArchivedCapability] = [],
  baseline_policy~ : @app.PolicyApplicabilitySummary? = None,
  trashed_items~ : ReadOnlyArray[@app.TrashedProductEntry] = [],
  writable_bundles~ : ReadOnlyArray[String] = [],
) -> @app.ProductsReport {
  {
    workspace,
    products,
    standalone_components,
    capabilities,
    archived_products,
    archived_components,
    archived_capabilities,
    baseline_policy,
    trashed_items,
    writable_bundles,
    findings: [],
    problems: [],
  }
}

///|
test "switching to Products strip requests list_products and workspace switch reloads for new workspace" {
  let view = connected_view()
  let w1 = test_ws(1, "/code/research", "main")
  let w2 = test_ws(2, "/code/research-2", "feat")
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([w1, w2], default_id=w1.id)),
    ),
  )
  // Initially not on Products strip -> no list_products call yet.
  assert_eq(view.model.active_products_load(), Idle)

  // Switching to Products strip triggers list_products for w1.
  let (m1, fx1) = step(view.model, ActionChosen(SelectStripItem(Products)))
  assert_eq(m1.strip, Products)
  assert_eq(m1.products_load(w1.id), Loading)
  assert_true(
    fx1
    .iter()
    .any(e => {
      e is Call(ReadWorkspaceProducts({ project, workspace, })) &&
      project == id(1) &&
      workspace == w1.id
    }),
  )

  // Switching workspace while on Products strip keeps Products strip and loads w2.
  let (m2, fx2) = step(
    m1,
    ActionChosen(OpenWorkspace(project(1, "/code/research"), w2)),
  )
  assert_eq(m2.strip, Products)
  assert_eq(m2.products_load(w2.id), Loading)
  assert_true(
    fx2
    .iter()
    .any(e => {
      e is Call(ReadWorkspaceProducts({ project, workspace, })) &&
      project == id(1) &&
      workspace == w2.id
    }),
  )
}

///|
test "Products selection survives bundle order changes, switches Overview/Graph, and handles standalone & failure" {
  let view = connected_view()
  let w1 = test_ws(1, "/code/research", "main")
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  )
  view.send(ActionChosen(SelectStripItem(Products)))

  let billing = test_product("Billing", "kb/billing", "/product.md")
  let auth = test_product("Auth", "kb/auth", "/product.md")
  let cli = test_standalone_component(
    "Standalone CLI", "kb/cli", "/component.md",
  )

  let report1 = empty_report(
    w1.id,
    products=[auth, billing],
    standalone_components=[cli],
    writable_bundles=["kb/auth", "kb/billing"],
  )
  view.send(ProductsListed(w1.id, Available(report1)))
  assert_eq(view.model.products_selection, LandscapeGraph)

  // Select Billing by stable (bundle_label, document_path).
  view.send(
    ProductsSelectionChosen(SelectedProduct("kb/billing", "/product.md")),
  )
  assert_eq(view.model.selected_product().map(p => p.title), Some("Billing"))

  // Switch Overview -> Graph -> Overview.
  assert_eq(view.model.product_detail_tab, Overview)
  view.send(ProductDetailTabChosen(Graph))
  assert_eq(view.model.product_detail_tab, Graph)
  view.send(ProductDetailTabChosen(Overview))
  assert_eq(view.model.product_detail_tab, Overview)

  // Refresh returns products in a different order -> Billing stays selected!
  let report2 = empty_report(
    w1.id,
    products=[billing, auth],
    standalone_components=[cli],
    writable_bundles=["kb/billing", "kb/auth"],
  )
  view.send(ProductsListed(w1.id, Available(report2)))
  assert_eq(
    view.model.products_selection,
    SelectedProduct("kb/billing", "/product.md"),
  )
  assert_eq(view.model.selected_product().map(p => p.title), Some("Billing"))

  // Select standalone component.
  view.send(
    ProductsSelectionChosen(
      SelectedStandaloneComponent("kb/cli", "/component.md"),
    ),
  )
  assert_eq(
    view.model.selected_standalone_component().map(c => c.title),
    Some("Standalone CLI"),
  )

  // Refresh removes that component -> falls back cleanly to LandscapeGraph.
  let report3 = empty_report(w1.id, products=[billing])
  view.send(ProductsListed(w1.id, Available(report3)))
  assert_eq(view.model.products_selection, LandscapeGraph)

  // Transport failure stores Failed(reason).
  view.send(ProductsFailed(w1.id, "hub offline"))
  assert_eq(view.model.active_products_load(), Failed("hub offline"))
  assert_eq(view.model.active_products_report(), None)
}

///|
test "create studio auto-slugs zero-bundle bootstrap, blocks reserved attribute keys, and previews OKF Markdown" {
  let view = connected_view()
  let w1 = test_ws(1, "/code/research", "main")
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  )
  view.send(ActionChosen(SelectStripItem(Products)))
  view.send(ProductsListed(w1.id, Available(empty_report(w1.id))))

  // Start creating a product in a zero-bundle workspace.
  view.send(
    ProductsAction(
      StartCreate(
        kind=Product,
        suite=None,
        parent_product=None,
        default_bundle=None,
      ),
    ),
  )
  assert_eq(view.model.products_selection, CreateDraft)
  guard view.model.products_authoring.draft is Some(d0) else {
    fail("expected create draft")
  }
  assert_true(d0.bootstrap_bundle)
  assert_eq(d0.bundle_dir, "kb")
  assert_eq(d0.document_path, "/products/product/product.md")
  // Empty title blocks Save.
  assert_false(d0.can_save())

  // Typing title updates the canonical document path inside `kb` while keeping bundle_dir stable.
  view.send(ProductsAction(SetDraftTitle("Eventing Scala")))
  guard view.model.products_authoring.draft is Some(d1) else {
    fail("expected draft")
  }
  assert_eq(d1.bundle_dir, "kb")
  assert_eq(d1.document_path, "/products/eventing-scala/product.md")
  assert_true(d1.can_save())

  // Switching to the per-product preset `kb/<slug>` targets a dedicated bundle at `/product.md`.
  view.send(ProductsAction(SelectDraftBundlePreset(PerResourceKb)))
  guard view.model.products_authoring.draft is Some(d1_per) else {
    fail("expected draft")
  }
  assert_eq(d1_per.bundle_dir, "kb/eventing-scala")
  assert_eq(d1_per.document_path, "/product.md")
  assert_true(d1_per.bootstrap_bundle)
  assert_eq(d1_per.bundle_choice, Preset(PerResourceKb))

  // Switching to `docs/kb` uses the docs-rooted shared workspace bundle layout.
  view.send(ProductsAction(SelectDraftBundlePreset(DocsKb)))
  guard view.model.products_authoring.draft is Some(d1_docs) else {
    fail("expected draft")
  }
  assert_eq(d1_docs.bundle_dir, "docs/kb")
  assert_eq(d1_docs.document_path, "/products/eventing-scala/product.md")
  assert_eq(d1_docs.bundle_choice, Preset(DocsKb))

  // Opening Custom path keeps the custom input active while typing.
  view.send(ProductsAction(OpenCustomBundlePath))
  view.send(ProductsAction(SetDraftBundleDir("packages/billing/kb")))
  guard view.model.products_authoring.draft is Some(d1_custom) else {
    fail("expected draft")
  }
  assert_eq(d1_custom.bundle_dir, "packages/billing/kb")
  assert_eq(d1_custom.bundle_choice, CustomBundlePath)
  assert_true(d1_custom.bootstrap_bundle)

  // Switching back to canonical `kb` restores workspace-bundle defaults.
  view.send(ProductsAction(SelectDraftBundlePreset(WorkspaceKb)))
  guard view.model.products_authoring.draft is Some(d1_kb) else {
    fail("expected draft")
  }
  assert_eq(d1_kb.bundle_dir, "kb")
  assert_eq(d1_kb.document_path, "/products/eventing-scala/product.md")
  assert_eq(d1_kb.bundle_choice, Preset(WorkspaceKb))

  // Adding a reserved custom attribute key ("owner") flags collision and blocks Save.
  view.send(ProductsAction(AddDraftAttribute))
  view.send(ProductsAction(UpdateDraftAttributeKey(0, "owner")))
  view.send(ProductsAction(UpdateDraftAttributeValue(0, "team-a")))
  guard view.model.products_authoring.draft is Some(d2) else {
    fail("expected draft")
  }
  assert_false(d2.can_save())
  assert_true(
    d2.validation_issues().iter().any(i => i.message.contains("reserved")),
  )
  let (_, save_blocked_fx) = step(view.model, ProductsAction(SaveDraft))
  assert_eq(save_blocked_fx.length(), 0)

  // Fixing the key to x-tier unblocks Save.
  view.send(ProductsAction(UpdateDraftAttributeKey(0, "x-tier")))
  guard view.model.products_authoring.draft is Some(d3) else {
    fail("expected draft")
  }
  assert_true(d3.can_save())

  // Toggling Form -> OKF Markdown dispatches PreviewProductDraft.
  let (m_preview, fx_preview) = step(
    view.model,
    ProductsAction(SelectStudioTab(OkfMarkdown)),
  )
  assert_eq(m_preview.products_authoring.studio_tab, OkfMarkdown)
  assert_true(fx_preview.iter().any(e => e is Call(PreviewProductDraft(1, _))))

  // Stale preview reply (seq 0) is ignored; matching seq 1 populates PreviewReady.
  let (m_stale, _) = step(
    m_preview,
    ProductPreviewReplied(w1.id, 0, Unavailable("old")),
  )
  assert_eq(m_stale.products_authoring.preview_load, PreviewLoading(1))
  let (m_ready, _) = step(
    m_stale,
    ProductPreviewReplied(
      w1.id,
      1,
      Available(
        markdown="---\ntype: Product\ntitle: Eventing Scala\n---\n",
        target_bundle="kb/eventing-scala",
        target_path="/product.md",
        findings=[],
        additional_files=["kb/eventing-scala/index.md"],
      ),
    ),
  )
  assert_true(m_ready.products_authoring.preview_load is PreviewReady(1, _))
}

///|
test "edit draft emits sparse UpdateProductPatch preserving untouched fields and non-scalar attributes" {
  let prod = test_product(
    "Billing",
    "kb/billing",
    "/product.md",
    fingerprint="fp-1",
    attributes=[
      { key: "x-tier", value: "gold", is_scalar: true, },
      { key: "x-sla", value: "{\"p99\":200}", is_scalar: false, },
    ],
  )
  let draft = ProductStudioDraft::from_product(prod)
  // Unmodified edit produces an all-Keep patch with empty attribute changes.
  guard draft.to_save_mode() is Update(noop_patch) else {
    fail("expected Update patch")
  }
  assert_eq(noop_patch.title, Keep)
  assert_eq(noop_patch.owner, Keep)
  assert_eq(noop_patch.version, Keep)
  assert_eq(noop_patch.attributes_upsert.length(), 0)
  assert_eq(noop_patch.attributes_remove.length(), 0)

  // Changing only version and x-tier leaves x-sla (non-scalar) completely untouched.
  let edited : ProductStudioDraft = {
    ..draft,
    version: "2.0.0",
    attributes: [
      {
        key: "x-tier",
        value: "platinum",
        is_scalar: true,
        original_key: Some("x-tier"),
      },
      {
        key: "x-sla",
        value: "{\"p99\":200}",
        is_scalar: false,
        original_key: Some("x-sla"),
      },
    ],
  }
  guard edited.to_save_mode() is Update(patch) else {
    fail("expected Update patch")
  }
  assert_eq(patch.title, Keep)
  assert_eq(patch.version, Set("2.0.0"))
  assert_eq(patch.attributes_remove.length(), 0)
  assert_eq(patch.attributes_upsert.length(), 1)
  assert_eq(patch.attributes_upsert[0].key, "x-tier")
  assert_eq(patch.attributes_upsert[0].value, "platinum")
}

///|
test "archive active-children prompt handles BlockedByActiveChildren, ChildSetChanged, and Cascade" {
  let view = connected_view()
  let w1 = test_ws(1, "/code/research", "main")
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  )
  view.send(ActionChosen(SelectStripItem(Products)))
  let billing = test_product(
    "Billing",
    "kb/billing",
    "/product.md",
    fingerprint="fp-b",
  )
  view.send(
    ProductsListed(w1.id, Available(empty_report(w1.id, products=[billing]))),
  )

  // Request archive -> sends RefuseIfActiveChildren.
  let (m1, fx1) = step(
    view.model,
    ProductsAction(
      RequestArchive(
        bundle_label="kb/billing",
        document_path="/product.md",
        title="Billing",
        expected_fingerprint="fp-b",
        note=None,
      ),
    ),
  )
  assert_true(
    fx1
    .iter()
    .any(e => {
      e
      is Call(ArchiveProductResource({ children: RefuseIfActiveChildren, .. }))
    }),
  )

  // Server replies BlockedByActiveChildren -> opens children_prompt.
  let child1 : @app.ChildTargetSnapshot = {
    bundle_label: "kb/billing",
    document_path: "/components/api.md",
    title: "API",
    document_fingerprint: "fp-api",
  }
  let (m2, _) = step(
    m1,
    ProductMutationReplied(w1.id, BlockedByActiveChildren(children=[child1])),
  )
  guard m2.products_authoring.children_prompt is Some(prompt) else {
    fail("expected children prompt")
  }
  assert_eq(prompt.children.length(), 1)
  assert_false(prompt.stale_notice)

  // Confirm Cascade -> sends Cascade(expected_children=[child1]).
  let (m3, fx3) = step(m2, ProductsAction(ConfirmChildrenCascade))
  assert_true(
    fx3
    .iter()
    .any(e => e is Call(ArchiveProductResource({ children: Cascade(..), .. }))),
  )

  // Server replies ChildSetChanged -> updates prompt with stale_notice=true.
  let child2 : @app.ChildTargetSnapshot = {
    bundle_label: "kb/billing",
    document_path: "/components/ledger.md",
    title: "Ledger",
    document_fingerprint: "fp-ledger",
  }
  let (m4, _) = step(
    m3,
    ProductMutationReplied(
      w1.id,
      ChildSetChanged(current_children=[child1, child2]),
    ),
  )
  guard m4.products_authoring.children_prompt is Some(prompt2) else {
    fail("expected updated children prompt")
  }
  assert_eq(prompt2.children.length(), 2)
  assert_true(prompt2.stale_notice)

  // Confirm Detach -> sends Detach(expected_children=[child1, child2]).
  let (_, fx5) = step(m4, ProductsAction(ConfirmChildrenDetach))
  assert_true(
    fx5
    .iter()
    .any(e => e is Call(ArchiveProductResource({ children: Detach(..), .. }))),
  )
}

///|
test "recycle bin permanent delete requires two-step confirmation" {
  let view = connected_view()
  let w1 = test_ws(1, "/code/research", "main")
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  )
  view.send(ActionChosen(SelectStripItem(Products)))
  let entry : @app.TrashedProductEntry = {
    id: "01JTRASH000000000000000001",
    kind: Product,
    title: "Spike",
    bundle_label: "kb/spike",
    document_path: "/product.md",
    was_archived: false,
    trashed_at: "2026-12-11T10:00:00Z",
    files: [{ original_path: "kb/spike/product.md", fingerprint: "fp-s", }],
  }
  view.send(
    ProductsListed(w1.id, Available(empty_report(w1.id, trashed_items=[entry]))),
  )

  // Step 1: clicking Delete permanently only sets ConfirmSingle, calls NO RPC.
  let (m1, fx1) = step(
    view.model,
    ProductsAction(PromptPurgeSingle(entry_id=entry.id)),
  )
  assert_eq(m1.products_authoring.purge_confirm, ConfirmSingle(entry.id))
  assert_eq(fx1.length(), 0)

  // Cancelling aborts without RPC.
  let (m_cancel, fx_cancel) = step(m1, ProductsAction(CancelPurgeConfirm))
  assert_eq(m_cancel.products_authoring.purge_confirm, ConfirmNone)
  assert_eq(fx_cancel.length(), 0)

  // Step 2: confirming dispatches PurgeProductTrash(Single).
  let (m2, fx2) = step(
    m1,
    ProductsAction(ConfirmPurgeSingle(entry_id=entry.id)),
  )
  assert_eq(m2.products_authoring.purge_confirm, ConfirmNone)
  assert_true(
    fx2
    .iter()
    .any(e => e is Call(PurgeProductTrash({ target: Single(..), .. }))),
  )

  // Empty bin also requires two-step confirmation and sends expected_entry_ids.
  let (m_empty1, fx_empty1) = step(view.model, ProductsAction(PromptEmptyBin))
  assert_eq(m_empty1.products_authoring.purge_confirm, ConfirmEmptyAll)
  assert_eq(fx_empty1.length(), 0)
  let (_, fx_empty2) = step(m_empty1, ProductsAction(ConfirmEmptyBin))
  assert_true(
    fx_empty2
    .iter()
    .any(e => {
      e is Call(PurgeProductTrash({ target: All(expected_entry_ids~), .. })) &&
      expected_entry_ids == [entry.id]
    }),
  )
}

///|
test "editing requirements in studio preserves cross-bundle requirement bundle_label" {
  let view = connected_view()
  let w1 = test_ws(1, "/code/research", "main")
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  )
  view.send(ActionChosen(SelectStripItem(Products)))
  let prod_a : @app.DeclaredProduct = {
    ..test_product("Billing", "kb/a", "/product.md"),
    requirements: [
      {
        title: "Shared Security",
        bundle_label: "kb/b",
        document_path: "/req.md",
        version: Some("1.0.0"),
        date: None,
        status: Some("accepted"),
        declared_type: None,
      },
    ],
  }
  view.send(
    ProductsListed(
      w1.id,
      Available(
        empty_report(w1.id, products=[prod_a], writable_bundles=["kb/a", "kb/b"]),
      ),
    ),
  )
  view.send(
    ProductsAction(
      StartEditProduct(
        bundle_label="kb/a",
        document_path="/product.md",
        focus_charter=false,
      ),
    ),
  )
  view.send(ProductsAction(AddDraftRequirement(is_scaffold=false)))
  guard view.model.products_authoring.draft is Some(draft0) else {
    fail("expected edit draft")
  }
  assert_eq(draft0.requirements.length(), 2)
  assert_eq(draft0.requirements[0].bundle_label, Some("kb/b"))
  assert_eq(draft0.requirements[0].path, "/req.md")
  view.send(
    ProductsAction(
      UpdateDraftRequirement(1, {
        ..draft0.requirements[1],
        path: "/requirements/local.md",
      }),
    ),
  )
  guard view.model.products_authoring.draft is Some(draft1) else {
    fail("expected updated draft")
  }
  match draft1.to_save_mode() {
    Update(patch) =>
      assert_eq(
        patch.requirements,
        @app.FieldPatchDto::Set([
          @app.RequirementDraft::LinkExisting(
            bundle_label=Some("kb/b"),
            path="/req.md",
          ),
          @app.RequirementDraft::LinkExisting(
            bundle_label=None,
            path="/requirements/local.md",
          ),
        ]),
      )
    _ => fail("expected Update save mode")
  }
}

///|
test "a save of a product keeps the last setup on the page until the new one comes" {
  let view = connected_view()
  let workspace = test_ws(1, "/code/research", "main")
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([workspace], default_id=workspace.id)),
    ),
  )
  view.send(ActionChosen(SelectStripItem(Products)))
  let report = {
    ..home_view().model.setup.report.unwrap(),
    project: view.model.open_project(),
    workspace: Some(workspace),
  }
  let loaded = (model : Model) => {
    step(model, SetupChanged(Loaded(model.setup.epoch, Status, Ok(report)))).0
  }
  let shown = loaded(view.model)
  assert_true(shown.setup.report is Some(_))
  let products = empty_report(workspace.id)
  let saved : Msg = ProductMutationReplied(
    workspace.id,
    Applied(
      report=products,
      written_files=[],
      selected_bundle=None,
      selected_path=None,
    ),
  )
  for msg in [saved, ProductsRefreshRequested] {
    let (next, effects) = step(shown, msg)
    assert_true(next.setup.pending)
    assert_eq(next.setup.report, Some(report))
    assert_true(
      effects.iter().any(e => e is Call(GuidedSetup(_, { action: Status, .. }))),
    )
  }
  // A different place does not show this setup.
  let (other, _) = step(shown, HashChanged(ProjectRoute(id(2))))
  assert_eq(other.setup.report, None)
}
