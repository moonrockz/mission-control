// End-to-end Mission Control MoonBit consumer trial (Campaign #184 Task 10.1 /
// Wave 7 Task 4.1):
// 1. Locked standards install from a Maven JAR without executing scripts
// 2. Offline repeat install + check after deleting the source JAR
// 3. Shared + local dictionary lookup (ReadOnly shared + ReadWrite local, 0 ambiguities)
// 4. DRY assessment on real Mission Control code (`kb_live.mbt` / `components.mbt`)
//    with unchanged historical debt excluded from change debit and advisory-only status
// 5. Server `read_workspace_decision` + independent approval via `submit_review_response`
//    + deterministic Rego replay parity (`@core.evaluate_decision_replay` / `verify_decision_replay`)
// 6. Failed-update rollback leaving prior locked standards state intact

///|
async test "Campaign 184 Task 10.1: Mission Control MoonBit end-to-end trial from install through rollback" {
  with_workspace(ws => {
    // 1. Locked standards install from Maven JAR (zero script execution).
    write_text(
      ws.mount_dir,
      "selection.json",
      @sample.governance_selection(@sample.jar_pin),
    )
    let jar_path = ws.mount_dir
      .join_tree(@app.TreePath("rules.jar"))
      .to_string()
    let jar_bytes = @fs.read_file("tools-bundle-acceptance/fixtures/rules.jar").binary()
    @fs.write_file(jar_path, jar_bytes, create_mode=CreateOrTruncate)
    let repo = @extension.RepositoryPath(ws.root.to_string())
    let origin = @extension.RepositoryPath(ws.mount_dir.to_string())
    let installed = @host.standards(repo, Install(Some(origin)))
    assert_eq(installed.nodes.length(), 1)
    assert_eq(installed.nodes[0].pin.digest.text(), @sample.governance_digest)
    assert_false(@fs.exists(ws.mount_dir.to_string() + "/executed"))

    let lock_path = ws.root
      .join_tree(@app.TreePath(".mission-control/standards.lock.json"))
      .to_string()
    let lock_before = @fs.read_file(lock_path).text()

    // 2. Offline repeat install + check after removing the origin JAR.
    @fs.remove(jar_path)
    let repeat_lock = @host.standards(repo, Install(Some(origin)))
    assert_eq(repeat_lock.nodes.length(), installed.nodes.length())
    assert_eq(
      repeat_lock.nodes[0].pin.digest.text(),
      installed.nodes[0].pin.digest.text(),
    )
    ignore(@host.standards(repo, Check))

    // 3. Shared + local dictionary lookup with explicit `skos:exactMatch`.
    write_text(
      ws.root,
      ".mission-control/dictionary/local.ttl",
      (
        #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
        #|@prefix local: <https://mission-control.local/dict/> .
        #|@prefix gov: <https://moonrockz.org/standards/governance#> .
        #|
        #|local:reviewer a skos:Concept ;
        #|    skos:prefLabel "Reviewer"@en ;
        #|    skos:definition "Independent reviewer for Mission Control changes."@en ;
        #|    skos:exactMatch gov:reviewer .
        #|
      ),
    )
    let dict = inspect_dictionary_on(ws)
    assert_eq(dict.problems, [])
    assert_eq(dict.ambiguities, [])
    assert_true(
      dict.concepts
      .iter()
      .any(c => {
        c.iri == "https://moonrockz.org/standards/governance#reviewer" &&
        c.access is ReadOnly
      }),
    )
    assert_true(
      dict.concepts
      .iter()
      .any(c => {
        c.iri == "https://mission-control.local/dict/reviewer" &&
        c.access is ReadWrite &&
        c.exact_matches.contains(
          "https://moonrockz.org/standards/governance#reviewer",
        )
      }),
    )

    // 4. Configure OpenSpec change, real MoonBit DRY snapshot (`kb_live.mbt` /
    //    `components.mbt`), and independent Tier-2 review fixture.
    write_text(
      ws.root,
      "openspec/changes/bundle-label-cleanup/proposal.md",
      "# Unify bundle kind labels\n\n## Why\n\nAvoid duplicating bundle kind label formatting.\n\n## What Changes\n\n- Reuse `bundle_kind_label` from `apps/web/ui/components.mbt`.\n",
    )
    write_text(
      ws.root,
      "openspec/changes/bundle-label-cleanup/design.md",
      "# Design\n\nImport `bundle_kind_label` instead of copying it into `kb_live.mbt`.\n\n## Decisions\n\n- Keep DRY checks advisory-only during trial.\n",
    )
    write_text(
      ws.root,
      "fixtures/dry-snapshot.json",
      @sample.moonbit_trial_dry_snapshot_json(),
    )
    write_text(
      ws.root,
      "fixtures/reviews.json",
      @sample.moonbit_trial_reviews_fixture_json(),
    )
    write_text(
      ws.root,
      "mission-control.toml",
      (
        #|[reviews]
        #|reviews_fixture = "fixtures/reviews.json"
        #|actor = "bob"
        #|
        #|[dry]
        #|snapshot = "fixtures/dry-snapshot.json"
        #|
      ),
    )

    // 5. Server decision evaluation BEFORE approval:
    //    DRY flags `kb_bundle_kind_label` vs `bundle_kind_label` as advisory-only
    //    (unchanged `legacy_bundle_kind_label` does NOT add debit), yet the high
    //    DRY score still holds `allow = false` because independent approval is pending!
    let (server, ws_ref) = ensure_registered(ws)
    let before = server.call(@app.read_workspace_decision, ws_ref)
    assert_true(before.configured_dry)
    assert_true(before.configured_reviews)
    assert_eq(before.problems, [])
    guard before.dry_report is Some(dry) else { fail("expected dry_report") }
    assert_true(dry.advisory_only)
    assert_true(dry.score_complete)
    // Only the new copy in `kb_live.mbt` is penalized, not unchanged `old_labels.mbt`.
    assert_eq(dry.findings.length(), 1)
    assert_eq(
      dry.findings[0].candidate_site.file,
      "apps/web/knowledge/kb_live.mbt",
    )
    assert_eq(dry.findings[0].candidate_site.name, "kb_bundle_kind_label")
    assert_eq(dry.findings[0].target_site.file, "apps/web/ui/components.mbt")
    assert_eq(dry.findings[0].target_site.name, "bundle_kind_label")
    guard dry.change_score is Some(sc) else { fail("expected change_score") }
    assert_true(sc >= 80 && sc < 100)

    assert_false(before.workspace_replay.allow)
    assert_false(before.workspace_replay.reviews_summary.approvals_complete)
    assert_eq(@core.verify_decision_replay(before.workspace_replay), Verified)

    // Record independent approval as `bob` (distinct from author `alice`).
    let outcome = server.call(@app.submit_review_response, {
      workspace: ws_ref,
      request_id: "rev-trial-1",
      expected_revision: "rev-001",
      response_kind: Approve,
      note: "Verified bundle_kind_label reuse plan independently.",
      idempotency_key: "trial-10-1-approve",
    })
    guard outcome is Accepted(..) else {
      fail("expected Accepted approval, got \{@debug.to_string(outcome)}")
    }

    // Re-evaluate decision AFTER independent approval: now `allow == true`,
    // and deterministic CLI/core replay reproduces exact digests and verdict!
    let after = server.call(@app.read_workspace_decision, ws_ref)
    assert_true(after.workspace_replay.allow)
    assert_true(after.workspace_replay.reviews_summary.approvals_complete)
    assert_eq(@core.verify_decision_replay(after.workspace_replay), Verified)
    let input_val = @rego_value.Value::from_json_string(
      after.workspace_replay.canonical_input_json,
    )
    let replayed = match @core.evaluate_decision_replay(input_val) {
      Ok(ev) => ev
      Err(err) => fail("CLI/core replay failed: \{err}")
    }
    assert_eq(replayed.input_digest, after.workspace_replay.input_digest)
    assert_eq(replayed.policy_digest, after.workspace_replay.policy_digest)
    assert_eq(replayed.allow, after.workspace_replay.allow)
    assert_eq(replayed.advisory_only_dry, true)

    // 6. Failed-update rollback: corrupt replacement JAR triggers SHA-256 mismatch
    //    and leaves the previously locked standards installation completely intact.
    @fs.write_file(
      jar_path,
      jar_bytes + b"tampered",
      create_mode=CreateOrTruncate,
    )
    let update_err = try {
      ignore(@host.standards(repo, Update(origin)))
      ""
    } catch {
      err => "\{err}"
    }
    assert_true(
      update_err.contains("package SHA-256 mismatch"),
      msg="expected SHA-256 mismatch, got: \{update_err}",
    )
    let lock_after = @fs.read_file(lock_path).text()
    assert_eq(lock_after, lock_before)
    ignore(@host.standards(repo, Check))
  })
}
