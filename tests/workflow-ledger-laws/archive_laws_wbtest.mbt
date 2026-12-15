// Four-target (`wasm`, `wasm-gc`, `js`, `native`) property-based QuickCheck
// laws for Group 5 workflow ledger retention, verified archive summaries,
// late correction overlays, and local compaction (`add-workflow-ledger` 5.1 & 5.2).

///|
fn arc_law_ts(ms : Int64) -> @app.UnixMillis {
  @app.UnixMillis(1_765_800_000_000L + ms) catch {
    _ => abort("valid archive law timestamp")
  }
}

///|
fn gen_archive_id(dice : Dice) -> @app.WireArchiveId {
  let raw = "arc-" + gen_hex(dice, 12)
  @app.WireArchiveId(raw) catch {
    _ => panic()
  }
}

///|
fn gen_hold_id(dice : Dice) -> @app.WireRetentionHoldId {
  let raw = "hold-" + gen_hex(dice, 8)
  @app.WireRetentionHoldId(raw) catch {
    _ => panic()
  }
}

///|
fn gen_retention_subject(dice : Dice) -> @app.WireRetentionSubject {
  if dice.roll(2) == 0 {
    Discovery(
      discovery_id=@app.WireDiscoveryId("disc-" + gen_hex(dice, 6)) catch {
        _ => panic()
      },
    )
  } else {
    Effort(
      effort_id=@app.WireEffortId("eff-" + gen_hex(dice, 6)) catch {
        _ => panic()
      },
    )
  }
}

///|
fn gen_disposition(dice : Dice) -> @app.WireDisposition {
  let all : ReadOnlyArray[@app.WireDisposition] = [
    Delivered,
    Withdrawn,
    Deferred,
    Cancelled,
    Superseded,
  ]
  dice.pick(all)
}

///|
fn gen_retained_locator(
  dice : Dice,
  ts : @app.UnixMillis,
) -> @app.WireRetainedSourceLocator {
  if dice.roll(2) == 0 {
    RetainedArchiveCopy(
      location=@app.WireSourceRef(
        "retained_archives/arc_" + gen_hex(dice, 16) + ".json",
      ) catch {
        _ => panic()
      },
      digest=@app.WirePreviewDigest("sha256:" + gen_hex(dice, 64)) catch {
        _ => panic()
      },
      verified_at=ts,
    )
  } else {
    GitJournal(
      branch=@app.WireJournalBranchName::default_branch(),
      commit_id=@app.WireGitCommitId(gen_hex(dice, 40)) catch { _ => panic() },
      stream_id=@app.WireStreamKey("wf/links") catch { _ => panic() },
      version=@app.WireStreamPosition((dice.roll(50) + 1).to_int64()) catch {
        _ => panic()
      },
      digest=@app.WireStreamDigest("sha256:" + gen_hex(dice, 64)) catch {
        _ => panic()
      },
    )
  }
}

///|
fn gen_valid_sealed_summary(
  dice : Dice,
  proj : @app.ProjectId,
  subject : @app.WireRetentionSubject,
  scope : @app.WireReportScope,
  ts : @app.UnixMillis,
) -> @app.WireArchiveSummaryRecord {
  let aid = gen_archive_id(dice)
  let disp = gen_disposition(dice)
  let title = @app.WireDiscoveryTitle("Subject " + gen_hex(dice, 6)) catch {
    _ => panic()
  }
  let rationale = @app.WireRationale("Rationale " + gen_hex(dice, 8)) catch {
    _ => panic()
  }
  let loc = gen_retained_locator(dice, ts)
  let fid = @app.WireFactId("f-" + gen_hex(dice, 8)) catch { _ => panic() }
  let seq_pos = @app.WireStreamPosition((dice.roll(20) + 1).to_int64()) catch {
    _ => panic()
  }
  let covered : ReadOnlyArray[@app.WireStreamSourceProgress] = match scope {
    Private =>
      [
        LocalStream(
          stream=@app.WireStreamKey("g_links") catch { _ => panic() },
          sequence=seq_pos,
        ),
      ]
    Published =>
      [
        PublishedStream(
          stream_id=@app.WireStreamKey("wf/links") catch { _ => panic() },
          version=seq_pos,
          digest=@app.WireStreamDigest("sha256:" + gen_hex(dice, 64)) catch {
            _ => panic()
          },
        ),
      ]
  }
  let dig = @workflow_ledger.compute_archive_summary_digest({
    archive_id: aid,
    project: proj,
    subject,
    scope,
    disposition: disp,
    title,
    rationale,
    source_refs: [],
    revision_links: [],
    workflow_digests: [],
    evidence_refs: [],
    decision_fact_ids: [fid],
    distinct_pull_requests: [],
    distinct_runs: [],
    distinct_work_items: [],
    distinct_releases: [],
    outcomes: [],
    missing_evidence: [],
    covered_prefixes: covered,
    projection_schema_version: 1,
    retained_sources: [loc],
  }) catch {
    _ => panic()
  }
  {
    archive_schema_version: 1,
    archive_id: aid,
    project: proj,
    subject,
    scope,
    stage: Archived,
    disposition: disp,
    title,
    rationale,
    source_refs: [],
    revision_links: [],
    workflow_digests: [],
    evidence_refs: [],
    decision_fact_ids: [fid],
    distinct_pull_requests: [],
    distinct_runs: [],
    distinct_work_items: [],
    distinct_releases: [],
    outcomes: [],
    missing_evidence: [],
    distinct_work_count: 0,
    distinct_artifact_count: 0,
    covered_prefixes: covered,
    projection_schema_version: 1,
    retained_sources: [loc],
    summary_digest: dig,
    sealed_at: ts,
  }
}

///|
test "law 5.1: QuickCheck retention event codec round-trips every variant, verifies summary digest determinism, and rejects unsupported versions on all 4 targets" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c ^ 0x51a1)
      let proj = @app.ProjectId("urn:mc:proj:search-" + gen_hex(dice, 8)) catch {
        _ => panic()
      }
      let ts = arc_law_ts((dice.roll(10_000) + 1).to_int64())
      let sub = gen_retention_subject(dice)
      let scope : @app.WireReportScope = if dice.roll(2) == 0 {
        Private
      } else {
        Published
      }
      let fid = @workflow_ledger.FactId("ret-" + gen_hex(dice, 8)) catch {
        _ => panic()
      }
      let prod = @workflow_ledger.ProducerRef("pm:alex") catch { _ => panic() }
      let rat = @workflow_ledger.Rationale("Law check " + gen_hex(dice, 6)) catch {
        _ => panic()
      }
      let ev : @workflow_ledger.LedgerRetentionEvent = match dice.roll(6) {
        0 =>
          CompletionRecorded(
            fact_id=fid,
            subject=sub,
            disposition=gen_disposition(dice),
            producer=prod,
            rationale=rat,
            recorded_at=ts,
          )
        1 =>
          RetentionHoldPlaced(
            fact_id=fid,
            hold_id=gen_hold_id(dice),
            subject=sub,
            producer=prod,
            rationale=rat,
            recorded_at=ts,
          )
        2 =>
          RetentionHoldReleased(
            fact_id=fid,
            hold_id=gen_hold_id(dice),
            subject=sub,
            producer=prod,
            rationale=rat,
            recorded_at=ts,
          )
        3 =>
          WorkArchived(
            fact_id=fid,
            summary=gen_valid_sealed_summary(dice, proj, sub, scope, ts),
          )
        4 => {
          let aid = gen_archive_id(dice)
          let fname = @workflow_ledger.archive_storage_file_name(aid)
          LocalDetailCompacted(
            fact_id=fid,
            archive_id=aid,
            subject=sub,
            detail_class=if dice.roll(2) == 0 {
              LocalAttemptDetail
            } else {
              LocalDetailMirror
            },
            removed_items=["local_detail/\{fname}"],
            verified_sources=[gen_retained_locator(dice, ts)],
            compacted_at=ts,
          )
        }
        _ =>
          LocalDetailRestored(
            fact_id=fid,
            archive_id=gen_archive_id(dice),
            subject=sub,
            restored_attempts_count=dice.roll(10),
            verified_source=gen_retained_locator(dice, ts),
            restored_at=ts,
          )
      }
      let encoded = @workflow_ledger.encode_retention_event(ev)
      let decoded = @workflow_ledger.decode_retention_event(encoded)
      let raw_json = encoded.stringify()
      @expect.expect_all(s => {
        s.expect(decoded, label="retention event round-trip").to_equal(ev)
        s
        .expect(raw_json.contains("\"kind\""), label="no kind tag")
        .to_be_false()
        s
        .expect(raw_json.contains("\"type\""), label="no type tag")
        .to_be_false()
        if ev is WorkArchived(summary~, ..) {
          s
          .expect(
            @workflow_ledger.verify_archive_summary_digest(summary) is Ok(_),
            label="summary digest deterministic",
          )
          .to_be_true()
        }
      })
    },
    count=200,
    max_size=20,
    max_shrinks=100,
    seed=7501,
  )

  let bad_version = Json::object({
    "schema_version": @json.to_json(99),
    "event": Json::object({}),
  })
  let bad_res : Result[
    @workflow_ledger.LedgerRetentionEvent,
    @workflow_ledger.LedgerCodecError,
  ] = Ok(@workflow_ledger.decode_retention_event(bad_version)) catch {
    err => Err(err)
  }
  @expect.expect(bad_res is Err(UnsupportedSchemaVersion(found=99, ..))).to_be_true()
}

///|
test "law 5.2: QuickCheck compaction scope invariant, sealed summary immutability across fold/late-corrections, and collision-free filenames on all 4 targets" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c ^ 0x52b2)
      let proj = @app.ProjectId("urn:mc:proj:search-" + gen_hex(dice, 8)) catch {
        _ => panic()
      }
      let ts = arc_law_ts((dice.roll(10_000) + 1).to_int64())
      let sub = gen_retention_subject(dice)
      let summary = gen_valid_sealed_summary(dice, proj, sub, Private, ts)
      let aid = summary.archive_id
      let fname = @workflow_ledger.archive_storage_file_name(aid)
      let loc = summary.retained_sources[0]

      // Compaction scope report MUST always round-trip and assert remote_storage_reclaimed == false.
      let scope_report = @workflow_ledger.build_compaction_scope_report(
        project=proj,
        archive_id=aid,
        subject=sub,
        detail_class=LocalAttemptDetail,
        local_detail_removed=["local_detail/\{fname}"],
        retained_sources_verified=[loc],
        compacted_at=ts,
      )
      let rt : @app.WireCompactionScopeReport = @json.from_json(
        scope_report.to_json(),
      )

      // Folding WorkArchived twice NEVER overwrites the first sealed summary.
      let mut st = @workflow_ledger.LedgerRetentionState::initial(proj)
      st = st.apply_event(
        1L,
        WorkArchived(
          fact_id=@workflow_ledger.FactId("arc-1") catch { _ => panic() },
          summary~,
        ),
      )
      let tampered_summary : @app.WireArchiveSummaryRecord = {
        ..summary,
        rationale: @app.WireRationale("Mutated rationale") catch {
          _ => panic()
        },
      }
      st = st.apply_event(
        2L,
        WorkArchived(
          fact_id=@workflow_ledger.FactId("arc-2") catch { _ => panic() },
          summary=tampered_summary,
        ),
      )

      // Duplicate post-archive late corrections overlay ONCE and never mutate summary_digest.
      let target_fid = summary.decision_fact_ids[0].to_string()
      let prov = @workflow_ledger.ObservationProvenance(
        producer=@workflow_ledger.ProducerRef("pm:alex") catch { _ => panic() },
        source=@workflow_ledger.SourceAuthorityId("audit") catch {
          _ => panic()
        },
        source_revision=@workflow_ledger.SourceRevision("sha-late") catch {
          _ => panic()
        },
        observed_at=ts,
        rationale=@workflow_ledger.Rationale("Late audit clarification") catch {
          _ => panic()
        },
      )
      let late_seq_base = 50L
      let tail : ReadOnlyArray[@workflow_ledger.StoredLinkEvent] = [
        @workflow_ledger.StoredLinkEvent(
          sequence=late_seq_base,
          recorded_at=ts,
          event=FactCorrected(
            fact_id=@workflow_ledger.FactId("corr-dup") catch { _ => panic() },
            corrects_fact=@workflow_ledger.FactId(target_fid) catch {
              _ => panic()
            },
            resolution=Superseded,
            provenance=prov,
          ),
        ) catch {
          _ => panic()
        },
        @workflow_ledger.StoredLinkEvent(
          sequence=late_seq_base + 1L,
          recorded_at=ts,
          event=FactCorrected(
            fact_id=@workflow_ledger.FactId("corr-dup") catch { _ => panic() },
            corrects_fact=@workflow_ledger.FactId(target_fid) catch {
              _ => panic()
            },
            resolution=Superseded,
            provenance=prov,
          ),
        ) catch {
          _ => panic()
        },
      ]
      let overlays = @workflow_ledger.collect_late_corrections_for_summary(
        summary,
        tail[:],
      )
      let other_aid = gen_archive_id(dice)
      let other_fname = @workflow_ledger.archive_storage_file_name(other_aid)

      @expect.expect_all(s => {
        s.expect(scope_report.remote_storage_reclaimed).to_be_false()
        s.expect(scope_report.trial_rebuild_verified).to_be_true()
        s.expect(rt).to_equal(scope_report)
        s.expect(st.archive_by_id(aid)).to_equal(Some(summary))
        s.expect(overlays.length()).to_equal(1)
        s
        .expect(
          @workflow_ledger.verify_archive_summary_digest(summary) is Ok(_),
        )
        .to_be_true()
        s.expect(fname.has_prefix("arc_")).to_be_true()
        s.expect(fname.has_suffix(".json")).to_be_true()
        if aid != other_aid {
          s.expect(fname != other_fname).to_be_true()
        }
      })
    },
    count=200,
    max_size=20,
    max_shrinks=100,
    seed=7502,
  )
}
