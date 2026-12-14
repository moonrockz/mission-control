// End-to-end server acceptance tests for `read_workspace_decision` (Wave 7
// Task 2.1): per-item Rego inputs match `mc.gates`, snapshot code-point
// excerpts survive disk edits, unreadable `[reviews]` fails closed, and
// unconfigured `[dry]` degrades cleanly.

///|
fn server_decision_dry_snapshot() -> String {
  let shared = "// \u{1F680} shared\r\npub fn compute_fee(a : Int, b : Int) -> Int {\r\n  let s = a + b\r\n  let m = s * 2\r\n  m + 1\r\n}\r\n"
  let copy = "// \u{1F680} copy\r\nfn compute_bill_fee(a : Int, b : Int) -> Int {\r\n  let s = a + b\r\n  let m = s * 2\r\n  m + 1\r\n}\r\n"
  let snap : Json = {
    "format": 1,
    "files": [
      {
        "side": "base",
        "repo": "northwind",
        "revision": "base",
        "id": "urn:mc:res:01jf2m00000000000000000001",
        "path": "src/shared.mbt",
        "language": "moonbit",
        "package_name": "northwind/shared",
        "targets": ["native", "js"],
        "text": shared,
      },
      {
        "side": "candidate",
        "repo": "northwind",
        "revision": "proposed",
        "id": "urn:mc:res:01jf2m00000000000000000001",
        "path": "src/shared.mbt",
        "language": "moonbit",
        "package_name": "northwind/shared",
        "targets": ["native", "js"],
        "text": shared,
      },
      {
        "side": "candidate",
        "repo": "northwind",
        "revision": "proposed",
        "id": "urn:mc:res:01jf2m00000000000000000002",
        "path": "src/billing.mbt",
        "language": "moonbit",
        "package_name": "northwind/billing",
        "targets": ["native", "js"],
        "dependencies": { "northwind/shared": "allow:declared" },
        "text": copy,
      },
    ],
  }
  snap.stringify()
}

///|
async test "read_workspace_decision evaluates per-item replay, survives disk edits on snapshot excerpts, and unblocks after independent approval" {
  with_folder("mc-decision-server-", async fn(folder) {
    let ws_root = below(folder, "ws")
    @fs.mkdir("\{ws_root}/fixtures", recursive=true, allow_exist=true)
    @fs.mkdir("\{ws_root}/src", recursive=true, allow_exist=true)
    @fs.mkdir(
      "\{ws_root}/openspec/changes/billing-fee",
      recursive=true,
      allow_exist=true,
    )
    @fs.write_file(
      "\{ws_root}/openspec/changes/billing-fee/proposal.md",
      "# Billing fee alignment\n\n## Why\n\nKeep billing calculations consistent.\n\n## What Changes\n\n- Align fee logic.\n",
    )
    @fs.write_file(
      "\{ws_root}/openspec/changes/billing-fee/design.md",
      "# Design\n\nReuse the shared fee helper across billing packages.\n\n## Decisions\n\n- Use shared helper.\n",
    )
    @fs.write_file(
      "\{ws_root}/src/billing.mbt",
      "// completely different disk file\nfn unrelated() -> Unit { () }\n",
    )
    @fs.write_file("\{ws_root}/fixtures/reviews.json", server_reviews_fixture)
    @fs.write_file(
      "\{ws_root}/fixtures/dry-snapshot.json",
      server_decision_dry_snapshot(),
    )
    @fs.write_file(
      "\{ws_root}/mission-control.toml",
      (
        $|[reviews]
        $|reviews_fixture = "fixtures/reviews.json"
        $|actor = "ada"
        $|
        $|[dry]
        $|snapshot = "fixtures/dry-snapshot.json"
        $|
      ),
    )

    let home = { "MISSION_CONTROL_HOME": below(folder, "home") }
    let instance = @core.BaseFolder::of_env(test_platform(), home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let clock = Ref(1_734_000_000_000L)

    @async.with_task_group(async fn(group) {
      let app = comments_app(instance, group, clock)
      let ws = add_workspace(app, ws_root)

      let before = app.read_workspace_decision(ws)
      assert_true(before.configured_dry)
      assert_true(before.configured_reviews)
      assert_eq(before.problems.length(), 0)
      assert_eq(before.items.length(), 1)
      assert_eq(before.items[0].slug, "billing-fee")
      // Pending independent review holds allow even though DRY score is 90.
      assert_false(before.items[0].replay.allow)
      assert_false(before.workspace_replay.allow)
      assert_eq(@core.verify_decision_replay(before.items[0].replay), Verified)
      // Snapshot excerpt comes from snapshot JSON, NOT the modified disk file!
      guard before.dry_report is Some(dry) else { fail("expected dry_report") }
      assert_eq(dry.change_score, Some(90))
      assert_eq(dry.findings.length(), 1)
      assert_true(
        dry.findings[0].candidate_site.snippet_lines
        .iter()
        .any(l => l.text.contains("compute_bill_fee")),
      )

      // Independent reviewer Ada approves req-adr-08.
      let reply = app.submit_review_response({
        workspace: ws,
        request_id: "req-adr-08",
        expected_revision: "v4",
        idempotency_key: "approve-decision-1",
        response_kind: Approve,
        note: "Looks good",
      })
      assert_true(reply is Accepted(..))

      // Re-reading workspace decision now passes mandatory checks while DRY remains advisory.
      let after = app.read_workspace_decision(ws)
      assert_true(after.items[0].replay.reviews_summary.approvals_complete)
      assert_true(after.workspace_replay.reviews_summary.approvals_complete)
      assert_eq(@core.verify_decision_replay(after.items[0].replay), Verified)
      assert_true(
        after.items[0].replay.advisory_checks
        .iter()
        .any(c => {
          c.rego_rule == "data.mc.decisions.dry_decision_requested" && c.passed
        }),
      )
    })
  })
}

///|
async test "read_workspace_decision fails closed on unreadable reviews fixture and degrades cleanly when dry is unconfigured" {
  with_folder("mc-decision-closed-", async fn(folder) {
    let ws_root = below(folder, "ws")
    @fs.mkdir(ws_root, recursive=true, allow_exist=true)
    @fs.write_file(
      "\{ws_root}/mission-control.toml",
      "[reviews]\nreviews_fixture = \"fixtures/missing-reviews.json\"\n",
    )

    let home = { "MISSION_CONTROL_HOME": below(folder, "home") }
    let instance = @core.BaseFolder::of_env(test_platform(), home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let clock = Ref(1_734_000_000_000L)

    @async.with_task_group(async fn(group) {
      let app = comments_app(instance, group, clock)
      let ws = add_workspace(app, ws_root)

      let rep = app.read_workspace_decision(ws)
      assert_false(rep.configured_dry)
      assert_eq(rep.dry_report, None)
      assert_true(rep.configured_reviews)
      assert_true(rep.problems.length() > 0)
      assert_false(rep.workspace_replay.allow)
      assert_true(rep.workspace_replay.reviews_summary.problem_count > 0)
    })
  })
}
