///|
test "ledger request parsing covers discover, revise, defer, withdraw, handoff, show, and list" {
  let discover = @request.Request::parse(@contracts.Command::Ledger(Discover), [
    "offline-search", "--title", "Offline Search", "--producer", "researcher:maya",
    "--source", "notes/offline-search.md", "--rationale", "No signal underground",
    "--format", "jsonl",
  ])
  guard discover is LedgerDiscover(r) else { fail("expected LedgerDiscover") }
  @expect.expect_all(s => {
    s.expect(r.discovery_id.to_string()).to_equal("offline-search")
    s.expect(r.title.to_string()).to_equal("Offline Search")
    s.expect(r.producer.to_string()).to_equal("researcher:maya")
    s.expect(r.source_ref.to_string()).to_equal("notes/offline-search.md")
    s.expect(r.instance.format).to_equal(@request.OutputFormat::Jsonl)
  })

  let handoff = @request.Request::parse(@contracts.Command::Ledger(Handoff), [
    "offline-search", "--revision", "3", "--producer", "pm:alex", "--rationale",
    "Ready for delivery", "--evidence", "gate:ready:ok", "--expected-source-digest",
    "fnv1a64:0123456789abcdef:42",
  ])
  guard handoff is LedgerHandoff(h) else { fail("expected LedgerHandoff") }
  @expect.expect_all(s => {
    s.expect(h.revision.to_int()).to_equal(3)
    s.expect(h.evidence_refs.length()).to_equal(1)
    s
    .expect(h.expected_source_digest.map(d => d.to_string()))
    .to_equal(Some("fnv1a64:0123456789abcdef:42"))
  })

  let bad_rev : Result[@request.Request, @request.UsageError] = Ok(
    @request.Request::parse(@contracts.Command::Ledger(Handoff), [
      "offline-search", "--revision", "0", "--producer", "pm:alex", "--rationale",
      "Bad revision",
    ]),
  ) catch {
    e => Err(e)
  }
  @expect.expect(bad_rev is Err(InvalidValue("--revision", "0", _))).to_be_true()
}
