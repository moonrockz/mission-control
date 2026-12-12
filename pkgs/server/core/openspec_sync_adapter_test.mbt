// Unit tests for `OpenSpecSyncAdapter` (OSPC-1) across all four targets.

///|
let sample_ready_product_doc : String =
  #|---
  #|# Product intent for billing alerts
  #|type: Product Intent
  #|id: billing-alerts
  #|product_urn: "urn:mc:product:billing"
  #|title: "Billing Alerts"
  #|status: Ready
  #|x-owner-team: billing-platform
  #|---
  #|
  #|# Billing Alerts
  #|
  #|## Purpose
  #|
  #|Notify operators when monthly spend crosses the configured alert threshold.
  #|
  #|## Scope
  #|
  #|- Configure per-account spend thresholds.
  #|- Deliver alert notifications to billing operators.
  #|

///|
test "OpenSpecSyncAdapter materializes Ready product intent with portable URI and preserves comments" {
  let adapter = @core.OpenSpecSyncAdapter()
  let path = @intent.DocumentPath("kb/billing/alerts.md")
  let doc = @intent.parse_product_intent_document(
    path~,
    raw_text=sample_ready_product_doc,
    default_product_urn=@intent.ProductUrn("urn:mc:product:billing"),
  )
  let plan = adapter.plan_materialize(
    @intent.MaterializeInput(
      product_doc=doc,
      slug="add-billing-alerts",
      target_workspace=@intent.WorkspaceKey("billing-service"),
      capability=Some("billing/alerts"),
    ),
  )
  let paths = plan.writes().iter().map(w => w.path().as_str()).collect()
  let mut proposal_text = ""
  let mut updated_product = ""
  for w in plan.writes() {
    if w.path().as_str() == "openspec/changes/add-billing-alerts/proposal.md" {
      proposal_text = w.content()
    }
    if w.path().as_str() == "kb/billing/alerts.md" {
      updated_product = w.content()
    }
  }
  let expected_uri = plan.link().portable_uri().as_str()
  assert_eq(paths, [
    "openspec/changes/add-billing-alerts/proposal.md", "openspec/changes/add-billing-alerts/design.md",
    "openspec/changes/add-billing-alerts/specs/billing/alerts/spec.md", "openspec/changes/add-billing-alerts/tasks.md",
    "kb/billing/alerts.md",
  ])
  assert_true(proposal_text.has_prefix("# Proposal"))
  assert_true(proposal_text.contains(expected_uri))
  assert_false(proposal_text.contains("../"))
  assert_true(updated_product.contains("# Product intent for billing alerts"))
  assert_true(updated_product.contains("x-owner-team: billing-platform"))
  assert_eq(
    @intent.parse_intent_sync_frontmatter(path, updated_product),
    Some(plan.link()),
  )
}

///|
test "OpenSpecSyncAdapter refuses Draft product intent and unsafe slugs" {
  let adapter = @core.OpenSpecSyncAdapter(platform=Windows)
  let path = @intent.DocumentPath("kb/billing/draft.md")
  let draft_text = sample_ready_product_doc.replace_all(
    old="status: Ready",
    new="status: Draft",
  )
  let draft_doc = @intent.parse_product_intent_document(
    path~,
    raw_text=draft_text,
    default_product_urn=@intent.ProductUrn("urn:mc:product:billing"),
  )
  let ready_doc = @intent.parse_product_intent_document(
    path=@intent.DocumentPath("kb/billing/alerts.md"),
    raw_text=sample_ready_product_doc,
    default_product_urn=@intent.ProductUrn("urn:mc:product:billing"),
  )
  let target_ws = @intent.WorkspaceKey("billing-service")
  let draft_res : Result[@intent.MaterializePlan, @intent.IntentSyncError] = Ok(
    adapter.plan_materialize(
      @intent.MaterializeInput(
        product_doc=draft_doc,
        slug="add-billing-alerts",
        target_workspace=target_ws,
      ),
    ),
  ) catch {
    err => Err(err)
  }
  assert_true(draft_res is Err(NotReady(..)))
  for bad_slug in ["../escape", "CON", "alerts.", ".git", "a:b"] {
    let bad_res : Result[@intent.MaterializePlan, @intent.IntentSyncError] = Ok(
      adapter.plan_materialize(
        @intent.MaterializeInput(
          product_doc=ready_doc,
          slug=bad_slug,
          target_workspace=target_ws,
        ),
      ),
    ) catch {
      err => Err(err)
    }
    assert_true(bad_res is Err(InvalidPath(..)), msg=bad_slug)
  }
}

///|
test "OpenSpecSyncAdapter reconciles ProductChanged without modifying specs or tasks and flags BothChanged conflicts" {
  let adapter = @core.OpenSpecSyncAdapter()
  let path = @intent.DocumentPath("kb/billing/alerts.md")
  let doc = @intent.parse_product_intent_document(
    path~,
    raw_text=sample_ready_product_doc,
    default_product_urn=@intent.ProductUrn("urn:mc:product:billing"),
  )
  let mat = adapter.plan_materialize(
    @intent.MaterializeInput(
      product_doc=doc,
      slug="add-billing-alerts",
      target_workspace=@intent.WorkspaceKey("billing-service"),
      capability=Some("billing/alerts"),
    ),
  )
  let fw_files : Array[(@intent.DocumentPath, String)] = []
  let mut linked_prod_text = ""
  for w in mat.writes() {
    match w.workspace_role() {
      FrameworkWorkspace => fw_files.push((w.path(), w.content()))
      ProductWorkspace => linked_prod_text = w.content()
    }
  }
  // ProductChanged: update product scope only
  let edited_prod_text = linked_prod_text.replace_all(
    old="Deliver alert notifications to billing operators.",
    new="Deliver alert notifications to billing operators and Slack webhooks.",
  )
  let edited_prod_doc = @intent.parse_product_intent_document(
    path~,
    raw_text=edited_prod_text,
    default_product_urn=@intent.ProductUrn("urn:mc:product:billing"),
  )
  let draft_prod = adapter.plan_reconcile(
    @intent.ReconcileInput(
      link=mat.link(),
      product_doc=Some(edited_prod_doc),
      framework_files=fw_files,
    ),
  )
  let prod_write_paths = draft_prod
    .writes()
    .iter()
    .map(w => w.path().as_str())
    .collect()
  assert_eq(draft_prod.drift(), ProductChanged)
  assert_true(draft_prod.approval_required())
  assert_eq(prod_write_paths, [
    "openspec/changes/add-billing-alerts/proposal.md", "kb/billing/alerts.md",
  ])
  // BothChanged: modify framework proposal too
  let fw_files_edited = fw_files.map(p => {
    if p.0.as_str().has_suffix("/proposal.md") {
      (
        p.0,
        p.1.replace_all(
          old="Deliver alert notifications to billing operators.",
          new="Deliver alert notifications via PagerDuty.",
        ),
      )
    } else {
      p
    }
  })
  let draft_both = adapter.plan_reconcile(
    @intent.ReconcileInput(
      link=mat.link(),
      product_doc=Some(edited_prod_doc),
      framework_files=fw_files_edited,
    ),
  )
  let draft_resolved_prod = adapter.plan_reconcile(
    @intent.ReconcileInput(
      link=mat.link(),
      product_doc=Some(edited_prod_doc),
      framework_files=fw_files_edited,
      resolutions=[
        @intent.ConflictDecision(section=Scope, resolution=KeepProductScope),
      ],
    ),
  )
  let draft_resolved_fw = adapter.plan_reconcile(
    @intent.ReconcileInput(
      link=mat.link(),
      product_doc=Some(edited_prod_doc),
      framework_files=fw_files_edited,
      resolutions=[
        @intent.ConflictDecision(section=Scope, resolution=KeepFramework),
      ],
    ),
  )
  assert_eq(draft_both.drift(), BothChanged)
  assert_true(draft_both.conflicts().length() >= 1)
  assert_true(draft_both.writes().is_empty())
  assert_eq(draft_resolved_prod.writes().length(), 2)
  assert_eq(draft_resolved_fw.writes().length(), 1)
  assert_true(
    draft_resolved_prod.draft_digest() != draft_resolved_fw.draft_digest(),
  )
}

///|
test "adopted framework titles with quotes and backslashes round-trip through OKF YAML reader" {
  let adapter = @core.OpenSpecSyncAdapter::OpenSpecSyncAdapter()
  let quoted_title = "Support \"quoted\" \\\\ paths"
  let proposal_md =
    #|# Proposal: Support "quoted" \\ paths
    #|
    #|## Why
    #|
    #|Handle YAML-sensitive characters cleanly during adoption.
    #|
    #|## What Changes
    #|
    #|- Escape quotes and backslashes in frontmatter.
    #|
  let plan = adapter.plan_adopt(
    @intent.AdoptInput(
      product_urn=@intent.ProductUrn("urn:mc:product:billing"),
      bundle_path=@intent.DocumentPath("kb/billing"),
      target_workspace=@intent.WorkspaceKey("billing-service"),
      origin_path=@intent.DocumentPath("openspec/changes/add-quoted-titles"),
      framework_files=[
        (
          @intent.DocumentPath("openspec/changes/add-quoted-titles/proposal.md"),
          proposal_md,
        ),
        (
          @intent.DocumentPath("openspec/changes/add-quoted-titles/tasks.md"),
          "- [ ] 1.1 Escape YAML scalars\n",
        ),
      ],
    ),
  )
  assert_eq(plan.writes().length(), 1)
  let rendered = plan.writes()[0].content()
  assert_true(
    rendered.contains("title: \"Support \\\"quoted\\\" \\\\\\\\ paths\""),
  )

  // Verify the rendered product intent parses cleanly through the OKF YAML reader
  // and preserves the exact unescaped title value.
  let doc_path = plan.writes()[0].path().as_str()
  let set = @okf.DocumentSet::of_texts([
    (
      "kb/billing/index.md", "---\ntype: Bundle\ntitle: Billing\n---\n\n# Billing\n",
    ),
    (doc_path, rendered),
  ])
  let bundle = @okf.load_bundle(
    set,
    root=@okf.StoreDir("kb/billing"),
    label=@okf.BundleLabel("billing"),
  )
  let okf_doc = match
    bundle
    .documents()
    .iter()
    .find_first(d => d.path().to_string().has_suffix("add-quoted-titles.md")) {
    Some(d) => d
    None => fail("expected OKF bundle to contain adopted product document")
  }
  assert_eq(okf_doc.metadata().text("title"), Some(quoted_title))

  // Also verify Superpowers adoption shares the same safe YAML escaping.
  let sp_adapter = @core.SuperpowersSyncAdapter::SuperpowersSyncAdapter()
  let sp_spec =
    #|# Support "quoted" \\ paths
    #|
    #|## Goal
    #|
    #|Verify Superpowers adoption escapes YAML titles too.
    #|
    #|## Scope
    #|
    #|- Keep frontmatter valid.
    #|
  let sp_plan = sp_adapter.plan_adopt(
    @intent.AdoptInput(
      product_urn=@intent.ProductUrn("urn:mc:product:billing"),
      bundle_path=@intent.DocumentPath("kb/billing"),
      target_workspace=@intent.WorkspaceKey("billing-service"),
      origin_path=@intent.DocumentPath(
        "docs/superpowers/specs/2026-12-10-quoted-titles-design.md",
      ),
      framework_files=[
        (
          @intent.DocumentPath(
            "docs/superpowers/specs/2026-12-10-quoted-titles-design.md",
          ),
          sp_spec,
        ),
      ],
    ),
  )
  let sp_rendered = sp_plan.writes()[0].content()
  let sp_set = @okf.DocumentSet::of_texts([
    (
      "kb/billing/index.md", "---\ntype: Bundle\ntitle: Billing\n---\n\n# Billing\n",
    ),
    (sp_plan.writes()[0].path().as_str(), sp_rendered),
  ])
  let sp_bundle = @okf.load_bundle(
    sp_set,
    root=@okf.StoreDir("kb/billing"),
    label=@okf.BundleLabel("billing"),
  )
  let sp_okf_doc = match
    sp_bundle
    .documents()
    .iter()
    .find_first(d => d.path().to_string().has_suffix("quoted-titles.md")) {
    Some(d) => d
    None => fail("expected OKF bundle to contain adopted Superpowers document")
  }
  assert_eq(sp_okf_doc.metadata().text("title"), Some(quoted_title))
}
