///|
fn apply_all(
  state : @workflow_ledger.WorkflowLedgerState,
  events : ReadOnlyArray[@workflow_ledger.WorkflowLedgerEvent],
  ts : @app.UnixMillis,
) -> @workflow_ledger.WorkflowLedgerState raise {
  let mut cur = state
  let mut seq = state.last_sequence()
  for ev in events {
    seq += 1L
    cur = cur.apply(
      @workflow_ledger.StoredLedgerEvent(sequence=seq, recorded_at=ts, event=ev),
    )
  }
  cur
}

///|
test "smart constructors enforce domain boundaries" {
  let max_id = "a".repeat(64)
  let max_fact = "f".repeat(96)
  let max_producer = "p".repeat(128)
  let max_source_ref = "s".repeat(256)
  let max_evidence = "e".repeat(256)
  let max_gate = "g".repeat(64)
  let max_title = "t".repeat(160)
  let max_rationale = "r".repeat(1024)
  let valid_fnv = "fnv1a64:0123456789abcdef:42"
  let valid_sha = "sha256:" + "0".repeat(64)
  @expect.expect_all(s => {
    s.expect(@workflow_ledger.DiscoveryId(max_id).as_str()).to_equal(max_id)
    s.expect(@workflow_ledger.FactId(max_fact).as_str()).to_equal(max_fact)
    s.expect(@workflow_ledger.RevisionNumber::first().to_int()).to_equal(1)
    s
    .expect(@workflow_ledger.RevisionNumber::first().next().to_int())
    .to_equal(2)
    s
    .expect(@workflow_ledger.ProducerRef(max_producer).as_str())
    .to_equal(max_producer)
    s
    .expect(@workflow_ledger.SourceRef(max_source_ref).as_str())
    .to_equal(max_source_ref)
    s
    .expect(@workflow_ledger.SourceDigest(valid_fnv).as_str())
    .to_equal(valid_fnv)
    s
    .expect(@workflow_ledger.SourceDigest(valid_sha).as_str())
    .to_equal(valid_sha)
    s
    .expect(@workflow_ledger.EvidenceRef(max_evidence).as_str())
    .to_equal(max_evidence)
    s.expect(@workflow_ledger.GateName::ready().as_str()).to_equal("ready")
    s.expect(@workflow_ledger.GateName(max_gate).as_str()).to_equal(max_gate)
    s
    .expect(@workflow_ledger.DiscoveryTitle(max_title).as_str())
    .to_equal(max_title)
    s
    .expect(@workflow_ledger.Rationale(max_rationale).as_str())
    .to_equal(max_rationale)
  })
  let bad_id_empty : Result[
    @workflow_ledger.DiscoveryId,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.DiscoveryId("")) catch { e => Err(e) }
  let bad_id_long : Result[
    @workflow_ledger.DiscoveryId,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.DiscoveryId("a".repeat(65))) catch { e => Err(e) }
  let bad_fact_long : Result[
    @workflow_ledger.FactId,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.FactId("f".repeat(97))) catch { e => Err(e) }
  let bad_rev : Result[
    @workflow_ledger.RevisionNumber,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.RevisionNumber(0)) catch { e => Err(e) }
  let bad_producer : Result[
    @workflow_ledger.ProducerRef,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.ProducerRef("p".repeat(129))) catch { e => Err(e) }
  let bad_source_ref : Result[
    @workflow_ledger.SourceRef,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.SourceRef("s".repeat(257))) catch { e => Err(e) }
  let bad_evidence : Result[
    @workflow_ledger.EvidenceRef,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.EvidenceRef("e".repeat(257))) catch { e => Err(e) }
  let bad_gate_len : Result[
    @workflow_ledger.GateName,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.GateName("g".repeat(65))) catch { e => Err(e) }
  let bad_gate_case : Result[
    @workflow_ledger.GateName,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.GateName("Ready")) catch { e => Err(e) }
  let bad_title : Result[
    @workflow_ledger.DiscoveryTitle,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.DiscoveryTitle("t".repeat(161))) catch { e => Err(e) }
  let bad_rationale_blank : Result[
    @workflow_ledger.Rationale,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.Rationale("   \n  ")) catch { e => Err(e) }
  let bad_rationale_long : Result[
    @workflow_ledger.Rationale,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.Rationale("r".repeat(1025))) catch { e => Err(e) }
  let bad_digest_sha : Result[
    @workflow_ledger.SourceDigest,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.SourceDigest("sha256:" + "A".repeat(64))) catch {
    e => Err(e)
  }
  let bad_digest_fnv : Result[
    @workflow_ledger.SourceDigest,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef")) catch {
    e => Err(e)
  }
  let seq_ts = @app.UnixMillis(1_765_700_000_000L)
  let seq_ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryDeferred(
    fact_id=@workflow_ledger.FactId("f1"),
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Defer"),
    recorded_at=seq_ts,
  )
  let bad_seq : Result[
    @workflow_ledger.StoredLedgerEvent,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(
    @workflow_ledger.StoredLedgerEvent(
      sequence=0L,
      recorded_at=seq_ts,
      event=seq_ev,
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s.expect(bad_id_empty is Err(InvalidDiscoveryId(..))).to_be_true()
    s.expect(bad_id_long is Err(InvalidDiscoveryId(..))).to_be_true()
    s.expect(bad_fact_long is Err(InvalidFactId(..))).to_be_true()
    s.expect(bad_rev is Err(InvalidRevisionNumber(..))).to_be_true()
    s.expect(bad_producer is Err(InvalidProducerRef(..))).to_be_true()
    s.expect(bad_source_ref is Err(InvalidSourceRef(..))).to_be_true()
    s.expect(bad_evidence is Err(InvalidEvidenceRef(..))).to_be_true()
    s.expect(bad_gate_len is Err(InvalidGateName(..))).to_be_true()
    s.expect(bad_gate_case is Err(InvalidGateName(..))).to_be_true()
    s.expect(bad_title is Err(InvalidDiscoveryTitle(..))).to_be_true()
    s.expect(bad_rationale_blank is Err(InvalidRationale(..))).to_be_true()
    s.expect(bad_rationale_long is Err(InvalidRationale(..))).to_be_true()
    s.expect(bad_digest_sha is Err(InvalidSourceDigest(..))).to_be_true()
    s.expect(bad_digest_fnv is Err(InvalidSourceDigest(..))).to_be_true()
    s.expect(bad_seq is Err(InvalidSequence(input=0L, ..))).to_be_true()
  })
}

///|
test "deferred idea retains discovery and deferral rationale without delivery" {
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let t1 = @app.UnixMillis(1_765_700_000_000L)
  let t2 = @app.UnixMillis(1_765_700_060_000L)
  let initial = @workflow_ledger.WorkflowLedgerState::initial()
  let ev1 = match
    @workflow_ledger.decide(
      initial,
      RecordDiscovery(
        fact_id=@workflow_ledger.FactId("fact-1"),
        project~,
        discovery_id=@workflow_ledger.DiscoveryId("offline-search"),
        title=@workflow_ledger.DiscoveryTitle("Offline Search"),
        producer=@workflow_ledger.ProducerRef("researcher:maya"),
        source_ref=@workflow_ledger.SourceRef("notes/offline-search.md"),
        rationale=@workflow_ledger.Rationale(
          "Field engineers lose connectivity underground",
        ),
        recorded_at=t1,
      ),
    ) {
    Ok(evs) => evs
    Err(err) => fail("unexpected refusal: \{err.message()}")
  }
  let s1 = apply_all(initial, ev1, t1)
  let ev2 = match
    @workflow_ledger.decide(
      s1,
      DeferDiscovery(
        fact_id=@workflow_ledger.FactId("fact-2"),
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale(
          "Deferred until storage quota lands",
        ),
        recorded_at=t2,
      ),
    ) {
    Ok(evs) => evs
    Err(err) => fail("unexpected refusal: \{err.message()}")
  }
  let s2 = apply_all(s1, ev2, t2)
  @expect.expect_all(s => {
    s.expect(s2.exists()).to_be_true()
    s.expect(s2.decisions().length()).to_equal(2)
    s.expect(s2.revisions().length()).to_equal(0)
    s.expect(s2.handoffs().length()).to_equal(0)
    s.expect(s2.lifecycle() is Deferred(..)).to_be_true()
  })
}

///|
test "offline search revisions 1-3 handoff succeeds, refusals emit no events, and revision 4 preserves revision 3 handoff" {
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let uri = @intent.PortableIntentUri(
    "mc-intent:urn:mc:product:search/offline-search?path=kb%2Fsearch%2Foffline-search.md",
  )
  let d1 = @workflow_ledger.SourceDigest("sha256:" + "1".repeat(64))
  let d2 = @workflow_ledger.SourceDigest("sha256:" + "2".repeat(64))
  let d3 = @workflow_ledger.SourceDigest("sha256:" + "3".repeat(64))
  let d4 = @workflow_ledger.SourceDigest("sha256:" + "4".repeat(64))
  let fnv3 = @workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:30")
  let fnv4 = @workflow_ledger.SourceDigest("fnv1a64:fedcba9876543210:40")
  let live3 = @workflow_ledger.LiveSourceDigests(fnv1a64=fnv3, sha256=d3)
  let live4 = @workflow_ledger.LiveSourceDigests(fnv1a64=fnv4, sha256=d4)
  let wrong_uri = @intent.PortableIntentUri(
    "mc-intent:urn:mc:product:other/different-intent?path=kb%2Fsearch%2Foffline-search.md",
  )
  let wf_digest = @app.WorkflowDigest("sha256:" + "f".repeat(64))
  let wf_name = @app.WireWorkflowName("product-lifecycle")
  let t0 = @app.UnixMillis(1_765_700_000_000L)

  let mut state = @workflow_ledger.WorkflowLedgerState::initial()
  let cmds : Array[@workflow_ledger.WorkflowLedgerCommand] = [
    RecordDiscovery(
      fact_id=@workflow_ledger.FactId("fact-disc"),
      project~,
      discovery_id=@workflow_ledger.DiscoveryId("offline-search"),
      title=@workflow_ledger.DiscoveryTitle("Offline Search"),
      producer=@workflow_ledger.ProducerRef("researcher:maya"),
      source_ref=@workflow_ledger.SourceRef("notes/offline-search.md"),
      rationale=@workflow_ledger.Rationale("Need offline search in field mode"),
      recorded_at=t0,
    ),
    RecordRevision(
      fact_id=@workflow_ledger.FactId("fact-rev-1"),
      intent_uri=Some(uri),
      source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
      source_digest=d1,
      status=Draft,
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Initial draft"),
      recorded_at=t0,
    ),
    RecordRevision(
      fact_id=@workflow_ledger.FactId("fact-rev-2"),
      intent_uri=Some(uri),
      source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
      source_digest=d2,
      status=Draft,
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Clarified local index scope"),
      recorded_at=t0,
    ),
    RecordRevision(
      fact_id=@workflow_ledger.FactId("fact-rev-3"),
      intent_uri=Some(uri),
      source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
      source_digest=d3,
      status=Ready,
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Ready for library and CLI delivery"),
      recorded_at=t0,
    ),
  ]
  for cmd in cmds {
    match @workflow_ledger.decide(state, cmd) {
      Ok(evs) => state = apply_all(state, evs, t0)
      Err(err) => fail("unexpected refusal: \{err.message()}")
    }
  }

  // Failed gate is refused with unmet condition
  let failed_gate = @workflow_ledger.decide(
    state,
    RecordIntentHandoff(
      workspace=None,
      fact_id=@workflow_ledger.FactId("fact-ho-fail-gate"),
      revision=@workflow_ledger.RevisionNumber(3),
      intent_uri=uri,
      expected_source_digest=Some(d3),
      live_digests=live3,
      current_status=Ready,
      workflow=wf_name,
      workflow_digest=wf_digest,
      gate_check=Unsatisfied(
        gate=@workflow_ledger.GateName::ready(),
        unmet_condition="missing requirements-specification",
      ),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Attempt handoff before gate"),
      recorded_at=t0,
    ),
  )
  // Stale source digest is refused
  let stale_digest = @workflow_ledger.decide(
    state,
    RecordIntentHandoff(
      workspace=None,
      fact_id=@workflow_ledger.FactId("fact-ho-stale-digest"),
      revision=@workflow_ledger.RevisionNumber(3),
      intent_uri=uri,
      expected_source_digest=Some(d3),
      live_digests=live4,
      current_status=Ready,
      workflow=wf_name,
      workflow_digest=wf_digest,
      gate_check=Satisfied(gate=@workflow_ledger.GateName::ready(), evidence_refs=[
        @workflow_ledger.EvidenceRef("gate:ready:passed"),
      ]),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Stale digest attempt"),
      recorded_at=t0,
    ),
  )
  // Conflicting recorded intent identity is refused
  let wrong_identity = @workflow_ledger.decide(
    state,
    RecordIntentHandoff(
      workspace=None,
      fact_id=@workflow_ledger.FactId("fact-ho-wrong-uri"),
      revision=@workflow_ledger.RevisionNumber(3),
      intent_uri=wrong_uri,
      expected_source_digest=Some(d3),
      live_digests=live3,
      current_status=Ready,
      workflow=wf_name,
      workflow_digest=wf_digest,
      gate_check=Satisfied(gate=@workflow_ledger.GateName::ready(), evidence_refs=[
        @workflow_ledger.EvidenceRef("gate:ready:passed"),
      ]),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Wrong intent URI attempt"),
      recorded_at=t0,
    ),
  )
  @expect.expect_all(s => {
    s.expect(failed_gate is Err(GateNotSatisfied(..))).to_be_true()
    s.expect(stale_digest is Err(StaleSourceDigest(..))).to_be_true()
    s.expect(wrong_identity is Err(IntentIdentityMismatch(..))).to_be_true()
    s.expect(state.handoffs().length()).to_equal(0)
  })

  // Valid handoff for revision 3 succeeds (verifying sha256 against live sha256)
  let ho3_events = match
    @workflow_ledger.decide(
      state,
      RecordIntentHandoff(
        workspace=None,
        fact_id=@workflow_ledger.FactId("fact-ho-3"),
        revision=@workflow_ledger.RevisionNumber(3),
        intent_uri=uri,
        expected_source_digest=Some(d3),
        live_digests=live3,
        current_status=Ready,
        workflow=wf_name,
        workflow_digest=wf_digest,
        gate_check=Satisfied(gate=@workflow_ledger.GateName::ready(), evidence_refs=[
          @workflow_ledger.EvidenceRef("gate:ready:passed"),
        ]),
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Offer revision 3 for delivery"),
        recorded_at=t0,
      ),
    ) {
    Ok(evs) => evs
    Err(err) => fail("expected handoff 3 to succeed: \{err.message()}")
  }
  state = apply_all(state, ho3_events, t0)

  // Revision 4 adds ranking without disturbing revision 3's handoff
  let rev4_events = match
    @workflow_ledger.decide(
      state,
      RecordRevision(
        fact_id=@workflow_ledger.FactId("fact-rev-4"),
        intent_uri=Some(uri),
        source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
        source_digest=d4,
        status=Ready,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Add ranking to offline search"),
        recorded_at=t0,
      ),
    ) {
    Ok(evs) => evs
    Err(err) => fail("expected rev 4 to succeed: \{err.message()}")
  }
  state = apply_all(state, rev4_events, t0)

  // Stale revision handoff for revision 3 after revision 4 is refused
  let stale_rev = @workflow_ledger.decide(
    state,
    RecordIntentHandoff(
      workspace=None,
      fact_id=@workflow_ledger.FactId("fact-ho-3-late"),
      revision=@workflow_ledger.RevisionNumber(3),
      intent_uri=uri,
      expected_source_digest=Some(d3),
      live_digests=live3,
      current_status=Ready,
      workflow=wf_name,
      workflow_digest=wf_digest,
      gate_check=Satisfied(gate=@workflow_ledger.GateName::ready(), evidence_refs=[
        @workflow_ledger.EvidenceRef("gate:ready:passed"),
      ]),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Late handoff for rev 3"),
      recorded_at=t0,
    ),
  )

  let rev3 = state.find_revision(@workflow_ledger.RevisionNumber(3))
  let rev4 = state.find_revision(@workflow_ledger.RevisionNumber(4))
  @expect.expect_all(s => {
    s.expect(stale_rev is Err(StaleRevision(..))).to_be_true()
    s.expect(state.revisions().length()).to_equal(4)
    s.expect(state.handoffs().length()).to_equal(1)
    s.expect(rev3.bind(r => r.handoff()) is Some(_)).to_be_true()
    s.expect(rev3.map(r => r.source_digest())).to_equal(Some(d3))
    s
    .expect(rev4.map(r => r.supersedes()))
    .to_equal(Some(Some(@workflow_ledger.RevisionNumber(3))))
    s.expect(rev4.bind(r => r.handoff()) is None).to_be_true()
  })
}

///|
test "event codec round-trips all event variants and rejects unknown schema version" {
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let uri = @intent.PortableIntentUri(
    "mc-intent:urn:mc:product:search/offline-search?path=kb%2Fsearch%2Foffline-search.md",
  )
  let digest = @workflow_ledger.SourceDigest("sha256:" + "a".repeat(64))
  let wf_digest = @app.WorkflowDigest("sha256:" + "b".repeat(64))
  let ts = @app.UnixMillis(1_765_700_000_000L)
  let events : Array[@workflow_ledger.WorkflowLedgerEvent] = [
    DiscoveryRecorded(
      fact_id=@workflow_ledger.FactId("f1"),
      project~,
      discovery_id=@workflow_ledger.DiscoveryId("offline-search"),
      title=@workflow_ledger.DiscoveryTitle("Offline Search"),
      producer=@workflow_ledger.ProducerRef("researcher:maya"),
      source_ref=@workflow_ledger.SourceRef("notes/offline-search.md"),
      rationale=@workflow_ledger.Rationale("Need offline search"),
      recorded_at=ts,
    ),
    RevisionRecorded(
      fact_id=@workflow_ledger.FactId("f2"),
      revision=@workflow_ledger.RevisionNumber(1),
      supersedes=None,
      intent_uri=Some(uri),
      source_ref=@workflow_ledger.SourceRef("kb/search/offline-search.md"),
      source_digest=digest,
      status=Ready,
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("First revision"),
      recorded_at=ts,
    ),
    DiscoveryDeferred(
      fact_id=@workflow_ledger.FactId("f3"),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Defer for now"),
      recorded_at=ts,
    ),
    DiscoveryWithdrawn(
      fact_id=@workflow_ledger.FactId("f4"),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Superseded"),
      recorded_at=ts,
    ),
    IntentHandoffRecorded(
      workspace=None,
      fact_id=@workflow_ledger.FactId("f5"),
      revision=@workflow_ledger.RevisionNumber(1),
      intent_uri=uri,
      source_digest=digest,
      workflow=@app.WireWorkflowName("product-lifecycle"),
      workflow_digest=wf_digest,
      gate=@workflow_ledger.GateName::ready(),
      evidence_refs=[@workflow_ledger.EvidenceRef("gate:ready:passed")],
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Hand off to delivery"),
      recorded_at=ts,
    ),
  ]
  for ev in events {
    let encoded = @workflow_ledger.encode_event_json(ev)
    let decoded = @workflow_ledger.decode_event_json(encoded)
    @expect.expect(decoded).to_equal(ev)
  }
  let bad_version : Result[
    @workflow_ledger.WorkflowLedgerEvent,
    @workflow_ledger.LedgerCodecError,
  ] = Ok(
    @workflow_ledger.decode_event_json(
      Json::object({
        "schema_version": @json.to_json(99),
        "event": Json::object({}),
      }),
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect(bad_version is Err(UnsupportedSchemaVersion(found=99, ..))).to_be_true()
  let frac_version : Result[
    @workflow_ledger.WorkflowLedgerEvent,
    @workflow_ledger.LedgerCodecError,
  ] = Ok(
    @workflow_ledger.decode_event_json(
      Json::object({
        "schema_version": Json::number(1.5),
        "event": Json::object({}),
      }),
    ),
  ) catch {
    e => Err(e)
  }
  let frac_rev : Result[
    @workflow_ledger.WorkflowLedgerEvent,
    @workflow_ledger.LedgerCodecError,
  ] = Ok(
    @workflow_ledger.decode_event_json(
      Json::object({
        "schema_version": @json.to_json(1),
        "event": Json::object({
          "RevisionRecorded": Json::object({
            "fact_id": Json::string("f-frac"),
            "revision": Json::number(1.5),
            "source_ref": Json::string("kb/search/offline-search.md"),
            "source_digest": Json::string(digest.as_str()),
            "status": Json::string("Draft"),
            "producer": Json::string("pm:alex"),
            "rationale": Json::string("Fractional revision"),
            "recorded_at": @json.to_json(ts),
          }),
        }),
      }),
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s.expect(frac_version is Err(MalformedEnvelope(..))).to_be_true()
    s.expect(frac_rev is Err(MalformedEnvelope(..))).to_be_true()
  })
}

///|
test "discovery stream key codec is bijective and case-safe" {
  let ids = [
    @workflow_ledger.DiscoveryId("OfflineSearch"),
    @workflow_ledger.DiscoveryId("offlineSearch"),
    @workflow_ledger.DiscoveryId("offline_search"),
    @workflow_ledger.DiscoveryId("Offline_Search"),
    @workflow_ledger.DiscoveryId("a".repeat(64)),
    @workflow_ledger.DiscoveryId("A".repeat(64)),
  ]
  let seen : Map[String, Unit] = Map([])
  for id in ids {
    let stream = @workflow_ledger.discovery_stream_name(id)
    let is_lower_ascii = stream
      .iter()
      .all(c => {
        (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_'
      })
    @expect.expect_all(s => {
      s.expect(is_lower_ascii).to_be_true()
      s.expect(seen.contains(stream)).to_equal(false)
      s
      .expect(@workflow_ledger.decode_discovery_stream_name(stream))
      .to_equal(Some(id))
    })
    seen[stream] = ()
  }
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  @expect.expect_all(s => {
    s
    .expect(@workflow_ledger.project_store_dir_name(project))
    .to_equal("p_search-11223344")
    s
    .expect(@workflow_ledger.decode_discovery_stream_name("discovery-old"))
    .to_equal(None)
    s
    .expect(@workflow_ledger.decode_discovery_stream_name("d_bad_"))
    .to_equal(None)
    s
    .expect(@workflow_ledger.decode_discovery_stream_name("d_Upper"))
    .to_equal(None)
  })
}

///|
test "long portable intent URI round-trips through state_to_wire_detail without aborting" {
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let t0 = @app.UnixMillis(1_765_700_000_000L)
  let long_path = @intent.DocumentPath("a/".repeat(120) + "b.md")
  let long_uri = @intent.PortableIntentUri::build(
    product_urn=@intent.ProductUrn("urn:mc:product:" + "x".repeat(40)),
    intent_id=@intent.IntentKey("offline-search"),
    path=long_path,
  )
  let digest = @workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:512")
  let mut state = @workflow_ledger.WorkflowLedgerState::initial()
  let ev1 = match
    @workflow_ledger.decide(
      state,
      RecordDiscovery(
        fact_id=@workflow_ledger.FactId("f1"),
        project~,
        discovery_id=@workflow_ledger.DiscoveryId("long-uri-test"),
        title=@workflow_ledger.DiscoveryTitle("Long URI Test"),
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        source_ref=@workflow_ledger.SourceRef("notes/long.md"),
        rationale=@workflow_ledger.Rationale("Verify long portable intent URI"),
        recorded_at=t0,
      ),
    ) {
    Ok(evs) => evs
    Err(err) => fail("unexpected refusal: \{err.message()}")
  }
  state = apply_all(state, ev1, t0)
  let ev2 = match
    @workflow_ledger.decide(
      state,
      RecordRevision(
        fact_id=@workflow_ledger.FactId("f2"),
        intent_uri=Some(long_uri),
        source_ref=@workflow_ledger.SourceRef("kb/long.md"),
        source_digest=digest,
        status=Ready,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Record long URI revision"),
        recorded_at=t0,
      ),
    ) {
    Ok(evs) => evs
    Err(err) => fail("unexpected refusal: \{err.message()}")
  }
  state = apply_all(state, ev2, t0)
  let detail_opt = @workflow_ledger.state_to_wire_detail(state, verified_at=t0)
  let summary_opt = @workflow_ledger.state_to_wire_summary(
    state,
    verified_at=t0,
  )
  @expect.expect_all(s => {
    s.expect(long_uri.as_str().length() > 512).to_be_true()
    s.expect(detail_opt is Some(_)).to_be_true()
    s.expect(summary_opt is Some(_)).to_be_true()
  })
}

///|
test "RevisionNumber::next rejects Int32 overflow and decide returns RevisionLimitReached" {
  let max_rev = @workflow_ledger.RevisionNumber(
    @workflow_ledger.max_revision_number,
  )
  let next_res : Result[
    @workflow_ledger.RevisionNumber,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(max_rev.next()) catch { e => Err(e) }
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let t0 = @app.UnixMillis(1_765_700_000_000L)
  let d = @workflow_ledger.SourceDigest("fnv1a64:0123456789abcdef:42")
  let ev1 = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=t0,
    event=DiscoveryRecorded(
      fact_id=@workflow_ledger.FactId("f1"),
      project~,
      discovery_id=@workflow_ledger.DiscoveryId("max-rev-test"),
      title=@workflow_ledger.DiscoveryTitle("Max Rev"),
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      source_ref=@workflow_ledger.SourceRef("notes/max.md"),
      rationale=@workflow_ledger.Rationale("Discovery"),
      recorded_at=t0,
    ),
  )
  let ev2 = @workflow_ledger.StoredLedgerEvent(
    sequence=2L,
    recorded_at=t0,
    event=RevisionRecorded(
      fact_id=@workflow_ledger.FactId("f2"),
      revision=max_rev,
      supersedes=None,
      intent_uri=None,
      source_ref=@workflow_ledger.SourceRef("kb/max.md"),
      source_digest=d,
      status=Draft,
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("At max Int32"),
      recorded_at=t0,
    ),
  )
  let state = @workflow_ledger.WorkflowLedgerState::fold_checked([ev1, ev2][:])
  let overflow_decision = @workflow_ledger.decide(
    state,
    RecordRevision(
      fact_id=@workflow_ledger.FactId("f3"),
      intent_uri=None,
      source_ref=@workflow_ledger.SourceRef("kb/max.md"),
      source_digest=d,
      status=Draft,
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      rationale=@workflow_ledger.Rationale("Overflow attempt"),
      recorded_at=t0,
    ),
  )
  @expect.expect_all(s => {
    s.expect(next_res is Err(InvalidRevisionNumber(..))).to_be_true()
    s
    .expect(
      overflow_decision is Err(RevisionLimitReached(current~)) &&
      current == max_rev,
    )
    .to_be_true()
  })
}

///|
test "fold_checked rejects out-of-order, duplicate DiscoveryRecorded, and non-monotonic sequences" {
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let t0 = @app.UnixMillis(1_765_700_000_000L)
  let disc_ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
    fact_id=@workflow_ledger.FactId("f1"),
    project~,
    discovery_id=@workflow_ledger.DiscoveryId("order-test"),
    title=@workflow_ledger.DiscoveryTitle("Order Test"),
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    source_ref=@workflow_ledger.SourceRef("notes/order.md"),
    rationale=@workflow_ledger.Rationale("Initial"),
    recorded_at=t0,
  )
  let defer_ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryDeferred(
    fact_id=@workflow_ledger.FactId("f2"),
    producer=@workflow_ledger.ProducerRef("pm:alex"),
    rationale=@workflow_ledger.Rationale("Defer"),
    recorded_at=t0,
  )
  let s1_disc = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=t0,
    event=disc_ev,
  )
  let s1_defer = @workflow_ledger.StoredLedgerEvent(
    sequence=1L,
    recorded_at=t0,
    event=defer_ev,
  )
  let s2_disc = @workflow_ledger.StoredLedgerEvent(
    sequence=2L,
    recorded_at=t0,
    event=disc_ev,
  )
  let missing_first : Result[
    @workflow_ledger.WorkflowLedgerState,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(@workflow_ledger.WorkflowLedgerState::fold_checked([s1_defer][:])) catch {
    e => Err(e)
  }
  let duplicate_disc : Result[
    @workflow_ledger.WorkflowLedgerState,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(
    @workflow_ledger.WorkflowLedgerState::fold_checked([s1_disc, s2_disc][:]),
  ) catch {
    e => Err(e)
  }
  let non_mono : Result[
    @workflow_ledger.WorkflowLedgerState,
    @workflow_ledger.WorkflowLedgerError,
  ] = Ok(
    @workflow_ledger.WorkflowLedgerState::fold_checked([s1_disc, s1_defer][:]),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s
    .expect(missing_first is Err(InvalidEventOrder(sequence=1L, ..)))
    .to_be_true()
    s
    .expect(duplicate_disc is Err(InvalidEventOrder(sequence=2L, ..)))
    .to_be_true()
    s.expect(non_mono is Err(InvalidEventOrder(sequence=1L, ..))).to_be_true()
  })
}
