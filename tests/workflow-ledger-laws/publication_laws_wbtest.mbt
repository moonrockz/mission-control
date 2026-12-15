// Property-based publication laws for `add-workflow-ledger` Group 3 (`PUB-1`).
// Runs identically across wasm, wasm-gc, js, and native with deterministic seeds.

///|
#derive(Debug)
priv struct CanaryCase {
  seed : Int32
  draft_count : Int32
  ready_count : Int32
  private_path_style : Int32
}

///|
impl @quickcheck.Arbitrary for CanaryCase with fn arbitrary(size, rs) {
  let bound = if size < 1 { 1 } else if size > 4 { 4 } else { size }
  let seed = rs.split().next_positive_int() % 10000
  let draft_count = rs.split().next_positive_int() % bound + 1
  let ready_count = rs.split().next_positive_int() % bound + 1
  let private_path_style = rs.split().next_positive_int() % 6
  { seed, draft_count, ready_count, private_path_style, }
}

///|
impl @shrink.Shrink for CanaryCase with fn shrink(self) {
  let out : Array[CanaryCase] = []
  if self.draft_count > 1 {
    out.push({ ..self, draft_count: self.draft_count - 1, })
  }
  if self.ready_count > 1 {
    out.push({ ..self, ready_count: self.ready_count - 1, })
  }
  out.iter()
}

///|
fn private_canary_path(style : Int32, idx : Int32) -> String {
  match style {
    0 => "/Users/alice/private/canary-\{idx}.md"
    1 => "/tmp/canary-secret-\{idx}.txt"
    2 => "C:\\Users\\alice\\secret-\{idx}.md"
    3 => "file:///private/var/canary-\{idx}.md"
    4 => "~/secrets/canary-\{idx}.md"
    _ => "../outside/canary-\{idx}.md"
  }
}

///|
fn pub_law_project(seed : Int32) -> @app.ProjectId {
  let hex = "01234567"
  let tag = (seed % 9000 + 1000).to_string()
  @app.ProjectId("urn:mc:proj:pub-\{tag}-\{hex}") catch {
    _ => abort("valid law project id")
  }
}

///|
fn pub_law_workspace() -> @app.WorkspaceId {
  @app.WorkspaceId("urn:mc:ws:main-11223344") catch {
    _ => abort("valid law workspace id")
  }
}

///|
fn pub_law_ts(ms : Int64) -> @app.UnixMillis {
  @app.UnixMillis(ms) catch {
    _ => abort("valid law ts")
  }
}

///|
test "law: allowlist publication never leaks draft revisions or private paths and produces contiguous streams" {
  @expect.for_all(
    (c : CanaryCase) => {
      let proj = pub_law_project(c.seed)
      let disc_id = @workflow_ledger.DiscoveryId("disc-\{c.seed}") catch {
        _ => abort("valid disc id")
      }
      let stored : Array[@workflow_ledger.StoredLedgerEvent] = []
      let mut seq = 1L
      let mut rev_num = 1
      let disc_ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
        fact_id=@workflow_ledger.FactId("f-disc-\{c.seed}") catch {
          _ => abort("valid fact")
        },
        project=proj,
        discovery_id=disc_id,
        title=@workflow_ledger.DiscoveryTitle("Canary Discovery") catch {
          _ => abort("valid title")
        },
        producer=@workflow_ledger.ProducerRef("researcher:maya") catch {
          _ => abort("valid producer")
        },
        source_ref=@workflow_ledger.SourceRef("notes/idea.md") catch {
          _ => abort("valid source")
        },
        rationale=@workflow_ledger.Rationale("Approved rationale") catch {
          _ => abort("valid rationale")
        },
        recorded_at=pub_law_ts(1000L),
      )
      stored.push(
        @workflow_ledger.StoredLedgerEvent(
          sequence=seq,
          recorded_at=pub_law_ts(1000L),
          event=disc_ev,
        ) catch {
          _ => abort("valid stored")
        },
      )
      seq += 1L
      // Insert Draft canary revisions.
      for i in 0..<c.draft_count {
        let rev = @workflow_ledger.RevisionNumber(rev_num) catch {
          _ => abort("valid rev")
        }
        let prev : @workflow_ledger.RevisionNumber? = if rev_num == 1 {
          None
        } else {
          Some(
            @workflow_ledger.RevisionNumber(rev_num - 1) catch {
              _ => abort("valid prev")
            },
          )
        }
        let ev = @workflow_ledger.WorkflowLedgerEvent::RevisionRecorded(
          fact_id=@workflow_ledger.FactId("f-draft-\{i}") catch {
            _ => abort("valid fid")
          },
          revision=rev,
          supersedes=prev,
          intent_uri=None,
          source_ref=@workflow_ledger.SourceRef("kb/draft-\{i}.md") catch {
            _ => abort("valid ref")
          },
          source_digest=@workflow_ledger.SourceDigest(
            "fnv1a64:0123456789abcdef:10",
          ) catch {
            _ => abort("valid dig")
          },
          status=Draft,
          producer=@workflow_ledger.ProducerRef("pm:alex") catch {
            _ => abort("valid prod")
          },
          rationale=@workflow_ledger.Rationale("CANARY_DRAFT_\{c.seed}_\{i}") catch {
            _ => abort("valid rat")
          },
          recorded_at=pub_law_ts(2000L + seq),
        )
        stored.push(
          @workflow_ledger.StoredLedgerEvent(
            sequence=seq,
            recorded_at=pub_law_ts(2000L + seq),
            event=ev,
          ) catch {
            _ => abort("valid stored")
          },
        )
        seq += 1L
        rev_num += 1
      }
      // Insert a Ready revision carrying a private local filesystem path canary.
      let priv_path = private_canary_path(c.private_path_style, c.seed)
      let priv_rev = @workflow_ledger.RevisionNumber(rev_num) catch {
        _ => abort("valid rev")
      }
      let priv_prev = Some(
        @workflow_ledger.RevisionNumber(rev_num - 1) catch {
          _ => abort("valid prev")
        },
      )
      stored.push(
        @workflow_ledger.StoredLedgerEvent(
          sequence=seq,
          recorded_at=pub_law_ts(3000L + seq),
          event=RevisionRecorded(
            fact_id=@workflow_ledger.FactId("f-priv-\{c.seed}") catch {
              _ => abort("valid fid")
            },
            revision=priv_rev,
            supersedes=priv_prev,
            intent_uri=None,
            source_ref=@workflow_ledger.SourceRef(priv_path) catch {
              _ => abort("valid ref")
            },
            source_digest=@workflow_ledger.SourceDigest(
              "fnv1a64:0123456789abcdef:11",
            ) catch {
              _ => abort("valid dig")
            },
            status=Ready,
            producer=@workflow_ledger.ProducerRef("pm:alex") catch {
              _ => abort("valid prod")
            },
            rationale=@workflow_ledger.Rationale("CANARY_PRIVPATH_\{c.seed}") catch {
              _ => abort("valid rat")
            },
            recorded_at=pub_law_ts(3000L + seq),
          ),
        ) catch {
          _ => abort("valid stored")
        },
      )
      seq += 1L
      rev_num += 1
      // Insert safe Ready revisions.
      for i in 0..<c.ready_count {
        let rev = @workflow_ledger.RevisionNumber(rev_num) catch {
          _ => abort("valid rev")
        }
        let prev = Some(
          @workflow_ledger.RevisionNumber(rev_num - 1) catch {
            _ => abort("valid prev")
          },
        )
        stored.push(
          @workflow_ledger.StoredLedgerEvent(
            sequence=seq,
            recorded_at=pub_law_ts(4000L + seq),
            event=RevisionRecorded(
              fact_id=@workflow_ledger.FactId("f-ready-\{i}") catch {
                _ => abort("valid fid")
              },
              revision=rev,
              supersedes=prev,
              intent_uri=None,
              source_ref=@workflow_ledger.SourceRef("kb/ready-\{i}.md") catch {
                _ => abort("valid ref")
              },
              source_digest=@workflow_ledger.SourceDigest(
                "fnv1a64:0123456789abcdef:20",
              ) catch {
                _ => abort("valid dig")
              },
              status=Ready,
              producer=@workflow_ledger.ProducerRef("pm:alex") catch {
                _ => abort("valid prod")
              },
              rationale=@workflow_ledger.Rationale("Safe ready rev \{i}") catch {
                _ => abort("valid rat")
              },
              recorded_at=pub_law_ts(4000L + seq),
            ),
          ) catch {
            _ => abort("valid stored")
          },
        )
        seq += 1L
        rev_num += 1
      }
      let empty_hist = @journal.History::from_committed([]) catch {
        _ => abort("empty history")
      }
      let plan = @workflow_ledger.plan_publication(
        project=proj,
        workspace=pub_law_workspace(),
        branch=@workflow_ledger.JournalBranchName::default_branch(),
        selection=AllEligible,
        discoveries=[(disc_id, ReadOnlyArray::from_array(stored))],
        links=[],
        published_history=empty_hist,
        pending_batches=[],
      ) catch {
        _ => abort("plan_publication must succeed")
      }
      let expected_exported = 1 + c.ready_count
      let expected_excluded = c.draft_count + 1
      @expect.expect_all(s => {
        s.expect(plan.batches().length()).to_equal(1)
        s.expect(plan.excluded().length()).to_equal(expected_excluded)
        if !plan.batches().is_empty() {
          let batch = plan.batches()[0]
          s.expect(batch.facts().length()).to_equal(expected_exported)
          for ev in batch.batch().events {
            let txt = @utf8.decode(ev.payload) catch { _ => "" }
            s.expect(txt.contains("CANARY_DRAFT_")).to_be_false()
            s.expect(txt.contains("CANARY_PRIVPATH_")).to_be_false()
            s.expect(txt.contains(priv_path)).to_be_false()
            s.expect(txt.contains("\"kind\"")).to_be_false()
            s.expect(txt.contains("\"type\"")).to_be_false()
            let decoded = @workflow_ledger.decode_shareable_fact_bytes(
              ev.payload,
            ) catch {
              _ => abort("must decode exported bytes")
            }
            s
            .expect(@workflow_ledger.encode_shareable_fact_bytes(decoded))
            .to_equal(ev.payload)
          }
          // Contiguous versions 1..expected_exported with zero gaps.
          let committed = empty_hist.append(batch.batch()) catch {
            _ => abort("append must succeed")
          }
          let expected_ver = @eventing.StreamVersion(
            expected_exported.to_int64(),
          ) catch {
            _ => abort("valid stream version")
          }
          s
          .expect(committed.tail(batch.stream_id()).version)
          .to_equal(Some(expected_ver))
        }
      })
    },
    count=80,
    max_size=4,
    max_shrinks=50,
    seed=3101,
  )
}

///|
test "law: preview digest is deterministic and changes whenever branch or selection changes" {
  @expect.for_all(
    (c : CanaryCase) => {
      let proj = pub_law_project(c.seed)
      let disc_a = @workflow_ledger.DiscoveryId("disc-a-\{c.seed}") catch {
        _ => abort("valid disc")
      }
      let disc_b = @workflow_ledger.DiscoveryId("disc-b-\{c.seed}") catch {
        _ => abort("valid disc")
      }
      let mk_disc = (id : @workflow_ledger.DiscoveryId, fid : String) => {
        let ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
          fact_id=@workflow_ledger.FactId(fid) catch { _ => abort("fid") },
          project=proj,
          discovery_id=id,
          title=@workflow_ledger.DiscoveryTitle("Title") catch {
            _ => abort("title")
          },
          producer=@workflow_ledger.ProducerRef("pm:alex") catch {
            _ => abort("prod")
          },
          source_ref=@workflow_ledger.SourceRef("notes/a.md") catch {
            _ => abort("src")
          },
          rationale=@workflow_ledger.Rationale("Rationale") catch {
            _ => abort("rat")
          },
          recorded_at=pub_law_ts(1000L),
        )
        let st : ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] = [
          @workflow_ledger.StoredLedgerEvent(
            sequence=1L,
            recorded_at=pub_law_ts(1000L),
            event=ev,
          ) catch {
            _ => abort("st")
          },
        ]
        (id, st)
      }
      let discs = [
        mk_disc(disc_a, "fa-\{c.seed}"),
        mk_disc(disc_b, "fb-\{c.seed}"),
      ]
      let empty_hist = @journal.History::from_committed([]) catch {
        _ => abort("empty")
      }
      let branch1 = @workflow_ledger.JournalBranchName("workflow-ledger") catch {
        _ => abort("b1")
      }
      let branch2 = @workflow_ledger.JournalBranchName("team-ledger") catch {
        _ => abort("b2")
      }
      let p1 = @workflow_ledger.plan_publication(
        project=proj,
        workspace=pub_law_workspace(),
        branch=branch1,
        selection=AllEligible,
        discoveries=discs[:],
        links=[],
        published_history=empty_hist,
        pending_batches=[],
      ) catch {
        _ => abort("p1")
      }
      let p1_again = @workflow_ledger.plan_publication(
        project=proj,
        workspace=pub_law_workspace(),
        branch=branch1,
        selection=AllEligible,
        discoveries=discs[:],
        links=[],
        published_history=empty_hist,
        pending_batches=[],
      ) catch {
        _ => abort("p1_again")
      }
      let p_branch2 = @workflow_ledger.plan_publication(
        project=proj,
        workspace=pub_law_workspace(),
        branch=branch2,
        selection=AllEligible,
        discoveries=discs[:],
        links=[],
        published_history=empty_hist,
        pending_batches=[],
      ) catch {
        _ => abort("p_branch2")
      }
      let p_sel_a = @workflow_ledger.plan_publication(
        project=proj,
        workspace=pub_law_workspace(),
        branch=branch1,
        selection=Discoveries([disc_a]),
        discoveries=discs[:],
        links=[],
        published_history=empty_hist,
        pending_batches=[],
      ) catch {
        _ => abort("p_sel_a")
      }
      @expect.expect_all(s => {
        s.expect(p1.selection_digest()).to_equal(p1_again.selection_digest())
        s
        .expect(p1.selection_digest() == p_branch2.selection_digest())
        .to_be_false()
        s
        .expect(p1.selection_digest() == p_sel_a.selection_digest())
        .to_be_false()
      })
    },
    count=60,
    max_size=4,
    max_shrinks=50,
    seed=3102,
  )
}

///|
test "law: export receipt reconciliation is idempotent and yields unique receipts per export_id" {
  @expect.for_all(
    (c : CanaryCase) => {
      let proj = pub_law_project(c.seed)
      let disc_id = @workflow_ledger.DiscoveryId("rec-\{c.seed}") catch {
        _ => abort("disc")
      }
      let sid = @workflow_ledger.published_discovery_stream_id(disc_id)
      let fid = @workflow_ledger.FactId("f-rec-\{c.seed}") catch {
        _ => abort("fid")
      }
      let payload = @workflow_ledger.encode_shareable_fact_bytes(
        DiscoveryPublished(
          fact_id=fid,
          project=proj,
          discovery_id=disc_id,
          title=@workflow_ledger.DiscoveryTitle("Receipt Law") catch {
            _ => abort("title")
          },
          producer=@workflow_ledger.ProducerRef("pm:alex") catch {
            _ => abort("prod")
          },
          source_ref=@workflow_ledger.SourceRef("notes/rec.md") catch {
            _ => abort("src")
          },
          rationale=@workflow_ledger.Rationale("Test idempotent receipt") catch {
            _ => abort("rat")
          },
          recorded_at=pub_law_ts(1000L),
        ),
      )
      let export_id = @workflow_ledger.ExportId("exp-rec-\{c.seed}") catch {
        _ => abort("exp")
      }
      let batch = @journal.Batch(
        export_id.to_batch_id() catch {
          _ => abort("bid")
        },
        sid,
        @journal.Prefix::empty(),
        [
          @journal.Event(
            @workflow_ledger.export_event_id_for_fact(fid),
            payload,
          ),
        ],
      ) catch {
        _ => abort("batch")
      }
      let entry = @workflow_ledger.ExportMappingEntry(
        export_event_id=@workflow_ledger.export_event_id_for_fact(fid).as_string(),
        local_stream=@workflow_ledger.discovery_stream_name(disc_id),
        local_sequence=1L,
        local_fact_id=fid,
      ) catch {
        _ => abort("entry")
      }
      let digest = @workflow_ledger.PreviewDigest("sha256:" + "e".repeat(64)) catch {
        _ => abort("dig")
      }
      let branch = @workflow_ledger.JournalBranchName::default_branch()
      let initial = @workflow_ledger.ExportReceiptRecord(
        export_id~,
        stream_id=sid.as_string(),
        branch~,
        selection_digest=digest,
        entries=[entry],
        state=Queued,
      )
      // Duplicate upserts collapse to one record.
      let deduped = @workflow_ledger.upsert_export_receipts([initial], [initial])
      let published_hist = (@journal.History::from_committed([]) catch {
        _ => abort("empty")
      }).append(batch) catch {
        _ => abort("append")
      }
      let cid = Some(
        @app.WireGitCommitId("a".repeat(40)) catch {
          _ => abort("valid commit id")
        },
      )
      let r1 = @workflow_ledger.reconcile_export_receipts(
        deduped[:],
        branch~,
        published_commit_id=cid,
        published_history=published_hist,
        pending_batches=[],
        conflicts=[],
      )
      let r2 = @workflow_ledger.reconcile_export_receipts(
        r1[:],
        branch~,
        published_commit_id=cid,
        published_history=published_hist,
        pending_batches=[],
        conflicts=[],
      )
      let encoded = @workflow_ledger.encode_export_receipts_json(r2[:])
      let decoded = @workflow_ledger.decode_export_receipts_json(encoded) catch {
        _ => abort("decode receipts must succeed")
      }
      @expect.expect_all(s => {
        s.expect(deduped.length()).to_equal(1)
        s.expect(r1.length()).to_equal(1)
        s.expect(r2).to_equal(r1)
        s.expect(r2[0].state() is Published(commit_id=Some(_), ..)).to_be_true()
        s.expect(decoded).to_equal(r2)
      })
    },
    count=60,
    max_size=4,
    max_shrinks=50,
    seed=3103,
  )
}
