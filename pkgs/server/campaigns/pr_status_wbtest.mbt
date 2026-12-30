///|
test "reduce_status_check_rollup matches trigger_checks semantics strictly" {
  let pass_json = @json.parse(
    "[{\"status\":\"COMPLETED\",\"conclusion\":\"SUCCESS\"},{\"status\":\"COMPLETED\",\"conclusion\":\"NEUTRAL\"}]",
  )
  guard pass_json is Array(pass_arr) else { fail("expected array") }
  assert_eq(reduce_status_check_rollup(pass_arr), "PASSED")

  let fail_json = @json.parse(
    "[{\"status\":\"COMPLETED\",\"conclusion\":\"SUCCESS\"},{\"state\":\"FAILURE\"}]",
  )
  guard fail_json is Array(fail_arr) else { fail("expected array") }
  assert_eq(reduce_status_check_rollup(fail_arr), "FAILED")

  let pend_json = @json.parse(
    "[{\"status\":\"IN_PROGRESS\"},{\"status\":\"COMPLETED\",\"conclusion\":\"SUCCESS\"}]",
  )
  guard pend_json is Array(pend_arr) else { fail("expected array") }
  assert_eq(reduce_status_check_rollup(pend_arr), "PENDING")

  let unknown_json = @json.parse("[{\"status\":\"SOMETHING_WEIRD\"}]")
  guard unknown_json is Array(unk_arr) else { fail("expected array") }
  assert_eq(reduce_status_check_rollup(unk_arr), "UNKNOWN")
}

///|
async test "refresh_campaign_pr_statuses caches cleanly outside git, preserves last-good chips on GitHub outage, and never caches redacted items" {
  let root = "/tmp/mc-pr-status-wbtest-" +
    sha256_hex("pr-status-seed")[:8].to_owned()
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
    "id: pr-test\ntitle: PR Status Test\n",
  )
  write_text(
    join_path(root, "items/HUNT-001.md"),
    "---\nhunt:\n  id: HUNT-001\n  title: Fix retry storm\n  severity: MAJOR\n  tier: CODE_VERIFIED\n  state: in_progress\n  fix_pr: https://github.com/acme/api/pull/42\n---\n\n## Symptom\nRetry storm.\n",
  )
  write_text(
    join_path(root, "items/HUNT-002.md"),
    "---\nhunt:\n  id: HUNT-002\n  title: Secret vulnerability\n  redacted: true\n  severity: CRITICAL\n  tier: CODE_VERIFIED\n  state: needs_decision\n  fix_pr: https://github.com/acme/api/pull/99\n---\n\n## Symptom\nSecret.\n",
  )
  let _ = @process.collect_output("git", ["add", "."], cwd=root)
  let _ = @process.collect_output("git", ["commit", "-m", "init"], cwd=root)
  let detail1 = match load_campaign_detail(root) {
    Ok(d) => d
    Err(e) => fail(e)
  }
  // 1. Live refresh succeeds for HUNT-001 and skips redacted HUNT-002
  let fetched_prs : Array[Int32] = []
  let resp_live = refresh_campaign_pr_statuses(
    root,
    detail1,
    { force: true, pr_urls: [], },
    "2026-12-30T16:00:00Z",
    fetcher=fn(_owner, _repo, num) noraise {
      fetched_prs.push(num)
      Ok(
        "{\"headRefOid\":\"a1b2c3\",\"state\":\"OPEN\",\"isDraft\":false,\"reviewDecision\":\"APPROVED\",\"mergedAt\":\"\",\"updatedAt\":\"2026-12-30T15:30:00Z\",\"statusCheckRollup\":[{\"status\":\"COMPLETED\",\"conclusion\":\"SUCCESS\"}]}",
      )
    },
  )
  assert_eq(fetched_prs, [42])
  assert_eq(resp_live.live_available, true)
  match resp_live.statuses.get("https://github.com/acme/api/pull/42") {
    Some(snap) => {
      assert_eq(snap.state, "OPEN")
      assert_eq(snap.checks_state, "PASSED")
      assert_eq(snap.review_decision, "APPROVED")
      assert_eq(snap.observed_at, "2026-12-30T16:00:00Z")
      assert_eq(snap.stale, false)
    }
    None => fail("expected live snapshot for PR #42")
  }
  // Working tree MUST remain 100% clean (zero git noise from PR cache!)
  let (_, git_status, _) = run_git_cmd(root, ["status", "--porcelain"])
  assert_eq(git_status, "")
  // 2. Reloading campaign detail joins cached PR status without network
  let detail2 = match load_campaign_detail(root) {
    Ok(d) => d
    Err(e) => fail(e)
  }
  assert_true(detail2.items[0].pr_status is Some(_))
  assert_true(detail2.items[1].pr_status is None)
  // 3. Simulated GitHub outage preserves last-good chip + original observed_at + stale=true
  let resp_outage = refresh_campaign_pr_statuses(
    root,
    detail2,
    { force: true, pr_urls: [], },
    "2026-12-30T17:00:00Z",
    fetcher=fn(_owner, _repo, _num) noraise { Err("503 Service Unavailable") },
  )
  assert_eq(resp_outage.live_available, false)
  match resp_outage.statuses.get("https://github.com/acme/api/pull/42") {
    Some(snap) => {
      assert_eq(snap.state, "OPEN")
      assert_eq(snap.checks_state, "PASSED")
      assert_eq(snap.observed_at, "2026-12-30T16:00:00Z")
      assert_eq(snap.stale, true)
      assert_true(snap.error.contains("503"))
    }
    None => fail("expected preserved last-good snapshot on outage")
  }
}
