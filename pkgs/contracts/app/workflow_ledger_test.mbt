///|
test "workflow ledger wire identifiers enforce domain rules and boundaries" {
  let max_id = "a".repeat(64)
  let over_id = "a".repeat(65)
  let max_fact = "f".repeat(96)
  let over_fact = "f".repeat(97)
  let max_prod = "p".repeat(128)
  let over_prod = "p".repeat(129)
  let max_src = "s".repeat(256)
  let over_src = "s".repeat(257)
  let max_title = "t".repeat(160)
  let over_title = "t".repeat(161)
  let max_rat = "r".repeat(1024)
  let over_rat = "r".repeat(1025)
  let long_uri = "mc-intent:urn:mc:product:search/" +
    "a".repeat(64) +
    "?path=" +
    "p%2F".repeat(200)

  @expect.expect_all(s => {
    s.expect(@app.WireDiscoveryId(max_id).to_string()).to_equal(max_id)
    s.expect(@app.WireFactId(max_fact).to_string()).to_equal(max_fact)
    s.expect(@app.WireRevisionNumber(1).to_int()).to_equal(1)
    s.expect(@app.WireProducerRef(max_prod).to_string()).to_equal(max_prod)
    s.expect(@app.WireSourceRef(max_src).to_string()).to_equal(max_src)
    s.expect(@app.WireEvidenceRef(max_src).to_string()).to_equal(max_src)
    s.expect(@app.WireDiscoveryTitle(max_title).to_string()).to_equal(max_title)
    s.expect(@app.WireRationale(max_rat).to_string()).to_equal(max_rat)
    s
    .expect(@app.WireSourceDigest("sha256:" + "a".repeat(64)).to_string())
    .to_equal("sha256:" + "a".repeat(64))
    s
    .expect(@app.WireSourceDigest("fnv1a64:0123456789abcdef:256").to_string())
    .to_equal("fnv1a64:0123456789abcdef:256")
    s.expect(@app.WireGateName("ready").to_string()).to_equal("ready")
    s
    .expect(@app.WirePortableIntentUri(long_uri).to_string())
    .to_equal(long_uri)
  })

  let bad_id_prefix : Result[@app.WireDiscoveryId, @app.WorkflowLedgerWireError] = Ok(
    @app.WireDiscoveryId("-bad"),
  ) catch {
    e => Err(e)
  }
  let bad_id_len : Result[@app.WireDiscoveryId, @app.WorkflowLedgerWireError] = Ok(
    @app.WireDiscoveryId(over_id),
  ) catch {
    e => Err(e)
  }
  let bad_fact_len : Result[@app.WireFactId, @app.WorkflowLedgerWireError] = Ok(
    @app.WireFactId(over_fact),
  ) catch {
    e => Err(e)
  }
  let bad_rev : Result[@app.WireRevisionNumber, @app.WorkflowLedgerWireError] = Ok(
    @app.WireRevisionNumber(0),
  ) catch {
    e => Err(e)
  }
  let bad_prod_len : Result[@app.WireProducerRef, @app.WorkflowLedgerWireError] = Ok(
    @app.WireProducerRef(over_prod),
  ) catch {
    e => Err(e)
  }
  let bad_src_len : Result[@app.WireSourceRef, @app.WorkflowLedgerWireError] = Ok(
    @app.WireSourceRef(over_src),
  ) catch {
    e => Err(e)
  }
  let bad_ev_len : Result[@app.WireEvidenceRef, @app.WorkflowLedgerWireError] = Ok(
    @app.WireEvidenceRef(over_src),
  ) catch {
    e => Err(e)
  }
  let bad_title_len : Result[
    @app.WireDiscoveryTitle,
    @app.WorkflowLedgerWireError,
  ] = Ok(@app.WireDiscoveryTitle(over_title)) catch { e => Err(e) }
  let bad_rat_len : Result[@app.WireRationale, @app.WorkflowLedgerWireError] = Ok(
    @app.WireRationale(over_rat),
  ) catch {
    e => Err(e)
  }
  let bad_digest_sha : Result[
    @app.WireSourceDigest,
    @app.WorkflowLedgerWireError,
  ] = Ok(@app.WireSourceDigest("sha256:short")) catch { e => Err(e) }
  let bad_digest_fnv : Result[
    @app.WireSourceDigest,
    @app.WorkflowLedgerWireError,
  ] = Ok(@app.WireSourceDigest("fnv1a64:0123456789abcdef:abc")) catch {
    e => Err(e)
  }
  let bad_gate : Result[@app.WireGateName, @app.WorkflowLedgerWireError] = Ok(
    @app.WireGateName("Ready"),
  ) catch {
    e => Err(e)
  }
  let bad_uri : Result[@app.WirePortableIntentUri, @app.WorkflowLedgerWireError] = Ok(
    @app.WirePortableIntentUri("https://example.com/not-mc-intent"),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s.expect(bad_id_prefix is Err(InvalidDiscoveryId(..))).to_be_true()
    s.expect(bad_id_len is Err(InvalidDiscoveryId(..))).to_be_true()
    s.expect(bad_fact_len is Err(InvalidFactId(..))).to_be_true()
    s.expect(bad_rev is Err(InvalidRevisionNumber(..))).to_be_true()
    s.expect(bad_prod_len is Err(InvalidProducerRef(..))).to_be_true()
    s.expect(bad_src_len is Err(InvalidSourceRef(..))).to_be_true()
    s.expect(bad_ev_len is Err(InvalidEvidenceRef(..))).to_be_true()
    s.expect(bad_title_len is Err(InvalidDiscoveryTitle(..))).to_be_true()
    s.expect(bad_rat_len is Err(InvalidRationale(..))).to_be_true()
    s.expect(bad_digest_sha is Err(InvalidSourceDigest(..))).to_be_true()
    s.expect(bad_digest_fnv is Err(InvalidSourceDigest(..))).to_be_true()
    s.expect(bad_gate is Err(InvalidGateName(..))).to_be_true()
    s.expect(bad_uri is Err(InvalidPortableIntentUri(..))).to_be_true()
  })
}

///|
test "workflow ledger wire replies round-trip JSON with constructor-wrapper unions" {
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let disc_id = @app.WireDiscoveryId("offline-search")
  let digest = @app.WireSourceDigest("fnv1a64:0123456789abcdef:369")
  let wf_digest = @app.WorkflowDigest("sha256:" + "c".repeat(64))
  let uri = @app.WirePortableIntentUri(
    "mc-intent:urn:mc:product:search/offline-search?path=kb%2Fsearch%2Foffline-search.md",
  )
  let ts = @app.UnixMillis(1_765_713_600_000L)
  let handoff : @app.WireIntentHandoff = {
    workspace: None,
    fact_id: @app.WireFactId("fact-handoff-3"),
    revision: @app.WireRevisionNumber(3),
    intent_uri: uri,
    source_digest: digest,
    workflow: @app.WireWorkflowName("product-lifecycle"),
    workflow_digest: wf_digest,
    gate: @app.WireGateName("ready"),
    evidence_refs: [@app.WireEvidenceRef("gate:ready:satisfied")],
    producer: @app.WireProducerRef("pm:alex"),
    rationale: @app.WireRationale("Ready for library and CLI delivery"),
    recorded_at: ts,
  }
  let detail : @app.WireLedgerDiscoveryDetail = {
    project,
    discovery_id: disc_id,
    title: @app.WireDiscoveryTitle("Offline Search"),
    producer: @app.WireProducerRef("researcher:maya"),
    source_ref: @app.WireSourceRef("notes/offline-search.md"),
    rationale: @app.WireRationale("Field engineers lose signal underground"),
    lifecycle: Active,
    revisions: [
      {
        fact_id: @app.WireFactId("fact-rev-3"),
        revision: @app.WireRevisionNumber(3),
        supersedes: Some(@app.WireRevisionNumber(2)),
        intent_uri: Some(uri),
        source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
        source_digest: digest,
        status: Ready,
        producer: @app.WireProducerRef("pm:alex"),
        rationale: @app.WireRationale("Ready specification"),
        recorded_at: ts,
        handoff: Some(handoff),
      },
    ],
    handoffs: [handoff],
    decisions: [
      {
        sequence: 1L,
        fact_id: @app.WireFactId("fact-disc-1"),
        decision: DiscoveryRecorded,
        revision: None,
        producer: @app.WireProducerRef("researcher:maya"),
        rationale: @app.WireRationale("Field engineers lose signal underground"),
        source_ref: Some(@app.WireSourceRef("notes/offline-search.md")),
        recorded_at: ts,
      },
    ],
    freshness: {
      local_sequence: 1L,
      journal_configured: false,
      publication_state: LocalOnly,
      verified_at: ts,
    },
    created_at: ts,
    updated_at: ts,
  }
  let reply : @app.LedgerDiscoveryReply = Ready(detail~)
  let encoded = @json.to_json(reply)
  let decoded : @app.LedgerDiscoveryReply = @json.from_json(encoded)
  guard encoded is Object(map) else { fail("expected JSON object") }
  let deferred : @app.WireDiscoveryLifecycle = Deferred(
    rationale=@app.WireRationale("Wait for Q3 budget"),
    producer=@app.WireProducerRef("pm:alex"),
    deferred_at=ts,
  )
  let deferred_json = @json.to_json(deferred)
  let deferred_back : @app.WireDiscoveryLifecycle = @json.from_json(
    deferred_json,
  )
  // Negative sequence / count rejected by FromJson
  let neg_freshness : Result[@app.WireLedgerFreshness, @json.JsonDecodeError] = Ok(
    @json.from_json(
      Json::object({
        "local_sequence": @json.to_json(-1L),
        "journal_configured": Json::boolean(false),
        "publication_state": Json::string("LocalOnly"),
        "verified_at": @json.to_json(ts),
      }),
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s.expect(decoded).to_equal(reply)
    s.expect(map.contains("Ready")).to_be_true()
    s.expect(map.contains("kind")).to_equal(false)
    s.expect(deferred_back).to_equal(deferred)
    s.expect(neg_freshness is Err(_)).to_be_true()
  })
}
