// End-to-end Mission Control MoonBit consumer trial (Campaign #184 Task 10.1 /
// Wave 7 Task 4.1):
// 1. Locked standards install from a Maven JAR without executing scripts
// 2. Offline repeat install + check after deleting the source JAR
// 3. Shared + local dictionary lookup (ReadOnly shared + ReadWrite local, 0 ambiguities)
// 4. DRY assessment on real Mission Control code (`kb_live.mbt` / `components.mbt`)
//    verifying exact 80/92 confidence and 90/100 score, plus a separate unchanged
//    historical-debt snapshot verifying exact 100/100 score with 0 debit
// 5. Server `read_workspace_decision` + independent approval via `submit_review_response`
//    + real CLI `@command.execute(["decision", "evaluate"|"replay", ...])` parity
// 6. Failed-update rollback leaving prior locked standards state intact

///|
priv struct TrialLauncher {}

///|
impl @command.Launcher for TrialLauncher with fn start(
  _self,
  _instance,
  _port,
  late~,
) {
  let _ = late
  raise @command.LaunchFailure::Refused("unused in stdin replay")
}

///|
impl @command.Launcher for TrialLauncher with fn start_desktop(
  _self,
  _instance,
  folder~,
  late~,
) {
  let _ = (folder, late)
  raise @command.LaunchFailure::Refused("unused in stdin replay")
}

///|
impl @command.Launcher for TrialLauncher with fn running(_self, _instance) {
  []
}

///|
impl @command.Launcher for TrialLauncher with fn link(
  _self,
  _server,
  _surface,
  _project,
) {
  raise @command.LaunchFailure::Refused("unused in stdin replay")
}

///|
impl @command.Launcher for TrialLauncher with fn code(_self, _server, _surface) {
  raise @command.LaunchFailure::Refused("unused in stdin replay")
}

///|
impl @command.Launcher for TrialLauncher with fn call(
  _self,
  _server,
  _method,
  _payload,
) {
  raise @command.LaunchFailure::Refused("unused in stdin replay")
}

///|
impl @command.Launcher for TrialLauncher with fn post_tool_json(
  _self,
  _server,
  _path,
  _body,
) {
  raise @command.LaunchFailure::Refused("unused in stdin replay")
}

///|
impl @command.Launcher for TrialLauncher with fn post_hosted_tool_json(
  _self,
  server_url~,
  token~,
  path~,
  body~,
) {
  let _ = (server_url, token, path, body)
  raise @command.LaunchFailure::Refused("unused in stdin replay")
}

///|
impl @command.Launcher for TrialLauncher with fn stream_agent_session(
  _self,
  _server,
  session_id~,
  after~,
  turn_id~,
  on_event~,
) {
  let _ = (session_id, after, turn_id, on_event)
  raise @command.LaunchFailure::Refused("unused in stdin replay")
}

///|
impl @command.Launcher for TrialLauncher with fn probe_agent_providers(
  _self,
  _cfg,
) {
  []
}

///|
impl @command.Launcher for TrialLauncher with fn stop(_self, _instance) {
  raise @command.LaunchFailure::Refused("unused in stdin replay")
}

///|
impl @command.Launcher for TrialLauncher with fn serve(
  _self,
  _instance,
  _port,
  ready~,
  permit~,
  extension_host~,
) {
  let _ = (ready, permit, extension_host)
  raise @command.LaunchFailure::Refused("unused in stdin replay")
}

///|
impl @command.Launcher for TrialLauncher with fn open_browser(_self, _url) {
  Opened
}

///|
impl @command.Launcher for TrialLauncher with fn copy_to_clipboard(_self, _text) {
  Copied
}

///|
fn trial_cli_host(working_dir : String, stdin_text : String) -> @command.Host {
  let store = @memory.MemoryStore()
  {
    store,
    config_files: @settings.StoreFiles(store),
    working_dir,
    env_vars: {},
    platform: None,
    read_stdin: fn() { stdin_text },
    read_stdin_line: None,
    clock: @okf.FixedClock(@okf.Instant::of_millis(1_734_000_000_000L)),
    launcher: TrialLauncher::{ },
    desktop_app: (_, _) => {
      raise @desktop.ProviderError::Failed("unused in stdin replay")
    },
    log: (_, work) => (work(@logging.null_logger()), NoSteps),
    real_folder: fn(f) noraise { f },
    real_folder_strict: fn(f) noraise { Some(f) },
    write: fn(_) noraise { () },
    stderr_is_terminal: false,
    extension_host: None,
    workspace_files: @command.MemoryFiles::new(),
    repo_setup: @command.NoopRepoSetupHost::{ },
  }
}

///|
fn cli_stdout_lines(outcome : @command.Outcome) -> Array[String] {
  let out : Array[String] = []
  for line in outcome.lines {
    if line is Stdout(text) {
      out.push(text)
    }
  }
  out
}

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
        #|@prefix gov: <https://moonrockz.github.io/standards/governance#> .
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
        c.iri == "https://moonrockz.github.io/standards/governance#reviewer" &&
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
          "https://moonrockz.github.io/standards/governance#reviewer",
        )
      }),
    )

    // 4. Verify separate unchanged-historical-debt snapshot scores exactly 100/100 (0 debit).
    let debt_only = match
      @core.assess_dry_snapshot_text(
        @sample.moonbit_trial_unchanged_debt_only_snapshot_json(),
      ) {
      Ok(d) => d
      Err(e) => fail("unchanged debt snapshot failed: \{e}")
    }
    assert_eq(debt_only.change_score, Some(100))
    assert_eq(debt_only.findings.length(), 1)
    assert_eq(debt_only.findings[0].debit, 0)
    assert_eq(debt_only.findings[0].status, "unchanged")
    assert_true(debt_only.advisory_only)

    // 5. Configure OpenSpec change, real MoonBit DRY snapshot (`kb_live.mbt` /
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

    // 6. Server decision evaluation BEFORE approval:
    //    Exact 80/92 confidence and 90/100 score (unchanged `old_labels.mbt` adds 0 debit),
    //    yet `allow == false` because Accountable review approval is pending!
    let (server, ws_ref) = ensure_registered(ws)
    let before = server.call(@app.read_workspace_decision, ws_ref)
    assert_true(before.configured_dry)
    assert_true(before.configured_reviews)
    assert_eq(before.problems, [])
    guard before.dry_report is Some(dry) else { fail("expected dry_report") }
    assert_true(dry.advisory_only)
    assert_true(dry.score_complete)
    assert_eq(dry.change_score, Some(90))
    assert_eq(dry.findings.length(), 1)
    assert_eq(dry.findings[0].match_confidence, 80)
    assert_eq(dry.findings[0].reuse_confidence, 92)
    assert_eq(dry.findings[0].debit, 10)
    assert_eq(
      dry.findings[0].candidate_site.file,
      "apps/web/knowledge/kb_live.mbt",
    )
    assert_eq(dry.findings[0].candidate_site.name, "kb_bundle_kind_label")
    assert_eq(dry.findings[0].target_site.file, "apps/web/ui/components.mbt")
    assert_eq(dry.findings[0].target_site.name, "bundle_kind_label")

    assert_false(before.workspace_replay.allow)
    assert_false(before.workspace_replay.reviews_summary.approvals_complete)
    assert_true(
      before.workspace_replay.blocking_reasons
      .iter()
      .any(r => r.contains("Accountable") && r.contains("rev-trial-1")),
    )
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

    // Re-evaluate via server AFTER approval AND compare directly with the real
    // CLI `decision evaluate --stdin` + `decision replay` execution path!
    let after = server.call(@app.read_workspace_decision, ws_ref)
    assert_true(after.workspace_replay.allow)
    assert_true(after.workspace_replay.reviews_summary.approvals_complete)

    let cli_eval = @command.execute(
      ["decision", "evaluate", "--stdin", "--format", "jsonl"],
      trial_cli_host(
        ws.root.to_string(),
        after.workspace_replay.canonical_input_json,
      ),
    )
    assert_eq(cli_eval.exit, @command.ExitCode::success())
    let cli_eval_lines = cli_stdout_lines(cli_eval)
    assert_eq(cli_eval_lines.length(), 1)
    guard @output.Line::parse(cli_eval_lines[0]).record()
      is DecisionReplay(cli_rec) else {
      fail("expected decision.replay from CLI evaluate")
    }
    assert_eq(
      cli_rec.evidence.input_digest,
      after.workspace_replay.input_digest,
    )
    assert_eq(
      cli_rec.evidence.policy_digest,
      after.workspace_replay.policy_digest,
    )
    assert_eq(cli_rec.evidence.allow, after.workspace_replay.allow)
    assert_eq(cli_rec.evidence.advisory_only_dry, true)
    assert_eq(cli_rec.verification, Verified)

    let cli_replay = @command.execute(
      ["decision", "replay", "--format", "jsonl"],
      trial_cli_host(ws.root.to_string(), cli_eval_lines[0]),
    )
    assert_eq(cli_replay.exit, @command.ExitCode::success())
    guard @output.Line::parse(cli_stdout_lines(cli_replay)[0]).record()
      is DecisionReplay(replayed_rec) else {
      fail("expected decision.replay from CLI replay")
    }
    assert_eq(replayed_rec.verification, Verified)
    assert_eq(
      replayed_rec.evidence.input_digest,
      after.workspace_replay.input_digest,
    )

    // 7. Failed-update rollback: corrupt replacement JAR triggers SHA-256 mismatch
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
