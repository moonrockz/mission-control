///|
test "validate_git_ref and validate_git_pathspec reject injection flags and traversal" {
  assert_true(validate_git_ref("deadbeef"))
  assert_true(validate_git_ref("main"))
  assert_true(validate_git_ref("feat/fix-auth_1.2"))
  assert_false(validate_git_ref(""))
  assert_false(validate_git_ref("-x"))
  assert_false(validate_git_ref("--output=/tmp/pwn"))
  assert_false(validate_git_ref("main..HEAD"))
  assert_false(validate_git_ref("HEAD@{1}"))
  assert_false(validate_git_ref("refs/heads/foo.lock"))
  assert_false(validate_git_ref("main;id"))
  assert_true(validate_git_pathspec("src/auth/token.mbt"))
  assert_false(validate_git_pathspec("-flag"))
  assert_false(validate_git_pathspec(":(top)secret.txt"))
  assert_false(validate_git_pathspec("../escape.txt"))
  assert_false(validate_git_pathspec("/etc/passwd"))
}

///|
test "sanitize_agent_html strips scripts, styles, handlers, iframes, forms, and javascript URLs" {
  let hostile =
    #|<!doctype html>
    #|<html><head><meta http-equiv="refresh" content="0;url=https://evil.example"><style>body{background:url(https://evil.example/x)}</style></head>
    #|<body>
    #|<section class="summary" onclick="alert(1)" style="color:red">
    #|  <h2>Summary</h2>
    #|  <p>Safe text <a href="javascript:alert(1)">bad link</a> <a href="#hunk-1">ok anchor</a></p>
    #|  <script>alert("xss")</script>
    #|  <iframe src="https://evil.example"></iframe>
    #|  <form action="https://evil.example"><input name="x"></form>
    #|  <svg onload="alert(2)"><foreignObject>bad</foreignObject></svg>
    #|</section>
    #|</body></html>
  let safe = match sanitize_agent_html(hostile) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_true(safe.contains("<h2>Summary</h2>"))
  assert_true(safe.contains("Safe text"))
  assert_true(safe.contains("href=\"about:srcdoc#hunk-1\""))
  assert_false(safe.to_lower().contains("<script"))
  assert_false(safe.to_lower().contains("alert("))
  assert_false(safe.to_lower().contains("onclick"))
  assert_false(safe.to_lower().contains("onload"))
  assert_false(safe.to_lower().contains("<iframe"))
  assert_false(safe.to_lower().contains("<form"))
  assert_false(safe.to_lower().contains("<style"))
  assert_false(safe.to_lower().contains("style="))
  assert_false(safe.to_lower().contains("javascript:"))
  assert_false(safe.to_lower().contains("http-equiv"))
  // Unterminated tag must fail closed
  assert_true(sanitize_agent_html("<section>hello <div") is Err(_))
  // Empty visible content after stripping scripts must fail closed
  assert_true(sanitize_agent_html("<script>alert(1)</script>") is Err(_))
}

///|
test "render_deterministic_explain_html escapes XSS payloads and includes locked CSP shell" {
  let raw =
    #|---
    #|hunt:
    #|  id: HUNT-XSS
    #|  title: "Fix <script>alert(1)</script> in auth header"
    #|  kind: security
    #|  severity: CRITICAL
    #|  tier: CODE_VERIFIED
    #|  state: needs_decision
    #|  group: auth
    #|  repo: edge-api
    #|---
    #|
    #|## Symptom
    #|Unescaped `<img src=x onerror=alert(2)>` rendered in response.
    #|
    #|## Impact
    #|Session hijack.
    #|
    #|## Proposed Fix
    #|Escape HTML entities before writing to DOM.
    #|
    #|```diff
    #|--- a/src/auth/header.ts
    #|+++ b/src/auth/header.ts
    #|@@ -10,2 +10,2 @@
    #|-el.innerHTML = "<script>alert(3)</script>";
    #|+el.textContent = escapeHtml(input);
    #|```
    #|
  let item = parse_campaign_item("items/HUNT-XSS.md", raw)
  let fenced = extract_fenced_diffs(item.raw_body)
  let (html, stats) = render_deterministic_explain_html(
    "q4-hunt",
    item,
    "fenced_diff",
    "body diff",
    "0123456789abcdef",
    fenced,
    "",
    Map([]),
    false,
  )
  assert_eq(stats.files_changed, 1)
  assert_eq(stats.additions, 1)
  assert_eq(stats.deletions, 1)
  assert_eq(stats.risk_level, "critical")
  assert_true(html.contains(explain_diff_inner_csp))
  assert_true(html.contains("&lt;script&gt;alert(1)&lt;/script&gt;"))
  assert_true(html.contains("&lt;img src=x onerror=alert(2)&gt;"))
  assert_true(html.contains("&lt;script&gt;alert(3)&lt;/script&gt;"))
  assert_false(html.contains("<script>"))
  assert_false(html.contains("<img "))
}

///|
async test "explain_diff resolves git commits, caches cleanly without dirtying git status, blocks redacted items with 403, and filters cross-item redactions" {
  let root = "/tmp/mc-explain-diff-wbtest-" +
    sha256_hex("explain-diff-test-seed")[:8].to_owned()
  let _ = @process.collect_output("rm", ["-rf", root])
  @async_fs.mkdir(root, recursive=true, allow_exist=true)
  @async_fs.mkdir(join_path(root, "items"), recursive=true, allow_exist=true)
  @async_fs.mkdir(join_path(root, "src"), recursive=true, allow_exist=true)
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
    ["config", "user.name", "Test Reviewer"],
    cwd=root,
  )
  let _ = @process.collect_output(
    "git",
    ["config", "user.email", "reviewer@example.com"],
    cwd=root,
  )
  write_text(
    join_path(root, "campaign.yaml"),
    "id: demo-hunt\ntitle: Demo Hunt\nwrite_mode: local-commit\n",
  )
  write_text(
    join_path(root, "src/token_guard.txt"),
    "allow_wildcard = true\ntimeout_ms = 5000\n",
  )
  let _ = @process.collect_output("git", ["add", "."], cwd=root)
  let _ = @process.collect_output("git", ["commit", "-m", "initial"], cwd=root)
  // Second commit introducing a concrete fix diff + touching a redacted item
  write_text(
    join_path(root, "src/token_guard.txt"),
    "allow_wildcard = false\ntimeout_ms = 5000\n",
  )
  write_text(
    join_path(root, "items/HUNT-RED.md"),
    "---\nhunt:\n  id: HUNT-RED\n  title: \"TOP SECRET TOKEN\"\n  redacted: true\n  severity: CRITICAL\n  tier: CODE_VERIFIED\n  state: needs_decision\n---\n\n## Symptom\nSecret body.\n",
  )
  let _ = @process.collect_output("git", ["add", "."], cwd=root)
  let _ = @process.collect_output(
    "git",
    ["commit", "-m", "fix guard"],
    cwd=root,
  )
  let (_, sha_out, _) = run_git_cmd(root, ["rev-parse", "HEAD"])
  let fix_sha = sha_out.trim().to_owned()
  write_text(
    join_path(root, "items/HUNT-001.md"),
    "---\nhunt:\n  id: HUNT-001\n  title: \"Disable wildcard token fallback\"\n  kind: security\n  severity: MAJOR\n  tier: CODE_VERIFIED\n  state: needs_decision\n  repo: demo-repo\n  commit: " +
    fix_sha +
    "\n---\n\n## Symptom\nWildcard token bypasses strict scope check.\n\n## Impact\nUnauthorized read access.\n\n## Proposed Fix\nSet allow_wildcard = false.\n",
  )
  let _ = @process.collect_output("git", ["add", "items/HUNT-001.md"], cwd=root)
  let _ = @process.collect_output("git", ["commit", "-m", "add item"], cwd=root)
  // 1. Lookup before generation -> status == "absent"
  let before = match
    lookup_item_explain_diff(root, [root], "demo-hunt", "HUNT-001") {
    Ok(r) => r
    Err(_) => fail("expected absent lookup")
  }
  assert_eq(before.status, "absent")
  assert_eq(before.source_kind, "git_commit")
  // 2. Redacted item MUST return Forbidden on both GET and POST
  match lookup_item_explain_diff(root, [root], "demo-hunt", "HUNT-RED") {
    Err(Forbidden(_)) => ()
    _ => fail("expected Forbidden on redacted GET")
  }
  match
    generate_item_explain_diff(
      root,
      [root],
      "demo-hunt",
      "HUNT-RED",
      @camp.ExplainDiffRequest::default_deterministic(),
    ) {
    Err(Forbidden(_)) => ()
    _ => fail("expected Forbidden on redacted POST")
  }
  // 3. First POST generates fresh report & withholds cross-item redacted file
  let rep1 = match
    generate_item_explain_diff(
      root,
      [root],
      "demo-hunt",
      "HUNT-001",
      @camp.ExplainDiffRequest::default_deterministic(),
    ) {
    Ok(r) => r
    Err(_) => fail("expected report generation to succeed")
  }
  assert_eq(rep1.status, "ready")
  assert_eq(rep1.mode, "deterministic")
  assert_eq(rep1.source_kind, "git_commit")
  assert_eq(rep1.cache_hit, false)
  assert_true(rep1.stats.files_changed >= 1)
  assert_true(rep1.html.contains("allow_wildcard = false"))
  assert_true(
    rep1.html.contains(
      "Content withheld: this file belongs to a redacted campaign item.",
    ),
  )
  assert_false(rep1.html.contains("TOP SECRET TOKEN"))
  // 4. Git working tree must stay 100% clean (cache lives inside .git/)
  let (_, st_out, _) = run_git_cmd(root, ["status", "--porcelain"])
  assert_eq(st_out.trim().to_owned(), "")
  // 5. Second POST returns cache hit; force=true regenerates fresh
  let rep2 = match
    generate_item_explain_diff(
      root,
      [root],
      "demo-hunt",
      "HUNT-001",
      @camp.ExplainDiffRequest::default_deterministic(),
    ) {
    Ok(r) => r
    Err(_) => fail("expected cached report")
  }
  assert_eq(rep2.cache_hit, true)
  assert_eq(rep2.diff_sha, rep1.diff_sha)
  let rep3 = match
    generate_item_explain_diff(
      root,
      [root],
      "demo-hunt",
      "HUNT-001",
      @camp.ExplainDiffRequest::default_deterministic(force=true),
    ) {
    Ok(r) => r
    Err(_) => fail("expected forced regeneration")
  }
  assert_eq(rep3.cache_hit, false)
  // 6. Stale fingerprint returns StaleItem (422)
  match
    generate_item_explain_diff(
      root,
      [root],
      "demo-hunt",
      "HUNT-001",
      @camp.ExplainDiffRequest::default_deterministic(
        expected_fingerprint="wrong-fingerprint",
      ),
    ) {
    Err(StaleItem(_)) => ()
    _ => fail("expected StaleItem error")
  }
  // 7. Requesting agent mode without MC_EXPLAIN_DIFF_CMD degrades cleanly when allow_fallback=true
  let fb = match
    generate_item_explain_diff(root, [root], "demo-hunt", "HUNT-001", {
      mode: "agent",
      force: true,
      allow_fallback: true,
      expected_fingerprint: "",
      staged_triage: None,
    }) {
    Ok(r) => r
    Err(_) => fail("expected graceful deterministic fallback")
  }
  assert_eq(fb.mode, "deterministic")
  assert_eq(fb.requested_mode, "agent")
  assert_eq(fb.fallback_reason, "agent_not_configured")
}
