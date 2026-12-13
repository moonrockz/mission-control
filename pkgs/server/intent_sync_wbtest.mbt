// White-box server tests for intent sync invariants (tasks.md 4.3):
// - OpenSpec & Superpowers materialize / adopt / reconcile
// - Ready gate integration with Change 1's active `refine -> deliver` `ready` gate
// - ExactByteDigest staleness (metadata-only & CRLF/LF-only edits -> StaleInput)
// - DraftDigestMismatch (altered planned output under identical source bytes)
// - Deterministic concurrency interleaving (pre-publish hook & concurrent adopt)
// - Path containment (traversal, UNC, Windows reserved/trailing dot, nonexistent parents)
// - Injected mid-batch failure across workspaces (reverse-order rollback & PartialSyncFailure)
// - Durable link index lifecycle (MissingProduct, MissingFramework, rename healing, duplicate adoption)
// - Portable URI relocation across moved checkouts & PeerWorkspaceUnavailable
// - Per-workspace read/write authorization (UnauthorizedWorkspace)

///|
let wb_ready_intent_doc : String =
  #|---
  #|# Keep this comment
  #|type: Product Intent
  #|id: billing-alerts
  #|product_urn: "urn:mc:product:billing"
  #|title: "Billing Alerts"
  #|status: Ready
  #|x-owner-team: billing-core
  #|---
  #|
  #|# Billing Alerts
  #|
  #|## Purpose
  #|
  #|Notify operators when monthly spend crosses the configured threshold.
  #|
  #|## Scope
  #|
  #|- Configure per-account spend thresholds.
  #|- Deliver alert notifications to billing operators.
  #|

///|
async fn add_registered_workspace(
  app : App,
  dir : String,
  title : String,
) -> @app.WorkspaceRef {
  let added = app.add_project({
    path: dir,
    title: Some(@app.ProjectTitle(title)),
    caption: None,
  })
  let ws_list = app.list_workspaces(added.project.id)
  guard ws_list is Populated(set) else {
    fail("expected populated workspace set for \{dir}")
  }
  { project: added.project.id, workspace: set.default_id(), }
}

///|
async test "intent sync: Ready gate integration with active product-lifecycle-v1 refine -> deliver ready gate" {
  with_workspace_app(
    "intent-sync-ready-gate",
    async fn(ws_dir) {
      // Forged self-declared `x-ready-artifacts` frontmatter WITHOUT real files
      // must NOT satisfy the active `refine -> deliver` `ready` exit gate!
      let forged_doc = wb_ready_intent_doc.replace_all(
        old="x-owner-team: billing-core",
        new="x-owner-team: billing-core\nx-ready-artifacts: [design, requirements-specification, task-list, review-verdict]",
      )
      write_below(ws_dir, "kb/billing/alerts.md", forged_doc)
      write_below(
        ws_dir, ".mission-control/workflow.toml", "[workflow]\npreset = \"product-lifecycle-v1\"\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      // 1. Forged `x-ready-artifacts` without actual artifact files -> REFUSED with NotReady!
      let blocked = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-billing-alerts",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      guard blocked is NotReady(reason~) else {
        fail(
          "expected NotReady when forged x-ready-artifacts has no real files, got \{@debug.to_string(blocked)}",
        )
      }
      assert_true(reason.contains("ready"))
      assert_true(reason.contains("design"))
      assert_false(
        @fs.exists(
          below(ws_dir, "openspec/changes/add-billing-alerts/proposal.md"),
        ),
      )

      // 2. Add 3 of 4 real OKF bundle artifacts (still missing review-verdict) -> REFUSED!
      let linked_doc = wb_ready_intent_doc +
        "\n## Supporting Artifacts\n\n" +
        "- [Design](alerts-design.md)\n" +
        "- [Spec](alerts-spec.md)\n" +
        "- [Tasks](alerts-tasks.md)\n" +
        "- [Review](alerts-review.md)\n"
      write_below(ws_dir, "kb/billing/alerts.md", linked_doc)
      write_below(
        ws_dir, "kb/billing/alerts-design.md", "---\ntype: Design\ntitle: Billing Alerts Design\nwork_item: billing-alerts\n---\n# Design\n",
      )
      write_below(
        ws_dir, "kb/billing/alerts-spec.md", "---\ntype: Requirements Specification\ntitle: Billing Alerts Spec\nwork_item: billing-alerts\n---\n# Spec\n",
      )
      write_below(
        ws_dir, "kb/billing/alerts-tasks.md", "---\ntype: Task List\ntitle: Billing Alerts Tasks\nwork_item: billing-alerts\n---\n# Tasks\n",
      )
      let still_blocked = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-billing-alerts",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      guard still_blocked is NotReady(reason=missing_review) else {
        fail(
          "expected NotReady when review-verdict artifact is missing, got \{@debug.to_string(still_blocked)}",
        )
      }
      assert_true(missing_review.contains("review-verdict"))

      // 3. Add the 4th real artifact (`alerts-review.md`) -> SATISFIED and Materialized!
      write_below(
        ws_dir, "kb/billing/alerts-review.md", "---\ntype: Review Verdict\ntitle: Billing Alerts Adversarial Review\nwork_item: billing-alerts\n---\n# Review\nApproved.\n",
      )
      let ok = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-billing-alerts",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      guard ok is Materialized(written_files~, ..) else {
        fail(
          "expected Materialized after real ready gate artifacts exist, got \{@debug.to_string(ok)}",
        )
      }
      assert_eq(written_files.length(), 5)
      assert_true(
        @fs.exists(
          below(ws_dir, "openspec/changes/add-billing-alerts/proposal.md"),
        ),
      )
    },
  )
}

///|
async test "intent sync: metadata-only and CRLF/LF-only edits trigger StaleInput, and altered output triggers DraftDigestMismatch" {
  with_workspace_app(
    "intent-sync-cas-draft",
    async fn(ws_dir) {
      write_below(ws_dir, "kb/billing/alerts.md", wb_ready_intent_doc)
    },
    async fn(app, ws_ref, ws_dir) {
      let mat = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-billing-alerts",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      guard mat is Materialized(..) else { fail("expected Materialized") }

      // Edit product scope to enter ProductChanged.
      let prod_abs = below(ws_dir, "kb/billing/alerts.md")
      let cur_prod = @utf8.decode_lossy(@fs.read_file(prod_abs).binary())
      let edited_prod = cur_prod.replace_all(
        old="Deliver alert notifications to billing operators.",
        new="Deliver alert notifications to billing operators and webhooks.",
      )
      write_below(ws_dir, "kb/billing/alerts.md", edited_prod)

      // Plan reconcile.
      let planned = app.plan_intent_reconcile({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        resolutions: [],
      })
      guard planned
        is Draft(
          drift=ProductChanged,
          draft_digest~,
          product_exact_digest~,
          framework_exact_digest~,
          expected_tokens~,
          ..
        ) else {
        fail("expected ProductChanged draft, got \{@debug.to_string(planned)}")
      }

      // 1. CRLF-only change on product file leaves SemanticFingerprint equal
      //    but changes ExactByteDigest -> StaleInput, zero writes.
      let crlf_prod = edited_prod.replace_all(old="\n", new="\r\n")
      write_below(ws_dir, "kb/billing/alerts.md", crlf_prod)
      let stale_crlf = app.apply_intent_reconcile({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        approved: true,
        draft_digest,
        expected_product_digest: product_exact_digest,
        expected_framework_digest: framework_exact_digest,
        expected_tokens,
        resolutions: [],
      })
      assert_true(stale_crlf is StaleInput(..))

      // 2. Metadata-only change to x-intent-sync -> StaleInput, zero writes.
      let meta_only = edited_prod.replace_all(
        old="intent_id: billing-alerts",
        new="intent_id: \"billing-alerts\"",
      )
      write_below(ws_dir, "kb/billing/alerts.md", meta_only)
      let stale_meta = app.apply_intent_reconcile({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        approved: true,
        draft_digest,
        expected_product_digest: product_exact_digest,
        expected_framework_digest: framework_exact_digest,
        expected_tokens,
        resolutions: [],
      })
      assert_true(stale_meta is StaleInput(..))

      // 3. Restore exact planned bytes and tamper recomputed output under lock
      //    -> DraftDigestMismatch with zero writes.
      write_below(ws_dir, "kb/billing/alerts.md", edited_prod)
      app.intent_sync_draft_tamper_hook.val = Some(content => {
        content + "\n<!-- tampered -->\n"
      })
      let mismatch = app.apply_intent_reconcile({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        approved: true,
        draft_digest,
        expected_product_digest: product_exact_digest,
        expected_framework_digest: framework_exact_digest,
        expected_tokens,
        resolutions: [],
      })
      app.intent_sync_draft_tamper_hook.val = None
      assert_true(mismatch is DraftDigestMismatch(..))

      // 4. Clean apply with matching tokens and draft_digest succeeds!
      let applied = app.apply_intent_reconcile({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        approved: true,
        draft_digest,
        expected_product_digest: product_exact_digest,
        expected_framework_digest: framework_exact_digest,
        expected_tokens,
        resolutions: [],
      })
      assert_true(applied is Applied(..))
    },
  )
}

///|
async test "intent sync: pre-publish hook detects external edit and mid-batch failure rolls back with PartialSyncFailure" {
  with_workspace_app(
    "intent-sync-rollback",
    async fn(ws_dir) {
      write_below(ws_dir, "kb/billing/alerts.md", wb_ready_intent_doc)
    },
    async fn(app, ws_ref, ws_dir) {
      // 1. Pre-publish hook simulates an external editor changing kb/billing/alerts.md
      //    right before publish -> StaleInput preserving external editor bytes!
      let prod_abs = below(ws_dir, "kb/billing/alerts.md")
      app.intent_sync_before_publish_hook.val = Some(async fn(_) noraise {
        let cur = @utf8.decode_lossy(
          @fs.read_file(prod_abs).binary() catch {
            _ => Bytes::make(0, b'\x00')
          },
        )
        write_below(
          ws_dir,
          "kb/billing/alerts.md",
          cur + "\n<!-- external edit -->\n",
        ) catch {
          _ => ()
        }
      })
      let raced = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-billing-alerts",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      app.intent_sync_before_publish_hook.val = None
      assert_true(raced is StaleInput(..))
      let after_race = @utf8.decode_lossy(@fs.read_file(prod_abs).binary())
      assert_true(after_race.contains("<!-- external edit -->"))
      assert_false(
        @fs.exists(
          below(ws_dir, "openspec/changes/add-billing-alerts/proposal.md"),
        ),
      )

      // 2. Inject mid-batch write failure on tasks.md after design/proposal/spec
      //    publish -> reverse-order rollback removes created files and returns PartialSyncFailure!
      app.intent_sync_fail_write_path.val = Some(
        "openspec/changes/add-billing-alerts/tasks.md",
      )
      let partial = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-billing-alerts",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      app.intent_sync_fail_write_path.val = None
      guard partial is PartialSyncFailure(report) else {
        fail("expected PartialSyncFailure, got \{@debug.to_string(partial)}")
      }
      assert_true(report.succeeded_files.length() >= 1)
      assert_eq(
        report.rolled_back_files.length(),
        report.succeeded_files.length(),
      )
      assert_true(
        report.remaining_files.contains(
          "openspec/changes/add-billing-alerts/tasks.md",
        ),
      )
      assert_true(report.recovery_action.contains("intent reconcile"))
      // All rolled-back files were removed cleanly from disk.
      assert_false(
        @fs.exists(
          below(ws_dir, "openspec/changes/add-billing-alerts/proposal.md"),
        ),
      )
      assert_false(
        @fs.exists(
          below(ws_dir, "openspec/changes/add-billing-alerts/design.md"),
        ),
      )

      // 3. Idempotent retry after clearing failure succeeds cleanly!
      let retry = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-billing-alerts",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      assert_true(retry is Materialized(..))
    },
  )
}

///|
async test "intent sync: link index lifecycle, duplicate adoption across bundles, rename healing, and concurrent adopt" {
  with_workspace_app(
    "intent-sync-lifecycle",
    async fn(ws_dir) {
      write_below(
        ws_dir, "openspec/changes/add-bookmark-removal/proposal.md", "# Proposal\n\n## Why\n\nUsers need to remove bookmarks.\n\n## What Changes\n\n- Add delete button.\n",
      )
      write_below(
        ws_dir, "openspec/changes/add-bookmark-removal/tasks.md", "# Tasks\n\n- [ ] 1.1 Remove bookmark\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      // 1. Concurrent adopt race: serialize via canonical locks -> one Adopted, one AlreadyLinked/TargetAlreadyExists!
      let results : Array[@app.AdoptIntentReply] = []
      @async.with_task_group(group => {
        let t1 = group.spawn(() => {
          app.adopt_intent({
            workspace: ws_ref,
            framework_path: "openspec/changes/add-bookmark-removal",
            bundle: "kb/billing",
            framework: Some(@app.AdapterId::openspec()),
            source_workspace: None,
            intent_id: None,
            dry_run: false,
          })
        })
        let t2 = group.spawn(() => {
          app.adopt_intent({
            workspace: ws_ref,
            framework_path: "openspec/changes/add-bookmark-removal",
            bundle: "kb/billing",
            framework: Some(@app.AdapterId::openspec()),
            source_workspace: None,
            intent_id: None,
            dry_run: false,
          })
        })
        results.push(t1.wait())
        results.push(t2.wait())
      })
      let adopted_count = results.iter().filter(r => r is Adopted(..)).count()
      let refused_count = results
        .iter()
        .filter(r => r is AlreadyLinked(..) || r is TargetAlreadyExists(..))
        .count()
      assert_eq(adopted_count, 1)
      assert_eq(refused_count, 1)

      // 2. Duplicate adoption into a DIFFERENT bundle (`kb/payments`) -> AlreadyLinked naming `kb/billing`!
      let dup = app.adopt_intent({
        workspace: ws_ref,
        framework_path: "openspec/changes/add-bookmark-removal",
        bundle: "kb/payments",
        framework: Some(@app.AdapterId::openspec()),
        source_workspace: None,
        intent_id: None,
        dry_run: false,
      })
      guard dup is AlreadyLinked(existing~, ..) else {
        fail(
          "expected AlreadyLinked across bundles, got \{@debug.to_string(dup)}",
        )
      }
      assert_true(existing.has_prefix("kb/billing/"))
      assert_false(
        @fs.exists(below(ws_dir, "kb/payments/add-bookmark-removal.md")),
      )

      // 3. Move product intent file to a new path within the workspace keeping portable identity -> heals without duplicate!
      let old_prod = below(ws_dir, "kb/billing/add-bookmark-removal.md")
      let prod_bytes = @fs.read_file(old_prod).binary()
      write_below(
        ws_dir,
        "kb/renamed/add-bookmark-removal.md",
        @utf8.decode_lossy(prod_bytes),
      )
      @fs.remove(old_prod)
      let st_moved = app.intent_sync_status({ workspace: ws_ref, item: None, })
      guard st_moved is Status(items~, ..) else { fail("expected Status") }
      assert_eq(items.length(), 1)
      assert_eq(
        items[0].link.product_path,
        "kb/renamed/add-bookmark-removal.md",
      )
      assert_eq(
        items[0].relocated_product_path,
        Some("kb/renamed/add-bookmark-removal.md"),
      )
      assert_eq(items[0].drift, InSync)

      // 4. Delete product file -> durable outside-Git link index discovers MissingProduct!
      @fs.remove(below(ws_dir, "kb/renamed/add-bookmark-removal.md"))
      let st_missing_prod = app.intent_sync_status({
        workspace: ws_ref,
        item: None,
      })
      guard st_missing_prod is Status(items=mp_items, ..) else {
        fail("expected Status")
      }
      assert_eq(mp_items.length(), 1)
      assert_eq(mp_items[0].drift, MissingProduct)

      // 5. Restore product file and delete framework folder -> MissingFramework!
      write_below(
        ws_dir,
        "kb/billing/add-bookmark-removal.md",
        @utf8.decode_lossy(prod_bytes),
      )
      remove_tree(
        @core.FolderPath::FolderPath(
          below(ws_dir, "openspec/changes/add-bookmark-removal"),
          test_platform(),
        ),
      )
      let st_missing_fw = app.intent_sync_status({
        workspace: ws_ref,
        item: None,
      })
      guard st_missing_fw is Status(items=mf_items, ..) else {
        fail("expected Status")
      }
      assert_eq(mf_items.length(), 1)
      assert_eq(mf_items[0].drift, MissingFramework)
    },
  )
}

///|
async test "intent sync: portable cross-workspace URI relocation, PeerWorkspaceUnavailable, authorization, and path containment" {
  with_case(async fn(case) {
    let prod_dir1 = case.make("product-repo-v1")
    let comp_dir1 = case.make("billing-service-v1")
    write_below(prod_dir1, "kb/billing/alerts.md", wb_ready_intent_doc)

    let fixed_now = millis(1_700_000_000_000L)
    @async.with_task_group(group => {
      let states = FolderStates(group, check=folder_state)
      let app = App(
        case.app.folder,
        case.app.version,
        @core.ProjectList::empty(),
        states~,
        machine=RealMachine::RealMachine(group) as &Machine,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => fixed_now,
      )
      let prod_ref = add_registered_workspace(app, prod_dir1, "billing-product")
      let comp_ref = add_registered_workspace(app, comp_dir1, "billing-service")

      // 1. Per-workspace authorization: deny write on target workspace -> UnauthorizedWorkspace!
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_writes=[
        "billing-service",
      ])
      let unauth_mat = app.materialize_intent({
        workspace: prod_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-billing-alerts",
        target_workspace: Some(comp_ref),
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      assert_true(unauth_mat is UnauthorizedWorkspace(permission="write", ..))
      assert_false(
        @fs.exists(
          below(comp_dir1, "openspec/changes/add-billing-alerts/proposal.md"),
        ),
      )

      // 2. Deny read on source workspace during adopt -> UnauthorizedWorkspace!
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_reads=[
        "billing-service",
      ])
      let unauth_adopt = app.adopt_intent({
        workspace: prod_ref,
        framework_path: "openspec/changes/add-billing-alerts",
        bundle: "kb/billing",
        framework: Some(@app.AdapterId::openspec()),
        source_workspace: Some(comp_ref),
        intent_id: None,
        dry_run: false,
      })
      assert_true(unauth_adopt is UnauthorizedWorkspace(permission="read", ..))

      // Restore policy and check lexical path escapes (UNC, traversal, Windows reserved, trailing dot).
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy::allow_all()
      for bad_path in ["../escape.md", "\\\\server\\share\\x.md", ".git/config"] {
        let esc = app.materialize_intent({
          workspace: prod_ref,
          product_intent: bad_path,
          framework: @app.AdapterId::openspec(),
          slug: "add-billing-alerts",
          target_workspace: Some(comp_ref),
          capability: None,
          date: None,
          dry_run: false,
        })
        assert_true(esc is PathEscapesWorkspace(..), msg=bad_path)
      }

      // 3. Cross-workspace materialize succeeds!
      let mat = app.materialize_intent({
        workspace: prod_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-billing-alerts",
        target_workspace: Some(comp_ref),
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      guard mat is Materialized(..) else {
        fail(
          "expected cross-workspace Materialized, got \{@debug.to_string(mat)}",
        )
      }

      // 4. Unregister peer workspace -> PeerWorkspaceUnavailable with portable URI!
      ignore(app.remove_project(comp_ref.project))
      let st_unavail = app.intent_sync_status({
        workspace: prod_ref,
        item: None,
      })
      guard st_unavail is Status(items=u_items, ..) else {
        fail("expected Status")
      }
      assert_eq(u_items.length(), 1)
      guard u_items[0].drift is PeerWorkspaceUnavailable(uri~, ..) else {
        fail(
          "expected PeerWorkspaceUnavailable, got \{@debug.to_string(u_items[0].drift)}",
        )
      }
      assert_true(
        uri.has_prefix("mc-intent:urn:mc:product:billing/billing-alerts?path="),
      )

      // 5. Move BOTH checkouts independently to new directories and re-register -> resolves as InSync!
      let prod_dir2 = below(case.folder, "moved-product-repo")
      let comp_dir2 = below(case.folder, "moved-billing-service")
      ignore(app.remove_project(prod_ref.project))
      @fs.rename(prod_dir1, prod_dir2)
      @fs.rename(comp_dir1, comp_dir2)
      let prod_ref2 = add_registered_workspace(
        app, prod_dir2, "billing-product",
      )
      ignore(add_registered_workspace(app, comp_dir2, "billing-service"))
      let st_relocated = app.intent_sync_status({
        workspace: prod_ref2,
        item: None,
      })
      guard st_relocated is Status(items=r_items, ..) else {
        fail("expected Status after relocation")
      }
      assert_eq(r_items.length(), 1)
      assert_eq(r_items[0].drift, InSync)
    })
  })
}

///|
async fn make_dir_link(target : String, link : String) -> Int32 {
  if @async.platform is Windows {
    let win_link = link.replace_all(old="/", new="\\")
    let win_target = target.replace_all(old="/", new="\\")
    let (code, _, _) = @process.collect_output(
      "cmd",
      ["/c", "mklink", "/J", win_link, win_target],
      no_console_window=true,
    )
    code
  } else {
    let (code, _, _) = @process.collect_output(
      "ln",
      ["-s", target, link],
      no_console_window=true,
    )
    code
  }
}

///|
async fn remove_dir_link(link : String) -> Unit {
  if @async.platform is Windows {
    let win_link = link.replace_all(old="/", new="\\")
    ignore(
      @process.collect_output(
        "cmd",
        ["/c", "rmdir", win_link],
        no_console_window=true,
      ),
    )
  } else {
    @fs.remove(link)
  }
}

///|
async test "intent sync: symlink/junction containment, Windows path safety, pre-publish swap, and CreateNew race" {
  with_case(async fn(case) {
    let ws_dir = case.make("ws")
    let outside_dir = case.make("outside")
    write_below(ws_dir, "kb/billing/alerts.md", wb_ready_intent_doc)
    write_below(outside_dir, "secret.md", "# Outside secret\n")
    @fs.mkdir(below(ws_dir, "openspec"), recursive=true, allow_exist=true)
    // Link `ws/openspec/changes` -> `outside` (Windows junction or POSIX symlink).
    let link_code = make_dir_link(
      outside_dir,
      below(ws_dir, "openspec/changes"),
    )
    assert_eq(link_code, 0)
    let fixed_now = millis(1_700_000_000_000L)
    @async.with_task_group(group => {
      let states = FolderStates(group, check=folder_state)
      let app = App(
        case.app.folder,
        case.app.version,
        @core.ProjectList::empty(),
        states~,
        machine=RealMachine::RealMachine(group) as &Machine,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => fixed_now,
      )
      let ws_ref = add_registered_workspace(app, ws_dir, "billing-ws")

      // 1. Junction/symlink pointing outside workspace is rejected with PathEscapesWorkspace.
      let esc_mat = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-billing-alerts",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      assert_true(
        esc_mat is PathEscapesWorkspace(..),
        msg="expected PathEscapesWorkspace for escaping junction/symlink, got \{@debug.to_string(esc_mat)}",
      )
      assert_false(
        @fs.exists(below(outside_dir, "add-billing-alerts/proposal.md")),
      )

      // Remove the junction/symlink safely (rmdir on Windows for junctions, remove on POSIX).
      remove_dir_link(below(ws_dir, "openspec/changes"))

      // 2. Windows reserved names, trailing dots, trailing spaces rejected with PathEscapesWorkspace.
      for
        bad in [
          "kb/con/alerts.md", "kb/billing./alerts.md", "kb/billing /alerts.md",
        ] {
        let res = app.materialize_intent({
          workspace: ws_ref,
          product_intent: bad,
          framework: @app.AdapterId::openspec(),
          slug: "add-billing-alerts",
          target_workspace: None,
          capability: None,
          date: None,
          dry_run: false,
        })
        assert_true(res is PathEscapesWorkspace(..), msg=bad)
      }

      // 3. Pre-publish symlink/junction swap hook detected and refused!
      let swapped_link = Ref(false)
      let swap_dir = below(ws_dir, "openspec/changes/add-link-swap")
      app.intent_sync_before_publish_hook.val = Some(async fn(path) noraise {
        if !swapped_link.val && path.contains("add-link-swap") {
          swapped_link.val = true
          ignore(
            remove_tree(
              @core.FolderPath::FolderPath(swap_dir, test_platform()) catch {
                _ => return
              },
            ) catch {
              _ => ()
            },
          )
          ignore(make_dir_link(outside_dir, swap_dir) catch { _ => 1 })
        }
      })
      let link_swap_res = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-link-swap",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      app.intent_sync_before_publish_hook.val = None
      assert_true(
        link_swap_res is PathEscapesWorkspace(..),
        msg="expected PathEscapesWorkspace on pre-publish link swap, got \{@debug.to_string(link_swap_res)}",
      )
      assert_false(@fs.exists(below(outside_dir, "proposal.md")))
      remove_dir_link(swap_dir)

      // 4. Simultaneous CreateNew exclusive creation race preserves winning writer's bytes!
      let raced_create = Ref(false)
      app.intent_sync_before_publish_hook.val = Some(async fn(path) noraise {
        if !raced_create.val && path.contains("add-swap-test") {
          raced_create.val = true
          let dir = below(ws_dir, "openspec/changes/add-swap-test")
          let target = below(ws_dir, "openspec/changes/add-swap-test/design.md")
          ignore(
            @fs.mkdir(dir, recursive=true, allow_exist=true) catch {
              _ => ()
            },
          )
          ignore(
            @fs.write_file(
              target,
              @utf8.encode("# Winner bytes\n"),
              create_mode=CreateOrTruncate,
            ) catch {
              _ => ()
            },
          )
        }
      })
      let race_mat = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-swap-test",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      app.intent_sync_before_publish_hook.val = None
      assert_true(
        race_mat is StaleInput(..) ||
        race_mat is TargetAlreadyExists(..) ||
        race_mat is PartialSyncFailure(_),
        msg="expected refusal on concurrent CreateNew race, got \{@debug.to_string(race_mat)}",
      )
      assert_eq(
        @utf8.decode_lossy(
          @fs.read_file(
            below(ws_dir, "openspec/changes/add-swap-test/design.md"),
          ).binary(),
        ),
        "# Winner bytes\n",
      )

      // 5. Deep nonexistent parent segments created segment-by-segment safely.
      let ok_mat = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-deep-nested",
        target_workspace: None,
        capability: Some("billing/sub/alerts"),
        date: None,
        dry_run: false,
      })
      guard ok_mat is Materialized(written_files~, ..) else {
        fail(
          "expected deep nested Materialized, got \{@debug.to_string(ok_mat)}",
        )
      }
      assert_eq(written_files.length(), 5)
      assert_true(
        @fs.exists(
          below(
            ws_dir, "openspec/changes/add-deep-nested/specs/billing/sub/alerts/spec.md",
          ),
        ),
      )
    })
  })
}

///|
async test "intent sync: multi-product workspace scoping, identical relative paths, and redacted cross-product AlreadyLinked" {
  with_case(async fn(case) {
    let prod_a = case.make("product-a")
    let prod_b = case.make("product-b")
    let comp_a = case.make("comp-a")
    let comp_b = case.make("comp-b")
    let comp_shared = case.make("comp-shared")
    let doc_a = wb_ready_intent_doc.replace_all(
      old="urn:mc:product:billing",
      new="urn:mc:product:alpha",
    )
    let doc_b = wb_ready_intent_doc
      .replace_all(old="urn:mc:product:billing", new="urn:mc:product:beta")
      .replace_all(old="Billing Alerts", new="Beta Alerts")
    // IDENTICAL relative path `kb/shared/alerts.md` in two distinct product workspaces!
    write_below(prod_a, "kb/shared/alerts.md", doc_a)
    write_below(prod_b, "kb/shared/alerts.md", doc_b)
    write_below(
      comp_shared, "openspec/changes/add-shared-feature/proposal.md", "## Why\n\nShared feature.\n\n## What Changes\n\n- Add shared feature.\n",
    )

    let fixed_now = millis(1_700_000_000_000L)
    @async.with_task_group(group => {
      let states = FolderStates(group, check=folder_state)
      let app = App(
        case.app.folder,
        case.app.version,
        @core.ProjectList::empty(),
        states~,
        machine=RealMachine::RealMachine(group) as &Machine,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => fixed_now,
      )
      let ref_a = add_registered_workspace(app, prod_a, "product-a")
      let ref_b = add_registered_workspace(app, prod_b, "product-b")
      let ref_comp_a = add_registered_workspace(app, comp_a, "comp-a")
      let ref_comp_b = add_registered_workspace(app, comp_b, "comp-b")
      let ref_shared = add_registered_workspace(app, comp_shared, "comp-shared")

      // Materialize both products at identical relative path `kb/shared/alerts.md`.
      guard app.materialize_intent({
          workspace: ref_a,
          product_intent: "kb/shared/alerts.md",
          framework: @app.AdapterId::openspec(),
          slug: "add-alpha-alerts",
          target_workspace: Some(ref_comp_a),
          capability: Some("alpha/alerts"),
          date: None,
          dry_run: false,
        })
        is Materialized(..) else {
        fail("expected Materialized for product-a")
      }
      guard app.materialize_intent({
          workspace: ref_b,
          product_intent: "kb/shared/alerts.md",
          framework: @app.AdapterId::openspec(),
          slug: "add-beta-alerts",
          target_workspace: Some(ref_comp_b),
          capability: Some("beta/alerts"),
          date: None,
          dry_run: false,
        })
        is Materialized(..) else {
        fail("expected Materialized for product-b")
      }

      // 1. Deny read on product-b AND comp-b; status on product-a MUST succeed
      //    and ONLY return product-a's link (zero cross-product leakage!).
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_reads=[
        "product-b", "comp-b",
      ])
      let st_a = app.intent_sync_status({ workspace: ref_a, item: None, })
      guard st_a is Status(items=items_a, ..) else {
        fail("expected Status for product-a, got \{@debug.to_string(st_a)}")
      }
      assert_eq(items_a.length(), 1)
      assert_eq(items_a[0].link.product_urn, "urn:mc:product:alpha")
      assert_eq(items_a[0].link.target_workspace, "comp-a")

      // 2. Delete product-a's `kb/shared/alerts.md` -> MissingProduct lookup by
      //    `(product_workspace, product_path)` MUST pick product-a's link, NOT product-b's!
      @fs.remove(below(prod_a, "kb/shared/alerts.md"))
      let plan_a = app.plan_intent_reconcile({
        workspace: ref_a,
        product_intent: "kb/shared/alerts.md",
        resolutions: [],
      })
      guard plan_a is Draft(link=missing_link, drift=MissingProduct, ..) else {
        fail(
          "expected MissingProduct Draft for product-a, got \{@debug.to_string(plan_a)}",
        )
      }
      assert_eq(missing_link.product_urn, "urn:mc:product:alpha")
      assert_eq(missing_link.target_workspace, "comp-a")

      // 3. Redacted cross-product AlreadyLinked: product-b adopts comp-shared
      //    into `kb/secret-beta`, then read on product-b is denied, and product-a
      //    tries to adopt the same artifact -> AlreadyLinked WITHOUT disclosing
      //    `kb/secret-beta`!
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy::allow_all()
      guard app.adopt_intent({
          workspace: ref_b,
          framework_path: "openspec/changes/add-shared-feature",
          bundle: "kb/secret-beta",
          framework: Some(@app.AdapterId::openspec()),
          source_workspace: Some(ref_shared),
          intent_id: None,
          dry_run: false,
        })
        is Adopted(..) else {
        fail("expected Adopted for product-b")
      }
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_reads=[
        "product-b",
      ])
      let dup_redacted = app.adopt_intent({
        workspace: ref_a,
        framework_path: "openspec/changes/add-shared-feature",
        bundle: "kb/alpha",
        framework: Some(@app.AdapterId::openspec()),
        source_workspace: Some(ref_shared),
        intent_id: None,
        dry_run: false,
      })
      guard dup_redacted is AlreadyLinked(existing~, reason~) else {
        fail(
          "expected AlreadyLinked for cross-product duplicate, got \{@debug.to_string(dup_redacted)}",
        )
      }
      assert_false(existing.contains("secret-beta"))
      assert_false(reason.contains("secret-beta"))
      assert_eq(existing, "<redacted>")
    })
  })
}

///|
async test "intent sync: unified lock serializes agent authoring and intent sync, and concurrent cross-bundle adoption serializes" {
  with_workspace_app(
    "intent-sync-unified-lock",
    async fn(ws_dir) {
      write_below(ws_dir, "kb/billing/alerts.md", wb_ready_intent_doc)
      write_below(
        ws_dir, "openspec/changes/add-race-adopt/proposal.md", "## Why\n\nRace test.\n\n## What Changes\n\n- Test concurrent adopt.\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let ws_folder = @core.FolderPath(ws_dir, test_platform())
      let events : Array[String] = []
      app.intent_sync_before_publish_hook.val = Some(async fn(_) noraise {
        @async.pause()
        events.push("intent_sync_publishing")
      })
      // 1. Hold the unified workspace lock via `with_workspace_apply_lock`
      //    (agent authoring) while `materialize_intent` runs concurrently.
      @async.with_task_group(group => {
        let locked_ready = @aqueue.Queue(kind=Unbounded)
        let t_auth = group.spawn(() => {
          let hold_lock = async fn() -> Unit raise Refusal {
            if false {
              raise Refusal("")
            }
            events.push("authoring_acquired")
            ignore(locked_ready.try_put(true) catch { _ => false })
            @async.sleep(80)
            events.push("authoring_releasing")
          }
          ignore(
            with_workspace_apply_lock(app.agents, ws_folder, hold_lock) catch {
              _ => Ok(())
            },
          )
        })
        ignore(locked_ready.get())
        let t_sync = group.spawn(() => {
          let mat = app.materialize_intent({
            workspace: ws_ref,
            product_intent: "kb/billing/alerts.md",
            framework: @app.AdapterId::openspec(),
            slug: "add-locked-alerts",
            target_workspace: None,
            capability: Some("billing/alerts"),
            date: None,
            dry_run: false,
          })
          guard mat is Materialized(..) else {
            fail(
              "expected Materialized after lock release, got \{@debug.to_string(mat)}",
            )
          }
        })
        t_auth.wait()
        t_sync.wait()
      })
      app.intent_sync_before_publish_hook.val = None
      assert_eq(events, [
        "authoring_acquired", "authoring_releasing", "intent_sync_publishing",
      ])

      // 2. Concurrent cross-bundle adoption inside the same product workspace:
      //    exactly one succeeds and the second returns AlreadyLinked!
      let outcomes : Array[@app.AdoptIntentReply] = []
      @async.with_task_group(group => {
        let t1 = group.spawn(() => {
          outcomes.push(
            app.adopt_intent({
              workspace: ws_ref,
              framework_path: "openspec/changes/add-race-adopt",
              bundle: "kb/bundle-one",
              framework: Some(@app.AdapterId::openspec()),
              source_workspace: None,
              intent_id: None,
              dry_run: false,
            }),
          )
        })
        let t2 = group.spawn(() => {
          outcomes.push(
            app.adopt_intent({
              workspace: ws_ref,
              framework_path: "openspec/changes/add-race-adopt",
              bundle: "kb/bundle-two",
              framework: Some(@app.AdapterId::openspec()),
              source_workspace: None,
              intent_id: None,
              dry_run: false,
            }),
          )
        })
        t1.wait()
        t2.wait()
      })
      let adopted_count = outcomes.filter(r => r is Adopted(..)).length()
      let already_count = outcomes.filter(r => r is AlreadyLinked(..)).length()
      assert_eq(adopted_count, 1)
      assert_eq(already_count, 1)
    },
  )
}

///|
async test "intent sync: failed write after CreateNew cleans up orphan file and reports cleanup failure in PartialSyncFailure" {
  with_workspace_app(
    "intent-sync-create-cleanup",
    async fn(ws_dir) {
      write_below(ws_dir, "kb/billing/alerts.md", wb_ready_intent_doc)
    },
    async fn(app, ws_ref, ws_dir) {
      // 1. Write fails AFTER CreateNew on first file (`design.md`); cleanup succeeds -> zero orphan file left!
      app.intent_sync_fail_after_create_path.val = Some(
        "openspec/changes/add-clean-fail/design.md",
      )
      let res1 = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-clean-fail",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      app.intent_sync_fail_after_create_path.val = None
      assert_true(res1 is Failed(..), msg="got \{@debug.to_string(res1)}")
      assert_false(
        @fs.exists(below(ws_dir, "openspec/changes/add-clean-fail/design.md")),
      )

      // 2. Write fails AFTER CreateNew AND cleanup fails -> PartialSyncFailure explicitly tracks the unremoved file!
      app.intent_sync_fail_after_create_path.val = Some(
        "openspec/changes/add-dirty-fail/design.md",
      )
      app.intent_sync_fail_cleanup_path.val = Some(
        "openspec/changes/add-dirty-fail/design.md",
      )
      let res2 = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-dirty-fail",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      app.intent_sync_fail_after_create_path.val = None
      app.intent_sync_fail_cleanup_path.val = None
      guard res2 is PartialSyncFailure(report) else {
        fail(
          "expected PartialSyncFailure when cleanup fails, got \{@debug.to_string(res2)}",
        )
      }
      assert_true(
        report.succeeded_files.contains(
          "openspec/changes/add-dirty-fail/design.md",
        ),
      )
      assert_false(
        report.rolled_back_files.contains(
          "openspec/changes/add-dirty-fail/design.md",
        ),
      )
      assert_true(report.reason.contains("Cleanup of partially written file"))
    },
  )
}

///|
async test "intent sync: corrupt or unreadable durable link index fails closed without overwriting" {
  with_workspace_app(
    "intent-sync-corrupt-index",
    async fn(ws_dir) {
      write_below(ws_dir, "kb/billing/alerts.md", wb_ready_intent_doc)
    },
    async fn(app, ws_ref, ws_dir) {
      let index_path = app.folder.intent_sync_links()
      make_private_folder(app.folder.path())
      // 1. Corrupt JSONL line in existing index -> refuses status & materialize and NEVER overwrites!
      let corrupt_bytes = "{not valid json\n"
      @fs.write_file(
        index_path,
        @utf8.encode(corrupt_bytes),
        create_mode=CreateOrTruncate,
      )
      let st = app.intent_sync_status({ workspace: ws_ref, item: None, })
      guard st is Unavailable(reason=st_reason) else {
        fail(
          "expected Unavailable on corrupt index, got \{@debug.to_string(st)}",
        )
      }
      assert_true(st_reason.contains("corrupt"))
      let mat = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-corrupt-test",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      guard mat is Failed(reason=mat_reason) else {
        fail("expected Failed on corrupt index, got \{@debug.to_string(mat)}")
      }
      assert_true(mat_reason.contains("corrupt"))
      assert_false(
        @fs.exists(
          below(ws_dir, "openspec/changes/add-corrupt-test/proposal.md"),
        ),
      )
      // Corrupt file bytes were NOT overwritten!
      assert_eq(
        @utf8.decode_lossy(@fs.read_file(index_path).binary()),
        corrupt_bytes,
      )

      // 2. Unreadable index (directory at index path -> non-ENOENT error) -> fails closed!
      @fs.remove(index_path)
      @fs.mkdir(index_path, recursive=true, allow_exist=true)
      let st_unreadable = app.intent_sync_status({
        workspace: ws_ref,
        item: None,
      })
      guard st_unreadable is Unavailable(reason=ur_reason) else {
        fail(
          "expected Unavailable on unreadable index, got \{@debug.to_string(st_unreadable)}",
        )
      }
      assert_true(ur_reason.contains("unreadable"))
      let mat_unreadable = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-unreadable-test",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      guard mat_unreadable is Failed(reason=mu_reason) else {
        fail(
          "expected Failed on unreadable index, got \{@debug.to_string(mat_unreadable)}",
        )
      }
      assert_true(mu_reason.contains("unreadable"))
    },
  )
}

///|
async test "intent sync: failed CreateNew cleanup rollback preserves intervening external edit" {
  with_workspace_app(
    "intent-sync-cleanup-rollback-guard",
    async fn(ws_dir) {
      write_below(ws_dir, "kb/billing/alerts.md", wb_ready_intent_doc)
    },
    async fn(app, ws_ref, ws_dir) {
      let external_edit = "# External edit made mid-batch\n"
      app.intent_sync_after_file_published_hook.val = Some(async fn(
        rel,
      ) noraise {
        if rel == "openspec/changes/add-rollback-guard/design.md" {
          write_below(ws_dir, rel, external_edit) catch {
            _ => ()
          }
        }
      })
      app.intent_sync_fail_after_create_path.val = Some(
        "openspec/changes/add-rollback-guard/proposal.md",
      )
      app.intent_sync_fail_cleanup_path.val = Some(
        "openspec/changes/add-rollback-guard/proposal.md",
      )
      let reply = app.materialize_intent({
        workspace: ws_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-rollback-guard",
        target_workspace: None,
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      guard reply is PartialSyncFailure(report) else {
        fail(
          "expected PartialSyncFailure on cleanup failure, got \{@debug.to_string(reply)}",
        )
      }
      // design.md was modified externally after publish, so digest-guarded rollback MUST NOT delete it!
      assert_false(
        report.rolled_back_files.contains(
          "openspec/changes/add-rollback-guard/design.md",
        ),
      )
      let live_design = @utf8.decode_lossy(
        @fs.read_file(
          below(ws_dir, "openspec/changes/add-rollback-guard/design.md"),
        ).binary(),
      )
      assert_eq(live_design, external_edit)
      // Failed-cleanup file is explicitly reported in succeeded_files and remaining_files.
      assert_true(
        report.succeeded_files.contains(
          "openspec/changes/add-rollback-guard/proposal.md",
        ),
      )
    },
  )
}

///|
async test "intent sync: dry-run adoption acquires locks and serializes with concurrent adopt" {
  with_workspace_app(
    "intent-sync-dry-run-adopt-lock",
    async fn(ws_dir) {
      write_below(
        ws_dir, "openspec/changes/add-dry-race/proposal.md", "# Proposal: Dry Race\n\n## Why\n\nLock dry-run adoption.\n\n## What Changes\n\n- Serialize.\n",
      )
      write_below(
        ws_dir, "openspec/changes/add-dry-race/tasks.md", "- [ ] 1.1 Go\n",
      )
    },
    async fn(app, ws_ref, _ws_dir) {
      let real_res : Ref[@app.AdoptIntentReply?] = Ref(None)
      let dry_res : Ref[@app.AdoptIntentReply?] = Ref(None)
      let entered_lock : Ref[Bool] = Ref(false)
      let dry_finished_while_locked : Ref[Bool] = Ref(false)
      app.intent_sync_before_publish_hook.val = Some(async fn(_) noraise {
        entered_lock.val = true
        @async.sleep(40)
        if dry_res.val is Some(_) {
          dry_finished_while_locked.val = true
        }
      })
      @async.with_task_group(group => {
        group.spawn_bg(async fn() {
          real_res.val = Some(
            app.adopt_intent({
              workspace: ws_ref,
              framework_path: "openspec/changes/add-dry-race",
              bundle: "kb/billing",
              framework: Some(@app.AdapterId::openspec()),
              source_workspace: None,
              intent_id: None,
              dry_run: false,
            }),
          )
        })
        group.spawn_bg(async fn() {
          // Wait until real adopt has acquired the workspace+index locks.
          let mut tries = 0
          while !entered_lock.val && tries < 50 {
            @async.sleep(5)
            tries += 1
          }
          dry_res.val = Some(
            app.adopt_intent({
              workspace: ws_ref,
              framework_path: "openspec/changes/add-dry-race",
              bundle: "kb/billing",
              framework: Some(@app.AdapterId::openspec()),
              source_workspace: None,
              intent_id: None,
              dry_run: true,
            }),
          )
        })
      })
      assert_true(entered_lock.val)
      assert_false(dry_finished_while_locked.val)
      guard real_res.val is Some(Adopted(..)) else {
        fail(
          "expected real adopt to succeed, got \{@debug.to_string(real_res.val)}",
        )
      }
      guard dry_res.val is Some(AlreadyLinked(..)) else {
        fail(
          "expected dry-run adopt after lock release to see AlreadyLinked, got \{@debug.to_string(dry_res.val)}",
        )
      }
    },
  )
}

///|
async test "intent sync: multi-worktree target and product workspaces persist unambiguous workspace IDs" {
  with_case(async fn(case) {
    let prod_dir = case.make("prod-wt-repo")
    let comp_main = case.make("comp-wt-main")
    let comp_feat = below(case.folder, "comp-wt-feature")
    write_below(prod_dir, "kb/billing/alerts.md", wb_ready_intent_doc)
    write_below(comp_main, "README.md", "# Billing Service\n")

    let git_env : Map[String, String] = Map([
      ("GIT_AUTHOR_NAME", "Test"),
      ("GIT_AUTHOR_EMAIL", "test@example.com"),
      ("GIT_COMMITTER_NAME", "Test"),
      ("GIT_COMMITTER_EMAIL", "test@example.com"),
      ("GIT_CONFIG_NOSYSTEM", "1"),
      ("GIT_CONFIG_GLOBAL", "/dev/null"),
    ])
    for
      args in [
        ["-C", comp_main, "init", "-b", "main"],
        ["-C", comp_main, "add", "README.md"],
        ["-C", comp_main, "commit", "-m", "init"],
        ["-C", comp_main, "worktree", "add", "-b", "feat/alerts", comp_feat],
      ] {
      let (code, _, stderr) = @process.collect_output(
        "git",
        args[:],
        extra_env=git_env,
        inherit_env=true,
      )
      guard code == 0 else {
        let cmd = args.join(" ")
        fail("git \{cmd} failed: \{stderr.text()}")
      }
    }

    let fixed_now = millis(1_700_000_000_000L)
    @async.with_task_group(group => {
      let states = FolderStates(group, check=folder_state)
      let app = App(
        case.app.folder,
        case.app.version,
        @core.ProjectList::empty(),
        states~,
        machine=RealMachine::RealMachine(group) as &Machine,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => fixed_now,
      )
      let prod_ref = add_registered_workspace(app, prod_dir, "billing-product")
      let comp_main_ref = add_registered_workspace(
        app, comp_main, "billing-service",
      )
      ignore(add_registered_workspace(app, comp_feat, "billing-service"))
      let comp_workspaces = app
        .all_registered_workspaces()
        .iter()
        .filter(rw => rw.ws_ref.project == comp_main_ref.project)
        .collect()
      guard comp_workspaces.length() == 2 else {
        fail(
          "expected 2 Git worktree workspaces, got \{comp_workspaces.length()}",
        )
      }
      let comp_feat_ws = match
        comp_workspaces
        .iter()
        .find_first(w => w.ws_ref.workspace != comp_main_ref.workspace) {
        Some(w) => w
        None => fail("expected non-default worktree workspace")
      }
      let comp_feat_ref = comp_feat_ws.ws_ref

      // Materialize explicitly into the non-default worktree `comp_feat_ref`.
      let mat = app.materialize_intent({
        workspace: prod_ref,
        product_intent: "kb/billing/alerts.md",
        framework: @app.AdapterId::openspec(),
        slug: "add-billing-alerts",
        target_workspace: Some(comp_feat_ref),
        capability: Some("billing/alerts"),
        date: None,
        dry_run: false,
      })
      guard mat is Materialized(link~, ..) else {
        fail("expected Materialized, got \{@debug.to_string(mat)}")
      }
      // Persisted target_workspace must be the selected worktree's WorkspaceId, not project_title!
      assert_eq(link.target_workspace, comp_feat_ref.workspace.to_string())
      assert_true(
        @fs.exists(
          below(comp_feat, "openspec/changes/add-billing-alerts/proposal.md"),
        ),
      )
      assert_false(
        @fs.exists(
          below(comp_main, "openspec/changes/add-billing-alerts/proposal.md"),
        ),
      )

      // Status must immediately resolve `comp_feat_ref` as InSync (not MissingFramework on `comp_main`).
      let st = app.intent_sync_status({ workspace: prod_ref, item: None, })
      guard st is Status(items~, ..) else {
        fail("expected Status, got \{@debug.to_string(st)}")
      }
      assert_eq(items.length(), 1)
      assert_eq(items[0].drift, InSync)

      // Edit product scope and reconcile -> must update `comp_feat`, leaving `comp_main` untouched.
      let updated_prod = @fs.read_file(below(prod_dir, "kb/billing/alerts.md"))
        .text()
        .replace(
          old="Deliver alert notifications to billing operators.",
          new="Deliver alert notifications to billing operators and webhooks.",
        )
      write_below(prod_dir, "kb/billing/alerts.md", updated_prod)
      let draft = app.plan_intent_reconcile({
        workspace: prod_ref,
        product_intent: "kb/billing/alerts.md",
        resolutions: [],
      })
      guard draft
        is Draft(
          drift=ProductChanged,
          draft_digest~,
          product_exact_digest~,
          framework_exact_digest~,
          expected_tokens~,
          ..
        ) else {
        fail("expected ProductChanged draft, got \{@debug.to_string(draft)}")
      }
      let applied = app.apply_intent_reconcile({
        workspace: prod_ref,
        product_intent: "kb/billing/alerts.md",
        approved: true,
        draft_digest,
        expected_product_digest: product_exact_digest,
        expected_framework_digest: framework_exact_digest,
        expected_tokens,
        resolutions: [],
      })
      guard applied is Applied(..) else {
        fail("expected Applied, got \{@debug.to_string(applied)}")
      }
      let feat_proposal = @fs.read_file(
        below(comp_feat, "openspec/changes/add-billing-alerts/proposal.md"),
      ).text()
      assert_true(feat_proposal.contains("webhooks"))
      assert_false(
        @fs.exists(
          below(comp_main, "openspec/changes/add-billing-alerts/proposal.md"),
        ),
      )
    })
  })
}
