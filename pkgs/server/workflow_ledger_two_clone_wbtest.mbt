// Native two-clone real Git journal integration tests for `add-workflow-ledger`
// Group 3 (Tasks 3.1, 3.2, 3.3):
// - Private canaries (drafts, private paths, and live run prompts/logs/paths)
//   never enter preview or the published Git tree.
// - Changed selection and permission scope mismatches are refused with zero
//   writes.
// - Two isolated clones with a real bare `origin` perform offline edits, first
//   publication, interrupted acknowledgement recovery (unique published receipt),
//   and conflicting same-stream decisions (rejected decision stays out of shared
//   branch while both histories remain recoverable).
// - Factory ledger ref, `main` ref, working trees, and private live run stores
//   remain untouched, and reads never publish.

///|
async fn pub_git(
  dir : @core.FolderPath,
  empty_cfg : @core.FolderPath,
  args : Array[String],
) -> String {
  let extra_env : Map[String, String] = Map([
    ("GIT_CONFIG_NOSYSTEM", "1"),
    ("GIT_ATTR_NOSYSTEM", "1"),
    ("GIT_CONFIG_GLOBAL", empty_cfg.to_string()),
    ("GIT_TERMINAL_PROMPT", "0"),
  ])
  let argv : Array[String] = []
  for setting in @core.isolated_git_settings() {
    argv.push("-c")
    argv.push("\{setting.name}=\{setting.value}")
  }
  for a in args {
    argv.push(a)
  }
  let (code, stdout, stderr) = @process.collect_output(
    "git",
    argv,
    cwd=dir.to_string(),
    extra_env~,
    no_console_window=true,
  )
  guard code == 0 else {
    let joined = args.join(" ")
    fail(
      "git \{joined} in \{dir.to_string()} failed (exit \{code}): \{stderr.text()}",
    )
  }
  stdout.text().trim_end(chars="\r\n").to_owned()
}

///|
async fn pub_git_show_refs(
  dir : @core.FolderPath,
  empty_cfg : @core.FolderPath,
) -> String {
  let extra_env : Map[String, String] = Map([
    ("GIT_CONFIG_NOSYSTEM", "1"),
    ("GIT_ATTR_NOSYSTEM", "1"),
    ("GIT_CONFIG_GLOBAL", empty_cfg.to_string()),
    ("GIT_TERMINAL_PROMPT", "0"),
  ])
  let argv : Array[String] = []
  for setting in @core.isolated_git_settings() {
    argv.push("-c")
    argv.push("\{setting.name}=\{setting.value}")
  }
  argv.push("show-ref")
  let (_, stdout, _) = @process.collect_output(
    "git",
    argv,
    cwd=dir.to_string(),
    extra_env~,
    no_console_window=true,
  )
  stdout.text().trim_end(chars="\r\n").to_owned()
}

///|
async fn seed_bare_origin_with_factory_ledger(
  root : @core.FolderPath,
) -> (
  @core.FolderPath,
  @core.FolderPath,
  @core.FolderPath,
  @core.FolderPath,
  String,
  String,
) {
  let empty_cfg = root.child("empty-gitconfig")
  @fs.write_file(empty_cfg.to_string(), "", create_mode=CreateOrTruncate)
  let origin_dir = root.child("origin.git")
  let seed_dir = root.child("seed")
  let clone_a = root.child("clone-a")
  let clone_b = root.child("clone-b")
  @fs.mkdir(origin_dir.to_string(), recursive=true, allow_exist=true)
  @fs.mkdir(seed_dir.to_string(), recursive=true, allow_exist=true)
  ignore(
    pub_git(origin_dir, empty_cfg, ["init", "--bare", "--initial-branch=main"]),
  )
  ignore(pub_git(seed_dir, empty_cfg, ["init", "--initial-branch=main"]))
  @fs.write_file(
    seed_dir.child("README.md").to_string(),
    "# Offline Search Repo\n",
    create_mode=CreateOrTruncate,
  )
  @fs.write_file(
    seed_dir.child("mission-control.toml").to_string(),
    "[workflow_ledger]\nenabled = true\nbranch = \"workflow-ledger\"\n",
    create_mode=CreateOrTruncate,
  )
  ignore(
    pub_git(seed_dir, empty_cfg, ["add", "README.md", "mission-control.toml"]),
  )
  ignore(pub_git(seed_dir, empty_cfg, ["commit", "-m", "initial commit"]))
  ignore(
    pub_git(seed_dir, empty_cfg, [
      "remote",
      "add",
      "origin",
      origin_dir.to_string(),
    ]),
  )
  ignore(pub_git(seed_dir, empty_cfg, ["push", "-u", "origin", "main"]))
  let main_sha = pub_git(origin_dir, empty_cfg, ["rev-parse", "refs/heads/main"])

  // Seed an independent `factory-ledger` orphan branch on `origin` to prove
  // workflow ledger publication never touches it.
  ignore(
    pub_git(seed_dir, empty_cfg, ["checkout", "--orphan", "factory-ledger"]),
  )
  ignore(pub_git(seed_dir, empty_cfg, ["rm", "-rf", "."]))
  @fs.write_file(
    seed_dir.child("situation.json").to_string(),
    "{\"factory_canary\":\"FACTORY_LEDGER_UNTOUCHED\"}\n",
    create_mode=CreateOrTruncate,
  )
  ignore(pub_git(seed_dir, empty_cfg, ["add", "situation.json"]))
  ignore(pub_git(seed_dir, empty_cfg, ["commit", "-m", "seed factory-ledger"]))
  ignore(pub_git(seed_dir, empty_cfg, ["push", "origin", "factory-ledger"]))
  let factory_sha = pub_git(origin_dir, empty_cfg, [
    "rev-parse", "refs/heads/factory-ledger",
  ])

  // Clone two isolated working repositories from `origin`.
  ignore(
    pub_git(root, empty_cfg, [
      "clone",
      "--branch",
      "main",
      origin_dir.to_string(),
      clone_a.to_string(),
    ]),
  )
  ignore(
    pub_git(root, empty_cfg, [
      "clone",
      "--branch",
      "main",
      origin_dir.to_string(),
      clone_b.to_string(),
    ]),
  )
  (empty_cfg, origin_dir, clone_a, clone_b, main_sha, factory_sha)
}

///|
/// Whitebox fault-injection helper: prepares and pushes pending batches to
/// `origin` without writing local acknowledgement so interrupted-ack recovery
/// can be exercised deterministically without polluting `WorkflowLedgerGitJournal`.
async fn push_without_ack_for_test(
  repo_dir~ : @core.FolderPath,
  branch~ : @workflow_ledger.JournalBranchName,
  replay~ : (@journal.Batch, ReadOnlyArray[@journal.Entry]) -> @journal.Decision,
) -> Bool raise JournalAdapterError {
  let j = open_eventing_git_journal(repo_dir, branch)
  let pub_attempt = j.prepare(replay~) catch {
    err => raise map_eventing_git_error(err)
  }
  let push_res = pub_attempt.push() catch {
    err => raise map_eventing_git_error(err)
  }
  match push_res {
    Sent => true
    NoChange | Unconfirmed => false
  }
}

///|
async fn serve_real_place(
  place : Place,
  run : async (RunningServer) -> Unit,
) -> Unit {
  let started : @aqueue.Queue[RunningServer] = @aqueue.Queue(kind=Unbounded)
  @async.with_task_group(reads => {
    let runtime : ServerRuntime = {
      ..place.machine,
      machine: RealMachine::RealMachine(reads) as &Machine,
    }
    @async.with_task_group(group => {
      let serving = group.spawn(() => {
        serve_with(place.options(), runtime, running => {
          ignore(started.try_put(running) catch { _ => false })
        })
      })
      run(started.get()) catch {
        ServerCallError::Refused(msg) => {
          serving.cancel()
          fail("ServerCallError.Refused: \{msg}")
        }
        err => {
          serving.cancel()
          raise err
        }
      }
      serving.cancel()
    })
  })
}

///|
async test "two isolated clones exercise private canaries, changed selection, interrupted ack, conflicting decisions, and unchanged factory/live-run stores" {
  let platform = machine_platform()
  let git_root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-twoclone-")),
    platform,
  )
  defer remove_tree(git_root)
  let (
    empty_cfg,
    origin_dir,
    clone_a,
    clone_b,
    initial_main_sha,
    initial_factory_sha,
  ) = seed_bare_origin_with_factory_ledger(git_root)

  with_place(place_a => {
    serve_real_place(place_a, async fn(running_a) {
      with_place(place_b => {
        serve_real_place(place_b, async fn(running_b) {
          let proj_a = running_a.call(@app.add_project, {
              path: clone_a.to_string(),
              title: None,
              caption: None,
            }).project.id
          let proj_b = running_b.call(@app.add_project, {
              path: clone_b.to_string(),
              title: None,
              caption: None,
            }).project.id

          // Seed a private live run in Clone A carrying prompt, raw log,
          // private path, and env token canaries to verify ZERO leakage into Git!
          let started_run = running_a.call(@app.start_live_run, {
            project: proj_a,
            run_id: Some(@app.LiveRunId("run-canary-1")),
            binding: @app.LiveRunBinding(
              level=Campaign,
              work_item=@app.WorkItemRef("CANARY_PROMPT_SECRET"),
            ),
            workflow: @app.WireWorkflowName("product-lifecycle-v1"),
            stage: @app.WireStageId("refine"),
            step: None,
            policy: None,
          })
          let run_id = started_run.summary.run_id
          let _ = running_a.call(@app.record_run_step, {
            project: proj_a,
            run_id,
            stage: @app.WireStageId("refine"),
            step: @app.WireStepId("draft-proposal"),
            actor: None,
            available_models: None,
            outcome: Succeeded,
            detail: Some(
              "CANARY_RAW_LOG_SECRET /private/tmp/canary-secret.txt ENV=CANARY_ENV_TOKEN",
            ),
            expected_version: None,
          })
          let live_audit_before = running_a.call(@app.list_run_audit, {
            project: proj_a,
            run_id,
          })

          // Clone A offline edits: discovery + Draft canary + private-path canary + Ready revision + RunOutcome observation.
          let disc_id = @app.WireDiscoveryId("offline-search")
          let _ = running_a.call(@app.record_ledger_discovery, {
            project: proj_a,
            discovery_id: disc_id,
            title: @app.WireDiscoveryTitle("Offline Search"),
            producer: @app.WireProducerRef("researcher:maya"),
            source_ref: @app.WireSourceRef("notes/offline-search.md"),
            rationale: @app.WireRationale("Field engineers lose signal"),
          })
          let _ = running_a.call(@app.record_ledger_revision, {
            project: proj_a,
            workspace: None,
            discovery_id: disc_id,
            source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
            source_digest: Some(
              @app.WireSourceDigest("fnv1a64:0123456789abcdef:10"),
            ),
            intent_uri: None,
            status: Some(Draft),
            producer: @app.WireProducerRef("pm:alex"),
            rationale: @app.WireRationale("CANARY_DRAFT_SECRET do not export"),
          })
          let _ = running_a.call(@app.record_ledger_revision, {
            project: proj_a,
            workspace: None,
            discovery_id: disc_id,
            source_ref: @app.WireSourceRef("/Users/alice/private/canary.md"),
            source_digest: Some(
              @app.WireSourceDigest("fnv1a64:0123456789abcdef:11"),
            ),
            intent_uri: None,
            status: Some(Ready),
            producer: @app.WireProducerRef("pm:alex"),
            rationale: @app.WireRationale("CANARY_PRIVATE_PATH_SECRET"),
          })
          let _ = running_a.call(@app.record_ledger_revision, {
            project: proj_a,
            workspace: None,
            discovery_id: disc_id,
            source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
            source_digest: Some(
              @app.WireSourceDigest("fnv1a64:0123456789abcdef:12"),
            ),
            intent_uri: None,
            status: Some(Ready),
            producer: @app.WireProducerRef("pm:alex"),
            rationale: @app.WireRationale("Approved ready revision"),
          })
          let _ = running_a.call(@app.record_ledger_observation, {
            project: proj_a,
            observation: RunOutcomeObserved(
              run={ project: proj_a, run_id, },
              outcome=Succeeded,
            ),
            producer: @app.WireProducerRef("ci:runner"),
            source: @app.WireSourceAuthorityId("mission-control"),
            source_revision: @app.WireSourceRevision("run-1"),
            effective_at: None,
            rationale: @app.WireRationale("Coarse run outcome only"),
          })

          let _ = running_a.call(@app.record_ledger_observation, {
            project: proj_a,
            observation: PullRequestStateObserved(
              pr={
                project: proj_a,
                forge: @app.WireForgeHost("github.com"),
                repository: @app.WireRepositorySlug("acme/search-lib"),
                number: @app.WirePullRequestNumber(12),
              },
              state=Merged,
              authoritative=true,
            ),
            producer: @app.WireProducerRef("forge:github"),
            source: @app.WireSourceAuthorityId("github.com"),
            source_revision: @app.WireSourceRevision("pr-12-merged"),
            effective_at: None,
            rationale: @app.WireRationale("Authoritative PR merge in Clone A"),
          })

          // 1. Preview on Clone A: verify zero private canaries and verify preview is read-only.
          let refs_before_preview = pub_git_show_refs(clone_a, empty_cfg)
          let preview_1 = match
            running_a.call(@app.preview_ledger_publication, {
              project: proj_a,
              workspace: None,
              selection: AllEligible,
            }) {
            Ready(preview~) => preview
            Refused(code~, reason~) =>
              fail("preview_1 failed: \{code.label()} \{reason}")
          }
          let preview_json = preview_1.to_json().stringify()
          let refs_after_preview = pub_git_show_refs(clone_a, empty_cfg)

          // 2. Permission scope mismatch (wrong branch) MUST refuse with zero writes.
          let wrong_branch_res = running_a.call(
            @app.confirm_ledger_publication,
            {
              project: proj_a,
              workspace: None,
              branch: @app.WireJournalBranchName("other-branch"),
              selection: AllEligible,
              expected_digest: preview_1.selection_digest,
              queue_only: false,
              attempts: None,
            },
          )

          // 3. Mutate local state after preview -> confirming stale digest MUST refuse!
          let _ = running_a.call(@app.record_ledger_revision, {
            project: proj_a,
            workspace: None,
            discovery_id: disc_id,
            source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
            source_digest: Some(
              @app.WireSourceDigest("fnv1a64:0123456789abcdef:13"),
            ),
            intent_uri: None,
            status: Some(Draft),
            producer: @app.WireProducerRef("pm:alex"),
            rationale: @app.WireRationale("CANARY_POST_PREVIEW_DRAFT"),
          })
          let stale_confirm_res = running_a.call(
            @app.confirm_ledger_publication,
            {
              project: proj_a,
              workspace: None,
              branch: @app.WireJournalBranchName::default_branch(),
              selection: AllEligible,
              expected_digest: preview_1.selection_digest,
              queue_only: false,
              attempts: None,
            },
          )
          let refs_after_stale = pub_git_show_refs(clone_a, empty_cfg)

          // 4. Fresh preview + first publication from Clone A -> creates origin/workflow-ledger.
          let preview_2 = match
            running_a.call(@app.preview_ledger_publication, {
              project: proj_a,
              workspace: None,
              selection: AllEligible,
            }) {
            Ready(preview~) => preview
            Refused(code~, reason~) =>
              fail("preview_2 failed: \{code.label()} \{reason}")
          }
          let first_pub = match
            running_a.call(@app.confirm_ledger_publication, {
              project: proj_a,
              workspace: None,
              branch: @app.WireJournalBranchName::default_branch(),
              selection: AllEligible,
              expected_digest: preview_2.selection_digest,
              queue_only: false,
              attempts: None,
            }) {
            Ready(status~) => status
            Refused(code~, reason~) =>
              fail("first_pub failed: \{code.label()} \{reason}")
          }
          let first_commit = match first_pub.published_commit_id {
            Some(c) => c.to_string()
            None => fail("expected published commit id after first publication")
          }
          // Inspect ALL blobs in origin/workflow-ledger tree for zero canary leaks!
          let tree_files = pub_git(origin_dir, empty_cfg, [
            "ls-tree", "-r", "--name-only", "refs/heads/workflow-ledger",
          ])
          let mut leaked_canary = false
          for line in tree_files.split("\n") {
            let name = line.trim().to_owned()
            if name.is_empty() {
              continue
            }
            let blob = pub_git(origin_dir, empty_cfg, [
              "show",
              "refs/heads/workflow-ledger:\{name}",
            ])
            if blob.contains("CANARY_PROMPT_SECRET") ||
              blob.contains("CANARY_RAW_LOG_SECRET") ||
              blob.contains("CANARY_ENV_TOKEN") ||
              blob.contains("CANARY_DRAFT_SECRET") ||
              blob.contains("CANARY_PRIVATE_PATH_SECRET") ||
              blob.contains("CANARY_POST_PREVIEW_DRAFT") ||
              blob.contains("/Users/alice/private") ||
              blob.contains("/private/tmp/canary") {
              leaked_canary = true
            }
          }

          // 5. Interrupted acknowledgement on Clone A's second batch:
          //    Record Ready revision 5 -> preview -> confirm(queue_only=true) ->
          //    push without local acknowledgement -> status is still Pending ->
          //    sync reconciles by export_id -> ONE unique Published receipt!
          let _ = running_a.call(@app.record_ledger_revision, {
            project: proj_a,
            workspace: None,
            discovery_id: disc_id,
            source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
            source_digest: Some(
              @app.WireSourceDigest("fnv1a64:0123456789abcdef:15"),
            ),
            intent_uri: None,
            status: Some(Ready),
            producer: @app.WireProducerRef("pm:alex"),
            rationale: @app.WireRationale("Second published batch"),
          })
          let preview_3 = match
            running_a.call(@app.preview_ledger_publication, {
              project: proj_a,
              workspace: None,
              selection: Discoveries(
                discovery_ids=@app.WireNonEmptyDiscoveryIds([disc_id]),
              ),
            }) {
            Ready(preview~) => preview
            Refused(code~, reason~) =>
              fail("preview_3 failed: \{code.label()} \{reason}")
          }
          let batch2_export_id = preview_3.batches[0].export_id
          let queued_status = match
            running_a.call(@app.confirm_ledger_publication, {
              project: proj_a,
              workspace: None,
              branch: @app.WireJournalBranchName::default_branch(),
              selection: Discoveries(
                discovery_ids=@app.WireNonEmptyDiscoveryIds([disc_id]),
              ),
              expected_digest: preview_3.selection_digest,
              queue_only: true,
              attempts: None,
            }) {
            Ready(status~) => status
            Refused(code~, reason~) =>
              fail("queue_only confirm failed: \{code.label()} \{reason}")
          }
          // Push to origin WITHOUT local acknowledgement (simulated crash/disconnect).
          let native_journal : &WorkflowLedgerGitJournal = NativeEventingGitJournal()
          let pushed_unacked = push_without_ack_for_test(
            repo_dir=clone_a,
            branch=@workflow_ledger.JournalBranchName::default_branch(),
            replay=@workflow_ledger.evaluate_publication_replay,
          )
          let unacked_status = match
            running_a.call(@app.show_ledger_publication_status, {
              project: proj_a,
              workspace: None,
            }) {
            Ready(status~) => status
            Refused(code~, reason~) =>
              fail("unacked status failed: \{code.label()} \{reason}")
          }
          // Now sync -> recovers by export_id with zero duplicate receipts!
          let recovered_status = match
            running_a.call(@app.sync_ledger_publication, {
              project: proj_a,
              workspace: None,
              attempts: None,
            }) {
            Ready(status~) => status
            Refused(code~, reason~) =>
              fail("sync recovery failed: \{code.label()} \{reason}")
          }
          // Re-syncing again is an idempotent no-op with the exact same commit ID.
          let resync_status = match
            running_a.call(@app.sync_ledger_publication, {
              project: proj_a,
              workspace: None,
              attempts: None,
            }) {
            Ready(status~) => status
            Refused(code~, reason~) =>
              fail("resync failed: \{code.label()} \{reason}")
          }
          let mut matching_receipts = 0
          for r in recovered_status.receipts {
            if r.export_id == batch2_export_id && r.state is Published(..) {
              matching_receipts += 1
            }
          }

          // 6. Clone B offline edits (100% through real server RPCs!):
          //    Clone B records its own offline `offline-search` discovery +
          //    incompatible `withdraw` decision on the exact same portable
          //    published stream `wf/d/offline-search`, PLUS an independent
          //    discovery `mobile-cache` (`wf/d/mobile-cache`).
          let mobile_id = @app.WireDiscoveryId("mobile-cache")
          let _ = running_b.call(@app.record_ledger_discovery, {
            project: proj_b,
            discovery_id: mobile_id,
            title: @app.WireDiscoveryTitle("Mobile Cache"),
            producer: @app.WireProducerRef("researcher:sam"),
            source_ref: @app.WireSourceRef("notes/mobile-cache.md"),
            rationale: @app.WireRationale("Independent discovery from Clone B"),
          })
          let _ = running_b.call(@app.record_ledger_discovery, {
            project: proj_b,
            discovery_id: disc_id,
            title: @app.WireDiscoveryTitle("Offline Search"),
            producer: @app.WireProducerRef("pm:bob"),
            source_ref: @app.WireSourceRef("notes/offline-search.md"),
            rationale: @app.WireRationale("Clone B offline copy"),
          })
          let _ = running_b.call(@app.withdraw_ledger_discovery, {
            project: proj_b,
            discovery_id: disc_id,
            producer: @app.WireProducerRef("pm:bob"),
            rationale: @app.WireRationale("CONFLICTING_CLONE_B_WITHDRAWAL"),
          })
          // Also record a cross-clone conflicting PR observation on `wf/links`
          // (`proj_b != proj_a`) to verify portable conflict rejection!
          let _ = running_b.call(@app.record_ledger_observation, {
            project: proj_b,
            observation: PullRequestStateObserved(
              pr={
                project: proj_b,
                forge: @app.WireForgeHost("github.com"),
                repository: @app.WireRepositorySlug("acme/search-lib"),
                number: @app.WirePullRequestNumber(12),
              },
              state=ClosedUnmerged,
              authoritative=false,
            ),
            producer: @app.WireProducerRef("bot:stale"),
            source: @app.WireSourceAuthorityId("github.com"),
            source_revision: @app.WireSourceRevision("pr-12-stale"),
            effective_at: None,
            rationale: @app.WireRationale("CONFLICTING_CLONE_B_PR_STATE"),
          })
          let preview_b = match
            running_b.call(@app.preview_ledger_publication, {
              project: proj_b,
              workspace: None,
              selection: AllEligible,
            }) {
            Ready(preview~) => preview
            Refused(code~, reason~) =>
              fail("preview_b failed: \{code.label()} \{reason}")
          }
          let clone_b_sync = match
            running_b.call(@app.confirm_ledger_publication, {
              project: proj_b,
              workspace: None,
              branch: @app.WireJournalBranchName::default_branch(),
              selection: AllEligible,
              expected_digest: preview_b.selection_digest,
              queue_only: false,
              attempts: None,
            }) {
            Ready(status~) => status
            Refused(code~, reason~) =>
              fail("clone_b confirm failed: \{code.label()} \{reason}")
          }
          // Verify Clone B's rejected withdrawal & conflicting PR claim NEVER entered origin/workflow-ledger!
          let final_tree_files = pub_git(origin_dir, empty_cfg, [
            "ls-tree", "-r", "--name-only", "refs/heads/workflow-ledger",
          ])
          let mut conflict_leaked_to_shared = false
          for line in final_tree_files.split("\n") {
            let name = line.trim().to_owned()
            if name.is_empty() {
              continue
            }
            let blob = pub_git(origin_dir, empty_cfg, [
              "show",
              "refs/heads/workflow-ledger:\{name}",
            ])
            if blob.contains("CONFLICTING_CLONE_B_WITHDRAWAL") ||
              blob.contains("CONFLICTING_CLONE_B_PR_STATE") {
              conflict_leaked_to_shared = true
            }
          }
          // Verify Clone B still retains the conflicted proposals locally (recoverable!),
          // and previewing a new Ready revision on the conflicted stream excludes it
          // as `StreamConflicted` rather than planning an un-appendable batch!
          let clone_b_pending = native_journal.pending(
            repo_dir=clone_b,
            branch=@workflow_ledger.JournalBranchName::default_branch(),
          )
          let _ = running_b.call(@app.record_ledger_observation, {
            project: proj_b,
            observation: RunOutcomeObserved(
              run={ project: proj_b, run_id: @app.LiveRunId("run-blocked-1"), },
              outcome=Succeeded,
            ),
            producer: @app.WireProducerRef("ci:runner"),
            source: @app.WireSourceAuthorityId("mission-control"),
            source_revision: @app.WireSourceRevision("run-blocked-1"),
            effective_at: None,
            rationale: @app.WireRationale(
              "Blocked while links stream is conflicted",
            ),
          })
          let preview_b_conflicted = match
            running_b.call(@app.preview_ledger_publication, {
              project: proj_b,
              workspace: None,
              selection: LinksOnly,
            }) {
            Ready(preview~) => preview
            Refused(code~, reason~) =>
              fail("preview_b_conflicted failed: \{code.label()} \{reason}")
          }
          let clone_b_local_disc = running_b.call(@app.show_ledger_discovery, {
            project: proj_b,
            discovery_id: disc_id,
          })

          // 7. Create a brand-new unpublished discovery on Clone A and verify
          //    per-discovery freshness scoping (offline-search=Published,
          //    local-only-idea=LocalOnly), and that read-only commands leave
          //    ALL Git refs and stores unchanged.
          let local_only_id = @app.WireDiscoveryId("local-only-idea")
          let _ = running_a.call(@app.record_ledger_discovery, {
            project: proj_a,
            discovery_id: local_only_id,
            title: @app.WireDiscoveryTitle("Local Only Idea"),
            producer: @app.WireProducerRef("researcher:maya"),
            source_ref: @app.WireSourceRef("notes/local-only-idea.md"),
            rationale: @app.WireRationale("Never published to workflow-ledger"),
          })
          let origin_refs_before_reads = pub_git_show_refs(
            origin_dir, empty_cfg,
          )
          let clone_a_refs_before_reads = pub_git_show_refs(clone_a, empty_cfg)
          let show_published_a = running_a.call(@app.show_ledger_discovery, {
            project: proj_a,
            discovery_id: disc_id,
          })
          let show_local_only_a = running_a.call(@app.show_ledger_discovery, {
            project: proj_a,
            discovery_id: local_only_id,
          })
          let _ = running_a.call(@app.list_ledger_discoveries, proj_a)
          let _ = running_a.call(@app.show_ledger_links, {
            project: proj_a,
            effort_id: None,
          })
          let _ = running_a.call(@app.show_ledger_publication_status, {
            project: proj_a,
            workspace: None,
          })
          let origin_refs_after_reads = pub_git_show_refs(origin_dir, empty_cfg)
          let clone_a_refs_after_reads = pub_git_show_refs(clone_a, empty_cfg)

          // 8. Verify factory-ledger, main, and live-run store are completely untouched!
          let final_main_sha = pub_git(origin_dir, empty_cfg, [
            "rev-parse", "refs/heads/main",
          ])
          let final_factory_sha = pub_git(origin_dir, empty_cfg, [
            "rev-parse", "refs/heads/factory-ledger",
          ])
          let live_audit_after = running_a.call(@app.list_run_audit, {
            project: proj_a,
            run_id,
          })

          @expect.expect_all(s => {
            s.expect(refs_after_preview).to_equal(refs_before_preview)
            s
            .expect(preview_json.contains("CANARY_PROMPT_SECRET"))
            .to_be_false()
            s
            .expect(preview_json.contains("CANARY_RAW_LOG_SECRET"))
            .to_be_false()
            s.expect(preview_json.contains("CANARY_DRAFT_SECRET")).to_be_false()
            s
            .expect(preview_json.contains("CANARY_PRIVATE_PATH_SECRET"))
            .to_be_false()
            s
            .expect(
              wrong_branch_res is Refused(code=PermissionScopeMismatch, ..),
            )
            .to_be_true()
            s
            .expect(
              stale_confirm_res is Refused(code=SelectionDigestMismatch, ..),
            )
            .to_be_true()
            s.expect(refs_after_stale).to_equal(refs_before_preview)
            s.expect(first_pub.publication_state).to_equal(Published)
            s.expect(first_commit.length() >= 40).to_be_true()
            s.expect(leaked_canary).to_be_false()
            s.expect(queued_status.publication_state).to_equal(Pending)
            s.expect(pushed_unacked).to_be_true()
            s.expect(unacked_status.publication_state).to_equal(Pending)
            s.expect(unacked_status.pending_export_ids.length()).to_equal(1)
            s.expect(recovered_status.publication_state).to_equal(Published)
            s
            .expect(recovered_status.pending_export_ids.is_empty())
            .to_be_true()
            s.expect(matching_receipts).to_equal(1)
            s
            .expect(resync_status.published_commit_id)
            .to_equal(recovered_status.published_commit_id)
            s.expect(clone_b_sync.publication_state).to_equal(Conflict)
            s.expect(clone_b_sync.conflicts.length()).to_equal(2)
            s.expect(clone_b_sync.conflicts[0].reason).to_equal(Incompatible)
            s.expect(clone_b_sync.conflicts[1].reason).to_equal(Incompatible)
            s.expect(conflict_leaked_to_shared).to_be_false()
            s.expect(clone_b_pending.length()).to_equal(2)
            s.expect(preview_b_conflicted.batches.is_empty()).to_be_true()
            s
            .expect(
              preview_b_conflicted.excluded
              .iter()
              .any(ex => ex.reason == StreamConflicted),
            )
            .to_be_true()
            s
            .expect(
              match clone_b_local_disc {
                Ready(detail~) =>
                  detail.lifecycle is Withdrawn(..) &&
                  detail.freshness.publication_state == Conflict
                _ => false
              },
            )
            .to_be_true()
            // Mobile-cache published alongside Clone A's streams (3 total streams:
            // wf/d/offline-search, wf/links, wf/d/mobile-cache).
            s.expect(clone_b_sync.published_stream_count).to_equal(3)
            s
            .expect(
              match show_published_a {
                Ready(detail~) =>
                  detail.freshness.publication_state == Published
                _ => false
              },
            )
            .to_be_true()
            s
            .expect(
              match show_local_only_a {
                Ready(detail~) =>
                  detail.freshness.publication_state == LocalOnly
                _ => false
              },
            )
            .to_be_true()
            s.expect(origin_refs_after_reads).to_equal(origin_refs_before_reads)
            s
            .expect(clone_a_refs_after_reads)
            .to_equal(clone_a_refs_before_reads)
            s.expect(final_main_sha).to_equal(initial_main_sha)
            s.expect(final_factory_sha).to_equal(initial_factory_sha)
            s.expect(live_audit_after).to_equal(live_audit_before)
          })
        })
      })
    })
  })
}
