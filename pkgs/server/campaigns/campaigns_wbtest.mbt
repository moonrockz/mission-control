///|
test "patch_triage_frontmatter preserves hunt block, comments, and body byte-for-byte" {
  let raw =
    #|---
    #|# Exporter-owned metadata — never clobber!
    #|hunt:
    #|  id: HUNT-012
    #|  title: "Secret auth token leak in edge cache"
    #|  redacted: true
    #|  merged_into: HUNT-001
    #|  severity: MAJOR
    #|  tier: CODE_VERIFIED
    #|  state: needs_decision
    #|  group: auth
    #|  repo: edge-gateway
    #|---
    #|
    #|## Symptom
    #|Body text with exact spacing  and `code`.
    #|
    #|## Impact
    #|High impact.
    #|
  let next_triage : @camp.TriageState = {
    status: "duplicate",
    owner: "alex",
    jira_key: "SEC-404",
    duplicate_of: "HUNT-003",
    reason: "Same root cause in edge cache",
    expires_on: "",
    extended_count: 0,
    decided_on: Some({
      tier: "CODE_VERIFIED",
      severity: "MAJOR",
      support_weight: 2,
    }),
    verification: None,
  }
  let patched = match patch_triage_frontmatter(raw, next_triage) {
    Ok(p) => p
    Err(e) => fail(e)
  }
  // Exporter-owned comment, hunt.merged_into, and body must remain untouched!
  assert_true(patched.contains("# Exporter-owned metadata — never clobber!"))
  assert_true(patched.contains("  merged_into: HUNT-001"))
  assert_true(patched.contains("  duplicate_of: \"HUNT-003\""))
  assert_true(patched.contains("Body text with exact spacing  and `code`."))
  // Re-parsing preserves both exporter merged_into and human triage.duplicate_of
  let parsed = parse_campaign_item("items/HUNT-012.md", patched)
  assert_eq(parsed.id, "HUNT-012")
  assert_eq(parsed.redacted, true)
  assert_eq(parsed.title, "REDACTED")
  assert_eq(parsed.fix_launch_allowed, false)
  assert_eq(parsed.merged_into, "HUNT-001")
  assert_eq(parsed.triage.duplicate_of, "HUNT-003")
  assert_eq(parsed.triage.jira_key, "SEC-404")
  // Diff preview works cleanly
  let diff = unified_diff_preview("items/HUNT-012.md", raw, patched)
  assert_true(diff.contains("+triage:"))
  assert_true(diff.contains("+  duplicate_of: \"HUNT-003\""))
}

///|
async test "commit_campaign_session isolates dirty index, enforces real git identity, blocks stale SHA, and emits ID-only subjects" {
  let root = "/tmp/mc-campaigns-wbtest-" +
    sha256_hex("iso-test-seed")[:8].to_owned()
  let _ = @process.collect_output("rm", ["-rf", root])
  @async_fs.mkdir(root, recursive=true, allow_exist=true)
  @async_fs.mkdir(join_path(root, "items"), recursive=true, allow_exist=true)
  let write_text = async fn(path : String, text : String) -> Unit {
    let f = @async_fs.open(
      path,
      mode=WriteOnly,
      create_mode=CreateOrTruncate,
      permission=0o644,
    )
    defer f.close()
    f.write(@utf8.encode(text))
  }
  defer (@async.protect_from_cancel(() => {
    let _ = @process.collect_output("rm", ["-rf", root]) catch { _ => return }
  }) catch {
    _ => ()
  })
  let _ = @process.collect_output("git", ["init"], cwd=root)
  let _ = @process.collect_output(
    "git",
    ["config", "user.name", "Test Triager"],
    cwd=root,
  )
  let _ = @process.collect_output(
    "git",
    ["config", "user.email", "triager@example.com"],
    cwd=root,
  )
  write_text(
    join_path(root, "campaign.yaml"),
    "id: q4-hunt\ntitle: Q4 Hunt\nwrite_mode: local-commit\nunmatched_support_reports: 75\n",
  )
  let item1_raw =
    #|---
    #|hunt:
    #|  id: HUNT-001
    #|  title: "TOP SECRET REDACTED VULN TITLE"
    #|  redacted: true
    #|  severity: MAJOR
    #|  tier: CODE_VERIFIED
    #|  state: needs_decision
    #|  group: auth
    #|  repo: api-core
    #|  rank: 1
    #|---
    #|
    #|## Symptom
    #|Redacted symptom.
    #|
  let item2_raw =
    #|---
    #|hunt:
    #|  id: HUNT-002
    #|  title: "Checkout timeout retry storm"
    #|  redacted: false
    #|  severity: MAJOR
    #|  tier: CONFIRMED
    #|  state: needs_decision
    #|  group: checkout
    #|  repo: web-edge
    #|  rank: 2
    #|---
    #|
    #|## Symptom
    #|Timeouts spike under load.
    #|
    #|## Impact
    #|Failed orders.
    #|
    #|## Proposed Fix
    #|Add jittered backoff.
    #|
  write_text(join_path(root, "items/HUNT-001.md"), item1_raw)
  write_text(join_path(root, "items/HUNT-002.md"), item2_raw)
  let _ = @process.collect_output("git", ["add", "."], cwd=root)
  let _ = @process.collect_output(
    "git",
    ["commit", "-m", "initial export"],
    cwd=root,
  )
  // Load detail and verify counts
  let detail = match load_campaign_detail(root) {
    Ok(d) => d
    Err(e) => fail(e)
  }
  assert_eq(detail.summary.total_items, 2)
  assert_eq(detail.summary.needs_decision_count, 2)
  assert_eq(detail.summary.redacted_count, 1)
  assert_eq(detail.summary.unmatched_support_reports, 75)
  // Stage an UNRELATED file in .git/index to verify dirty-index isolation!
  write_text(
    join_path(root, "unrelated.txt"),
    "keep me staged outside triage commit\n",
  )
  let _ = @process.collect_output("git", ["add", "unrelated.txt"], cwd=root)
  // Test stale SHA-256 fingerprint refusal
  let stale_res = commit_campaign_session(root, {
    decisions: [
      {
        item_id: "HUNT-001",
        rel_path: "items/HUNT-001.md",
        expected_fingerprint: "stale-sha",
        triage: {
          ..@camp.TriageState::empty(),
          status: "approved",
          owner: "alex",
        },
      },
    ],
    write_mode: "local-commit",
  })
  assert_eq(stale_res.ok, false)
  assert_true(stale_res.error.contains("Fingerprint conflict"))
  // Test real batched commit of both items
  let res = commit_campaign_session(root, {
    decisions: [
      {
        item_id: "HUNT-001",
        rel_path: "items/HUNT-001.md",
        expected_fingerprint: detail.items[0].fingerprint,
        triage: {
          ..@camp.TriageState::empty(),
          status: "approved",
          owner: "alex",
        },
      },
      {
        item_id: "HUNT-002",
        rel_path: "items/HUNT-002.md",
        expected_fingerprint: detail.items[1].fingerprint,
        triage: {
          ..@camp.TriageState::empty(),
          status: "accepted_risk",
          owner: "alex",
          reason: "Rate-limited at CDN until Q1",
          expires_on: "2027-02-15",
          extended_count: 1,
        },
      },
    ],
    write_mode: "local-commit",
  })
  assert_eq(res.ok, true)
  assert_eq(res.updated_ids.length(), 2)
  // Commit subject must contain IDs only and NEVER leak the redacted title!
  assert_eq(
    res.commit_subject,
    "triage(campaigns): update 2 items (HUNT-001, HUNT-002)",
  )
  assert_true(!res.commit_subject.contains("TOP SECRET"))
  // Verify git commit touched ONLY items/HUNT-001.md and items/HUNT-002.md (NOT unrelated.txt)
  let (_, files_out, _) = @process.collect_output(
    "git",
    ["show", "--name-only", "--pretty=format:", "HEAD"],
    cwd=root,
  )
  let committed_files = files_out.text()
  assert_true(committed_files.contains("items/HUNT-001.md"))
  assert_true(committed_files.contains("items/HUNT-002.md"))
  assert_true(!committed_files.contains("unrelated.txt"))
  // Verify unrelated.txt is STILL staged in the user's .git/index!
  let (_, staged_out, _) = @process.collect_output(
    "git",
    ["diff", "--cached", "--name-only"],
    cwd=root,
  )
  assert_true(staged_out.text().contains("unrelated.txt"))
  // Verify commit author is real git config user (never Orbit Calendar Demo)
  let (_, author_out, _) = @process.collect_output(
    "git",
    ["log", "-1", "--format=%an <%ae>"],
    cwd=root,
  )
  assert_eq(
    author_out.text().trim().to_owned(),
    "Test Triager <triager@example.com>",
  )
  // Verify fail-closed when git identity is unset (isolated from global config)
  let _ = @process.collect_output(
    "git",
    ["config", "--unset", "user.name"],
    cwd=root,
  )
  let _ = @process.collect_output(
    "git",
    ["config", "--unset", "user.email"],
    cwd=root,
  )
  let id_check = verify_real_git_identity(root, isolate_global_config=true)
  assert_true(id_check is Err(_))
}

///|
async test "branch-and-pr mode creates triage branch and resurfaces upgraded evidence" {
  let root = "/tmp/mc-campaigns-branch-" +
    sha256_hex("branch-seed")[:8].to_owned()
  let _ = @process.collect_output("rm", ["-rf", root])
  @async_fs.mkdir(root, recursive=true, allow_exist=true)
  @async_fs.mkdir(join_path(root, "items"), recursive=true, allow_exist=true)
  let write_text = async fn(path : String, text : String) -> Unit {
    let f = @async_fs.open(
      path,
      mode=WriteOnly,
      create_mode=CreateOrTruncate,
      permission=0o644,
    )
    defer f.close()
    f.write(@utf8.encode(text))
  }
  defer (@async.protect_from_cancel(() => {
    let _ = @process.collect_output("rm", ["-rf", root]) catch { _ => return }
  }) catch {
    _ => ()
  })
  let _ = @process.collect_output("git", ["init"], cwd=root)
  let _ = @process.collect_output(
    "git",
    ["config", "user.name", "Test Triager"],
    cwd=root,
  )
  let _ = @process.collect_output(
    "git",
    ["config", "user.email", "triager@example.com"],
    cwd=root,
  )
  write_text(
    join_path(root, "campaign.yaml"),
    "id: branch-hunt\ntitle: Branch Hunt\nwrite_mode: branch-and-pr\n",
  )
  // Item was rejected when PLAUSIBLE/MINOR/0, now upgraded to CONFIRMED/MAJOR/4 -> must resurface!
  let resurface_raw =
    #|---
    #|hunt:
    #|  id: HUNT-099
    #|  title: "Upgraded evidence item"
    #|  severity: MAJOR
    #|  tier: CONFIRMED
    #|  state: open
    #|  support_weight: 4
    #|  rank: 1
    #|triage:
    #|  status: rejected
    #|  reason: "Not reproducible in week 1"
    #|  decided_on:
    #|    tier: PLAUSIBLE
    #|    severity: MINOR
    #|    support_weight: 0
    #|---
    #|
    #|## Symptom
    #|Now confirmed by 4 support reports.
    #|
  write_text(join_path(root, "items/HUNT-099.md"), resurface_raw)
  let _ = @process.collect_output("git", ["add", "."], cwd=root)
  let _ = @process.collect_output("git", ["commit", "-m", "seed"], cwd=root)
  let detail = match load_campaign_detail(root) {
    Ok(d) => d
    Err(e) => fail(e)
  }
  assert_eq(detail.items.length(), 1)
  assert_eq(detail.items[0].needs_decision, true)
  assert_true(
    detail.items[0].findings
    .iter()
    .any(f => f.rule_id == "hardening/evidence-upgraded"),
  )
  let res = commit_campaign_session(root, {
    decisions: [
      {
        item_id: "HUNT-099",
        rel_path: "items/HUNT-099.md",
        expected_fingerprint: detail.items[0].fingerprint,
        triage: {
          ..@camp.TriageState::empty(),
          status: "approved",
          owner: "alex",
        },
      },
    ],
    write_mode: "branch-and-pr",
  })
  assert_eq(res.ok, true)
  assert_eq(res.write_mode, "branch-and-pr")
  assert_true(res.branch_name.has_prefix("triage/campaigns-hunt-099-"))
}
