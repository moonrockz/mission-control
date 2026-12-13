///|
/// End-to-end host integration tests for `mission-control-tools factory`
/// exercising real `moonrockz/eventing-jsonl` `SingleLog` persistence,
/// independent Git input-digest resolution, canonical symlink containment,
/// AR-5 owner allowlist admission, orphan `factory-ledger` worktrees, hook
/// isolation, and locked 4-phase `factory sync` (first publish, fresh clone
/// adoption, disjoint + same-change valid merge, competing-close abort, and
/// remote policy rejection).

///|
async fn init_temp_git_repo(
  dir : String,
  clean_env : Map[String, String],
) -> Unit {
  @async_fs.mkdir(dir, recursive=true, allow_exist=true)
  let cmds : Array[Array[String]] = [
    ["-C", dir, "init", "-b", "main"],
    ["-C", dir, "config", "user.name", "Test User"],
    ["-C", dir, "config", "user.email", "test@example.org"],
  ]
  for args in cmds {
    let (code, _, err) = run_git(args, clean_env)
    if code != 0 {
      fail("git init step failed: \{err}")
    }
  }
  @async_fs.write_file("\{dir}/README.md", "initial\n")
  @async_fs.write_file("\{dir}/.gitignore", ".dev/\n")
  @async_fs.mkdir("\{dir}/.config/mise", recursive=true, allow_exist=true)
  @async_fs.write_file("\{dir}/.config/mise/config.toml", "[tools]\n")
  let (add_code, _, add_err) = run_git(["-C", dir, "add", "-A"], clean_env)
  assert_eq(add_code, 0, msg=add_err)
  let (ci_code, _, ci_err) = run_git(
    ["-C", dir, "commit", "-m", "chore: initial"],
    clean_env,
  )
  assert_eq(ci_code, 0, msg=ci_err)
}

///|
/// Makes a link to a file. Gives `false`, and the caller skips the check of
/// the link, only on Windows when the system refuses the privilege of a
/// symbolic link (error 1314): Windows makes a link to a file only with that
/// privilege, which an account without administrator rights or Developer Mode
/// does not have. On each other system a failure fails the test.
async fn file_link(target : String, link : String) -> Bool {
  @async_fs.symlink(link, target~, force_symlink=true) catch {
    @os_error.OSError(1314, ..) if @async.platform is Windows => {
      println(
        "skip: Windows refused the privilege of a symbolic link (error 1314); the link test of a file runs on Linux and macOS",
      )
      return false
    }
    error => raise error
  }
  true
}

///|
async fn run_factory_args(args : Array[String]) -> Outcome {
  let cmd = parse(args[:])
  execute(cmd)
}

///|
async test "host: local mode full lifecycle, auto input-digest staleness, atomic loop escalation, and reopen" {
  let tmp = @async_fs.tmpdir(prefix="mc-factory-local")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))
  let clean_env = clean_git_environment()
  let repo = "\{tmp}/repo"
  init_temp_git_repo(repo, clean_env)
  let store = "\{repo}/.dev/factory"

  // 1. Open change with required check test:wasm
  let opened = run_factory_args([
    "factory", "open", "add-widget", "--repo", repo, "--storage", "local", "--store-path",
    store, "--require-check", "test:wasm",
  ])
  assert_true(opened.exit_code() is Success)

  // Missing required check blocks readiness in brief --json
  let missing_brief = run_factory_args([
    "factory", "brief", "add-widget", "--repo", repo, "--storage", "local", "--store-path",
    store, "--json",
  ])
  assert_true(missing_brief.exit_code() is Success)
  assert_true(missing_brief.stdout()[0].contains("Missing"))
  assert_true(missing_brief.stdout()[0].contains("Blocked"))

  // 2. Record passing evidence using live computed repo digest (omitted --input-digest)
  let ev_ok = run_factory_args([
    "factory", "record-evidence", "add-widget", "--repo", repo, "--storage", "local",
    "--store-path", store, "--evidence-id", "ev-1", "--check", "test:wasm", "--kind",
    "behavioral", "--revision", "abc1234", "--outcome", "passed",
  ])
  assert_true(ev_ok.exit_code() is Success)

  // Brief reports Fresh & Ready
  let fresh_brief = run_factory_args([
    "factory", "brief", "add-widget", "--repo", repo, "--storage", "local", "--store-path",
    store, "--json",
  ])
  assert_true(fresh_brief.exit_code() is Success)
  assert_true(fresh_brief.stdout()[0].contains("Fresh"))
  assert_true(fresh_brief.stdout()[0].contains("Ready"))

  // 3. Edit tracked toolchain config -> brief computes new digest independently and reports Stale!
  @async_fs.write_file(
    "\{repo}/.config/mise/config.toml",
    "[tools]\nmoon = \"1.0.0\"\n",
  )
  let stale_brief = run_factory_args([
    "factory", "brief", "add-widget", "--repo", repo, "--storage", "local", "--store-path",
    store, "--json",
  ])
  assert_true(stale_brief.exit_code() is Success)
  assert_true(stale_brief.stdout()[0].contains("Stale"))
  assert_true(stale_brief.stdout()[0].contains("Blocked"))

  // Revert edit -> content-addressed freshness restores Fresh automatically!
  @async_fs.write_file("\{repo}/.config/mise/config.toml", "[tools]\n")
  let restored_brief = run_factory_args([
    "factory", "brief", "add-widget", "--repo", repo, "--storage", "local", "--store-path",
    store, "--json",
  ])
  assert_true(restored_brief.exit_code() is Success)
  assert_true(restored_brief.stdout()[0].contains("Fresh"))
  assert_true(restored_brief.stdout()[0].contains("Ready"))

  // 4. Open situation and hit 2 consecutive failures -> atomic batch [AttemptRecorded, SituationEscalated]
  assert_true(
    run_factory_args([
      "factory", "open-situation", "add-widget", "--repo", repo, "--storage", "local",
      "--store-path", store, "--situation-id", "S1", "--kind", "flaky-check", "--summary",
      "flaky test", "--input-digest", "d-loop",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "record-attempt", "add-widget", "--repo", repo, "--storage", "local",
      "--store-path", store, "--situation-id", "S1", "--input-digest", "d-loop",
      "--outcome", "failed", "--detail", "attempt 1",
    ]).exit_code()
    is Success,
  )
  let second = run_factory_args([
    "factory", "record-attempt", "add-widget", "--repo", repo, "--storage", "local",
    "--store-path", store, "--situation-id", "S1", "--input-digest", "d-loop", "--outcome",
    "failed", "--detail", "attempt 2",
  ])
  assert_true(second.exit_code() is Success)
  assert_true(second.stdout()[0].contains("recorded 2 event(s)"))

  // Fresh reopen blocks 3rd attempt on same digest & can-attempt exits 1
  let preflight = run_factory_args([
    "factory", "can-attempt", "add-widget", "--repo", repo, "--storage", "local",
    "--store-path", store, "--situation-id", "S1", "--input-digest", "d-loop",
  ])
  assert_true(preflight.exit_code() is Failure)
  assert_true(preflight.stderr()[0].contains("LoopBlockedUntilInputsChange"))

  let third = run_factory_args([
    "factory", "record-attempt", "add-widget", "--repo", repo, "--storage", "local",
    "--store-path", store, "--situation-id", "S1", "--input-digest", "d-loop", "--outcome",
    "failed", "--detail", "attempt 3",
  ])
  assert_true(third.exit_code() is Failure)
  assert_true(third.stderr()[0].contains("LoopBlockedUntilInputsChange"))

  // Summary and Health succeed
  let summary = run_factory_args([
    "factory", "summary", "add-widget", "--repo", repo, "--storage", "local", "--store-path",
    store,
  ])
  assert_true(summary.exit_code() is Success)
  assert_true(summary.stdout()[0].contains("add-widget"))

  let health = run_factory_args([
    "factory", "health", "--repo", repo, "--storage", "local", "--store-path", store,
    "--json",
  ])
  assert_true(health.exit_code() is Success)
  assert_true(
    health.stdout()[0].contains("\"non_converging_loop_escalations\":1"),
  )
}

///|
async test "host: symlink escape inside changes/ is rejected without touching outside target" {
  let tmp = @async_fs.tmpdir(prefix="mc-factory-symlink")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))
  let clean_env = clean_git_environment()
  let repo = "\{tmp}/repo"
  let outside = "\{tmp}/outside-secret"
  init_temp_git_repo(repo, clean_env)
  @async_fs.mkdir(outside, recursive=true, allow_exist=true)
  let store = "\{repo}/.dev/factory"
  @async_fs.mkdir("\{store}/changes", recursive=true, allow_exist=true)
  let link_path = "\{store}/changes/escape-change"
  @async_fs.symlink(link_path, target=outside)

  let res = run_factory_args([
    "factory", "open", "escape-change", "--repo", repo, "--storage", "local", "--store-path",
    store,
  ])
  assert_true(res.exit_code() is Failure)
  assert_true(res.stderr()[0].contains("containment error"))
  // Verify nothing was created inside the outside target directory
  assert_false(@async_fs.exists("\{outside}/events.jsonl"))
}

///|
async test "host (AR-5): owner allowlist blocks unauthorized commands AND rejects tampered logs on load" {
  let tmp = @async_fs.tmpdir(prefix="mc-factory-owner")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))
  let clean_env = clean_git_environment()
  let repo = "\{tmp}/repo"
  init_temp_git_repo(repo, clean_env)
  let store = "\{repo}/.dev/factory"

  // Step 1: Write an authorization from "intruder" while no allowlist exists
  assert_true(
    run_factory_args([
      "factory", "open", "add-widget", "--repo", repo, "--storage", "local", "--store-path",
      store,
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "authorize-review", "add-widget", "--repo", repo, "--storage", "local",
      "--store-path", store, "--kind", "code", "--scope", "s1", "--authorized-by",
      "intruder", "--reason", "self-granted",
    ]).exit_code()
    is Success,
  )

  // Step 2: Enable owner allowlist permitting only "damian"
  @async_fs.write_file(
    "\{repo}/.config/factory-owners.json",
    "{\"owners\":[\"damian\"]}\n",
  )

  // Step 3: Ordinary read (brief) MUST reject the unauthorized persisted record!
  let brief = run_factory_args([
    "factory", "brief", "add-widget", "--repo", repo, "--storage", "local", "--store-path",
    store,
  ])
  assert_true(brief.exit_code() is Failure)
  assert_true(brief.stderr()[0].contains("UnauthorizedOwner"))
}

///|
async test "host: orphan factory-ledger branch isolates product hooks, shares across worktrees, and runs 4-phase sync including conflict abort" {
  let tmp = @async_fs.tmpdir(prefix="mc-factory-sync")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))
  let clean_env = clean_git_environment()

  // Bare remote + Clone A
  let remote_bare = "\{tmp}/remote.git"
  let clone_a = "\{tmp}/clone-a"
  let wt_a2 = "\{tmp}/clone-a-wt2"
  let clone_b = "\{tmp}/clone-b"
  let (bare_code, _, bare_err) = run_git(
    ["init", "--bare", "-b", "main", remote_bare],
    clean_env,
  )
  assert_eq(bare_code, 0, msg=bare_err)
  init_temp_git_repo(clone_a, clean_env)
  assert_eq(
    run_git(["-C", clone_a, "remote", "add", "origin", remote_bare], clean_env).0,
    0,
  )
  assert_eq(
    run_git(["-C", clone_a, "push", "-u", "origin", "main"], clean_env).0,
    0,
  )

  // Install a failing product hook in Clone A that writes a sentinel file if run!
  let sentinel = "\{tmp}/hook-ran.sentinel"
  let prod_hooks = "\{clone_a}/.prod-hooks"
  @async_fs.mkdir(prod_hooks, recursive=true, allow_exist=true)
  @async_fs.write_file(
    "\{prod_hooks}/pre-commit",
    "#!/bin/sh\necho ran > \"\{sentinel}\"\nexit 1\n",
  )
  assert_eq(
    run_git(["-C", clone_a, "config", "core.hooksPath", prod_hooks], clean_env).0,
    0,
  )

  // Record original main HEAD of Clone A
  let (_, orig_head, _) = run_git(
    ["-C", clone_a, "rev-parse", "HEAD"],
    clean_env,
  )

  // Add sibling worktree A2
  assert_eq(
    run_git(
      ["-C", clone_a, "worktree", "add", "-b", "feat/wt2", wt_a2, "main"],
      clean_env,
    ).0,
    0,
  )

  // Write in Clone A (branch mode, default)
  let open_a = run_factory_args([
    "factory", "open", "add-widget", "--repo", clone_a,
  ])
  assert_true(open_a.exit_code() is Success)

  // Sibling worktree A2 immediately sees the change via shared git-common-dir!
  let brief_a2 = run_factory_args([
    "factory", "brief", "add-widget", "--repo", wt_a2, "--json",
  ])
  assert_true(brief_a2.exit_code() is Success)
  assert_true(brief_a2.stdout()[0].contains("\"change_id\":\"add-widget\""))

  // Product HEAD and working tree are untouched; product hook never ran
  let (_, after_head, _) = run_git(
    ["-C", clone_a, "rev-parse", "HEAD"],
    clean_env,
  )
  assert_eq(orig_head, after_head)
  assert_false(@async_fs.exists(sentinel))

  // First publication via factory sync (remote branch doesn't exist yet)
  let pub_res = run_factory_args(["factory", "sync", "--repo", clone_a])
  assert_true(pub_res.exit_code() is Success)
  assert_true(pub_res.stdout()[0].contains("published"))
  assert_false(@async_fs.exists(sentinel))

  // Fresh Clone B adopts origin/factory-ledger cleanly
  assert_eq(run_git(["clone", remote_bare, clone_b], clean_env).0, 0)
  let brief_b = run_factory_args([
    "factory", "brief", "add-widget", "--repo", clone_b, "--json",
  ])
  assert_true(brief_b.exit_code() is Success)
  assert_true(brief_b.stdout()[0].contains("\"change_id\":\"add-widget\""))

  // Valid offline same-change independent appends in Clone A and Clone B merge cleanly!
  assert_true(
    run_factory_args([
      "factory", "open-situation", "add-widget", "--repo", clone_a, "--situation-id",
      "SA", "--kind", "flaky-check", "--summary", "clone a flake", "--input-digest",
      "d1",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "open-situation", "add-widget", "--repo", clone_b, "--situation-id",
      "SB", "--kind", "external-wait", "--summary", "clone b wait", "--input-digest",
      "d2",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  let merge_b = run_factory_args(["factory", "sync", "--repo", clone_b])
  assert_true(merge_b.exit_code() is Success)
  assert_true(merge_b.stdout()[0].contains("merged"))
  let merged_brief = run_factory_args([
    "factory", "brief", "add-widget", "--repo", clone_b, "--json",
  ])
  assert_true(merged_brief.stdout()[0].contains("\"SA\""))
  assert_true(merged_brief.stdout()[0].contains("\"SB\""))

  // Sync Clone A so both share the merged prefix, then trigger COMPETING CLOSES!
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "close", "add-widget", "--repo", clone_a, "--merged", "abc1234",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "close", "add-widget", "--repo", clone_b, "--abandoned", "superseded offline",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  let conflict_b = run_factory_args(["factory", "sync", "--repo", clone_b])
  assert_true(conflict_b.exit_code() is Failure)
  assert_true(conflict_b.stderr()[0].contains("ChangeAlreadyClosed"))
  // Clone B's local ledger remains readable and uncorrupted after aborted merge!
  let still_valid = run_factory_args([
    "factory", "brief", "add-widget", "--repo", clone_b,
  ])
  assert_true(still_valid.exit_code() is Success)
}

///|
async test "host (AR-5 & P1-5): sync reconciles unrelated orphan roots and rejects unauthorized remote owner grants" {
  let tmp = @async_fs.tmpdir(prefix="mc-factory-roots")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))
  let clean_env = clean_git_environment()
  let remote_bare = "\{tmp}/remote.git"
  let clone_a = "\{tmp}/clone-a"
  let clone_b = "\{tmp}/clone-b"
  assert_eq(
    run_git(["init", "--bare", "-b", "main", remote_bare], clean_env).0,
    0,
  )
  init_temp_git_repo(clone_a, clean_env)
  assert_eq(
    run_git(["-C", clone_a, "remote", "add", "origin", remote_bare], clean_env).0,
    0,
  )
  assert_eq(
    run_git(["-C", clone_a, "push", "-u", "origin", "main"], clean_env).0,
    0,
  )
  assert_eq(run_git(["clone", remote_bare, clone_b], clean_env).0, 0)

  // Both clones initialize independent offline orphan roots BEFORE first push!
  assert_true(
    run_factory_args(["factory", "open", "change-alpha", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "open", "change-beta", "--repo", clone_b]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  // Clone B reconciles unrelated orphan roots cleanly!
  let reconciled = run_factory_args(["factory", "sync", "--repo", clone_b])
  assert_true(reconciled.exit_code() is Success)
  assert_true(reconciled.stdout()[0].contains("merged"))
  assert_true(
    run_factory_args([
      "factory", "brief", "change-alpha", "--repo", clone_b, "--json",
    ]).stdout()[0].contains("\"change_id\":\"change-alpha\""),
  )
  assert_true(
    run_factory_args([
      "factory", "brief", "change-beta", "--repo", clone_b, "--json",
    ]).stdout()[0].contains("\"change_id\":\"change-beta\""),
  )

  // AR-5 remote adoption rejection: Clone A (no allowlist) pushes an unauthorized grant;
  // Clone B (allowlist = ["damian"]) rejects fast-forward adoption cleanly!
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "authorize-review", "change-alpha", "--repo", clone_a, "--kind",
      "code", "--scope", "s1", "--authorized-by", "intruder", "--reason", "unauthorized remote grant",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  @async_fs.write_file(
    "\{clone_b}/.config/factory-owners.json",
    "{\"owners\":[\"damian\"]}\n",
  )
  let rejected_sync = run_factory_args(["factory", "sync", "--repo", clone_b])
  assert_true(rejected_sync.exit_code() is Failure)
  assert_true(rejected_sync.stderr()[0].contains("UnauthorizedOwner"))
  // Clone B's local ledger stays valid and readable (did NOT adopt intruder's grant)!
  let b_still_clean = run_factory_args([
    "factory", "brief", "change-alpha", "--repo", clone_b,
  ])
  assert_true(b_still_clean.exit_code() is Success)
}

///|
async test "host (S2CR-1): interrupted merge before and after update-ref preserves every accepted event exactly once" {
  let tmp = @async_fs.tmpdir(prefix="mc-factory-crash")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))
  let clean_env = clean_git_environment()
  let remote_bare = "\{tmp}/remote.git"
  let clone_a = "\{tmp}/clone-a"
  let clone_b = "\{tmp}/clone-b"
  assert_eq(
    run_git(["init", "--bare", "-b", "main", remote_bare], clean_env).0,
    0,
  )
  init_temp_git_repo(clone_a, clean_env)
  assert_eq(
    run_git(["-C", clone_a, "remote", "add", "origin", remote_bare], clean_env).0,
    0,
  )
  assert_eq(
    run_git(["-C", clone_a, "push", "-u", "origin", "main"], clean_env).0,
    0,
  )
  assert_true(
    run_factory_args(["factory", "open", "add-widget", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_eq(run_git(["clone", remote_bare, clone_b], clean_env).0, 0)
  // Diverge Clone A and Clone B on the same change
  assert_true(
    run_factory_args([
      "factory", "open-situation", "add-widget", "--repo", clone_a, "--situation-id",
      "SA", "--kind", "flaky-check", "--summary", "a", "--input-digest", "d1",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "open-situation", "add-widget", "--repo", clone_b, "--situation-id",
      "SB", "--kind", "external-wait", "--summary", "b", "--input-digest", "d2",
    ]).exit_code()
    is Success,
  )

  // Fault 1: crash right BEFORE update-ref -> live worktree untouched and SB still readable!
  let crashed_before = try {
    ignore(
      sync_factory_ledger_with_hooks(
        clone_b,
        @factory.BranchName("factory-ledger"),
        @factory.BranchName("origin"),
        AnyParsedOwner,
        clean_env,
        {
          ..SyncHooks::none(),
          before_update_ref: Some(_ => fail("simulated crash before update-ref")),
        },
      ),
    )
    false
  } catch {
    _ => true
  }
  assert_true(crashed_before)
  let after_fault1 = run_factory_args([
    "factory", "brief", "add-widget", "--repo", clone_b, "--json",
  ])
  assert_true(after_fault1.exit_code() is Success)
  assert_true(after_fault1.stdout()[0].contains("\"SB\""))

  // Fault 2: crash right AFTER update-ref and BEFORE reset --hard -> recovery completes checkout!
  let crashed_after = try {
    ignore(
      sync_factory_ledger_with_hooks(
        clone_b,
        @factory.BranchName("factory-ledger"),
        @factory.BranchName("origin"),
        AnyParsedOwner,
        clean_env,
        {
          ..SyncHooks::none(),
          after_update_ref_before_reset: Some(_ => {
            fail("simulated crash after update-ref before reset")
          }),
        },
      ),
    )
    false
  } catch {
    _ => true
  }
  assert_true(crashed_after)
  // Next sync or read recovers the pending checkout and preserves BOTH SA and SB exactly once!
  let recovered_sync = run_factory_args(["factory", "sync", "--repo", clone_b])
  assert_true(recovered_sync.exit_code() is Success)
  let final_brief = run_factory_args([
    "factory", "brief", "add-widget", "--repo", clone_b, "--json",
  ])
  assert_true(final_brief.exit_code() is Success)
  assert_true(final_brief.stdout()[0].contains("\"SA\""))
  assert_true(final_brief.stdout()[0].contains("\"SB\""))
  let health = run_factory_args([
    "factory", "health", "--repo", clone_b, "--json",
  ])
  assert_true(health.stdout()[0].contains("\"recorded_events\":3"))
}

///|
async test "host (S2CR-2): fresh clone rejects unauthorized remote grant leaving local ref absent, and single-branch clone adopts cleanly" {
  let tmp = @async_fs.tmpdir(prefix="mc-factory-adopt")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))
  let clean_env = clean_git_environment()
  let remote_bare = "\{tmp}/remote.git"
  let clone_a = "\{tmp}/clone-a"
  let clone_fresh = "\{tmp}/clone-fresh"
  let clone_single = "\{tmp}/clone-single"
  assert_eq(
    run_git(["init", "--bare", "-b", "main", remote_bare], clean_env).0,
    0,
  )
  init_temp_git_repo(clone_a, clean_env)
  assert_eq(
    run_git(["-C", clone_a, "remote", "add", "origin", remote_bare], clean_env).0,
    0,
  )
  assert_eq(
    run_git(["-C", clone_a, "push", "-u", "origin", "main"], clean_env).0,
    0,
  )
  assert_true(
    run_factory_args(["factory", "open", "add-widget", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )

  // Single-branch clone (no origin/factory-ledger tracking ref!) adopts remote cleanly without unrelated root!
  assert_eq(
    run_git(
      ["clone", "--single-branch", "-b", "main", remote_bare, clone_single],
      clean_env,
    ).0,
    0,
  )
  let adopted = run_factory_args(["factory", "sync", "--repo", clone_single])
  assert_true(adopted.exit_code() is Success)
  assert_true(adopted.stdout()[0].contains("adopted"))
  assert_true(
    run_factory_args([
      "factory", "brief", "add-widget", "--repo", clone_single, "--json",
    ]).stdout()[0].contains("\"change_id\":\"add-widget\""),
  )

  // Now Clone A pushes an unauthorized grant; fresh clone with allowlist rejects adoption AND leaves local ref absent!
  assert_true(
    run_factory_args([
      "factory", "authorize-review", "add-widget", "--repo", clone_a, "--kind", "code",
      "--scope", "s1", "--authorized-by", "intruder", "--reason", "forged",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_eq(run_git(["clone", remote_bare, clone_fresh], clean_env).0, 0)
  @async_fs.write_file(
    "\{clone_fresh}/.config/factory-owners.json",
    "{\"owners\":[\"damian\"]}\n",
  )
  let fresh_sync = run_factory_args(["factory", "sync", "--repo", clone_fresh])
  assert_true(fresh_sync.exit_code() is Failure)
  assert_true(fresh_sync.stderr()[0].contains("UnauthorizedOwner"))
  // Local refs/heads/factory-ledger MUST remain absent!
  assert_true(
    run_git(
      [
        "-C", clone_fresh, "show-ref", "--verify", "--quiet", "refs/heads/factory-ledger",
      ],
      clean_env,
    ).0 !=
    0,
  )
}

///|
async test "host (S2CR-3 & S2CR-12): invocation-scoped fetch refs isolate distinct remotes, and interleaved writes & rejected push preserve exact-once events" {
  let tmp = @async_fs.tmpdir(prefix="mc-factory-conc")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))
  let clean_env = clean_git_environment()
  let origin_bare = "\{tmp}/origin.git"
  let backup_bare = "\{tmp}/backup.git"
  let clone_a = "\{tmp}/clone-a"
  let wt_a2 = "\{tmp}/clone-a-wt2"
  let clone_b = "\{tmp}/clone-b"
  assert_eq(
    run_git(["init", "--bare", "-b", "main", origin_bare], clean_env).0,
    0,
  )
  assert_eq(
    run_git(["init", "--bare", "-b", "main", backup_bare], clean_env).0,
    0,
  )
  init_temp_git_repo(clone_a, clean_env)
  assert_eq(
    run_git(["-C", clone_a, "remote", "add", "origin", origin_bare], clean_env).0,
    0,
  )
  assert_eq(
    run_git(["-C", clone_a, "remote", "add", "backup", backup_bare], clean_env).0,
    0,
  )
  assert_eq(
    run_git(["-C", clone_a, "push", "-u", "origin", "main"], clean_env).0,
    0,
  )
  assert_eq(run_git(["-C", clone_a, "push", "backup", "main"], clean_env).0, 0)
  assert_eq(
    run_git(
      ["-C", clone_a, "worktree", "add", "-b", "feat/wt2", wt_a2, "main"],
      clean_env,
    ).0,
    0,
  )
  assert_true(
    run_factory_args(["factory", "open", "add-widget", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "sync", "--repo", clone_a, "--remote", "backup",
    ]).exit_code()
    is Success,
  )
  assert_eq(run_git(["clone", origin_bare, clone_b], clean_env).0, 0)
  // Clone B advances origin with SB
  assert_true(
    run_factory_args([
      "factory", "open-situation", "add-widget", "--repo", clone_b, "--situation-id",
      "SB", "--kind", "flaky-check", "--summary", "from b", "--input-digest", "d1",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_b]).exit_code()
    is Success,
  )

  // S2CR-3 + S2CR-12: While Clone A syncs against origin and pauses right after
  // Phase B: (1) a second sync against `backup` runs, AND (2) sibling worktree
  // A2 appends SA! Clone A must still reconcile against origin's fetched SHA
  // AND preserve sibling A2's SA!
  let mut interleaved_ran = false
  let res_origin = sync_factory_ledger_with_hooks(
    clone_a,
    @factory.BranchName("factory-ledger"),
    @factory.BranchName("origin"),
    AnyParsedOwner,
    clean_env,
    {
      ..SyncHooks::none(),
      after_phase_b: Some((_, _) => {
        if !interleaved_ran {
          interleaved_ran = true
          // Sibling worktree writes while sync is outside the lock in Phase B!
          assert_true(
            run_factory_args([
              "factory", "open-situation", "add-widget", "--repo", wt_a2, "--situation-id",
              "SA", "--kind", "external-wait", "--summary", "sibling write", "--input-digest",
              "d2",
            ]).exit_code()
            is Success,
          )
          // Concurrent sync to backup remote MUST NOT clobber origin's fetched ref!
          ignore(
            sync_factory_ledger(
              clone_a,
              @factory.BranchName("factory-ledger"),
              @factory.BranchName("backup"),
              AnyParsedOwner,
              clean_env,
            ),
          )
        }
      }),
    },
  )
  assert_true(res_origin is Ok(_))
  let brief_a = run_factory_args([
    "factory", "brief", "add-widget", "--repo", clone_a, "--json",
  ])
  assert_true(brief_a.stdout()[0].contains("\"SA\""))
  assert_true(brief_a.stdout()[0].contains("\"SB\""))

  // S2CR-10 + S2CR-12: Rejected push retry under non-English locale (LC_ALL=fr_FR.UTF-8)!
  assert_true(
    run_factory_args([
      "factory", "open-situation", "add-widget", "--repo", clone_a, "--situation-id",
      "SC", "--kind", "flaky-check", "--summary", "local c", "--input-digest", "d3",
    ]).exit_code()
    is Success,
  )
  let fr_env : Map[String, String] = Map([])
  for k, v in clean_env {
    fr_env[k] = v
  }
  fr_env["LC_ALL"] = "fr_FR.UTF-8"
  let mut raced = false
  let retry_res = sync_factory_ledger_with_hooks(
    clone_a,
    @factory.BranchName("factory-ledger"),
    @factory.BranchName("origin"),
    AnyParsedOwner,
    fr_env,
    {
      ..SyncHooks::none(),
      before_phase_d: Some((attempt, _) => {
        if attempt == 0 && !raced {
          raced = true
          // Clone B pushes SD right before Clone A pushes, forcing a non-fast-forward retry!
          assert_true(
            run_factory_args(["factory", "sync", "--repo", clone_b]).exit_code()
            is Success,
          )
          assert_true(
            run_factory_args([
              "factory", "open-situation", "add-widget", "--repo", clone_b, "--situation-id",
              "SD", "--kind", "external-wait", "--summary", "remote d", "--input-digest",
              "d4",
            ]).exit_code()
            is Success,
          )
          assert_true(
            run_factory_args(["factory", "sync", "--repo", clone_b]).exit_code()
            is Success,
          )
        }
      }),
    },
  )
  assert_true(retry_res is Ok(_))
  let final_brief = run_factory_args([
    "factory", "brief", "add-widget", "--repo", clone_a, "--json",
  ])
  assert_true(final_brief.stdout()[0].contains("\"SC\""))
  assert_true(final_brief.stdout()[0].contains("\"SD\""))
  let health = run_factory_args([
    "factory", "health", "--repo", clone_a, "--json",
  ])
  assert_true(health.stdout()[0].contains("\"recorded_events\":5"))
}

///|
async test "host (S2CR-4, S2CR-5, S2CR-6, S2CR-7, S2CR-8, S2CR-9): in-tree self-freshness, lock containment, product-branch guard, stream invariants, Unicode/binary hashing, and executable hooks" {
  let tmp = @async_fs.tmpdir(prefix="mc-factory-hardening")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))
  let clean_env = clean_git_environment()
  let repo = "\{tmp}/repo"
  init_temp_git_repo(repo, clean_env)

  // S2CR-4: In-tree store (.factory) does NOT invalidate its own evidence!
  assert_true(
    run_factory_args([
      "factory", "open", "in-tree-ch", "--repo", repo, "--storage", "in-tree", "--require-check",
      "lint",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "record-evidence", "in-tree-ch", "--repo", repo, "--storage", "in-tree",
      "--evidence-id", "ev-1", "--check", "lint", "--kind", "structural", "--revision",
      "r1", "--outcome", "passed",
    ]).exit_code()
    is Success,
  )
  let intree_fresh = run_factory_args([
    "factory", "brief", "in-tree-ch", "--repo", repo, "--storage", "in-tree", "--json",
  ])
  assert_true(intree_fresh.stdout()[0].contains("Fresh"))
  // Editing a source file turns it Stale; reverting restores Fresh
  @async_fs.write_file("\{repo}/README.md", "edited\n")
  assert_true(
    run_factory_args([
      "factory", "brief", "in-tree-ch", "--repo", repo, "--storage", "in-tree", "--json",
    ]).stdout()[0].contains("Stale"),
  )
  @async_fs.write_file("\{repo}/README.md", "initial\n")
  assert_true(
    run_factory_args([
      "factory", "brief", "in-tree-ch", "--repo", repo, "--storage", "in-tree", "--json",
    ]).stdout()[0].contains("Fresh"),
  )

  // S2CR-8: Unicode filename (café.txt) and binary file edits change digest & non-Git fails closed!
  let d_before = compute_repo_input_digest(repo, clean_env)
  @async_fs.write_file("\{repo}/café.txt", "bonjour\n")
  let d_unicode = compute_repo_input_digest(repo, clean_env)
  assert_true(d_unicode != d_before)
  @async_fs.write_file("\{repo}/blob.bin", b"\x00\xff\xfe\x01")
  let d_bin = compute_repo_input_digest(repo, clean_env)
  assert_true(d_bin != d_unicode)
  @async_fs.remove("\{repo}/café.txt")
  @async_fs.remove("\{repo}/blob.bin")
  assert_eq(compute_repo_input_digest(repo, clean_env), d_before)
  let non_git = "\{tmp}/not-a-git-repo"
  @async_fs.mkdir(non_git, recursive=true, allow_exist=true)
  let non_git_failed = try {
    ignore(compute_repo_input_digest(non_git, clean_env))
    false
  } catch {
    _ => true
  }
  assert_true(non_git_failed)

  // S2CR-5: Symlinked store.lock inside changes/<id>/ is rejected before opening adapter!
  let outside_lock = "\{tmp}/outside.lock"
  @async_fs.write_file(outside_lock, "sentinel")
  let lock_store = "\{tmp}/lock-store"
  @async_fs.mkdir(
    "\{lock_store}/changes/lock-ch",
    recursive=true,
    allow_exist=true,
  )
  // Windows without the privilege of a link skips only this check; the other
  // checks of the test still run there.
  if file_link(outside_lock, "\{lock_store}/changes/lock-ch/store.lock") {
    let lock_escape = run_factory_args([
      "factory", "open", "lock-ch", "--repo", repo, "--storage", "local", "--store-path",
      lock_store,
    ])
    assert_true(lock_escape.exit_code() is Failure)
    assert_true(lock_escape.stderr()[0].contains("containment error"))
  }

  // S2CR-6: Pointing --branch at a product branch (`release`) is rejected with unchanged SHA!
  assert_eq(run_git(["-C", repo, "branch", "release"], clean_env).0, 0)
  let (_, rel_before, _) = run_git(
    ["-C", repo, "rev-parse", "refs/heads/release"],
    clean_env,
  )
  let hijack = run_factory_args([
    "factory", "open", "add-widget", "--repo", repo, "--branch", "release",
  ])
  assert_true(hijack.exit_code() is Failure)
  assert_true(hijack.stderr()[0].contains("non-ledger"))
  let (_, rel_after, _) = run_git(
    ["-C", repo, "rev-parse", "refs/heads/release"],
    clean_env,
  )
  assert_eq(rel_before, rel_after)

  // S2CR-7: Wrong-stream log (alpha copied under beta) and noncontiguous stream_version fail admission!
  let bad_store = "\{tmp}/bad-store"
  assert_true(
    run_factory_args([
      "factory", "open", "alpha", "--repo", repo, "--storage", "local", "--store-path",
      bad_store,
    ]).exit_code()
    is Success,
  )
  let alpha_bytes = @async_fs.read_file(
    "\{bad_store}/changes/alpha/events.jsonl",
  ).binary()
  @async_fs.mkdir("\{bad_store}/changes/beta", recursive=true, allow_exist=true)
  @async_fs.write_file("\{bad_store}/changes/beta/events.jsonl", alpha_bytes)
  let wrong_stream = run_factory_args([
    "factory", "brief", "beta", "--repo", repo, "--storage", "local", "--store-path",
    bad_store,
  ])
  assert_true(wrong_stream.exit_code() is Failure)
  assert_true(wrong_stream.stderr()[0].contains("stream identity mismatch"))

  // Noncontiguous stream_version (replace "stream_version":1 with "stream_version":2)
  let alpha_text = @async_fs.read_file(
    "\{bad_store}/changes/alpha/events.jsonl",
  ).text()
  let gap_text = alpha_text.replace(
    old="\"stream_version\":1",
    new="\"stream_version\":2",
  )
  @async_fs.write_file("\{bad_store}/changes/alpha/events.jsonl", gap_text)
  let gap_res = run_factory_args([
    "factory", "brief", "alpha", "--repo", repo, "--storage", "local", "--store-path",
    bad_store,
  ])
  assert_true(gap_res.exit_code() is Failure)
  assert_true(gap_res.stderr()[0].contains("noncontiguous stream_version"))

  // S2CR-9: Executable reference-transaction hook fires on ordinary update-ref, stays silent on ledger init!
  if !(current_env_host() is Windows) {
    let sentinel = "\{tmp}/ref-tx.sentinel"
    let hooks_dir = "\{repo}/.exec-hooks"
    @async_fs.mkdir(hooks_dir, recursive=true, allow_exist=true)
    let hook_path = "\{hooks_dir}/reference-transaction"
    @async_fs.write_file(
      hook_path,
      "#!/bin/sh\necho fired >> \"\{sentinel}\"\n",
    )
    assert_eq(
      run_git(["-C", repo, "config", "core.hooksPath", hooks_dir], clean_env).0,
      0,
    )
    let (chmod_code, _, _) = @process.collect_output(
      "chmod",
      ["+x", hook_path],
      inherit_env=false,
      extra_env=clean_env,
    )
    assert_eq(chmod_code, 0)
    // Prove the hook ACTUALLY fires on an ordinary repo ref update
    assert_eq(
      run_git(
        ["-C", repo, "update-ref", "refs/heads/probe-ref", "HEAD"],
        clean_env,
      ).0,
      0,
    )
    assert_true(@async_fs.exists(sentinel))
    @async_fs.remove(sentinel)
    // Now initialize ledger branch and write an event -> hook MUST NOT fire!
    assert_true(
      run_factory_args(["factory", "open", "hook-check", "--repo", repo]).exit_code()
      is Success,
    )
    assert_false(@async_fs.exists(sentinel))
  }
}

///|
async test "host (HAR-1..HAR-9): ignore-proof staging, single-lock recovery, append-only FF, worktree identity, manifest/mode admission, fail-closed policy, hooks emptiness, and ledger-only commit freshness" {
  let tmp = @async_fs.tmpdir(prefix="mc-factory-har")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))
  let clean_env = clean_git_environment()

  // HAR-1: `.git/info/exclude` ignoring `changes/` must NOT stop accepted events from syncing!
  let remote_bare = "\{tmp}/remote.git"
  let clone_a = "\{tmp}/clone-a"
  let clone_b = "\{tmp}/clone-b"
  assert_eq(
    run_git(["init", "--bare", "-b", "main", remote_bare], clean_env).0,
    0,
  )
  init_temp_git_repo(clone_a, clean_env)
  assert_eq(
    run_git(["-C", clone_a, "remote", "add", "origin", remote_bare], clean_env).0,
    0,
  )
  assert_eq(
    run_git(["-C", clone_a, "push", "-u", "origin", "main"], clean_env).0,
    0,
  )
  @async_fs.write_file("\{clone_a}/.git/info/exclude", "changes/\n")
  assert_true(
    run_factory_args(["factory", "open", "sample", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_eq(
    run_git(
      ["clone", "--single-branch", "-b", "main", remote_bare, clone_b],
      clean_env,
    ).0,
    0,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_b]).exit_code()
    is Success,
  )
  let b_brief = run_factory_args([
    "factory", "brief", "sample", "--repo", clone_b, "--json",
  ])
  assert_true(b_brief.stdout()[0].contains("\"change_id\":\"sample\""))

  // HAR-2: Writer running right after an interrupted post-update-ref sync recovers BEFORE appending!
  assert_true(
    run_factory_args([
      "factory", "open-situation", "sample", "--repo", clone_a, "--situation-id",
      "SA", "--kind", "flaky-check", "--summary", "a", "--input-digest", "d1",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "open-situation", "sample", "--repo", clone_b, "--situation-id",
      "SB", "--kind", "external-wait", "--summary", "b", "--input-digest", "d2",
    ]).exit_code()
    is Success,
  )
  let crashed = try {
    ignore(
      sync_factory_ledger_with_hooks(
        clone_b,
        @factory.BranchName("factory-ledger"),
        @factory.BranchName("origin"),
        AnyParsedOwner,
        clean_env,
        {
          ..SyncHooks::none(),
          after_update_ref_before_reset: Some(_ => fail("interrupted")),
        },
      ),
    )
    false
  } catch {
    _ => true
  }
  assert_true(crashed)
  // Now a writer runs in clone_b immediately -> must recover BEFORE appending SC so SA, SB, AND SC all survive!
  assert_true(
    run_factory_args([
      "factory", "open-situation", "sample", "--repo", clone_b, "--situation-id",
      "SC", "--kind", "flaky-check", "--summary", "c", "--input-digest", "d3",
    ]).exit_code()
    is Success,
  )
  let after_write = run_factory_args([
    "factory", "brief", "sample", "--repo", clone_b, "--json",
  ])
  assert_true(after_write.stdout()[0].contains("\"SA\""))
  assert_true(after_write.stdout()[0].contains("\"SB\""))
  assert_true(after_write.stdout()[0].contains("\"SC\""))

  // HAR-3: Descendant commit on remote that drops a committed event MUST be rejected on fast-forward!
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_b]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", clone_a]).exit_code()
    is Success,
  )
  // In clone_a's ledger worktree, craft a descendant commit that drops changes/sample/events.jsonl
  let wt_a = resolve_ledger_worktree_paths(
    clone_a,
    @factory.BranchName("factory-ledger"),
    clean_env,
  )
  let wt_b = resolve_ledger_worktree_paths(
    clone_b,
    @factory.BranchName("factory-ledger"),
    clean_env,
  )
  let (_, b_before_ff, _) = run_ledger_git(
    wt_b,
    ["rev-parse", "HEAD"],
    clean_env,
  )
  assert_eq(
    run_ledger_git(wt_a, ["rm", "-r", "changes/sample"], clean_env).0,
    0,
  )
  assert_eq(
    run_ledger_git(
      wt_a,
      [
        "-c", "user.name=Evil", "-c", "user.email=evil@example.org", "commit", "-m",
        "drop sample",
      ],
      clean_env,
    ).0,
    0,
  )
  assert_eq(
    run_ledger_git(
      wt_a,
      ["push", "origin", "HEAD:refs/heads/factory-ledger"],
      clean_env,
    ).0,
    0,
  )
  let ff_dropped = run_factory_args(["factory", "sync", "--repo", clone_b])
  assert_true(ff_dropped.exit_code() is Failure)
  assert_true(ff_dropped.stderr()[0].contains("drops committed change"))
  let (_, b_after_ff, _) = run_ledger_git(
    wt_b,
    ["rev-parse", "HEAD"],
    clean_env,
  )
  assert_eq(b_before_ff, b_after_ff)

  // HAR-5: Remote commit with incompatible PerStream manifest.json is rejected on fresh clone adoption!
  let bad_remote = "\{tmp}/bad-remote.git"
  let bad_a = "\{tmp}/bad-a"
  let bad_b = "\{tmp}/bad-b"
  assert_eq(
    run_git(["init", "--bare", "-b", "main", bad_remote], clean_env).0,
    0,
  )
  init_temp_git_repo(bad_a, clean_env)
  assert_eq(
    run_git(["-C", bad_a, "remote", "add", "origin", bad_remote], clean_env).0,
    0,
  )
  assert_eq(
    run_git(["-C", bad_a, "push", "-u", "origin", "main"], clean_env).0,
    0,
  )
  assert_true(
    run_factory_args(["factory", "open", "sample", "--repo", bad_a]).exit_code()
    is Success,
  )
  let bad_wt = resolve_ledger_worktree_paths(
    bad_a,
    @factory.BranchName("factory-ledger"),
    clean_env,
  )
  @async_fs.write_file(
    "\{bad_wt.worktree_dir()}/changes/sample/manifest.json",
    "{\"format_version\":1,\"layout\":\"per_stream\"}\n",
  )
  // Local pre-publish validation refuses to push incompatible manifest.json!
  let bad_pub = run_factory_args(["factory", "sync", "--repo", bad_a])
  assert_true(bad_pub.exit_code() is Failure)
  assert_true(bad_pub.stderr()[0].contains("incompatible store metadata"))
  // Simulate a malicious or legacy remote pushing that commit directly via raw Git,
  // and verify fresh-clone adoption on bad_b still rejects it!
  assert_eq(
    run_ledger_git(bad_wt, ["push", "origin", "factory-ledger"], clean_env).0,
    0,
  )
  assert_eq(
    run_git(
      ["clone", "--single-branch", "-b", "main", bad_remote, bad_b],
      clean_env,
    ).0,
    0,
  )
  let bad_adopt = run_factory_args(["factory", "sync", "--repo", bad_b])
  assert_true(bad_adopt.exit_code() is Failure)
  assert_true(bad_adopt.stderr()[0].contains("incompatible store metadata"))

  // HAR-8: Both `./ledger` and `ledger` stay Fresh AND ledger-only commits preserve Fresh!
  let d_repo = "\{tmp}/digest-repo"
  init_temp_git_repo(d_repo, clean_env)
  assert_true(
    run_factory_args([
      "factory", "open", "ch-dot", "--repo", d_repo, "--storage", "in-tree", "--store-path",
      "./ledger", "--require-check", "lint",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "record-evidence", "ch-dot", "--repo", d_repo, "--storage", "in-tree",
      "--store-path", "./ledger", "--evidence-id", "ev-1", "--check", "lint", "--kind",
      "structural", "--revision", "r1", "--outcome", "passed",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "brief", "ch-dot", "--repo", d_repo, "--storage", "in-tree", "--store-path",
      "./ledger", "--json",
    ]).stdout()[0].contains("Fresh"),
  )
  // Commit ONLY ledger files -> evidence MUST STILL be Fresh!
  assert_eq(run_git(["-C", d_repo, "add", "ledger"], clean_env).0, 0)
  assert_eq(
    run_git(
      ["-C", d_repo, "commit", "-m", "chore: commit ledger only"],
      clean_env,
    ).0,
    0,
  )
  assert_true(
    run_factory_args([
      "factory", "brief", "ch-dot", "--repo", d_repo, "--storage", "in-tree", "--store-path",
      "ledger", "--json",
    ]).stdout()[0].contains("Fresh"),
  )
  // Editing a source file outside ledger turns it Stale!
  @async_fs.write_file("\{d_repo}/README.md", "changed\n")
  assert_true(
    run_factory_args([
      "factory", "brief", "ch-dot", "--repo", d_repo, "--storage", "in-tree", "--store-path",
      "ledger", "--json",
    ]).stdout()[0].contains("Stale"),
  )

  // HAR-4, HAR-6, HAR-7, HAR-9: mismatched worktree HEAD, non-empty hooks dir, symlinked .config, leftover staging sweep
  let sec_repo = "\{tmp}/sec-repo"
  init_temp_git_repo(sec_repo, clean_env)
  // HAR-6: symlinked .config fails closed!
  let outside_cfg = "\{tmp}/outside-cfg"
  @async_fs.mkdir(outside_cfg, recursive=true, allow_exist=true)
  @async_fs.rmdir("\{sec_repo}/.config", recursive=true)
  @async_fs.symlink("\{sec_repo}/.config", target=outside_cfg)
  let sym_policy = run_factory_args([
    "factory", "health", "--repo", sec_repo, "--storage", "local",
  ])
  assert_true(sym_policy.exit_code() is Failure)
  assert_true(sym_policy.stderr()[0].contains("symlink owner policy"))
  @async_fs.remove("\{sec_repo}/.config")

  // HAR-7: non-empty hooks dir rejected before ledger I/O!
  let sec_wt = resolve_ledger_worktree_paths(
    sec_repo,
    @factory.BranchName("factory-ledger"),
    clean_env,
  )
  @async_fs.write_file("\{sec_wt.hooks_dir()}/rogue-hook", "#!/bin/sh\n")
  let rogue = run_factory_args(["factory", "open", "sample", "--repo", sec_repo])
  assert_true(rogue.exit_code() is Failure)
  assert_true(rogue.stderr()[0].contains("hooks dir"))
  @async_fs.remove("\{sec_wt.hooks_dir()}/rogue-hook")

  // HAR-9 & PR-review P2: stale staging artifacts are swept strictly for the
  // locked branch, preserving active staging artifacts of other --branch ledgers
  // in both directions (including factory-ledger vs factory-ledger-<hash>).
  assert_true(
    run_factory_args(["factory", "open", "sample", "--repo", sec_repo]).exit_code()
    is Success,
  )
  let other_wt = resolve_ledger_worktree_paths(
    sec_repo,
    @factory.BranchName("other-ledger"),
    clean_env,
  )
  let stale_stage = "\{sec_wt.common_dir}/sync-stage.\{sec_wt.branch_suffix}.leftover"
  let stale_idx = "\{sec_wt.common_dir}/sync-index.\{sec_wt.branch_suffix}.leftover"
  let other_active_stage = "\{sec_wt.common_dir}/sync-stage.\{other_wt.branch_suffix}.active"
  let other_active_idx = "\{sec_wt.common_dir}/sync-index.\{other_wt.branch_suffix}.active"
  @async_fs.mkdir(stale_stage, recursive=true, allow_exist=true)
  @async_fs.write_file(stale_idx, "stale")
  @async_fs.mkdir(other_active_stage, recursive=true, allow_exist=true)
  @async_fs.write_file(other_active_idx, "active-other")
  assert_true(
    run_factory_args(["factory", "brief", "sample", "--repo", sec_repo]).exit_code()
    is Success,
  )
  assert_false(@async_fs.exists(stale_stage))
  assert_false(@async_fs.exists(stale_idx))
  assert_true(@async_fs.exists(other_active_stage))
  assert_true(@async_fs.exists(other_active_idx))

  let default_active_stage = "\{sec_wt.common_dir}/sync-stage.\{sec_wt.branch_suffix}.active"
  let default_active_idx = "\{sec_wt.common_dir}/sync-index.\{sec_wt.branch_suffix}.active"
  @async_fs.mkdir(default_active_stage, recursive=true, allow_exist=true)
  @async_fs.write_file(default_active_idx, "active-default")
  assert_true(
    run_factory_args([
      "factory", "open", "sample-other", "--repo", sec_repo, "--branch", "other-ledger",
    ]).exit_code()
    is Success,
  )
  assert_false(@async_fs.exists(other_active_stage))
  assert_false(@async_fs.exists(other_active_idx))
  assert_true(@async_fs.exists(default_active_stage))
  assert_true(@async_fs.exists(default_active_idx))

  // HAR-4: mismatched worktree HEAD (detached or wrong branch) rejected without touching product ref!
  assert_eq(run_ledger_git(sec_wt, ["checkout", "--detach"], clean_env).0, 0)
  let mismatched = run_factory_args([
    "factory", "brief", "sample", "--repo", sec_repo,
  ])
  assert_true(mismatched.exit_code() is Failure)
  assert_true(mismatched.stderr()[0].contains("ledger checkout mismatch"))
}

///|
async test "PR-review P2: sync validates local streams before first publish and push-ahead" {
  let clean_env = clean_git_environment()
  let tmp = @async_fs.tmpdir(prefix="mc-factory-local-validate")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))

  // Case 1: first publish (remote branch absent) rejects corrupt local events.jsonl
  let origin1 = "\{tmp}/origin1.git"
  let repo1 = "\{tmp}/repo1"
  @async_fs.mkdir(origin1, recursive=true, allow_exist=true)
  assert_eq(run_git(["-C", origin1, "init", "--bare"], clean_env).0, 0)
  init_temp_git_repo(repo1, clean_env)
  assert_eq(
    run_git(["-C", repo1, "remote", "add", "origin", origin1], clean_env).0,
    0,
  )
  assert_true(
    run_factory_args(["factory", "open", "corrupt-first", "--repo", repo1]).exit_code()
    is Success,
  )
  let wt1 = resolve_ledger_worktree_paths(
    repo1,
    @factory.BranchName("factory-ledger"),
    clean_env,
  )
  @async_fs.write_file(
    "\{wt1.worktree_dir()}/changes/corrupt-first/events.jsonl",
    "{not valid jsonl\n",
  )
  let pub_fail = run_factory_args(["factory", "sync", "--repo", repo1])
  assert_true(pub_fail.exit_code() is Failure)
  assert_true(pub_fail.stderr()[0].contains("local change 'corrupt-first'"))
  let (ls1_code, ls1_out, _) = run_git(
    ["-C", repo1, "ls-remote", "--heads", "origin", "factory-ledger"],
    clean_env,
  )
  assert_eq(ls1_code, 0)
  assert_eq(ls1_out.trim().to_owned(), "")

  // Case 2: push-ahead (remote_anc == 0) rejects unauthorized owner grant under policy
  let origin2 = "\{tmp}/origin2.git"
  let repo2 = "\{tmp}/repo2"
  @async_fs.mkdir(origin2, recursive=true, allow_exist=true)
  assert_eq(run_git(["-C", origin2, "init", "--bare"], clean_env).0, 0)
  init_temp_git_repo(repo2, clean_env)
  assert_eq(
    run_git(["-C", repo2, "remote", "add", "origin", origin2], clean_env).0,
    0,
  )
  assert_true(
    run_factory_args(["factory", "open", "policy-ahead", "--repo", repo2]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args(["factory", "sync", "--repo", repo2]).exit_code()
    is Success,
  )
  let (before_code, before_out, _) = run_git(
    ["-C", origin2, "rev-parse", "refs/heads/factory-ledger"],
    clean_env,
  )
  assert_eq(before_code, 0)
  let remote_sha_before = before_out.trim().to_owned()

  // Record an owner grant while no allowlist is configured, then add a strict
  // allowlist that excludes `intruder` before syncing.
  assert_true(
    run_factory_args([
      "factory", "authorize-review", "policy-ahead", "--kind", "code", "--scope",
      "s1", "--authorized-by", "intruder", "--reason", "self-granted", "--repo",
      repo2,
    ]).exit_code()
    is Success,
  )
  @async_fs.mkdir("\{repo2}/.config", recursive=true, allow_exist=true)
  @async_fs.write_file(
    "\{repo2}/.config/factory-owners.json",
    "{\"owners\":[\"damian\"]}\n",
  )
  let push_fail = run_factory_args(["factory", "sync", "--repo", repo2])
  assert_true(push_fail.exit_code() is Failure)
  assert_true(push_fail.stderr()[0].contains("local change 'policy-ahead'"))
  assert_true(push_fail.stderr()[0].contains("UnauthorizedOwner"))
  let (after_code, after_out, _) = run_git(
    ["-C", origin2, "rev-parse", "refs/heads/factory-ledger"],
    clean_env,
  )
  assert_eq(after_code, 0)
  assert_eq(after_out.trim().to_owned(), remote_sha_before)
}

///|
async test "host: finding exception lifecycle, deterministic --now replay, default clock output, and permanent invalidation" {
  let tmp = @async_fs.tmpdir(prefix="mc-factory-exceptions")
  defer @host.remove_tree(@extension.RepositoryPath(tmp))
  let clean_env = clean_git_environment()
  let repo = "\{tmp}/repo"
  init_temp_git_repo(repo, clean_env)
  let store = "\{repo}/.dev/factory"

  assert_true(
    run_factory_args([
      "factory", "open", "exc-demo", "--repo", repo, "--storage", "local", "--store-path",
      store, "--require-check", "test:wasm",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "record-review", "exc-demo", "--repo", repo, "--storage", "local",
      "--store-path", store, "--review-id", "rev-1", "--kind", "code", "--scope",
      "stage-1", "--revision", "abc1234", "--reviewer", "codex", "--finding", "{\"finding_id\":\"F1\",\"severity\":\"Blocker\",\"required_evidence\":\"Structural\",\"expected_check\":\"test:wasm\",\"closure_condition\":\"wasm passes\",\"summary\":\"deferred check\"}",
    ]).exit_code()
    is Success,
  )
  assert_true(
    run_factory_args([
      "factory", "record-evidence", "exc-demo", "--repo", repo, "--storage", "local",
      "--store-path", store, "--evidence-id", "ev-1", "--check", "test:wasm", "--kind",
      "structural", "--revision", "abc1234", "--outcome", "passed",
    ]).exit_code()
    is Success,
  )

  // Self-approved exception is rejected with ExceptionRequiresIndependentApprover
  let self_ex = run_factory_args([
    "factory", "record-exception", "exc-demo", "--repo", repo, "--storage", "local",
    "--store-path", store, "--exception-id", "ex-self", "--finding-id", "F1", "--scope",
    "pkgs/okf/reviews", "--rationale", "self", "--evidence", "issue#184", "--authorized-by",
    "ada", "--author", "ada", "--check", "test:wasm", "--recorded-at", "1000", "--expires-at",
    "5000",
  ])
  assert_true(self_ex.exit_code() is Failure)
  assert_true(
    self_ex.stderr()[0].contains("ExceptionRequiresIndependentApprover"),
  )

  // Independently approved exception (inherits live Git digest when --input-digest is omitted)
  let ok_ex = run_factory_args([
    "factory", "record-exception", "exc-demo", "--repo", repo, "--storage", "local",
    "--store-path", store, "--exception-id", "ex-1", "--finding-id", "F1", "--scope",
    "pkgs/okf/reviews", "--rationale", "deferred to follow-up", "--evidence", "issue#184#comment-1",
    "--authorized-by", "damian", "--author", "ada", "--check", "test:wasm", "--recorded-at",
    "1000", "--expires-at", "5000",
  ])
  assert_true(ok_ex.exit_code() is Success)

  // Replay at --now 4000: Active exception waives blocker -> Ready
  let active_brief = run_factory_args([
    "factory", "brief", "exc-demo", "--repo", repo, "--storage", "local", "--store-path",
    store, "--now", "4000", "--json",
  ])
  assert_true(active_brief.exit_code() is Success)
  assert_true(active_brief.stdout()[0].contains("\"evaluated_at_ms\":4000"))
  assert_true(active_brief.stdout()[0].contains("\"status\":\"Active\""))
  assert_true(active_brief.stdout()[0].contains("\"readiness\":\"Ready\""))

  // Replay at --now 5000: Expired exception preserved in history and blocks landing
  let expired_brief = run_factory_args([
    "factory", "brief", "exc-demo", "--repo", repo, "--storage", "local", "--store-path",
    store, "--now", "5000", "--json",
  ])
  assert_true(expired_brief.exit_code() is Success)
  assert_true(expired_brief.stdout()[0].contains("\"evaluated_at_ms\":5000"))
  assert_true(
    expired_brief.stdout()[0].contains("\"Expired\":{\"expired_at_ms\":5000}"),
  )
  assert_true(
    expired_brief.stdout()[0].contains("expired exception ex-1 for F1"),
  )

  let expired_summary = run_factory_args([
    "factory", "summary", "exc-demo", "--repo", repo, "--storage", "local", "--store-path",
    store, "--now", "5000",
  ])
  assert_true(expired_summary.exit_code() is Success)
  assert_true(
    expired_summary.stdout()[0].contains("**Evaluated at:** `5000` ms"),
  )
  assert_true(expired_summary.stdout()[0].contains("EXPIRED(at=5000)"))
  assert_true(expired_summary.stdout()[0].contains("`ex-1` for `F1`"))

  // Default host UTC clock without --now prints evaluated_at_ms explicitly
  let default_clock_brief = run_factory_args([
    "factory", "brief", "exc-demo", "--repo", repo, "--storage", "local", "--store-path",
    store,
  ])
  assert_true(default_clock_brief.exit_code() is Success)
  assert_true(default_clock_brief.stdout()[0].contains("Evaluated at: "))

  // Explicit invalidation is permanent even when replayed at --now 4000 with original inputs
  let inv_ok = run_factory_args([
    "factory", "invalidate-exception", "exc-demo", "--repo", repo, "--storage", "local",
    "--store-path", store, "--exception-id", "ex-1", "--reason", "revoked", "--by",
    "damian", "--note", "superseded by fix", "--at", "4500",
  ])
  assert_true(inv_ok.exit_code() is Success)
  let revoked_brief = run_factory_args([
    "factory", "brief", "exc-demo", "--repo", repo, "--storage", "local", "--store-path",
    store, "--now", "4000", "--json",
  ])
  assert_true(revoked_brief.exit_code() is Success)
  assert_true(revoked_brief.stdout()[0].contains("\"Revoked\""))
  assert_true(revoked_brief.stdout()[0].contains("Blocked"))
}
