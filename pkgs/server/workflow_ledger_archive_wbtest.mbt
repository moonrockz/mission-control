// Server whitebox tests for `add-workflow-ledger` Group 5 Tasks 5.1 & 5.2:
// explicit completion, retention holds, digest-bound verified archiving,
// retained source verification, genuine trial-rebuild verification, tampering &
// mid-compaction interruption safety, double-compaction refusal, missing-detail
// reporting (`NotRequested` vs `Available` vs `DetailUnavailable`), restoration,
// late-correction overlay, symlink path containment, and report equivalence
// after removing the local SQLite index (`Scenario: Lost cache`). Runs on both
// native and wasm.

///|
async fn setup_archive_test_project(
  root_dir : String,
  app : App,
  dir_name : String,
  retention_toml : String?,
) -> (@app.ProjectId, String) {
  let proj_dir = below(root_dir, dir_name)
  @fs.mkdir(proj_dir, recursive=true, allow_exist=true)
  if retention_toml is Some(toml) {
    @fs.write_file(
      below(proj_dir, "mission-control.toml"),
      toml,
      create_mode=CreateOrTruncate,
    )
  }
  let added = app.add_project({ path: proj_dir, title: None, caption: None, })
  let proj_id = added.project.id
  let disc_id = @app.WireDiscoveryId("offline-search")
  let eff_id = @app.WireEffortId("camp-search")
  let pr_ref : @app.WirePullRequestRef = {
    project: proj_id,
    forge: @app.WireForgeHost("github.com"),
    repository: @app.WireRepositorySlug("acme/search"),
    number: @app.WirePullRequestNumber(12),
  }
  let run_ref : @app.WireLiveRunRef = {
    project: proj_id,
    run_id: @app.LiveRunId("run-search-1"),
  }
  let _ = app.record_ledger_discovery({
    project: proj_id,
    discovery_id: disc_id,
    title: @app.WireDiscoveryTitle("Offline Search"),
    producer: @app.WireProducerRef("researcher:maya"),
    source_ref: @app.WireSourceRef("notes/offline-search.md"),
    rationale: @app.WireRationale("Field engineers need offline search"),
  })
  let _ = app.register_ledger_effort({
    project: proj_id,
    effort_id: eff_id,
    effort_kind: Campaign,
    title: @app.WireDiscoveryTitle("Offline Search Campaign"),
    producer: @app.WireProducerRef("pm:alex"),
    source: @app.WireSourceAuthorityId("mission-control"),
    source_revision: @app.WireSourceRevision("sha-1"),
    effective_at: None,
    rationale: @app.WireRationale("Deliver offline search"),
  })
  let _ = app.add_ledger_link({
    project: proj_id,
    link_id: @app.WireLinkId("link-pr"),
    from_ref: Effort(project=proj_id, effort_id=eff_id, effort_kind=Campaign),
    to_ref: PullRequest(
      project=proj_id,
      forge=pr_ref.forge,
      repository=pr_ref.repository,
      number=pr_ref.number,
    ),
    relation: ProducesArtifact,
    producer: @app.WireProducerRef("ci:github"),
    source: @app.WireSourceAuthorityId("github.com"),
    source_revision: @app.WireSourceRevision("sha-2"),
    effective_at: None,
    rationale: @app.WireRationale("Campaign produced PR #12"),
  })
  let _ = app.add_ledger_link({
    project: proj_id,
    link_id: @app.WireLinkId("link-run"),
    from_ref: LiveRun(project=proj_id, run_id=run_ref.run_id),
    to_ref: Effort(project=proj_id, effort_id=eff_id, effort_kind=Campaign),
    relation: ExecutesFor,
    producer: @app.WireProducerRef("runner:local"),
    source: @app.WireSourceAuthorityId("mission-control"),
    source_revision: @app.WireSourceRevision("sha-3"),
    effective_at: None,
    rationale: @app.WireRationale("Run executed for campaign"),
  })
  let _ = app.record_ledger_observation({
    project: proj_id,
    observation: PullRequestStateObserved(
      pr=pr_ref,
      state=Merged,
      authoritative=true,
    ),
    producer: @app.WireProducerRef("forge:github"),
    source: @app.WireSourceAuthorityId("github.com"),
    source_revision: @app.WireSourceRevision("sha-4"),
    effective_at: None,
    rationale: @app.WireRationale("PR #12 merged"),
  })
  let _ = app.record_ledger_observation({
    project: proj_id,
    observation: RunOutcomeObserved(run=run_ref, outcome=Succeeded),
    producer: @app.WireProducerRef("runner:local"),
    source: @app.WireSourceAuthorityId("mission-control"),
    source_revision: @app.WireSourceRevision("sha-5"),
    effective_at: None,
    rationale: @app.WireRationale("Run succeeded"),
  })
  (proj_id, proj_dir)
}

///|
async test "archive 5.1 & 5.2: end-to-end complete, hold, verify archive, compact, double-compact refusal, lost-cache rebuild equivalence, restore, and late correction overlay" {
  with_place(place => {
    @async.with_task_group(reads => {
      let opts = place.options()
      let folder = opts.folder
      @fs.mkdir(folder.path().to_string(), recursive=true, allow_exist=true)
      let clock_ms : Ref[Int64] = Ref(1_765_900_000_000L)
      let app = App(
        folder,
        @contracts.version(),
        @core.ProjectList::empty(),
        states=place.machine.states,
        machine=RealMachine::RealMachine(reads) as &Machine,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => {
          clock_ms.val += 1000L
          @app.UnixMillis(clock_ms.val) catch {
            _ => abort("valid test clock")
          }
        },
      )
      let retention_toml =
        #|[workflow_ledger.retention]
        #|allow_archive = true
        #|allow_local_compaction = true
        #|allow_withdrawn_without_delivery = true
        #|min_completed_age_ms = 0
        #|scopes = ["private", "published"]
        #|detail_classes = ["summary-only", "local-attempt-detail"]
        #|
      let (proj_id, _proj_dir) = setup_archive_test_project(
        place.folder,
        app,
        "archive-full-proj",
        Some(retention_toml),
      )
      let eff_sub : @app.WireRetentionSubject = Effort(
        effort_id=@app.WireEffortId("camp-search"),
      )

      // 1. Capture pre-archive reports (also warms SQLite index on native).
      guard app.query_ledger_handoffs_report({
          project: proj_id,
          workspace: None,
          scope: Private,
          discovery_id: None,
        })
        is Ready(report=pre_handoffs) else {
        fail("expected pre_handoffs")
      }
      guard app.query_ledger_progress_report({
          project: proj_id,
          workspace: None,
          scope: Private,
          effort_id: None,
        })
        is Ready(report=pre_progress) else {
        fail("expected pre_progress")
      }
      guard app.query_ledger_outcomes_report({
          project: proj_id,
          workspace: None,
          scope: Private,
          release: None,
          effort_id: None,
        })
        is Ready(report=pre_outcomes) else {
        fail("expected pre_outcomes")
      }
      guard app.query_ledger_history_report({
          project: proj_id,
          workspace: None,
          scope: Private,
          discovery_id: None,
          effort_id: None,
        })
        is Ready(report=pre_history) else {
        fail("expected pre_history")
      }

      // 2. Record explicit completion + place hold -> preview MUST be blocked by ActiveHold.
      let comp_res = app.record_ledger_completion({
        project: proj_id,
        subject: eff_sub,
        disposition: Delivered,
        producer: @app.WireProducerRef("pm:alex"),
        rationale: @app.WireRationale("Delivered offline search"),
      })
      let hold_id = @app.WireRetentionHoldId("hold-audit")
      let place_res = app.manage_ledger_retention_hold({
        project: proj_id,
        action: Place,
        hold_id,
        subject: eff_sub,
        producer: @app.WireProducerRef("legal:pat"),
        rationale: @app.WireRationale("Audit freeze"),
      })
      guard app.preview_ledger_retention({
          project: proj_id,
          workspace: None,
          scope: Private,
          detail_class: LocalAttemptDetail,
          subject: Some(eff_sub),
        })
        is Ready(preview=blocked_prev) else {
        fail("expected blocked preview")
      }
      guard blocked_prev.candidates[0].eligibility is Blocked(blockers~) else {
        fail("expected hold to block archiving")
      }

      // 3. Release hold -> preview is Eligible; seal archive with retained snapshot!
      let rel_res = app.manage_ledger_retention_hold({
        project: proj_id,
        action: Release,
        hold_id,
        subject: eff_sub,
        producer: @app.WireProducerRef("legal:pat"),
        rationale: @app.WireRationale("Audit cleared"),
      })
      guard app.preview_ledger_retention({
          project: proj_id,
          workspace: None,
          scope: Private,
          detail_class: LocalAttemptDetail,
          subject: Some(eff_sub),
        })
        is Ready(preview=ok_prev) else {
        fail("expected eligible preview")
      }
      let preview_digest = ok_prev.candidates[0].preview_digest
      let stale_confirm = app.confirm_ledger_archive({
        project: proj_id,
        workspace: None,
        scope: Private,
        subject: eff_sub,
        expected_digest: @app.WirePreviewDigest("sha256:" + "0".repeat(64)),
        retain_snapshot: true,
      })
      guard app.confirm_ledger_archive({
          project: proj_id,
          workspace: None,
          scope: Private,
          subject: eff_sub,
          expected_digest: preview_digest,
          retain_snapshot: true,
        })
        is Archived(summary=archived_summary) else {
        fail("expected archive confirmation to succeed")
      }
      let archive_id = archived_summary.archive_id
      let orig_summary_digest = archived_summary.summary_digest

      // Show with include_attempts=false returns NotRequested; include_attempts=true returns Available.
      guard app.show_ledger_archive_detail({
          project: proj_id,
          archive_id: Some(archive_id),
          subject: None,
          include_attempts: false,
        })
        is Ready(archives=no_att_list) else {
        fail("expected archive detail without attempts")
      }
      guard app.show_ledger_archive_detail({
          project: proj_id,
          archive_id: Some(archive_id),
          subject: None,
          include_attempts: true,
        })
        is Ready(archives=pre_compact_list) else {
        fail("expected pre-compact archive detail")
      }
      guard pre_compact_list[0].detail_availability is Available(attempts~) else {
        fail("expected Available attempts before compaction")
      }

      // 4. Preview compaction and compact local detail (and verify double-compact refuses!).
      guard app.preview_ledger_retention({
          project: proj_id,
          workspace: None,
          scope: Private,
          detail_class: LocalAttemptDetail,
          subject: Some(eff_sub),
        })
        is Ready(preview=compact_prev) else {
        fail("expected compaction preview")
      }
      let compact_digest = compact_prev.candidates[0].preview_digest
      guard app.compact_ledger_detail({
          project: proj_id,
          workspace: None,
          scope: Private,
          archive_id,
          detail_class: LocalAttemptDetail,
          expected_digest: compact_digest,
        })
        is Compacted(report=compact_report) else {
        fail("expected local compaction to succeed")
      }
      let double_compact = app.compact_ledger_detail({
        project: proj_id,
        workspace: None,
        scope: Private,
        archive_id,
        detail_class: LocalAttemptDetail,
        expected_digest: compact_digest,
      })

      // 5. Missing detail after compaction: summary returned + DetailUnavailable!
      guard app.show_ledger_archive_detail({
          project: proj_id,
          archive_id: Some(archive_id),
          subject: None,
          include_attempts: true,
        })
        is Ready(archives=post_compact_list) else {
        fail("expected post-compact archive detail")
      }
      let post_compact_detail = post_compact_list[0]

      // 6. Scenario: Lost cache — delete SQLite index file (if present on native)
      //    and verify all 4 reports match pre-archive reports EXACTLY on rebuild!
      let index_file = below(
        below(
          below(below(folder.path().to_string(), "workflow-ledger"), "projects"),
          @workflow_ledger.project_store_dir_name(proj_id),
        ),
        "reports_index.sqlite",
      )
      if @fs.exists(index_file) {
        @fs.remove(index_file)
      }
      guard app.query_ledger_handoffs_report({
          project: proj_id,
          workspace: None,
          scope: Private,
          discovery_id: None,
        })
        is Ready(report=post_handoffs) else {
        fail("expected post_handoffs")
      }
      guard app.query_ledger_progress_report({
          project: proj_id,
          workspace: None,
          scope: Private,
          effort_id: None,
        })
        is Ready(report=post_progress) else {
        fail("expected post_progress")
      }
      guard app.query_ledger_outcomes_report({
          project: proj_id,
          workspace: None,
          scope: Private,
          release: None,
          effort_id: None,
        })
        is Ready(report=post_outcomes) else {
        fail("expected post_outcomes")
      }
      guard app.query_ledger_history_report({
          project: proj_id,
          workspace: None,
          scope: Private,
          discovery_id: None,
          effort_id: None,
        })
        is Ready(report=post_history) else {
        fail("expected post_history")
      }

      // 7. Restore local attempt detail from verified retained snapshot!
      guard app.restore_ledger_detail({
          project: proj_id,
          workspace: None,
          archive_id,
        })
        is Restored(restoration~) else {
        fail("expected restoration to succeed")
      }
      guard app.show_ledger_archive_detail({
          project: proj_id,
          archive_id: Some(archive_id),
          subject: None,
          include_attempts: true,
        })
        is Ready(archives=restored_list) else {
        fail("expected restored detail")
      }
      guard restored_list[0].detail_availability is Available(attempts=rest_att) else {
        fail("expected Available attempts after restoration")
      }

      // 8. Late correction leaves sealed summary digest immutable and overlays ONCE!
      let target_fid = archived_summary.decision_fact_ids[0]
      let corr_res = app.correct_ledger_fact({
        project: proj_id,
        corrects_fact: target_fid,
        resolution: Superseded,
        producer: @app.WireProducerRef("auditor:lee"),
        source: @app.WireSourceAuthorityId("audit"),
        source_revision: @app.WireSourceRevision("sha-late-1"),
        effective_at: None,
        rationale: @app.WireRationale("Post-archive audit note"),
      })
      guard app.show_ledger_archive_detail({
          project: proj_id,
          archive_id: Some(archive_id),
          subject: None,
          include_attempts: false,
        })
        is Ready(archives=late_list) else {
        fail("expected archive detail with late correction")
      }

      @expect.expect_all(s => {
        s.expect(comp_res is Recorded(..)).to_be_true()
        s.expect(place_res is Recorded(..)).to_be_true()
        s.expect(blockers.iter().any(b => b is ActiveHold(..))).to_be_true()
        s.expect(rel_res is Recorded(..)).to_be_true()
        s.expect(ok_prev.candidates[0].eligibility is Eligible(..)).to_be_true()
        s
        .expect(stale_confirm is Refused(code=SelectionDigestMismatch, ..))
        .to_be_true()
        s
        .expect(archived_summary.stage)
        .to_equal(@app.WireRetentionStage::Archived)
        s.expect(archived_summary.distinct_pull_requests.length()).to_equal(1)
        s.expect(archived_summary.distinct_runs.length()).to_equal(1)
        s.expect(archived_summary.retained_sources.length()).to_equal(1)
        s
        .expect(no_att_list[0].detail_availability is NotRequested)
        .to_be_true()
        s.expect(attempts.length()).to_equal(1)
        s
        .expect(compact_prev.candidates[0].compaction.is_eligible())
        .to_be_true()
        s.expect(compact_report.remote_storage_reclaimed).to_be_false()
        s.expect(compact_report.trial_rebuild_verified).to_be_true()
        s.expect(compact_report.local_detail_removed.is_empty()).to_be_false()
        s
        .expect(double_compact is Refused(code=RetentionBlocked, ..))
        .to_be_true()
        s
        .expect(post_compact_detail.summary.stage)
        .to_equal(@app.WireRetentionStage::LocallyCompacted)
        s
        .expect(post_compact_detail.summary.summary_digest)
        .to_equal(orig_summary_digest)
        s
        .expect(
          post_compact_detail.detail_availability is DetailUnavailable(..),
        )
        .to_be_true()
        s
        .expect(post_handoffs.ready_backlog)
        .to_equal(pre_handoffs.ready_backlog)
        s.expect(post_handoffs.handed_off).to_equal(pre_handoffs.handed_off)
        s
        .expect(post_handoffs.freshness.coverage)
        .to_equal(pre_handoffs.freshness.coverage)
        s.expect(post_progress.efforts).to_equal(pre_progress.efforts)
        s.expect(post_outcomes.releases).to_equal(pre_outcomes.releases)
        s.expect(post_outcomes.efforts).to_equal(pre_outcomes.efforts)
        s.expect(post_history.discoveries).to_equal(pre_history.discoveries)
        s.expect(post_history.efforts).to_equal(pre_history.efforts)
        s.expect(post_history.timeline).to_equal(pre_history.timeline)
        s.expect(restoration.restored_attempts_count).to_equal(1)
        s.expect(rest_att.length()).to_equal(1)
        s.expect(corr_res is Ready(..)).to_be_true()
        s
        .expect(late_list[0].summary.summary_digest)
        .to_equal(orig_summary_digest)
        s.expect(late_list[0].late_corrections.length()).to_equal(1)
        s
        .expect(late_list[0].late_corrections[0].corrects_fact)
        .to_equal(target_fid)
      })
    })
  })
}

///|
async test "archive 5.2: compaction refuses tampered retained source, diverged trial rebuild, mid-compaction crash, and blocked preview digest bypass while preserving local detail" {
  with_place(place => {
    @async.with_task_group(reads => {
      let opts = place.options()
      let folder = opts.folder
      @fs.mkdir(folder.path().to_string(), recursive=true, allow_exist=true)
      let clock_ms : Ref[Int64] = Ref(1_765_950_000_000L)
      let app = App(
        folder,
        @contracts.version(),
        @core.ProjectList::empty(),
        states=place.machine.states,
        machine=RealMachine::RealMachine(reads) as &Machine,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => {
          clock_ms.val += 1000L
          @app.UnixMillis(clock_ms.val) catch {
            _ => abort("valid test clock")
          }
        },
      )
      // Start with summary-only policy to verify Blocked LocalAttemptDetail digest
      // CANNOT bypass policy during confirm_ledger_archive!
      let summary_only_toml =
        #|[workflow_ledger.retention]
        #|allow_archive = true
        #|allow_local_compaction = false
        #|scopes = ["private"]
        #|detail_classes = ["summary-only"]
        #|
      let (proj_id, proj_dir) = setup_archive_test_project(
        place.folder,
        app,
        "archive-safety-proj",
        Some(summary_only_toml),
      )
      let eff_sub : @app.WireRetentionSubject = Effort(
        effort_id=@app.WireEffortId("camp-search"),
      )
      let _ = app.record_ledger_completion({
        project: proj_id,
        subject: eff_sub,
        disposition: Delivered,
        producer: @app.WireProducerRef("pm:alex"),
        rationale: @app.WireRationale("Done"),
      })
      guard app.preview_ledger_retention({
          project: proj_id,
          workspace: None,
          scope: Private,
          detail_class: LocalAttemptDetail,
          subject: Some(eff_sub),
        })
        is Ready(preview=blocked_class_prev) else {
        fail("expected blocked class preview")
      }
      let blocked_confirm = app.confirm_ledger_archive({
        project: proj_id,
        workspace: None,
        scope: Private,
        subject: eff_sub,
        expected_digest: blocked_class_prev.candidates[0].preview_digest,
        retain_snapshot: true,
      })

      // Now enable local-attempt-detail ONLY (without summary-only!) to verify
      // confirming a LocalAttemptDetail preview succeeds cleanly.
      let attempt_only_toml =
        #|[workflow_ledger.retention]
        #|allow_archive = true
        #|allow_local_compaction = true
        #|scopes = ["private"]
        #|detail_classes = ["local-attempt-detail"]
        #|
      @fs.write_file(
        below(proj_dir, "mission-control.toml"),
        attempt_only_toml,
        create_mode=CreateOrTruncate,
      )
      guard app.preview_ledger_retention({
          project: proj_id,
          workspace: None,
          scope: Private,
          detail_class: LocalAttemptDetail,
          subject: Some(eff_sub),
        })
        is Ready(preview=p1) else {
        fail("expected preview")
      }
      guard app.confirm_ledger_archive({
          project: proj_id,
          workspace: None,
          scope: Private,
          subject: eff_sub,
          expected_digest: p1.candidates[0].preview_digest,
          retain_snapshot: true,
        })
        is Archived(summary~) else {
        fail("expected archive confirm with local-attempt-detail-only policy")
      }
      let aid = summary.archive_id
      guard app.preview_ledger_retention({
          project: proj_id,
          workspace: None,
          scope: Private,
          detail_class: LocalAttemptDetail,
          subject: Some(eff_sub),
        })
        is Ready(preview=p_comp) else {
        fail("expected compact preview")
      }
      let comp_dig = p_comp.candidates[0].preview_digest

      // A. Trial rebuild divergence hook MUST refuse with TrialRebuildDiverged.
      app.workflow_ledger.tamper_compaction_trial_hook.val = Some(bundle => {
        ..bundle,
        progress: { ..bundle.progress, efforts: [], },
      })
      let div_res = app.compact_ledger_detail({
        project: proj_id,
        workspace: None,
        scope: Private,
        archive_id: aid,
        detail_class: LocalAttemptDetail,
        expected_digest: comp_dig,
      })
      app.workflow_ledger.tamper_compaction_trial_hook.val = None
      guard app.show_ledger_archive_detail({
          project: proj_id,
          archive_id: Some(aid),
          subject: None,
          include_attempts: true,
        })
        is Ready(archives=after_div) else {
        fail("expected detail after divergence refusal")
      }

      // B. Pre-commit interruption hook MUST refuse and leave local detail intact.
      app.workflow_ledger.before_compaction_commit_hook.val = Some(fn() raise WorkflowLedgerStoreError {
        raise LedgerIoError(
          operation="compact",
          reason="simulated crash before compaction commit",
        )
      })
      let crash_res = app.compact_ledger_detail({
        project: proj_id,
        workspace: None,
        scope: Private,
        archive_id: aid,
        detail_class: LocalAttemptDetail,
        expected_digest: comp_dig,
      })
      app.workflow_ledger.before_compaction_commit_hook.val = None
      guard app.show_ledger_archive_detail({
          project: proj_id,
          archive_id: Some(aid),
          subject: None,
          include_attempts: true,
        })
        is Ready(archives=after_crash) else {
        fail("expected detail after crash refusal")
      }

      // C. Tampering with retained snapshot on disk MUST surface RetainedSourceMismatch
      //    in preview AND refuse compaction with UnrecoverableInput while keeping detail intact!
      let _ = app.workflow_ledger.store.val.save_retained_archive_snapshot(
        proj_id,
        aid,
        @utf8.encode("{\"tampered\":true}"),
      )
      guard app.preview_ledger_retention({
          project: proj_id,
          workspace: None,
          scope: Private,
          detail_class: LocalAttemptDetail,
          subject: Some(eff_sub),
        })
        is Ready(preview=tamper_prev) else {
        fail("expected preview after tampering")
      }
      let tamper_res = app.compact_ledger_detail({
        project: proj_id,
        workspace: None,
        scope: Private,
        archive_id: aid,
        detail_class: LocalAttemptDetail,
        expected_digest: comp_dig,
      })
      guard app.show_ledger_archive_detail({
          project: proj_id,
          archive_id: Some(aid),
          subject: None,
          include_attempts: true,
        })
        is Ready(archives=after_tamper) else {
        fail("expected detail after tamper refusal")
      }

      @expect.expect_all(s => {
        s
        .expect(blocked_class_prev.candidates[0].eligibility is Blocked(..))
        .to_be_true()
        s
        .expect(blocked_confirm is Refused(code=RetentionPolicyMissing, ..))
        .to_be_true()
        s.expect(div_res is Refused(code=TrialRebuildDiverged, ..)).to_be_true()
        s.expect(after_div[0].detail_availability is Available(..)).to_be_true()
        s.expect(crash_res is Refused(..)).to_be_true()
        s
        .expect(after_crash[0].detail_availability is Available(..))
        .to_be_true()
        s
        .expect(
          match tamper_prev.candidates[0].compaction {
            Blocked(blockers~) =>
              blockers.iter().any(b => b is RetainedSourceMismatch(..))
            Eligible => false
          },
        )
        .to_be_true()
        s
        .expect(tamper_res is Refused(code=UnrecoverableInput, ..))
        .to_be_true()
        s
        .expect(after_tamper[0].detail_availability is Available(..))
        .to_be_true()
        s
        .expect(after_tamper[0].summary.stage)
        .to_equal(@app.WireRetentionStage::Archived)
      })
    })
  })
}

///|
async test "archive 5.2: symlinked local_detail and retained_archives escaping ledger root are rejected with LedgerStorePathEscapesRoot" {
  with_place(place => {
    let platform = machine_platform()
    let root = @core.FolderPath(place.folder, platform)
    let ledger_dir = root.child("workflow-ledger")
    let outside_dir = root.child("outside-escape-target")
    @fs.mkdir(ledger_dir.to_string(), recursive=true, allow_exist=true)
    @fs.mkdir(outside_dir.to_string(), recursive=true, allow_exist=true)
    let real_probe = os_containment_probe()
    let proj_detail = @app.ProjectId("urn:mc:proj:escape-detail-11223344")
    let proj_retained = @app.ProjectId("urn:mc:proj:escape-retained-11223344")
    let aid = @app.WireArchiveId("arc-escape-1")
    // Case 1: local_detail resolves outside the ledger root.
    let detail_escape_probe : ContainmentProbe = {
      path_exists: async fn(raw : String) -> Bool raise LiveRunStoreError {
        if raw.contains("local_detail") {
          return true
        }
        (real_probe.path_exists)(raw)
      },
      realpath: async fn(raw : String) -> String raise LiveRunStoreError {
        if raw.contains("local_detail") {
          return outside_dir.to_string()
        }
        (real_probe.realpath)(raw)
      },
    }
    let concrete_detail = JsonlWorkflowLedgerStore(ledger_dir~, now=() => {
      @app.UnixMillis(1_765_960_000_000L) catch {
        _ => panic()
      }
    })
    concrete_detail.probe.val = detail_escape_probe
    let detail_store : &WorkflowLedgerStore = concrete_detail
    let write_detail_err : Result[String, WorkflowLedgerStoreError] = Ok(
      detail_store.write_local_attempt_detail(
        proj_detail,
        aid,
        @utf8.encode("{}"),
      ),
    ) catch {
      err => Err(err)
    }
    let remove_detail_err : Result[String?, WorkflowLedgerStoreError] = Ok(
      detail_store.remove_local_attempt_detail(proj_detail, aid),
    ) catch {
      err => Err(err)
    }
    // Case 2: retained_archives resolves outside the ledger root (independent project).
    let retained_escape_probe : ContainmentProbe = {
      path_exists: async fn(raw : String) -> Bool raise LiveRunStoreError {
        if raw.contains("retained_archives") {
          return true
        }
        (real_probe.path_exists)(raw)
      },
      realpath: async fn(raw : String) -> String raise LiveRunStoreError {
        if raw.contains("retained_archives") {
          return outside_dir.to_string()
        }
        (real_probe.realpath)(raw)
      },
    }
    let concrete_retained = JsonlWorkflowLedgerStore(ledger_dir~, now=() => {
      @app.UnixMillis(1_765_960_000_000L) catch {
        _ => panic()
      }
    })
    concrete_retained.probe.val = retained_escape_probe
    let retained_store : &WorkflowLedgerStore = concrete_retained
    let save_snap_err : Result[String, WorkflowLedgerStoreError] = Ok(
      retained_store.save_retained_archive_snapshot(
        proj_retained,
        aid,
        @utf8.encode("{}"),
      ),
    ) catch {
      err => Err(err)
    }
    let read_snap_err : Result[Bytes?, WorkflowLedgerStoreError] = Ok(
      retained_store.read_retained_archive_snapshot(proj_retained, aid),
    ) catch {
      err => Err(err)
    }
    @expect.expect_all(s => {
      s
      .expect(write_detail_err is Err(LedgerStorePathEscapesRoot(..)))
      .to_be_true()
      s
      .expect(remove_detail_err is Err(LedgerStorePathEscapesRoot(..)))
      .to_be_true()
      s
      .expect(save_snap_err is Err(LedgerStorePathEscapesRoot(..)))
      .to_be_true()
      s
      .expect(read_snap_err is Err(LedgerStorePathEscapesRoot(..)))
      .to_be_true()
    })
  })
}

///|
priv struct InMemoryArchiveGitJournal {
  committed_by_repo : Map[String, Array[@journal.Batch]]
  queued_by_repo : Map[String, Array[@journal.Batch]]
  commit_seq : Ref[Int32]
}

///|
fn InMemoryArchiveGitJournal::committed(
  self : InMemoryArchiveGitJournal,
  repo_dir : @core.FolderPath,
) -> Array[@journal.Batch] {
  let k = repo_dir.to_string()
  match self.committed_by_repo.get(k) {
    Some(xs) => xs
    None => {
      let xs : Array[@journal.Batch] = []
      self.committed_by_repo[k] = xs
      xs
    }
  }
}

///|
fn InMemoryArchiveGitJournal::queued(
  self : InMemoryArchiveGitJournal,
  repo_dir : @core.FolderPath,
) -> Array[@journal.Batch] {
  let k = repo_dir.to_string()
  match self.queued_by_repo.get(k) {
    Some(xs) => xs
    None => {
      let xs : Array[@journal.Batch] = []
      self.queued_by_repo[k] = xs
      xs
    }
  }
}

///|
impl WorkflowLedgerGitJournal for InMemoryArchiveGitJournal with fn adapter_available(
  _self,
) {
  Ok(())
}

///|
impl WorkflowLedgerGitJournal for InMemoryArchiveGitJournal with fn published(
  self,
  repo_dir~,
  branch~,
) {
  ignore(branch)
  let committed = self.committed(repo_dir)
  let history = @journal.History::from_committed(committed[:]) catch {
    err => abort("from_committed: \{journal_core_error_to_wire(err).1}")
  }
  let commit_id : String? = if committed.is_empty() {
    None
  } else {
    let hex = self.commit_seq.val.to_string()
    let pad = "a".repeat(40 - hex.length())
    Some("\{pad}\{hex}")
  }
  {
    commit_id,
    history,
    archive_count: 0,
    archive_bytes: 0,
    largest_archive_bytes: 0,
    archive_ids: [],
  }
}

///|
impl WorkflowLedgerGitJournal for InMemoryArchiveGitJournal with fn pending(
  self,
  repo_dir~,
  branch~,
) {
  ignore(branch)
  ReadOnlyArray::from_array(self.queued(repo_dir).copy())
}

///|
impl WorkflowLedgerGitJournal for InMemoryArchiveGitJournal with fn append(
  self,
  repo_dir~,
  branch~,
  batch~,
) {
  ignore(branch)
  self.queued(repo_dir).push(batch)
  Queued(batch)
}

///|
impl WorkflowLedgerGitJournal for InMemoryArchiveGitJournal with fn sync(
  self,
  repo_dir~,
  branch~,
  attempts~,
  replay~,
) {
  ignore(attempts)
  ignore(replay)
  let committed = self.committed(repo_dir)
  let queued = self.queued(repo_dir)
  for b in queued {
    committed.push(b)
  }
  queued.clear()
  self.commit_seq.val += 1
  let revision = WorkflowLedgerGitJournal::published(self, repo_dir~, branch~)
  { revision, pending: [], outcome: Confirmed, }
}

///|
async test "archive 5.2: Git-backed restoration slices to sealed prefixes and compaction refuses unrecoverable private attempt detail" {
  with_place(place => {
    @async.with_task_group(reads => {
      let opts = place.options()
      let folder = opts.folder
      @fs.mkdir(folder.path().to_string(), recursive=true, allow_exist=true)
      let clock_ms : Ref[Int64] = Ref(1_765_970_000_000L)
      let mock_journal : InMemoryArchiveGitJournal = {
        committed_by_repo: Map([]),
        queued_by_repo: Map([]),
        commit_seq: Ref(0),
      }
      let app = App(
        folder,
        @contracts.version(),
        @core.ProjectList::empty(),
        states=place.machine.states,
        machine=RealMachine::RealMachine(reads) as &Machine,
        workflow_ledger_git_journal=mock_journal as &WorkflowLedgerGitJournal,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => {
          clock_ms.val += 1000L
          @app.UnixMillis(clock_ms.val) catch {
            _ => abort("valid test clock")
          }
        },
      )
      let cfg_toml =
        #|[workflow_ledger]
        #|enabled = true
        #|branch = "workflow-ledger"
        #|
        #|[workflow_ledger.retention]
        #|allow_archive = true
        #|allow_local_compaction = true
        #|allow_withdrawn_without_delivery = true
        #|min_completed_age_ms = 0
        #|scopes = ["private", "published"]
        #|detail_classes = ["summary-only", "local-attempt-detail"]
        #|
      // --- Case A: Git-backed Published archive restores ONLY sealed prefix ---
      let (proj_pub, _dir_pub) = setup_archive_test_project(
        place.folder,
        app,
        "git-prefix-restore-proj",
        Some(cfg_toml),
      )
      let eff_sub : @app.WireRetentionSubject = Effort(
        effort_id=@app.WireEffortId("camp-search"),
      )
      let run_ref : @app.WireLiveRunRef = {
        project: proj_pub,
        run_id: @app.LiveRunId("run-search-1"),
      }
      // Publish initial effort + 1 run outcome observation.
      guard app.preview_ledger_publication({
          project: proj_pub,
          workspace: None,
          selection: AllEligible,
        })
        is Ready(preview=pub_prev_1) else {
        fail("expected initial publication preview")
      }
      guard app.confirm_ledger_publication({
          project: proj_pub,
          workspace: None,
          branch: @app.WireJournalBranchName::default_branch(),
          selection: AllEligible,
          expected_digest: pub_prev_1.selection_digest,
          queue_only: false,
          attempts: None,
        })
        is Ready(..) else {
        fail("expected initial publication to succeed")
      }
      guard app.record_ledger_completion({
          project: proj_pub,
          subject: eff_sub,
          disposition: Delivered,
          producer: @app.WireProducerRef("pm:alex"),
          rationale: @app.WireRationale("Campaign finished"),
        })
        is Recorded(..) else {
        fail("expected completion recorded")
      }
      // Preview and seal Published archive WITHOUT retained snapshot (GitJournal only).
      guard app.preview_ledger_retention({
          project: proj_pub,
          workspace: None,
          scope: Published,
          detail_class: LocalAttemptDetail,
          subject: Some(eff_sub),
        })
        is Ready(preview=ret_prev_pub) else {
        fail("expected published retention preview")
      }
      let pub_cand = ret_prev_pub.candidates[0]
      guard app.confirm_ledger_archive({
          project: proj_pub,
          workspace: None,
          scope: Published,
          subject: eff_sub,
          expected_digest: pub_cand.preview_digest,
          retain_snapshot: false,
        })
        is Archived(summary=pub_summary) else {
        fail("expected Git-backed Published archive to seal")
      }
      // Compact local detail (GitJournal covers the 1 sealed attempt).
      guard app.preview_ledger_retention({
          project: proj_pub,
          workspace: None,
          scope: Published,
          detail_class: LocalAttemptDetail,
          subject: Some(eff_sub),
        })
        is Ready(preview=cmp_prev_pub) else {
        fail("expected compaction preview")
      }
      guard app.compact_ledger_detail({
          project: proj_pub,
          workspace: None,
          scope: Published,
          archive_id: pub_summary.archive_id,
          detail_class: LocalAttemptDetail,
          expected_digest: cmp_prev_pub.candidates[0].preview_digest,
        })
        is Compacted(..) else {
        fail("expected Git-backed compaction to succeed")
      }
      // Publish a SECOND observation on the SAME run AFTER sealing/compacting!
      let _ = app.record_ledger_observation({
        project: proj_pub,
        observation: RunOutcomeObserved(run=run_ref, outcome=Succeeded),
        producer: @app.WireProducerRef("runner:local"),
        source: @app.WireSourceAuthorityId("mission-control"),
        source_revision: @app.WireSourceRevision("sha-post-seal-extra"),
        effective_at: None,
        rationale: @app.WireRationale("Post-seal duplicate run observation"),
      })
      guard app.preview_ledger_publication({
          project: proj_pub,
          workspace: None,
          selection: AllEligible,
        })
        is Ready(preview=pub_prev_2) else {
        fail("expected post-seal publication preview")
      }
      guard app.confirm_ledger_publication({
          project: proj_pub,
          workspace: None,
          branch: @app.WireJournalBranchName::default_branch(),
          selection: AllEligible,
          expected_digest: pub_prev_2.selection_digest,
          queue_only: false,
          attempts: None,
        })
        is Ready(..) else {
        fail("expected post-seal publication to succeed")
      }
      // Restore MUST slice GitJournal to sealed prefix (1 attempt, NOT 2).
      guard app.restore_ledger_detail({
          project: proj_pub,
          workspace: None,
          archive_id: pub_summary.archive_id,
        })
        is Restored(restoration=pub_rest) else {
        fail("expected Git-backed restoration to succeed")
      }
      guard app.show_ledger_archive_detail({
          project: proj_pub,
          archive_id: Some(pub_summary.archive_id),
          subject: None,
          include_attempts: true,
        })
        is Ready(archives=pub_restored_details) else {
        fail("expected restored archive detail")
      }
      let restored_attempts_count = match
        pub_restored_details[0].detail_availability {
        Available(attempts~) => attempts.length()
        _ => -1
      }

      // --- Case B: Private effort with private-only observation refuses compaction without snapshot ---
      let (proj_priv, _dir_priv) = setup_archive_test_project(
        place.folder,
        app,
        "priv-unrecoverable-obs-proj",
        Some(cfg_toml),
      )
      let run_ref_priv : @app.WireLiveRunRef = {
        project: proj_priv,
        run_id: @app.LiveRunId("run-search-1"),
      }
      // Add a private-only observation whose rationale references a local path
      // (excluded by `project_link_event_for_export` so Git never receives it).
      let _ = app.record_ledger_observation({
        project: proj_priv,
        observation: RunOutcomeObserved(run=run_ref_priv, outcome=Succeeded),
        producer: @app.WireProducerRef("runner:local"),
        source: @app.WireSourceAuthorityId("mission-control"),
        source_revision: @app.WireSourceRevision("sha-priv-only"),
        effective_at: None,
        rationale: @app.WireRationale("/Users/alice/private.log"),
      })
      // Publish all shareable facts (excludes the private-path observation).
      guard app.preview_ledger_publication({
          project: proj_priv,
          workspace: None,
          selection: AllEligible,
        })
        is Ready(preview=priv_pub_prev) else {
        fail("expected private-project publication preview")
      }
      guard app.confirm_ledger_publication({
          project: proj_priv,
          workspace: None,
          branch: @app.WireJournalBranchName::default_branch(),
          selection: AllEligible,
          expected_digest: priv_pub_prev.selection_digest,
          queue_only: false,
          attempts: None,
        })
        is Ready(..) else {
        fail("expected shareable prefix published")
      }
      guard app.record_ledger_completion({
          project: proj_priv,
          subject: eff_sub,
          disposition: Delivered,
          producer: @app.WireProducerRef("pm:alex"),
          rationale: @app.WireRationale("Done"),
        })
        is Recorded(..) else {
        fail("expected private completion")
      }
      // Seal Private archive WITHOUT retained snapshot (only GitJournal locator).
      guard app.preview_ledger_retention({
          project: proj_priv,
          workspace: None,
          scope: Private,
          detail_class: LocalAttemptDetail,
          subject: Some(eff_sub),
        })
        is Ready(preview=priv_ret_prev) else {
        fail("expected private retention preview")
      }
      let priv_summary = match
        app.confirm_ledger_archive({
          project: proj_priv,
          workspace: None,
          scope: Private,
          subject: eff_sub,
          expected_digest: priv_ret_prev.candidates[0].preview_digest,
          retain_snapshot: false,
        }) {
        Archived(summary~) => summary
        Refused(code~, reason~) =>
          fail(
            "expected private archive sealed, got \{code.label()}: \{reason}",
          )
      }
      // Attempting to compact local detail MUST refuse with UnrecoverableInput
      // because Git only has 1 attempt while local detail has 2 (private obs).
      guard app.preview_ledger_retention({
          project: proj_priv,
          workspace: None,
          scope: Private,
          detail_class: LocalAttemptDetail,
          subject: Some(eff_sub),
        })
        is Ready(preview=priv_cmp_prev) else {
        fail("expected private compaction preview")
      }
      let unrec_compact = app.compact_ledger_detail({
        project: proj_priv,
        workspace: None,
        scope: Private,
        archive_id: priv_summary.archive_id,
        detail_class: LocalAttemptDetail,
        expected_digest: priv_cmp_prev.candidates[0].preview_digest,
      })
      guard app.show_ledger_archive_detail({
          project: proj_priv,
          archive_id: Some(priv_summary.archive_id),
          subject: None,
          include_attempts: true,
        })
        is Ready(archives=priv_after_refusal) else {
        fail("expected private detail still intact after refusal")
      }
      let intact_priv_attempts = match
        priv_after_refusal[0].detail_availability {
        Available(attempts~) => attempts.length()
        _ => -1
      }
      @expect.expect_all(s => {
        s.expect(pub_rest.restored_attempts_count).to_equal(1)
        s.expect(restored_attempts_count).to_equal(1)
        s
        .expect(unrec_compact is Refused(code=UnrecoverableInput, ..))
        .to_be_true()
        s.expect(intact_priv_attempts).to_equal(2)
      })
    })
  })
}
