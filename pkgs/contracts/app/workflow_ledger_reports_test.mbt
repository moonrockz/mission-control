// Wire JSON round-trip and invariant tests for workflow ledger report DTOs
// (`pkgs/contracts/app/workflow_ledger_reports.mbt`).

///|
test "report scope, backend, coverage, and source progress unions use constructor-wrapper JSON and reject invalid payloads" {
  let scopes : Array[@app.WireReportScope] = [Private, Published]
  let backends : Array[@app.WireReportIndexBackend] = [Sqlite, PortableFold]
  let coverages : Array[@app.WireCoverageStatus] = [
    Complete,
    Incomplete(missing=["workflow-ledger journal not configured"]),
    Stale(reason="prefix digest changed for wf/d/offline-search"),
  ]
  let progresses : Array[@app.WireStreamSourceProgress] = [
    LocalStream(
      stream=@app.WireStreamKey("d_offline-search"),
      sequence=@app.WireStreamPosition(4L),
    ),
    PublishedStream(
      stream_id=@app.WireStreamKey("wf/d/offline-search"),
      version=@app.WireStreamPosition(2L),
      digest=@app.WireStreamDigest("a".repeat(64)),
    ),
  ]
  let bad_stream_key : Result[@app.WireStreamKey, @app.WorkflowLedgerWireError] = Ok(
    @app.WireStreamKey("   "),
  ) catch {
    err => Err(err)
  }
  let bad_stream_pos : Result[
    @app.WireStreamPosition,
    @app.WorkflowLedgerWireError,
  ] = Ok(@app.WireStreamPosition(-1L)) catch { err => Err(err) }
  let bad_stream_dig : Result[
    @app.WireStreamDigest,
    @app.WorkflowLedgerWireError,
  ] = Ok(@app.WireStreamDigest("  ")) catch { err => Err(err) }
  let bad_incomplete : Result[@app.WireCoverageStatus, Error] = Ok(
    @json.from_json(
      Json::object({
        "Incomplete": Json::object({ "missing": Json::array([]) }),
      }),
    ),
  ) catch {
    err => Err(err)
  }
  let bad_stale : Result[@app.WireCoverageStatus, Error] = Ok(
    @json.from_json(
      Json::object({ "Stale": Json::object({ "reason": Json::string("   ") }) }),
    ),
  ) catch {
    err => Err(err)
  }
  let bad_local_seq : Result[@app.WireStreamSourceProgress, Error] = Ok(
    @json.from_json(
      Json::object({
        "LocalStream": Json::object({
          "stream": Json::string("g_links"),
          "sequence": Json::string("-1"),
        }),
      }),
    ),
  ) catch {
    err => Err(err)
  }
  let bad_pub_ver : Result[@app.WireStreamSourceProgress, Error] = Ok(
    @json.from_json(
      Json::object({
        "PublishedStream": Json::object({
          "stream_id": Json::string("wf/d/offline-search"),
          "version": Json::string("-1"),
          "digest": Json::string("a".repeat(64)),
        }),
      }),
    ),
  ) catch {
    err => Err(err)
  }
  let valid_release_filter = @app.WireReleaseFilter("  v1.0.0  ")
  let max_release_filter = @app.WireReleaseFilter("r".repeat(160))
  let bad_release_blank : Result[
    @app.WireReleaseFilter,
    @app.WorkflowLedgerWireError,
  ] = Ok(@app.WireReleaseFilter("   ")) catch { err => Err(err) }
  let bad_release_long : Result[
    @app.WireReleaseFilter,
    @app.WorkflowLedgerWireError,
  ] = Ok(@app.WireReleaseFilter("r".repeat(161))) catch { err => Err(err) }
  let bad_decision_kind : Result[@app.WireUnresolvedDecisionKind, Error] = Ok(
    @json.from_json(Json::string("ArbitraryKind")),
  ) catch {
    err => Err(err)
  }
  let bad_fact_kind : Result[@app.WireLedgerFactKind, Error] = Ok(
    @json.from_json(Json::string("ArbitraryFact")),
  ) catch {
    err => Err(err)
  }
  @expect.expect_all(s => {
    for sc in scopes {
      let j = sc.to_json()
      let dec : @app.WireReportScope = @json.from_json(j)
      s.expect(dec).to_equal(sc)
    }
    for b in backends {
      let j = b.to_json()
      let dec : @app.WireReportIndexBackend = @json.from_json(j)
      s.expect(dec).to_equal(b)
    }
    for c in coverages {
      let j = c.to_json()
      s.expect(j.stringify().contains("\"kind\"")).to_be_false()
      s.expect(j.stringify().contains("\"type\"")).to_be_false()
      let dec : @app.WireCoverageStatus = @json.from_json(j)
      s.expect(dec).to_equal(c)
    }
    for p in progresses {
      let j = p.to_json()
      s.expect(j.stringify().contains("\"kind\"")).to_be_false()
      s.expect(j.stringify().contains("\"type\"")).to_be_false()
      let dec : @app.WireStreamSourceProgress = @json.from_json(j)
      s.expect(dec).to_equal(p)
    }
    s.expect(valid_release_filter.to_string()).to_equal("v1.0.0")
    s.expect(max_release_filter.to_string().length()).to_equal(160)
    s.expect(bad_incomplete is Err(_)).to_be_true()
    s.expect(bad_stale is Err(_)).to_be_true()
    s.expect(bad_local_seq is Err(_)).to_be_true()
    s.expect(bad_pub_ver is Err(_)).to_be_true()
    s.expect(bad_stream_key is Err(InvalidStreamKey(..))).to_be_true()
    s.expect(bad_stream_pos is Err(InvalidStreamPosition(..))).to_be_true()
    s.expect(bad_stream_dig is Err(InvalidStreamDigest(..))).to_be_true()
    s.expect(bad_release_blank is Err(InvalidReleaseFilter(..))).to_be_true()
    s.expect(bad_release_long is Err(InvalidReleaseFilter(..))).to_be_true()
    s.expect(bad_decision_kind is Err(_)).to_be_true()
    s.expect(bad_fact_kind is Err(_)).to_be_true()
  })
}
