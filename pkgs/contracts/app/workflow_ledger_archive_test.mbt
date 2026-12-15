// Wire JSON round-trip and invariant tests for workflow ledger retention &
// archive DTOs (`pkgs/contracts/app/workflow_ledger_archive.mbt`).

///|
test "workflow ledger archive unions use constructor-wrapper JSON and enforce wire invariants" {
  let stages : Array[@app.WireRetentionStage] = [
    Active,
    Completed,
    Archived,
    LocallyCompacted,
  ]
  let disps : Array[@app.WireDisposition] = [
    Delivered,
    Withdrawn,
    Deferred,
    Cancelled,
    Superseded,
  ]
  let classes : Array[@app.WireRetentionDetailClass] = [
    SummaryOnly,
    LocalAttemptDetail,
    LocalDetailMirror,
  ]
  let subjects : Array[@app.WireRetentionSubject] = [
    Discovery(discovery_id=@app.WireDiscoveryId("offline-search")),
    Effort(effort_id=@app.WireEffortId("camp-search")),
  ]
  let blockers : Array[@app.WireRetentionBlocker] = [
    NoPolicy(reason="no retention rule configured"),
    NotCompleted(subject="effort:camp-search", reason="still active"),
    OpenChildEffort(
      effort_id=@app.WireEffortId("camp-child"),
      reason="child campaign still open",
    ),
    LinkedIntentInRefinement(
      discovery_id=@app.WireDiscoveryId("offline-search"),
      revision=@app.WireRevisionNumber(4),
      reason="revision 4 still in refinement",
    ),
    UnresolvedEvidence(
      subject="release:v1",
      reason="goal outcome assessment missing",
    ),
    UnresolvedConflict(
      stream="wf/d/offline-search",
      reason="pending conflict unresolved",
    ),
    PendingExport(
      stream="wf/d/offline-search",
      export_id=Some(@app.WireExportId("exp-1")),
      reason="pending export queued",
    ),
    ActiveHold(
      hold_id=@app.WireRetentionHoldId("legal-hold-1"),
      reason="audit hold active",
    ),
    MinimumAgeNotMet(required_age_ms=86_400_000L, actual_age_ms=1000L),
    NoRetainedSource(reason="no verified copy outside eviction set"),
    RetainedSourceMismatch(reason="digest mismatch"),
    TrialRebuildDiverged(report_kind="progress", reason="PR count differed"),
  ]
  let ts = @app.UnixMillis(1_765_700_000_000L)
  let sources : Array[@app.WireRetainedSourceLocator] = [
    GitJournal(
      branch=@app.WireJournalBranchName::default_branch(),
      commit_id=@app.WireGitCommitId("a".repeat(40)),
      stream_id=@app.WireStreamKey("wf/d/offline-search"),
      version=@app.WireStreamPosition(3L),
      digest=@app.WireStreamDigest("b".repeat(64)),
    ),
    RetainedArchiveCopy(
      location=@app.WireSourceRef("retained_archives/arc-1.json"),
      digest=@app.WirePreviewDigest("sha256:" + "c".repeat(64)),
      verified_at=ts,
    ),
  ]
  let bad_archive_id : Result[@app.WireArchiveId, @app.WorkflowLedgerWireError] = Ok(
    @app.WireArchiveId(" bad id"),
  ) catch {
    err => Err(err)
  }
  let bad_hold_id : Result[
    @app.WireRetentionHoldId,
    @app.WorkflowLedgerWireError,
  ] = Ok(@app.WireRetentionHoldId("-bad")) catch { err => Err(err) }
  let bad_remote_reclaimed : Result[@app.WireCompactionScopeReport, Error] = Ok(
    @json.from_json(
      Json::object({
        "project": Json::string("urn:mc:proj:search-11223344"),
        "archive_id": Json::string("arc-1"),
        "subject": Json::object({
          "Discovery": Json::object({
            "discovery_id": Json::string("offline-search"),
          }),
        }),
        "detail_class": Json::string("LocalAttemptDetail"),
        "local_detail_removed": Json::array([]),
        "retained_sources_verified": Json::array([]),
        "trial_rebuild_verified": Json::boolean(true),
        "remote_storage_reclaimed": Json::boolean(true),
        "scope_note": Json::string("invalid"),
        "compacted_at": Json::string("1765700000000"),
      }),
    ),
  ) catch {
    err => Err(err)
  }
  @expect.expect_all(s => {
    for st in stages {
      let dec : @app.WireRetentionStage = @json.from_json(st.to_json())
      s.expect(dec).to_equal(st)
    }
    for d in disps {
      let dec : @app.WireDisposition = @json.from_json(d.to_json())
      s.expect(dec).to_equal(d)
    }
    for c in classes {
      let dec : @app.WireRetentionDetailClass = @json.from_json(c.to_json())
      s.expect(dec).to_equal(c)
    }
    for sub in subjects {
      let j = sub.to_json()
      s.expect(j.stringify().contains("\"kind\"")).to_be_false()
      s.expect(j.stringify().contains("\"type\"")).to_be_false()
      let dec : @app.WireRetentionSubject = @json.from_json(j)
      s.expect(dec).to_equal(sub)
    }
    for b in blockers {
      let j = b.to_json()
      s.expect(j.stringify().contains("\"kind\"")).to_be_false()
      s.expect(j.stringify().contains("\"type\"")).to_be_false()
      let dec : @app.WireRetentionBlocker = @json.from_json(j)
      s.expect(dec).to_equal(b)
    }
    for src in sources {
      let j = src.to_json()
      let dec : @app.WireRetainedSourceLocator = @json.from_json(j)
      s.expect(dec).to_equal(src)
    }
    s.expect(bad_archive_id is Err(InvalidArchiveId(..))).to_be_true()
    s.expect(bad_hold_id is Err(InvalidRetentionHoldId(..))).to_be_true()
    s.expect(bad_remote_reclaimed is Err(_)).to_be_true()
  })
}

///|
test "workflow ledger archive IDs enforce 1..128 bounds and codecs reject bypassed payloads" {
  let ts = @app.UnixMillis(1_765_700_000_000L)
  let ok_a1 = @app.WireArchiveId("a")
  let ok_a128 = @app.WireArchiveId("a".repeat(128))
  let bad_a0 : Result[@app.WireArchiveId, @app.WorkflowLedgerWireError] = Ok(
    @app.WireArchiveId(""),
  ) catch {
    e => Err(e)
  }
  let bad_a129 : Result[@app.WireArchiveId, @app.WorkflowLedgerWireError] = Ok(
    @app.WireArchiveId("a".repeat(129)),
  ) catch {
    e => Err(e)
  }
  let ok_h1 = @app.WireRetentionHoldId("h")
  let ok_h128 = @app.WireRetentionHoldId("h".repeat(128))
  let bad_h0 : Result[@app.WireRetentionHoldId, @app.WorkflowLedgerWireError] = Ok(
    @app.WireRetentionHoldId(""),
  ) catch {
    e => Err(e)
  }
  let bad_h129 : Result[@app.WireRetentionHoldId, @app.WorkflowLedgerWireError] = Ok(
    @app.WireRetentionHoldId("h".repeat(129)),
  ) catch {
    e => Err(e)
  }

  // GitJournal version 0 MUST be rejected.
  let bad_git_v0 : Result[@app.WireRetainedSourceLocator, Error] = Ok(
    @json.from_json(
      Json::object({
        "GitJournal": Json::object({
          "branch": Json::string("workflow-ledger"),
          "commit_id": Json::string("a".repeat(40)),
          "stream_id": Json::string("wf/links"),
          "version": Json::string("0"),
          "digest": Json::string("b".repeat(64)),
        }),
      }),
    ),
  ) catch {
    e => Err(e)
  }

  // WireCompactionScopeReport with trial_rebuild_verified=false or SummaryOnly MUST be rejected.
  let valid_loc = @app.WireRetainedSourceLocator::RetainedArchiveCopy(
    location=@app.WireSourceRef("retained_archives/arc_1.json"),
    digest=@app.WirePreviewDigest("sha256:" + "c".repeat(64)),
    verified_at=ts,
  )
  let bad_comp_trial : Result[@app.WireCompactionScopeReport, Error] = Ok(
    @json.from_json(
      Json::object({
        "project": Json::string("urn:mc:proj:search-11223344"),
        "archive_id": Json::string("arc-1"),
        "subject": Json::object({
          "Effort": Json::object({ "effort_id": Json::string("camp-1") }),
        }),
        "detail_class": Json::string("LocalAttemptDetail"),
        "local_detail_removed": Json::array([
          Json::string("local_detail/x.json"),
        ]),
        "retained_sources_verified": Json::array([valid_loc.to_json()]),
        "trial_rebuild_verified": Json::boolean(false),
        "remote_storage_reclaimed": Json::boolean(false),
        "scope_note": Json::string("note"),
        "compacted_at": ts.to_json(),
      }),
    ),
  ) catch {
    e => Err(e)
  }
  let bad_comp_summary_only : Result[@app.WireCompactionScopeReport, Error] = Ok(
    @json.from_json(
      Json::object({
        "project": Json::string("urn:mc:proj:search-11223344"),
        "archive_id": Json::string("arc-1"),
        "subject": Json::object({
          "Effort": Json::object({ "effort_id": Json::string("camp-1") }),
        }),
        "detail_class": Json::string("SummaryOnly"),
        "local_detail_removed": Json::array([
          Json::string("local_detail/x.json"),
        ]),
        "retained_sources_verified": Json::array([valid_loc.to_json()]),
        "trial_rebuild_verified": Json::boolean(true),
        "remote_storage_reclaimed": Json::boolean(false),
        "scope_note": Json::string("note"),
        "compacted_at": ts.to_json(),
      }),
    ),
  ) catch {
    e => Err(e)
  }

  // WireRetentionHoldView discriminated status round-trips cleanly.
  let hold_active : @app.WireRetentionHoldView = {
    hold_id: ok_h1,
    subject: Effort(effort_id=@app.WireEffortId("camp-1")),
    status: Active,
    producer: @app.WireProducerRef("legal:pat"),
    rationale: @app.WireRationale("Audit"),
    placed_at: ts,
  }
  let hold_released : @app.WireRetentionHoldView = {
    ..hold_active,
    status: Released(
      released_at=ts,
      released_by=@app.WireProducerRef("legal:pat"),
      release_rationale=@app.WireRationale("Cleared"),
    ),
  }
  let hold_a_rt : @app.WireRetentionHoldView = @json.from_json(
    hold_active.to_json(),
  )
  let hold_r_rt : @app.WireRetentionHoldView = @json.from_json(
    hold_released.to_json(),
  )

  // WireArchiveDetailAvailability NotRequested round-trip.
  let not_req : @app.WireArchiveDetailAvailability = NotRequested
  let not_req_rt : @app.WireArchiveDetailAvailability = @json.from_json(
    not_req.to_json(),
  )

  @expect.expect_all(s => {
    s.expect(ok_a1.to_string()).to_equal("a")
    s.expect(ok_a128.to_string().length()).to_equal(128)
    s.expect(bad_a0 is Err(InvalidArchiveId(..))).to_be_true()
    s.expect(bad_a129 is Err(InvalidArchiveId(..))).to_be_true()
    s.expect(ok_h1.to_string()).to_equal("h")
    s.expect(ok_h128.to_string().length()).to_equal(128)
    s.expect(bad_h0 is Err(InvalidRetentionHoldId(..))).to_be_true()
    s.expect(bad_h129 is Err(InvalidRetentionHoldId(..))).to_be_true()
    s.expect(bad_git_v0 is Err(_)).to_be_true()
    s.expect(bad_comp_trial is Err(_)).to_be_true()
    s.expect(bad_comp_summary_only is Err(_)).to_be_true()
    s.expect(hold_a_rt).to_equal(hold_active)
    s.expect(hold_r_rt).to_equal(hold_released)
    s.expect(not_req_rt).to_equal(not_req)
  })
}
