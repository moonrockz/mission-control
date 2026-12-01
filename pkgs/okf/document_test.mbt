///|
fn doc(path : String, text : String) -> @okf.Document raise {
  @okf.Document(@okf.BundlePath(path), @okf.StorePath(path), text)
}

///|
test "split_header finds the block and the body line" {
  let h = @okf.split_header("---\ntitle: A\n---\n# A\n")
  @debug.debug_inspect(h.shape, content="Block(raw=\"title: A\\n\")")
  @debug.debug_inspect(
    h.body,
    content=(
      #|"# A\n"
    ),
  )
  @debug.debug_inspect(h.body_line, content="4")
}

///|
test "split_header with CRLF and a dots closer" {
  let h = @okf.split_header("---\r\ntype: Metric\r\n...\r\nBody")
  @debug.debug_inspect(h.body_line, content="4")
  @debug.debug_inspect(
    h.body,
    content=(
      #|"Body"
    ),
  )
}

///|
test "unterminated and missing blocks" {
  @debug.debug_inspect(
    @okf.split_header("---\ntitle: A\n").shape,
    content="Unterminated",
  )
  @debug.debug_inspect(@okf.split_header("# A\n").shape, content="NoBlock")
}

///|
test "scan_entries locates top-level keys and their lines" {
  let entries = @okf.scan_entries(
    "type: Metric\ntags:\n  - a\n  - b\n# note\nstatus: draft # later\n",
  )
  @debug.debug_inspect(
    entries.map(e => (e.key, e.inline, e.first_line, e.last_line)),
    content=(
      #|[
      #|  ("type", "Metric", 0, 0),
      #|  ("tags", "", 1, 3),
      #|  ("status", "draft", 5, 5),
      #|]
    ),
  )
}

///|
test "metadata keeps scalar text and key order" {
  let m = @okf.Metadata(
    "type: Metric\nstale_after: 2026-09-01T00:00:00Z\ncount: 007\nowner_team: data\n",
  )
  @debug.debug_inspect(
    m.keys(),
    content="[\"type\", \"stale_after\", \"count\", \"owner_team\"]",
  )
  @debug.debug_inspect(m.text("count"), content="Some(\"007\")")
  @debug.debug_inspect(
    m.text("stale_after"),
    content="Some(\"2026-09-01T00:00:00Z\")",
  )
  @debug.debug_inspect(m.line_of("owner_team"), content="Some(5)")
}

///|
test "metadata errors carry file lines" {
  let d = doc("/a.md", "---\ntype: A\ntitle: [unclosed\n---\nBody\n")
  @debug.debug_inspect(d.written_metadata() is None, content="true")
  guard d.metadata_error() is Some(InvalidYaml(line~, ..)) else {
    fail("expected an invalid YAML error")
  }
  @debug.debug_inspect(line >= 3, content="true")
}

///|
test "duplicate keys are frontmatter errors" {
  let d = doc("/a.md", "---\ntitle: A\ntitle: B\n---\n")
  @debug.debug_inspect(d.metadata_error() is Some(_), content="true")
}

///|
test "lenient accessors" {
  let m = @okf.Metadata(
    "tags: \"sales, orders\"\nempty_str: \"\"\nnull_val: null\nwith_blank: [\"a\", \"\", \"b\"]\nflag: Yes\nn: 42\n",
  )
  @debug.debug_inspect(m.texts("tags"), content="[\"sales, orders\"]")
  @debug.debug_inspect(m.texts("empty_str"), content="[]")
  @debug.debug_inspect(m.texts("null_val"), content="[]")
  @debug.debug_inspect(m.texts("with_blank"), content="[\"a\", \"b\"]")
  @debug.debug_inspect(m.bool("flag"), content="Some(true)")
  @debug.debug_inspect(m.int("n"), content="Some(42)")
}

///|
test "typed fields, trust tier and staleness" {
  let m = @okf.Metadata(
    (
      #|type: Metric
      #|sources:
      #|  - id: ga4-schema
      #|    resource: https://example.com/schema
      #|  - title: no resource
      #|verified: {by: "human:jsmith", at: "2026-06-30T14:00:00Z"}
      #|stale_after: 2026-09-01T00:00:00Z
      #|status: archived
    ),
  )
  @debug.debug_inspect(
    m.sources().map(s => (s.id, s.resource)),
    content=(
      #|[(Some("ga4-schema"), "https://example.com/schema")]
    ),
  )
  @debug.debug_inspect(m.verified().length(), content="1")
  @debug.debug_inspect(m.trust_tier(), content="HumanReviewed")
  @debug.debug_inspect(
    m.status(),
    content="Some(Unknown({ text: \"archived\" }))",
  )
  let now = @okf.Instant::parse("2026-09-02T00:00:00Z").unwrap()
  @debug.debug_inspect(m.is_stale(now), content="true")
  let before = @okf.Instant::parse("2026-08-31T23:59:59+00:00").unwrap()
  @debug.debug_inspect(m.is_stale(before), content="false")
}

///|
test "status default and date-only option" {
  let m = @okf.Metadata("type: A\nstale_after: 2026-09-01\n")
  @debug.debug_inspect(m.effective_status(), content="Some(Stable)")
  let no_default = @okf.Options::default().update(status_default=None)
  @debug.debug_inspect(m.effective_status(options=no_default), content="None")
  let now = @okf.Instant::parse("2026-09-01T00:00:00Z").unwrap()
  // OKF v0.3 default accepts date-only instants.
  assert_true(m.freshness(now) is Stale(_))
  @debug.debug_inspect(m.is_stale(now), content="true")
  // OKF v0.2 preset rejects date-only instants; malformed stale_after is never fresh.
  @debug.debug_inspect(
    m.freshness(now, options=@okf.Options::v02()),
    content="Malformed(\"2026-09-01\")",
  )
  @debug.debug_inspect(
    m.is_stale(now, options=@okf.Options::v02()),
    content="true",
  )
}

///|
test "instants with offsets and dates" {
  let a = @okf.Instant::parse("2026-06-30T14:00:00Z").unwrap()
  let b = @okf.Instant::parse("2026-06-30T16:00:00+02:00").unwrap()
  @debug.debug_inspect(a == b, content="true")
  @debug.debug_inspect(@okf.Instant::parse("2026-06-30"), content="None")
  @debug.debug_inspect(
    a.date_text(),
    content=(
      #|"2026-06-30"
    ),
  )
  @debug.debug_inspect(
    @okf.Instant::parse("2026-02-30T00:00:00Z"),
    content="None",
  )
}

///|
test "actors" {
  @debug.debug_inspect(
    @okf.Actor::parse("okf-agent/0.2"),
    content=(
      #|Some(Producer(name="okf-agent", version="0.2"))
    ),
  )
  @debug.debug_inspect(
    @okf.Actor::parse("human:jsmith@acme"),
    content="Some(Human(\"jsmith@acme\"))",
  )
  @debug.debug_inspect(
    @okf.Actor::parse("team:ga4-docs"),
    content="Some(Team(\"ga4-docs\"))",
  )
  @debug.debug_inspect(
    @okf.Actor::parse("service:catalog-sync"),
    content="Some(Scheme(scheme=\"service\", id=\"catalog-sync\"))",
  )
  assert_false(@okf.Actor::parse("team:ga4-docs").unwrap().is_human())
  assert_true(@okf.Actor::parse("team:ga4-docs").unwrap().is_valid())
  assert_false(@okf.Actor::parse("plain-name").unwrap().is_valid())
}

///|
test "trust tier uses only current verified events and ignores incomplete ones" {
  let outdated = @okf.Metadata(
    (
      #|type: Metric
      #|generated: { by: "agent/1.0", at: "2026-06-25T10:00:00Z" }
      #|verified:
      #|  - { by: "human:alice", at: "2026-06-20T09:00:00Z" }
      #|  - { by: "human:bob" }
    ),
  )
  assert_eq(outdated.verified().length(), 1)
  assert_eq(outdated.current_verifications().length(), 0)
  assert_eq(outdated.historical_verifications().length(), 1)
  assert_eq(outdated.trust_tier(), Unverified)

  let team_verified = @okf.Metadata(
    (
      #|type: Metric
      #|generated: { by: "agent/1.0", at: "2026-06-20T09:00:00Z" }
      #|verified: { by: "team:finance-fpa", at: "2026-06-25T10:00:00Z" }
    ),
  )
  assert_eq(team_verified.trust_tier(), MachineConfirmed)
}

///|
test "superseded_by follows chains and stops safely on cycles" {
  let set = @okf.DocumentSet::of_texts([
    (
      "metrics/v1.md", "---\ntype: Metric\nstatus: deprecated\nsuperseded_by: /metrics/v2.md\n---\n",
    ),
    (
      "metrics/v2.md", "---\ntype: Metric\nstatus: deprecated\nsuperseded_by: /metrics/v3.md\n---\n",
    ),
    ("metrics/v3.md", "---\ntype: Metric\nstatus: stable\n---\n"),
    (
      "metrics/c1.md", "---\ntype: Metric\nstatus: deprecated\nsuperseded_by: /metrics/c2.md\n---\n",
    ),
    (
      "metrics/c2.md", "---\ntype: Metric\nstatus: deprecated\nsuperseded_by: /metrics/c1.md\n---\n",
    ),
    (
      "metrics/active.md", "---\ntype: Metric\nstatus: stable\nsuperseded_by: /metrics/v3.md\n---\n",
    ),
  ])
  let b = @okf.load_bundle(set)
  let v1 = b.document(@okf.BundlePath("/metrics/v1.md")).unwrap()
  let c1 = b.document(@okf.BundlePath("/metrics/c1.md")).unwrap()
  let active = b.document(@okf.BundlePath("/metrics/active.md")).unwrap()
  assert_eq(
    b.replacement_of(v1).map(d => d.path().to_string()),
    Some("/metrics/v3.md"),
  )
  assert_true(b.replacement_of(c1) is None)
  assert_true(b.replacement_of(active) is None)
}

///|
test "document kinds and concept ids" {
  @debug.debug_inspect(
    @okf.kind_of(@okf.BundlePath("/index.md")),
    content="RootIndex",
  )
  @debug.debug_inspect(
    @okf.kind_of(@okf.BundlePath("/tables/index.md")),
    content="SubIndex",
  )
  @debug.debug_inspect(
    @okf.kind_of(@okf.BundlePath("/tables/log.md")),
    content="Log",
  )
  @debug.debug_inspect(
    @okf.kind_of(@okf.BundlePath("/tables/customers.md")),
    content="Concept",
  )
  let id = @okf.ConceptId("/tables/customers.md")
  @debug.debug_inspect(
    id,
    content=(
      #|{ text: "tables/customers" }
    ),
  )
  @debug.debug_inspect(id == @okf.ConceptId("tables/customers"), content="true")
}

///|
test "links have file lines and kinds" {
  let d = doc(
    "/tables/orders.md",
    (
      #|---
      #|type: Table
      #|---
      #|# Orders
      #|
      #|See [Customers](/tables/customers.md) and [rev](../metrics/revenue.md#daily).
      #|
      #|```
      #|[Customers](/tables/customers.md)
      #|```
      #|
      #|![Diagram](/assets/flow.png) <https://example.com> [top](#orders)
      #|
      #|[ref]: customers.md
      #|Use [the ref][ref].
    ),
  )
  @debug.debug_inspect(
    d
    .links()
    .map(l => (l.text, l.destination, l.line_number().unwrap_or(0), l.kind)),
    content=(
      #|[
      #|  ("Customers", "/tables/customers.md", 6, BundleRooted),
      #|  ("rev", "../metrics/revenue.md#daily", 6, Relative),
      #|  ("https://example.com", "https://example.com", 12, External),
      #|  ("top", "#orders", 12, Anchor),
      #|  ("the ref", "customers.md", 15, Relative),
      #|]
    ),
  )
}

///|
test "footnote citations join sources" {
  let d = doc(
    "/a.md",
    (
      #|---
      #|type: Metric
      #|sources:
      #|  - id: ga4-schema
      #|    resource: https://example.com/schema
      #|---
      #|The field is daily.[^ga4-schema]
      #|
      #|[^ga4-schema]: From the schema.
    ),
  )
  @debug.debug_inspect(d.links(), content="[]")
  @debug.debug_inspect(
    d.cited_sources().map(p => (p.0.label, p.0.line, p.1.map(s => s.resource))),
    content=(
      #|[("ga4-schema", 7, Some("https://example.com/schema"))]
    ),
  )
}

///|
test "parse_date accepts only real YYYY-MM-DD dates" {
  assert_true(@okf.Instant::parse_date("2026-02-28") is Some(_))
  assert_true(@okf.Instant::parse_date("2028-02-29") is Some(_))
  for
    bad in ["2026-02-29", "2026-13-01", "2026-9-1", "2026-09-01T00:00:00Z", ""] {
    assert_true(@okf.Instant::parse_date(bad) is None, msg=bad)
  }
}

///|
test "verified returns typed Verification events with parsed Instant" {
  let m = @okf.Metadata(
    (
      #|type: Metric
      #|generated: { by: "agent/1.0", at: "2026-06-25T10:00:00Z" }
      #|verified:
      #|  - { by: "human:alice", at: "2026-06-20T09:00:00Z" }
      #|  - { by: "team:finance", at: "2026-06-26T12:00:00+02:00" }
      #|  - { by: "human:bob" }
    ),
  )
  let all = m.verified()
  assert_eq(all.length(), 2)
  assert_eq(all[0].by(), @okf.Actor::parse("human:alice").unwrap())
  assert_eq(all[0].at(), @okf.Instant::parse("2026-06-20T09:00:00Z").unwrap())
  assert_eq(all[0].at_text(), "2026-06-20T09:00:00Z")
  let current = m.current_verifications()
  assert_eq(current.length(), 1)
  assert_eq(current[0].by(), @okf.Actor::parse("team:finance").unwrap())
  assert_eq(
    current[0].at(),
    @okf.Instant::parse("2026-06-26T10:00:00Z").unwrap(),
  )
  assert_eq(current[0].at_text(), "2026-06-26T12:00:00+02:00")
  let historical = m.historical_verifications()
  assert_eq(historical.length(), 1)
  assert_eq(historical[0], all[0])
}

///|
test "non-scalar stale_after values are malformed and fail closed" {
  let now = @okf.Instant::parse("2026-06-01T00:00:00Z").unwrap()
  for
    absent in [
      "type: Metric\n", "type: Metric\nstale_after: null\n", "type: Metric\nstale_after: \"\"\n",
      "type: Metric\nstale_after: []\n",
    ] {
    let m = @okf.Metadata(absent)
    assert_eq(m.freshness(now), NoExpiry)
    assert_false(m.is_stale(now))
  }
  for
    malformed in [
      "type: Metric\nstale_after: [soon]\n", "type: Metric\nstale_after:\n  - soon\n",
      "type: Metric\nstale_after: {at: 2026-09-01}\n", "type: Metric\nstale_after: {}\n",
    ] {
    let m = @okf.Metadata(malformed)
    assert_true(m.freshness(now) is Malformed(_), msg=malformed)
    assert_true(m.is_stale(now), msg=malformed)
  }
  let set = @okf.DocumentSet::of_texts([
    (
      "metrics/bad.md", "---\ntype: Metric\ntitle: Bad\ndescription: Bad.\nstale_after: [soon]\n---\n",
    ),
  ])
  let k = @okf.Knowledge([@okf.load_bundle(set)])
  let report = @okf.validate(
    k,
    [@okf.okf_v03_conformance(), @okf.advisory()],
    @okf.FixedClock(now),
  )
  assert_true(
    report.findings().any(f => f.rule.to_string() == "stale-after-malformed"),
  )
}
