///|
/// End-to-end two-clone native CLI host tests for Wave 5 (`Task 6.1`, `Task 6.2`):
/// - Runs `parse_factory` + `execute_factory` for `factory migrate --from-branch factory-ledger --to-branch __mission-control__`
///   across three tracked changes (merged, active with situation/attempt, abandoned).
/// - Proves idempotent second run (`events_migrated == 0`, `events_skipped == first_run`),
///   verified projection equivalence (`ResumeBrief`, `PrSummary`, `FactoryHealth`),
///   and non-destructive preservation of `factory-ledger`.
/// - Proves a clean second clone syncs `__mission-control__` via `--storage journal`
///   without creating any `factory-ledger` worktree, reads identical projections,
///   and appends a 4th change via `--storage journal` that replicates back to clone A.

///|
fn clean_mig_git_env(empty_cfg : String) -> Map[String, String] {
  let env = @env.get_env_vars()
  for k in env.keys().collect() {
    if k.to_upper().has_prefix("GIT_") {
      env.remove(k)
    }
  }
  env["GIT_CONFIG_NOSYSTEM"] = "1"
  env["GIT_CONFIG_GLOBAL"] = empty_cfg
  env["GIT_ATTR_NOSYSTEM"] = "1"
  env["GIT_TERMINAL_PROMPT"] = "0"
  env["GIT_AUTHOR_NAME"] = "Test User"
  env["GIT_AUTHOR_EMAIL"] = "test@example.com"
  env["GIT_COMMITTER_NAME"] = "Test User"
  env["GIT_COMMITTER_EMAIL"] = "test@example.com"
  env
}

///|
async fn run_mig_git_ok(
  cwd : String,
  args : Array[String],
  env : Map[String, String],
) -> String {
  let (code, stdout, stderr) = @process.collect_output(
    "git",
    ["-C", cwd, ..args],
    inherit_env=false,
    extra_env=env,
  )
  if code != 0 {
    let joined = args.join(" ")
    fail("git \{joined} in \{cwd} failed (\{code}): \{stderr.text()}")
  }
  stdout.text().trim().to_owned()
}

///|
async fn run_factory_cli_ok(args : Array[String]) -> Outcome {
  let cmd = parse_factory(args)
  let out = execute_factory(cmd)
  if !(out.exit_code is Success) {
    let joined = args.join(" ")
    fail(
      "factory \{joined} failed: stdout=" +
      out.stdout.join(" | ") +
      " stderr=" +
      out.stderr.join(" | "),
    )
  }
  out
}

///|
async test "two-clone idempotent factory migrate preserves factory-ledger and replicates __mission-control__ journal" {
  let tmp = @async_fs.realpath(@async_fs.tmpdir(prefix="mc-fac-mig-"))
  defer (@async.protect_from_cancel(async fn() {
    @host.remove_tree(@extension.RepositoryPath(tmp)) catch {
      _ => ()
    }
  }) catch {
    _ => ()
  })
  let empty_cfg = "\{tmp}/empty-gitconfig"
  @async_fs.write_file(empty_cfg, b"", create_mode=CreateOrTruncate)
  let git_env = clean_mig_git_env(empty_cfg)
  let bare = "\{tmp}/origin.git"
  let clone_a = "\{tmp}/clone-a"
  let clone_b = "\{tmp}/clone-b"
  @async_fs.mkdir(bare)
  ignore(
    run_mig_git_ok(bare, ["init", "--bare", "--initial-branch=main"], git_env),
  )
  let (c1, _, e1) = @process.collect_output(
    "git",
    ["clone", bare, clone_a],
    inherit_env=false,
    extra_env=git_env,
  )
  @expect.expect(c1, label=e1.text()).to_equal(0)
  @async_fs.write_file(
    "\{clone_a}/README.md",
    b"# Repo\n",
    create_mode=CreateOrTruncate,
  )
  ignore(run_mig_git_ok(clone_a, ["add", "README.md"], git_env))
  ignore(run_mig_git_ok(clone_a, ["commit", "-m", "init"], git_env))
  ignore(run_mig_git_ok(clone_a, ["branch", "-M", "main"], git_env))
  ignore(run_mig_git_ok(clone_a, ["push", "-u", "origin", "main"], git_env))
  let head_sha = run_mig_git_ok(clone_a, ["rev-parse", "HEAD"], git_env)

  let (c2, _, e2) = @process.collect_output(
    "git",
    ["clone", bare, clone_b],
    inherit_env=false,
    extra_env=git_env,
  )
  @expect.expect(c2, label=e2.text()).to_equal(0)

  // Seed 3 tracked changes on legacy `factory-ledger` in clone_a.
  let digest_a = "1".repeat(64)
  ignore(
    run_factory_cli_ok([
      "open", "add-alpha", "--repo", clone_a, "--base-branch", "main", "--require-check",
      "lint",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "record-review", "add-alpha", "--repo", clone_a, "--review-id", "rev-1", "--kind",
      "code", "--scope", "diff", "--revision", head_sha, "--reviewer", "reviewer-a",
      "--finding", "{\"finding_id\":\"f-1\",\"severity\":\"Blocker\",\"required_evidence\":\"Structural\",\"expected_check\":\"lint\",\"closure_condition\":\"lint passes\",\"summary\":\"fix edge case\"}",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "record-evidence", "add-alpha", "--repo", clone_a, "--evidence-id", "ev-1",
      "--check", "lint", "--kind", "structural", "--revision", head_sha, "--input-digest",
      digest_a, "--target-env", "linux", "--command", "mise run lint", "--addresses-finding",
      "f-1", "--outcome", "passed",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "close-finding",
      "add-alpha",
      "--repo",
      clone_a,
      "--finding-id",
      "f-1",
      "--evidence-id",
      "ev-1",
      "--note",
      "fixed",
      "--input-digest",
      "lint=\{digest_a}",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "close", "add-alpha", "--repo", clone_a, "--merged", head_sha,
    ]),
  )

  ignore(
    run_factory_cli_ok([
      "open", "add-beta", "--repo", clone_a, "--base-branch", "main",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "open-situation", "add-beta", "--repo", clone_a, "--situation-id", "sit-1",
      "--kind", "flaky-check", "--summary", "flake in integration", "--input-digest",
      digest_a,
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "record-attempt", "add-beta", "--repo", clone_a, "--situation-id", "sit-1",
      "--input-digest", digest_a, "--outcome", "failed",
    ]),
  )

  ignore(
    run_factory_cli_ok([
      "open", "add-gamma", "--repo", clone_a, "--base-branch", "main",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "close", "add-gamma", "--repo", clone_a, "--abandoned", "superseded",
    ]),
  )

  // Sync legacy factory-ledger to origin and record its exact OID.
  ignore(run_factory_cli_ok(["sync", "--repo", clone_a, "--json"]))
  let legacy_oid_before = run_mig_git_ok(
    bare,
    ["rev-parse", "refs/heads/factory-ledger"],
    git_env,
  )

  // Snapshot legacy projections from clone_a before migration.
  let fixed_now = "1767225600000"
  let legacy_health = run_factory_cli_ok(["health", "--repo", clone_a, "--json"]).stdout[0]
  let legacy_brief_a = run_factory_cli_ok([
      "brief", "add-alpha", "--repo", clone_a, "--now", fixed_now, "--json",
    ]).stdout[0]
  let legacy_summary_a = run_factory_cli_ok([
      "summary", "add-alpha", "--repo", clone_a, "--now", fixed_now, "--json",
    ]).stdout[0]
  let legacy_brief_b = run_factory_cli_ok([
      "brief", "add-beta", "--repo", clone_a, "--now", fixed_now, "--json",
    ]).stdout[0]

  // Run 1: migrate factory-ledger -> __mission-control__
  let mig1_out = run_factory_cli_ok([
    "migrate", "--repo", clone_a, "--from-branch", "factory-ledger", "--to-branch",
    "__mission-control__", "--json",
  ])
  let mig1_json = @json.parse(mig1_out.stdout[0])
  guard mig1_json
    is {
      "changes_verified": Number(cv1, ..),
      "events_migrated": Number(em1, ..),
      "events_skipped": Number(es1, ..),
      "synced_to_origin": True,
      "legacy_branch_unchanged": True,
      "projections_verified": True,
      "target_streams": Array(streams1),
      ..
    } else {
    fail("unexpected migrate run 1 JSON: \{mig1_out.stdout[0]}")
  }
  @expect.expect(cv1.to_int()).to_equal(3)
  @expect.expect(em1.to_int() >= 10).to_equal(true)
  @expect.expect(es1.to_int()).to_equal(0)
  @expect.expect(streams1.length() >= 1).to_equal(true)

  // Run 2: second migration is an idempotent no-op!
  let mig2_out = run_factory_cli_ok([
    "migrate", "--repo", clone_a, "--from-branch", "factory-ledger", "--to-branch",
    "__mission-control__", "--json",
  ])
  let mig2_json = @json.parse(mig2_out.stdout[0])
  guard mig2_json
    is {
      "changes_verified": Number(cv2, ..),
      "events_migrated": Number(em2, ..),
      "events_skipped": Number(es2, ..),
      "legacy_branch_unchanged": True,
      "projections_verified": True,
      ..
    } else {
    fail("unexpected migrate run 2 JSON: \{mig2_out.stdout[0]}")
  }
  @expect.expect(cv2.to_int()).to_equal(3)
  @expect.expect(em2.to_int()).to_equal(0)
  @expect.expect(es2.to_int()).to_equal(em1.to_int())

  // Legacy factory-ledger on origin is strictly unmodified!
  let legacy_oid_after = run_mig_git_ok(
    bare,
    ["rev-parse", "refs/heads/factory-ledger"],
    git_env,
  )
  @expect.expect(legacy_oid_after).to_equal(legacy_oid_before)

  // __mission-control__ exists on origin with quarterly factory/<YYYY>-q<1..4> stream!
  let manifest_raw = run_mig_git_ok(
    bare,
    ["show", "refs/heads/__mission-control__:manifest.json"],
    git_env,
  )
  @expect.expect(manifest_raw.contains("\"__mission-control__\"")).to_equal(
    true,
  )
  @expect.expect(manifest_raw.contains("\"factory/")).to_equal(true)

  // Clean clone_b syncs __mission-control__ via --storage journal without creating any factory-ledger worktree!
  ignore(
    run_factory_cli_ok([
      "sync", "--repo", clone_b, "--storage", "journal", "--json",
    ]),
  )
  @expect.expect(@async_fs.exists("\{clone_b}/.git/factory-ledger")).to_equal(
    false,
  )

  // Projections on clone_b from __mission-control__ match legacy factory-ledger projections identically!
  let j_health = run_factory_cli_ok([
      "health", "--repo", clone_b, "--storage", "journal", "--json",
    ]).stdout[0]
  let j_brief_a = run_factory_cli_ok([
      "brief", "add-alpha", "--repo", clone_b, "--storage", "journal", "--now", fixed_now,
      "--json",
    ]).stdout[0]
  let j_summary_a = run_factory_cli_ok([
      "summary", "add-alpha", "--repo", clone_b, "--storage", "journal", "--now",
      fixed_now, "--json",
    ]).stdout[0]
  let j_brief_b = run_factory_cli_ok([
      "brief", "add-beta", "--repo", clone_b, "--storage", "journal", "--now", fixed_now,
      "--json",
    ]).stdout[0]
  @expect.expect(j_health).to_equal(legacy_health)
  @expect.expect(j_brief_a).to_equal(legacy_brief_a)
  @expect.expect(j_summary_a).to_equal(legacy_summary_a)
  @expect.expect(j_brief_b).to_equal(legacy_brief_b)

  // New write via --storage journal on clone_b replicates cleanly to clone_a!
  ignore(
    run_factory_cli_ok([
      "open", "add-delta", "--repo", clone_b, "--storage", "journal", "--base-branch",
      "main",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "sync", "--repo", clone_b, "--storage", "journal", "--json",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "sync", "--repo", clone_a, "--storage", "journal", "--json",
    ]),
  )
  let health_after = run_factory_cli_ok([
      "health", "--repo", clone_a, "--storage", "journal", "--json",
    ]).stdout[0]
  let health_json = @json.parse(health_after)
  guard health_json is { "total_changes": Number(tc, ..), .. } else {
    fail("unexpected health JSON: \{health_after}")
  }
  @expect.expect(tc.to_int()).to_equal(4)

  // P1-4: Concurrent offline writes on the SAME change (`add-delta`, version 2)
  // report `Conflicted` on sync without corrupting subsequent journal reads,
  // while concurrent offline writes on DISJOINT changes in the same quarter merge cleanly!
  ignore(
    run_factory_cli_ok([
      "open", "add-disjoint-a", "--repo", clone_a, "--storage", "journal", "--base-branch",
      "main",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "open", "add-disjoint-b", "--repo", clone_b, "--storage", "journal", "--base-branch",
      "main",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "sync", "--repo", clone_a, "--storage", "journal", "--json",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "sync", "--repo", clone_b, "--storage", "journal", "--json",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "sync", "--repo", clone_a, "--storage", "journal", "--json",
    ]),
  )
  let health_disjoint = @json.parse(
    run_factory_cli_ok([
      "health", "--repo", clone_a, "--storage", "journal", "--json",
    ]).stdout[0],
  )
  guard health_disjoint is { "total_changes": Number(tc_disjoint, ..), .. } else {
    fail("expected total_changes after disjoint merge")
  }
  @expect.expect(tc_disjoint.to_int()).to_equal(6)

  // Now both clones concurrently append version 2 to the SAME change `add-delta` offline.
  ignore(
    run_factory_cli_ok([
      "close", "add-delta", "--repo", clone_a, "--storage", "journal", "--abandoned",
      "closed on clone A",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "close", "add-delta", "--repo", clone_b, "--storage", "journal", "--abandoned",
      "closed on clone B",
    ]),
  )
  ignore(
    run_factory_cli_ok([
      "sync", "--repo", clone_a, "--storage", "journal", "--json",
    ]),
  )
  let conflict_sync = execute_factory(
    parse_factory(["sync", "--repo", clone_b, "--storage", "journal", "--json"]),
  )
  @expect.expect(conflict_sync.exit_code is Failure).to_equal(true)
  @expect.expect(conflict_sync.stdout[0].contains("\"Conflicted\"")).to_equal(
    true,
  )
  // Published journal on clone_a remains 100% healthy and readable!
  ignore(
    run_factory_cli_ok([
      "health", "--repo", clone_a, "--storage", "journal", "--json",
    ]),
  )

  // Cross-quarter conflict: two clones concurrently append version 2 for the
  // SAME change on opposite sides of a quarter boundary (`factory/2026-q1` vs
  // `factory/2026-q2`). Sync MUST refuse the second clone's push with Conflicted
  // and keep the published journal healthy across all quarters!
  let xq_cid = @factory.ChangeId("add-xquarter")
  let branch_name = JournalBranchName("__mission-control__")
  let q1_ts = 1_774_915_200_000L // 2026-03-31T00:00:00Z -> factory/2026-q1
  let q2_ts = 1_775_001_600_000L // 2026-04-01T00:00:00Z -> factory/2026-q2
  let q1_stream = factory_quarter_stream_name(q1_ts)
  let q2_stream = factory_quarter_stream_name(q2_ts)
  @expect.expect(q1_stream).to_equal("factory/2026-q1")
  @expect.expect(q2_stream).to_equal("factory/2026-q2")
  let xq_v1 = encode_factory_journal_envelope(
    change_id=xq_cid,
    version=1L,
    timestamp_ms=q1_ts,
    event=ChangeOpened(
      change_id=xq_cid,
      base_branch=@factory.BranchName("main"),
      openspec_change=None,
      required_checks=@factory.RequiredCheckSet::empty(),
      loop_threshold=@factory.LoopThreshold(3),
    ),
  )
  ignore(
    factory_journal_append_stream_events(
      clone_a,
      branch_name,
      Map([(q1_stream, [(@eventing.EventId("ev-xq-v1"), xq_v1)])]),
      "xq-open",
    ),
  )
  ignore(
    run_factory_cli_ok([
      "sync", "--repo", clone_a, "--storage", "journal", "--json",
    ]),
  )
  // Clone C (fresh clone) observes v1 cleanly without pending conflicts from earlier test.
  let clone_c = "\{tmp}/clone-c"
  let (c3, _, e3) = @process.collect_output(
    "git",
    ["clone", bare, clone_c],
    inherit_env=false,
    extra_env=git_env,
  )
  if c3 != 0 {
    fail("git clone c failed: \{e3.text()}")
  }
  ignore(
    run_factory_cli_ok([
      "sync", "--repo", clone_c, "--storage", "journal", "--json",
    ]),
  )
  // Clone A appends v2 in Q1 and pushes to origin.
  let xq_v2_a = encode_factory_journal_envelope(
    change_id=xq_cid,
    version=2L,
    timestamp_ms=q1_ts + 1000L,
    event=ChangeClosed(
      outcome=Abandoned(reason=@factory.NonEmptyText("closed in Q1")),
    ),
  )
  ignore(
    factory_journal_append_stream_events(
      clone_a,
      branch_name,
      Map([(q1_stream, [(@eventing.EventId("ev-xq-v2-q1"), xq_v2_a)])]),
      "xq-q1",
    ),
  )
  ignore(
    run_factory_cli_ok([
      "sync", "--repo", clone_a, "--storage", "journal", "--json",
    ]),
  )
  // Clone C appends a distinct v2 in Q2 (different quarterly stream!) and attempts sync.
  let xq_v2_c = encode_factory_journal_envelope(
    change_id=xq_cid,
    version=2L,
    timestamp_ms=q2_ts + 1000L,
    event=ChangeClosed(
      outcome=Abandoned(reason=@factory.NonEmptyText("closed in Q2")),
    ),
  )
  ignore(
    factory_journal_append_stream_events(
      clone_c,
      branch_name,
      Map([(q2_stream, [(@eventing.EventId("ev-xq-v2-q2"), xq_v2_c)])]),
      "xq-q2",
    ),
  )
  let xq_conflict = execute_factory(
    parse_factory(["sync", "--repo", clone_c, "--storage", "journal", "--json"]),
  )
  @expect.expect(xq_conflict.exit_code is Failure).to_equal(true)
  @expect.expect(xq_conflict.stdout[0].contains("\"Conflicted\"")).to_equal(
    true,
  )
  // Origin and clone_a remain 100% readable with contiguous versions [1, 2] for add-xquarter!
  ignore(
    run_factory_cli_ok([
      "sync", "--repo", clone_a, "--storage", "journal", "--json",
    ]),
  )
  let final_hist = factory_journal_effective_history(clone_a, branch_name)
  let final_by_change = decode_factory_journal_history(final_hist)
  @expect.expect(final_by_change.get("add-xquarter").unwrap().length()).to_equal(
    2,
  )
  ignore(
    run_factory_cli_ok([
      "health", "--repo", clone_a, "--storage", "journal", "--json",
    ]),
  )
}

///|
async test "factory --storage journal serializes concurrent local writes and rejects stale per-change version interleaving" {
  let root = @async_fs.realpath(
    @async_fs.tmpdir(prefix="mc-factory-journal-race-"),
  )
  defer (@async.protect_from_cancel(async fn() {
    @host.remove_tree(@extension.RepositoryPath(root)) catch {
      _ => ()
    }
  }) catch {
    _ => ()
  })
  let git_env = clean_git_environment()
  let repo = "\{root}/repo"
  @async_fs.mkdir(repo, recursive=true)
  ignore(run_mig_git_ok(repo, ["init", "-b", "main"], git_env))
  ignore(run_mig_git_ok(repo, ["config", "user.name", "Test"], git_env))
  ignore(run_mig_git_ok(repo, ["config", "user.email", "test@test"], git_env))
  @async_fs.write_file(
    "\{repo}/README.md",
    "hi\n",
    create_mode=CreateOrTruncate,
  )
  ignore(run_mig_git_ok(repo, ["add", "README.md"], git_env))
  ignore(run_mig_git_ok(repo, ["commit", "-m", "init"], git_env))

  // Open change `add-race` (version 1).
  ignore(
    run_factory_cli_ok([
      "open", "add-race", "--repo", repo, "--storage", "journal", "--base-branch",
      "main",
    ]),
  )

  // 1. Interleaving test: two writers both observed base_ver = 1 and prepared distinct v2 events.
  let branch = JournalBranchName("__mission-control__")
  let cid = @factory.ChangeId("add-race")
  let stream_name = factory_quarter_stream_name(1_780_272_000_000L)
  let ev_a = encode_factory_journal_envelope(
    change_id=cid,
    version=2L,
    timestamp_ms=1_780_272_000_000L,
    event=ChangeClosed(
      outcome=Abandoned(reason=@factory.NonEmptyText("writer A")),
    ),
  )
  let ev_b = encode_factory_journal_envelope(
    change_id=cid,
    version=2L,
    timestamp_ms=1_780_272_000_001L,
    event=ChangeClosed(
      outcome=Abandoned(reason=@factory.NonEmptyText("writer B")),
    ),
  )
  let id_a = @eventing.EventId("ev-race-a-v2")
  let id_b = @eventing.EventId("ev-race-b-v2")
  let (app_a, _) = factory_journal_append_stream_events(
    repo,
    branch,
    Map([(stream_name, [(id_a, ev_a)])]),
    "race-a",
    expected_change_versions=Map([("add-race", 1L)]),
  )
  @expect.expect(app_a).to_equal(1)

  // Stale expected_change_versions MUST reject writer B!
  let res_stale : Result[(Int32, Int32), String] = Ok(
    factory_journal_append_stream_events(
      repo,
      branch,
      Map([(stream_name, [(id_b, ev_b)])]),
      "race-b",
      expected_change_versions=Map([("add-race", 1L)]),
    ),
  ) catch {
    err => Err(err.message())
  }
  @expect.expect(res_stale is Err(_)).to_equal(true)

  // Even without expected_change_versions, duplicate per-change version 2 MUST be rejected!
  let res_dup_ver : Result[(Int32, Int32), String] = Ok(
    factory_journal_append_stream_events(
      repo,
      branch,
      Map([(stream_name, [(id_b, ev_b)])]),
      "race-b2",
    ),
  ) catch {
    err => Err(err.message())
  }
  @expect.expect(res_dup_ver is Err(_)).to_equal(true)

  // Journal history remains 100% readable with contiguous versions [1, 2].
  let hist = factory_journal_effective_history(repo, branch)
  let by_change = decode_factory_journal_history(hist)
  @expect.expect(by_change.get("add-race").unwrap().length()).to_equal(2)

  // 2. Concurrent local commands on a fresh change serialize via exclusive journal lock!
  ignore(
    run_factory_cli_ok([
      "open", "add-concurrent", "--repo", repo, "--storage", "journal", "--base-branch",
      "main",
    ]),
  )
  let out1 : Ref[Outcome?] = { val: None, }
  let out2 : Ref[Outcome?] = { val: None, }
  @async.with_task_group(fn(group) {
    group.spawn_bg(async fn() {
      out1.val = Some(
        execute_factory(
          parse_factory([
            "close", "add-concurrent", "--repo", repo, "--storage", "journal", "--abandoned",
            "concurrent close 1",
          ]),
        ),
      )
    })
    group.spawn_bg(async fn() {
      out2.val = Some(
        execute_factory(
          parse_factory([
            "close", "add-concurrent", "--repo", repo, "--storage", "journal", "--abandoned",
            "concurrent close 2",
          ]),
        ),
      )
    })
  })
  let s1 = out1.val.unwrap().exit_code is Success
  let s2 = out2.val.unwrap().exit_code is Success
  // Exactly one close succeeds; the second observes the closed state cleanly!
  @expect.expect(s1 != s2).to_equal(true)
  // Subsequent health + history decode succeed cleanly with contiguous versions [1, 2].
  let hist2 = factory_journal_effective_history(repo, branch)
  let by_change2 = decode_factory_journal_history(hist2)
  @expect.expect(by_change2.get("add-concurrent").unwrap().length()).to_equal(2)
  ignore(
    run_factory_cli_ok([
      "health", "--repo", repo, "--storage", "journal", "--json",
    ]),
  )
}
