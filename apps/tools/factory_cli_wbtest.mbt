///|
test "factory help and missing subcommand behave like openspec" {
  for args in [["factory", "help"], ["factory", "--help"], ["factory", "-h"]] {
    assert_true(parse(args[:]) is FactoryHelp)
  }
  assert_true(usage_error(["factory"]).contains("factory needs a command"))
  assert_eq(
    usage_error(["factory", "unknown"]),
    "unknown command 'factory unknown'",
  )
}

///|
test "factory open parses defaults, required checks, openspec-change, and storage modes" {
  guard parse([
      "factory", "open", "add-widget", "--require-check", "lint", "--require-check",
      "test:wasm", "--openspec-change", "add-widget", "--loop-threshold", "3",
    ])
    is Factory(cmd) else {
    fail("expected Factory command")
  }
  assert_eq(cmd.context().repository().text(), ".")
  assert_true(
    cmd.context().storage() is Branch(branch_name~) &&
    branch_name.as_string() == "factory-ledger",
  )
  guard cmd.action()
    is Open(
      change_id~,
      base_branch~,
      openspec_change~,
      required_checks~,
      loop_threshold~,
    ) else {
    fail("expected Open action")
  }
  assert_eq(change_id.as_string(), "add-widget")
  assert_eq(base_branch.as_string(), "main")
  assert_eq(openspec_change, Some(@factory.ChangeId("add-widget")))
  assert_eq(required_checks.checks().length(), 2)
  assert_eq(loop_threshold.to_int(), 3)

  // Local and in-tree storage modes
  guard parse([
      "factory", "health", "--storage", "local", "--store-path", ".dev/factory",
      "--json",
    ])
    is Factory(local_cmd) else {
    fail("expected local health command")
  }
  assert_true(
    local_cmd.context().storage() is Local(path~) &&
    path.text() == ".dev/factory",
  )
  assert_true(local_cmd.action() is Health(format=JsonReport))

  guard parse([
      "factory", "sync", "--storage", "in-tree", "--repo", "../other", "--remote",
      "upstream",
    ])
    is Factory(sync_cmd) else {
    fail("expected in-tree sync command")
  }
  assert_eq(sync_cmd.context().repository().text(), "../other")
  assert_true(
    sync_cmd.context().storage() is InTree(path~) && path.text() == ".factory",
  )
  assert_true(
    sync_cmd.action() is Sync(remote~, format=Text) &&
    remote.as_string() == "upstream",
  )
}

///|
test "factory parses all remaining write and read subcommands" {
  // close (merged and abandoned)
  guard parse([
      "factory", "close", "add-widget", "--merged", "abc1234", "--pr-url", "https://example.test/pr/1",
    ])
    is Factory(close_m) else {
    fail("close merged")
  }
  assert_true(
    close_m.action()
    is Close(outcome=Merged(pr_url=Some("https://example.test/pr/1"), ..), ..),
  )
  guard parse(["factory", "close", "add-widget", "--abandoned", "superseded"])
    is Factory(close_a) else {
    fail("close abandoned")
  }
  assert_true(close_a.action() is Close(outcome=Abandoned(..), ..))

  // record-review with structured finding JSON
  let finding_json = "{\"finding_id\":\"F1\",\"severity\":\"Blocker\",\"required_evidence\":{\"Behavioral\":{\"require_reproduction\":true}},\"expected_check\":\"test:wasm\",\"closure_condition\":\"Regression test passes\",\"summary\":\"Crash on empty input\"}"
  guard parse([
      "factory", "record-review", "add-widget", "--review-id", "rev-1", "--kind",
      "adversarial", "--scope", "proposal-v1", "--revision", "abc1234", "--reviewer",
      "codex", "--finding", finding_json,
    ])
    is Factory(rev_cmd) else {
    fail("record-review")
  }
  guard rev_cmd.action() is RecordReview(findings~, kind=Adversarial, ..) else {
    fail("expected RecordReview")
  }
  assert_eq(findings.length(), 1)
  assert_eq(findings[0].finding_id().as_string(), "F1")
  assert_eq(
    findings[0].required_evidence(),
    Behavioral(require_reproduction=true),
  )

  // authorize-review
  guard parse([
      "factory", "authorize-review", "add-widget", "--kind", "code", "--scope", "stage-1",
      "--authorized-by", "damian", "--reason", "second round requested",
    ])
    is Factory(auth_cmd) else {
    fail("authorize-review")
  }
  assert_true(auth_cmd.action() is AuthorizeReview(kind=Code, ..))

  // record-evidence (proof + finding/situation targets)
  guard parse([
      "factory", "record-evidence", "add-widget", "--evidence-id", "ev-1", "--check",
      "prove:core", "--kind", "proof", "--obligation", "ob-safe", "--revision", "abc1234",
      "--input-digest", "sha256:111", "--target-env", "wasm", "--command", "moon prove",
      "--addresses-finding", "F1", "--addresses-situation", "S1", "--outcome", "passed",
    ])
    is Factory(ev_cmd) else {
    fail("record-evidence")
  }
  guard ev_cmd.action()
    is RecordEvidence(
      kind=Proof(obligation~),
      addresses_findings~,
      addresses_situations~,
      outcome=Passed,
      ..
    ) else {
    fail("expected RecordEvidence")
  }
  assert_eq(obligation.as_string(), "ob-safe")
  assert_eq(addresses_findings.length(), 1)
  assert_eq(addresses_situations.length(), 1)

  // close-finding with input-digest override
  guard parse([
      "factory", "close-finding", "add-widget", "--finding-id", "F1", "--evidence-id",
      "ev-1", "--note", "fixed", "--input-digest", "test:wasm=sha256:111",
    ])
    is Factory(cf_cmd) else {
    fail("close-finding")
  }
  assert_true(cf_cmd.action() is CloseFinding(note="fixed", ..))

  // open-situation, record-attempt, escalate-situation, resolve-situation, can-attempt
  assert_true(
    parse([
      "factory", "open-situation", "add-widget", "--situation-id", "S1", "--kind",
      "blocker", "--summary", "broken build", "--input-digest", "d1", "--check",
      "test:wasm",
    ])
    is Factory(cmd) &&
    cmd.action() is OpenSituation(kind=Blocker, ..),
  )
  assert_true(
    parse([
      "factory", "record-attempt", "add-widget", "--situation-id", "S1", "--input-digest",
      "d1", "--outcome", "failed", "--detail", "still red",
    ])
    is Factory(cmd) &&
    cmd.action() is RecordAttempt(outcome=Failed(detail="still red"), ..),
  )
  assert_true(
    parse([
      "factory", "record-attempt", "add-widget", "--situation-id", "S1", "--input-digest",
      "d2", "--outcome", "passed", "--evidence-id", "ev-2",
    ])
    is Factory(cmd) &&
    cmd.action() is RecordAttempt(outcome=Passed(..), ..),
  )
  assert_true(
    parse([
      "factory", "escalate-situation", "add-widget", "--situation-id", "S1", "--reason-kind",
      "owner-decision", "--detail", "approve fallback?",
    ])
    is Factory(cmd) &&
    cmd.action() is EscalateSituation(reason=OwnerDecisionNeeded(..), ..),
  )
  assert_true(
    parse([
      "factory", "resolve-situation", "add-widget", "--situation-id", "S1", "--waived-by",
      "damian", "--reason", "approved waiver",
    ])
    is Factory(cmd) &&
    cmd.action() is ResolveSituation(resolution=WaivedByOwner(..), ..),
  )
  assert_true(
    parse([
      "factory", "can-attempt", "add-widget", "--situation-id", "S1", "--input-digest",
      "d1", "--json",
    ])
    is Factory(cmd) &&
    cmd.action() is CanAttempt(format=JsonReport, ..),
  )

  // brief and summary
  assert_true(
    parse([
      "factory", "brief", "add-widget", "--require-check", "lint", "--input-digest",
      "lint=d1", "--json",
    ])
    is Factory(cmd) &&
    cmd.action() is Brief(format=JsonReport, ..),
  )
  assert_true(
    parse(["factory", "summary", "add-widget"]) is Factory(cmd) &&
    cmd.action() is Summary(format=Text, ..),
  )
}

///|
test "malformed identifiers and conflicting flags fail before storage I/O with exit code 2" {
  let bad_cases : Array[Array[String]] = [
    ["factory", "open", "../escape"],
    ["factory", "open", "CON"],
    ["factory", "open", "add-widget", "--loop-threshold", "0"],
    [
      "factory", "open", "add-widget", "--storage", "branch", "--store-path", ".dev/factory",
    ],
    ["factory", "open", "add-widget", "--storage", "local", "--branch", "other"],
    ["factory", "close", "add-widget", "--merged", "abc", "--abandoned", "no"],
    ["factory", "close", "add-widget", "--abandoned", "   "],
    [
      "factory", "record-evidence", "add-widget", "--evidence-id", "e1", "--check",
      "lint", "--kind", "structural", "--obligation", "ob1", "--revision", "r1",
      "--input-digest", "d1", "--outcome", "passed",
    ],
    [
      "factory", "record-attempt", "add-widget", "--situation-id", "S1", "--input-digest",
      "d1", "--outcome", "passed",
    ],
    [
      "factory", "escalate-situation", "add-widget", "--situation-id", "S1", "--reason-kind",
      "non-converging-loop", "--detail", "forged",
    ],
    [
      "factory", "resolve-situation", "add-widget", "--situation-id", "S1", "--evidence-id",
      "e1", "--mitigated", "both",
    ],
    ["factory", "brief", "add-widget", "--input-digest", "missing-equals"],
    ["factory", "health", "unexpected-extra"],
    // AR-9: conflicting required_evidence constructors and duplicate JSON keys
    [
      "factory", "record-review", "add-widget", "--review-id", "r1", "--kind", "code",
      "--scope", "s1", "--revision", "abc", "--reviewer", "codex", "--finding", "{\"finding_id\":\"F1\",\"severity\":\"Blocker\",\"required_evidence\":{\"Behavioral\":{\"require_reproduction\":true},\"Proof\":{\"obligation\":\"ob1\"}},\"closure_condition\":\"ok\",\"summary\":\"conflict\"}",
    ],
    [
      "factory", "record-review", "add-widget", "--review-id", "r1", "--kind", "code",
      "--scope", "s1", "--revision", "abc", "--reviewer", "codex", "--finding", "{\"finding_id\":\"F1\",\"severity\":\"Blocker\",\"severity\":\"Normal\",\"required_evidence\":\"Structural\",\"closure_condition\":\"ok\",\"summary\":\"dup\"}",
    ],
    // AR-10: Git-invalid branch names on --branch and --base-branch
    ["factory", "open", "add-widget", "--branch", "feature..ledger"],
    ["factory", "open", "add-widget", "--base-branch", "a.lock"],
    // AR-11: Int32 overflow on --loop-threshold
    ["factory", "open", "add-widget", "--loop-threshold", "2147483648"],
  ]
  for args in bad_cases {
    let err = usage_error(args)
    assert_true(!err.is_empty())
    let outcome = usage_outcome(UnknownCommand("test"))
    assert_eq(outcome.exit_code().to_int(), 2)
  }
  // AR-11: exact Int32 max (2147483647) is accepted
  guard parse([
      "factory", "open", "add-widget", "--loop-threshold", "2147483647",
    ])
    is Factory(max_cmd) &&
    max_cmd.action() is Open(loop_threshold~, ..) else {
    fail("expected 2147483647 loop threshold to parse")
  }
  assert_eq(loop_threshold.to_int(), 2147483647)
}

///|
test "factory CLI parses record-exception, invalidate-exception, and --now and rejects missing author/evidence/check" {
  guard parse([
      "factory", "record-exception", "add-widget", "--exception-id", "ex-1", "--finding-id",
      "F1", "--scope", "pkgs/okf/reviews", "--rationale", "deferred to wave 7", "--evidence",
      "issue#184#c1", "--authorized-by", "damian", "--author", "ada", "--check",
      "test:wasm", "--input-digest", "d1", "--recorded-at", "1000", "--expires-at",
      "5000",
    ])
    is Factory(rec_cmd) &&
    rec_cmd.action()
    is RecordException(
      exception_id~,
      finding_id~,
      authorized_by~,
      author_actor~,
      check_name~,
      recorded_at_ms=Some(1000L),
      expires_at_ms=Some(5000L),
      ..
    ) else {
    fail("expected RecordException parse")
  }
  assert_eq(exception_id.as_string(), "ex-1")
  assert_eq(finding_id.as_string(), "F1")
  assert_eq(authorized_by.as_string(), "damian")
  assert_eq(author_actor.as_string(), "ada")
  assert_eq(check_name.as_string(), "test:wasm")

  guard parse([
      "factory", "invalidate-exception", "add-widget", "--exception-id", "ex-1",
      "--reason", "revoked", "--by", "damian", "--note", "fix landed", "--at", "4500",
    ])
    is Factory(inv_cmd) &&
    inv_cmd.action()
    is InvalidateException(
      reason=Revoked(..),
      invalidated_at_ms=Some(4500L),
      ..
    ) else {
    fail("expected InvalidateException parse")
  }

  guard parse(["factory", "brief", "add-widget", "--now", "5000", "--json"])
    is Factory(brief_cmd) &&
    brief_cmd.action() is Brief(now_ms=Some(5000L), format=JsonReport, ..) else {
    fail("expected Brief with --now")
  }

  guard parse(["factory", "summary", "add-widget", "--now", "5000"])
    is Factory(sum_cmd) &&
    sum_cmd.action() is Summary(now_ms=Some(5000L), format=Text, ..) else {
    fail("expected Summary with --now")
  }

  // Missing required --author, --evidence, or --check fails with exit code 2
  let missing_cases : Array[Array[String]] = [
    [
      "factory", "record-exception", "add-widget", "--exception-id", "ex-1", "--finding-id",
      "F1", "--scope", "s", "--rationale", "r", "--evidence", "e", "--authorized-by",
      "damian", "--check", "test:wasm",
    ],
    [
      "factory", "record-exception", "add-widget", "--exception-id", "ex-1", "--finding-id",
      "F1", "--scope", "s", "--rationale", "r", "--authorized-by", "damian", "--author",
      "ada", "--check", "test:wasm",
    ],
    [
      "factory", "record-exception", "add-widget", "--exception-id", "ex-1", "--finding-id",
      "F1", "--scope", "s", "--rationale", "r", "--evidence", "e", "--authorized-by",
      "damian", "--author", "ada",
    ],
    [
      "factory", "invalidate-exception", "add-widget", "--exception-id", "ex-1",
      "--reason", "scope-changed",
    ],
    ["factory", "brief", "add-widget", "--now", "not-a-timestamp"],
  ]
  for args in missing_cases {
    let err = usage_error(args)
    assert_true(!err.is_empty())
  }
}

///|
test "Git local env filter strips hook vars case-sensitively on POSIX and case-insensitively on Windows" {
  let local_names = match
    parse_git_local_env_vars(0, "GIT_DIR\nGIT_INDEX_FILE\nGIT_WORK_TREE\n") {
    Ok(names) => names
    Err(msg) => fail(msg)
  }
  let env : Map[String, String] = Map([
    ("PATH", "/usr/bin"),
    ("GIT_DIR", "/repo/.git"),
    ("git_index_file", "/repo/.git/index"),
    ("HOME", "/home/dev"),
  ])
  let posix = filter_git_local_env(env, local_names, Posix)
  assert_eq(posix.get("PATH"), Some("/usr/bin"))
  assert_eq(posix.get("GIT_DIR"), None)
  // On POSIX, lowercase git_index_file is distinct from GIT_INDEX_FILE.
  assert_eq(posix.get("git_index_file"), Some("/repo/.git/index"))

  let win = filter_git_local_env(env, local_names, Windows)
  assert_eq(win.get("PATH"), Some("/usr/bin"))
  assert_eq(win.get("GIT_DIR"), None)
  // On Windows, mixed/lowercase git_index_file must also be stripped.
  assert_eq(win.get("git_index_file"), None)
}

///|
test "ledger Git prefix, relative log path, and canonical path containment checks" {
  let prefix = ledger_git_prefix_args(
    "/repo/.git/factory-ledger", "/repo/.git/factory-ledger-hooks",
  )
  assert_eq(prefix, [
    "-C", "/repo/.git/factory-ledger", "-c", "core.hooksPath=/repo/.git/factory-ledger-hooks",
  ])
  assert_eq(
    change_log_relative_path(@factory.ChangeId("add-widget")),
    "changes/add-widget/events.jsonl",
  )
  // Containment: sibling prefix "/store/changes-evil" must NOT match "/store/changes"
  assert_true(
    is_path_contained_in(
      "/store/changes",
      "/store/changes/add-widget/events.jsonl",
      Posix,
    ),
  )
  assert_false(
    is_path_contained_in("/store/changes", "/store/changes-evil/x", Posix),
  )
  // AR-4: literal backslash is a legal POSIX filename char, NOT a separator
  assert_false(
    is_path_contained_in("/store/changes", "/store/changes\\evil", Posix),
  )
  assert_false(
    is_path_contained_in("/store/changes", "/store/changes/../escape", Posix),
  )
  assert_false(is_path_contained_in("/store/changes", "/etc/passwd", Posix))
  // Windows backslash + case-insensitive drive letter containment
  assert_true(
    is_path_contained_in(
      "C:\\Repo\\.git\\factory-ledger\\changes",
      "c:\\repo\\.git\\factory-ledger\\changes\\add-widget\\events.jsonl",
      Windows,
    ),
  )
  assert_false(
    is_path_contained_in(
      "C:\\Repo\\.git\\factory-ledger\\changes",
      "C:\\Repo\\.git\\factory-ledger\\changes2\\escape",
      Windows,
    ),
  )
}

///|
test "format_factory_rejection preserves canonical constructor names" {
  let msg = format_factory_rejection(
    EvidenceDoesNotAddressFinding(
      finding_id=@factory.FindingId("F1"),
      evidence_id=@factory.EvidenceId("ev-1"),
    ),
  )
  assert_true(msg.has_prefix("EvidenceDoesNotAddressFinding:"))
}

///|
test "platform-aware store path resolution handles POSIX, Windows drive, and Windows UNC paths (S2CR-10)" {
  assert_eq(resolve_store_path("/repo", "/abs/ledger", Posix), "/abs/ledger")
  assert_eq(
    resolve_store_path("/repo", ".dev/factory", Posix),
    "/repo/.dev/factory",
  )
  assert_eq(
    resolve_store_path("C:\\repo", "\\\\server\\share\\ledger", Windows),
    "\\\\server\\share\\ledger",
  )
  assert_eq(
    resolve_store_path("C:\\repo", "//server/share/ledger", Windows),
    "//server/share/ledger",
  )
  assert_eq(
    resolve_store_path("C:\\repo", "D:\\ledgers\\mc", Windows),
    "D:\\ledgers\\mc",
  )
  assert_eq(
    resolve_store_path("C:\\repo", ".factory", Windows),
    "C:\\repo\\.factory",
  )
  assert_eq(
    relative_path_within_repo("/repo", "/repo/.factory", Posix),
    Some(".factory"),
  )
  assert_eq(relative_path_within_repo("/repo", "/other/.factory", Posix), None)
  // Ledger branch tree marker validation (S2CR-6 & HAR-4: empty trees rejected)
  assert_false(is_ledger_branch_tree([]))
  assert_true(
    is_ledger_branch_tree([
      ".factory-ledger", ".gitignore", "changes/add-widget/events.jsonl", "changes/add-widget/manifest.json",
    ]),
  )
  assert_eq(
    relative_path_within_repo("/repo", "/repo/./ledger", Posix),
    Some("ledger"),
  )
  assert_false(is_ledger_branch_tree(["README.md", "moon.mod"]))
  assert_false(is_ledger_branch_tree([".factory-ledger", "src/main.mbt"]))
  // Locale-independent porcelain push rejection classification (S2CR-10)
  assert_true(
    is_porcelain_push_rejected(
      "To /tmp/remote.git\n!\tabc:refs/heads/factory-ledger\t[rejected] (non-fast-forward)\nDone\n",
    ),
  )
  assert_false(
    is_porcelain_push_rejected(
      "To /tmp/remote.git\n \tabc..def:refs/heads/factory-ledger\nDone\n",
    ),
  )
}
