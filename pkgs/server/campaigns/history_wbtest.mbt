///|
test "compute_item_aging enforces amber (1x) and red (2x) thresholds with explicit reasons" {
  let limits = @camp.StaleLimits::defaults()
  let ok = compute_item_aging(
    "needs_decision", "2026-12-27", 3, "2026-12-30", limits,
  )
  assert_eq(ok.level, "ok")
  assert_eq(ok.days_in_state, 3)

  let amber = compute_item_aging(
    "needs_decision", "2026-12-22", 8, "2026-12-30", limits,
  )
  assert_eq(amber.level, "amber")
  assert_eq(amber.days_in_state, 8)
  assert_true(amber.reason.contains("Stale"))

  let red = compute_item_aging(
    "needs_decision", "2026-12-10", 20, "2026-12-30", limits,
  )
  assert_eq(red.level, "red")
  assert_eq(red.days_in_state, 20)
  assert_true(red.reason.contains("Overdue"))
}

///|
async test "HEAD-SHA-cached git-history indexer replays commits, caches cleanly, detects resurfaced items, and updates cursor" {
  let root = "/tmp/mc-history-wbtest-" +
    sha256_hex("history-replay-seed")[:8].to_owned()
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
    ["config", "user.name", "Test Bot"],
    cwd=root,
  )
  let _ = @process.collect_output(
    "git",
    ["config", "user.email", "bot@example.invalid"],
    cwd=root,
  )
  write_text(
    join_path(root, "campaign.yaml"),
    "id: hist-test\ntitle: History Test\nstale_limits:\n  needs_decision: 5\nrank_rubric:\n  formula: severity*50 + support*10\n  weights:\n    severity: 50%\n    support: 10%\n",
  )
  // Commit 1: Initial export on 2026-12-01 with 2 items (1 redacted, 1 normal with pinned location)
  write_text(
    join_path(root, "items/HUNT-001.md"),
    "---\nhunt:\n  id: HUNT-001\n  title: Webhook retry loop\n  severity: MINOR\n  tier: PLAUSIBLE\n  state: needs_decision\n  group: billing\n  repo: api-core\n  support_weight: 1\n  fix_pr: https://github.com/acme/api/pull/55\n  locations:\n    - file: src/retry.ts\n      line: 88\n      commit: deadbeef0001\n---\n\n## Symptom\nRetry loop.\n",
  )
  write_text(
    join_path(root, "items/HUNT-002.md"),
    "---\nhunt:\n  id: HUNT-002\n  title: SECRET REDACTED TITLE NEVER LEAK\n  redacted: true\n  severity: CRITICAL\n  tier: CODE_VERIFIED\n  state: needs_decision\n  group: billing\n  repo: api-core\n---\n\n## Symptom\nSecret.\n",
  )
  let _ = @process.collect_output("git", ["add", "."], cwd=root)
  let _ = @process.collect_output(
    "git",
    ["commit", "-m", "export: initial bundle"],
    cwd=root,
    extra_env=Map([
      ("GIT_COMMITTER_DATE", "2026-12-01T10:00:00Z"),
      ("GIT_AUTHOR_DATE", "2026-12-01T10:00:00Z"),
    ]),
  )
  // Commit 2: Triage HUNT-001 as deferred on 2026-12-05 with decided_on snapshot
  write_text(
    join_path(root, "items/HUNT-001.md"),
    "---\nhunt:\n  id: HUNT-001\n  title: Webhook retry loop\n  severity: MAJOR\n  tier: CONFIRMED\n  state: needs_decision\n  group: billing\n  repo: api-core\n  support_weight: 5\n  fix_pr: https://github.com/acme/api/pull/55\n  locations:\n    - file: src/retry.ts\n      line: 88\n      commit: deadbeef0001\ntriage:\n  status: deferred\n  reason: \"Wait for Q1\"\n  decided_on:\n    tier: PLAUSIBLE\n    severity: MINOR\n    support_weight: 1\n---\n\n## Symptom\nRetry loop.\n",
  )
  let _ = @process.collect_output("git", ["add", "."], cwd=root)
  let _ = @process.collect_output(
    "git",
    ["commit", "-m", "triage(campaigns): update 1 item (HUNT-001)"],
    cwd=root,
    extra_env=Map([
      ("GIT_COMMITTER_DATE", "2026-12-05T10:00:00Z"),
      ("GIT_AUTHOR_DATE", "2026-12-05T10:00:00Z"),
    ]),
  )
  let detail = match load_campaign_detail(root, today="2026-12-30") {
    Ok(d) => d
    Err(e) => fail(e)
  }
  // 1. Clean working tree after HEAD-SHA history cache write
  let (_, st, _) = run_git_cmd(root, ["status", "--porcelain"])
  assert_eq(st, "")
  // 2. Resurfaced detection & reason populated
  assert_eq(detail.summary.resurfaced_count, 1)
  assert_eq(detail.items[0].resurfaced, true)
  assert_true(
    detail.items[0].resurfaced_reason.contains("PLAUSIBLE → CONFIRMED"),
  )
  // 3. D9 pinned location & D14 rank rubric loaded
  assert_eq(detail.items[0].locations.length(), 1)
  assert_eq(detail.items[0].locations[0].file, "src/retry.ts")
  assert_eq(detail.history.rank_rubric.formula, "severity*50 + support*10")
  // 4. Honest aging & stuck clusters derived from git history (25d > 2x 5d limit -> red!)
  assert_true(detail.items[0].aging is Some(_))
  assert_eq(detail.items[0].aging.unwrap().level, "red")
  assert_true(detail.history.stuck_clusters.length() >= 1)
  assert_eq(detail.history.stalled_prs.length(), 1)
  // 5. Journal events never leak redacted title
  assert_true(detail.history.events.length() >= 3)
  for ev in detail.history.events {
    assert_false(ev.summary.contains("SECRET REDACTED TITLE"))
  }
  // 6. Marking cursor caught up clears new_items & stage_transitions while staying clean
  let cur_resp = save_campaign_cursor(
    root,
    { head_sha: detail.history.head_sha, compare_mode: "cursor", },
    detail,
  )
  assert_eq(cur_resp.ok, true)
  assert_eq(cur_resp.delta.new_items, 0)
  assert_eq(cur_resp.delta.stage_transitions, 0)
  let (_, st2, _) = run_git_cmd(root, ["status", "--porcelain"])
  assert_eq(st2, "")
}
