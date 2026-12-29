///|
async test "load_campaign_detail parses full charter/scope/operations/links, enforces redaction & confinement, and stays legacy-compatible" {
  let root = "/tmp/mc-campaigns-ov-wbtest-" +
    sha256_hex("overview-test-seed")[:8].to_owned()
  let _ = @process.collect_output("rm", ["-rf", root])
  @async_fs.mkdir(root, recursive=true, allow_exist=true)
  @async_fs.mkdir(join_path(root, "items"), recursive=true, allow_exist=true)
  defer (@async.protect_from_cancel(() => {
    let _ = @process.collect_output("rm", ["-rf", root]) catch { _ => return }
  }) catch {
    _ => ()
  })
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
  let _ = @process.collect_output("git", ["init"], cwd=root)
  let _ = @process.collect_output(
    "git",
    ["config", "user.name", "Campaign Steward"],
    cwd=root,
  )
  let _ = @process.collect_output(
    "git",
    ["config", "user.email", "steward-private@example.invalid"],
    cwd=root,
  )
  let yaml_text =
    #|id: q1-auth-hardening
    #|title: "Q1 Auth Hardening"
    #|write_mode: local-commit
    #|unmatched_support_reports: 2
    #|summary: "Remediate authentication and session boundaries before beta."
    #|status: active
    #|phase: "Wave 2 · Triage"
    #|owners:
    #|  - "@alice"
    #|  - "@bob"
    #|window:
    #|  start: "2027-01-05"
    #|  end: "2027-03-31"
    #|  review_date: "2027-02-01"
    #|scope:
    #|  repos:
    #|    - "org/auth-service"
    #|  surfaces:
    #|    - "OAuth callback"
    #|  include:
    #|    - "src/auth/**"
    #|  exclude:
    #|    - "src/legacy/**"
    #|  sources:
    #|    - "hunt-exporter-v3"
    #|  severity_policy:
    #|    - severity: CRITICAL
    #|      sla_days: 7
    #|      action: "Immediate fix PR"
    #|operations:
    #|  cadence: "Weekly Tuesday triage"
    #|  triage_policy: "Human decision before fix PR."
    #|  skills:
    #|    - "/explain-diff-html"
    #|links:
    #|  - kind: roadmap
    #|    ref: "kb/plans:/security.md"
    #|    label: "2027 Security Roadmap"
    #|  - kind: external
    #|    ref: "https://status.example.invalid/security"
    #|    label: "Security Status"
    #|  - kind: external
    #|    ref: "javascript:alert(1)"
    #|    label: "Bad Link"
    #|
  write_text(join_path(root, "campaign.yaml"), yaml_text)
  let charter_text =
    #|# Q1 Auth Hardening Charter
    #|
    #|Keep auth boundaries clean and audited.
    #|
  write_text(join_path(root, "CHARTER.md"), charter_text)
  let item1_text =
    #|---
    #|hunt:
    #|  id: HUNT-001
    #|  title: "TOP_SECRET_VULN_LEAK_TITLE"
    #|  redacted: true
    #|  severity: CRITICAL
    #|  tier: CODE_VERIFIED
    #|  state: needs_decision
    #|  group: secret-group-xyz
    #|  repo: secret-repo-xyz
    #|  rank: 1
    #|  age_days: 40
    #|---
    #|
    #|## Symptom
    #|Secret.
    #|
  write_text(join_path(root, "items/HUNT-001.md"), item1_text)
  let item2_text =
    #|---
    #|hunt:
    #|  id: HUNT-002
    #|  title: "Session cookie missing SameSite"
    #|  severity: CRITICAL
    #|  tier: CONFIRMED
    #|  state: needs_decision
    #|  group: auth
    #|  repo: auth-service
    #|  rank: 2
    #|  age_days: 12
    #|---
    #|
    #|## Symptom
    #|Missing SameSite flag.
    #|
  write_text(join_path(root, "items/HUNT-002.md"), item2_text)
  let _ = @process.collect_output("git", ["add", "."], cwd=root)
  // Non-ID-only commit subject containing a sensitive word MUST be withheld when redacted_count > 0!
  let _ = @process.collect_output(
    "git",
    ["commit", "-m", "initial import with TOP_SECRET_VULN_LEAK_TITLE"],
    cwd=root,
  )
  let detail = match load_campaign_detail(root, today="2027-01-20") {
    Ok(d) => d
    Err(e) => fail(e)
  }
  let ov = detail.overview
  assert_eq(ov.declared, true)
  assert_eq(ov.status, "active")
  assert_eq(ov.phase, "Wave 2 · Triage")
  assert_eq(ov.owners, ["@alice", "@bob"])
  assert_eq(ov.window.start, "2027-01-05")
  assert_eq(ov.charter_source_path, "CHARTER.md")
  assert_true(ov.charter_markdown.contains("Q1 Auth Hardening Charter"))
  assert_eq(ov.charter_truncated, false)
  assert_eq(ov.scope.repos, ["org/auth-service"])
  assert_eq(ov.scope.severity_policy.length(), 1)
  assert_eq(ov.operations.cadence, "Weekly Tuesday triage")
  // Links: 1 roadmap (unresolved at store layer), 1 safe external, 1 blocked javascript: link
  assert_eq(ov.links.length(), 3)
  assert_eq(ov.links[1].status, "external")
  assert_eq(ov.links[2].status, "blocked")
  // Redaction invariants: secret group/repo/title/email MUST NOT appear in overview JSON!
  let ov_json = ov.to_json().stringify()
  assert_false(ov_json.contains("TOP_SECRET_VULN_LEAK_TITLE"))
  assert_false(ov_json.contains("secret-group-xyz"))
  assert_false(ov_json.contains("secret-repo-xyz"))
  assert_false(ov_json.contains("steward-private@example.invalid"))
  assert_eq(ov.rollups.sla.redacted_excluded_count, 1)
  assert_eq(ov.rollups.sla.policy_overdue_count, 1)
  match ov.rollups.latest_commit {
    Some(c) => {
      assert_eq(c.subject_redacted, true)
      assert_eq(c.author_name, "Campaign Steward")
    }
    None => fail("Expected latest_commit inside git repo")
  }
  // Confinement rejects traversal and non-.md paths
  assert_true(verify_confined_campaign_doc(root, "../secret.md") is Err(_))
  assert_true(verify_confined_campaign_doc(root, "/etc/passwd") is Err(_))
  assert_true(verify_confined_campaign_doc(root, "campaign.yaml") is Err(_))
}

///|
async test "legacy campaign without context keys or CHARTER.md loads cleanly with rollups" {
  let root = "/tmp/mc-campaigns-legacy-wbtest-" +
    sha256_hex("legacy-test-seed")[:8].to_owned()
  let _ = @process.collect_output("rm", ["-rf", root])
  @async_fs.mkdir(join_path(root, "items"), recursive=true, allow_exist=true)
  defer (@async.protect_from_cancel(() => {
    let _ = @process.collect_output("rm", ["-rf", root]) catch { _ => return }
  }) catch {
    _ => ()
  })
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
  write_text(
    join_path(root, "campaign.yaml"),
    "id: legacy-hunt\ntitle: Legacy Hunt\nwrite_mode: local-commit\n",
  )
  write_text(
    join_path(root, "items/HUNT-1.md"),
    "---\nhunt:\n  id: HUNT-1\n  title: Simple bug\n  severity: MINOR\n  state: needs_decision\n---\n\n## Symptom\nOops.\n",
  )
  let detail = match load_campaign_detail(root, today="2027-01-20") {
    Ok(d) => d
    Err(e) => fail(e)
  }
  assert_eq(detail.summary.id, "legacy-hunt")
  assert_eq(detail.overview.declared, false)
  assert_eq(detail.overview.charter_source_path, "")
  assert_eq(detail.overview.rollups.latest_commit, None)
  assert_eq(detail.overview.rollups.by_severity.length(), 1)
}
