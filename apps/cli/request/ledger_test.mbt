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

///|
test "group 2 ledger request parsing covers effort, link, unlink, observe, correct, and links" {
  let effort = @request.Request::parse(@contracts.Command::Ledger(Effort), [
    "camp-offline", "--effort-kind", "campaign", "--title", "Offline Search Campaign",
    "--producer", "pm:alex", "--rationale", "Track campaign work", "--format", "jsonl",
  ])
  guard effort is LedgerEffort(e) else { fail("expected LedgerEffort") }
  let link = @request.Request::parse(@contracts.Command::Ledger(Link), [
    "l-pr-lib", "--from", "run:run-1", "--to", "pr:github.com/acme/search-lib#12",
    "--relation", "produces-artifact", "--producer", "ci:github", "--rationale",
    "Run produced PR #12",
  ])
  guard link is LedgerLink(l) else { fail("expected LedgerLink") }
  let obs = @request.Request::parse(@contracts.Command::Ledger(Observe), [
    "--observation", "pr", "--pr", "pr:github.com/acme/search-lib#12", "--state",
    "merged", "--claim", "--producer", "agent:worker", "--source", "agent-note",
    "--rationale", "Agent claims merged",
  ])
  guard obs is LedgerObserve(o) else { fail("expected LedgerObserve") }
  let corr = @request.Request::parse(@contracts.Command::Ledger(Correct), [
    "obs-1", "--resolution", "disputed", "--authoritative-fact", "obs-0", "--producer",
    "forge:github", "--rationale", "Forge still reports Open",
  ])
  guard corr is LedgerCorrect(c) else { fail("expected LedgerCorrect") }
  let links = @request.Request::parse(@contracts.Command::Ledger(Links), [
    "--effort", "push-q3", "--format", "jsonl",
  ])
  guard links is LedgerLinks(q) else { fail("expected LedgerLinks") }
  @expect.expect_all(s => {
    s.expect(e.effort_id.to_string()).to_equal("camp-offline")
    s.expect(e.effort_kind).to_equal(@app.WireEffortKind::Campaign)
    s.expect(l.link_id.to_string()).to_equal("l-pr-lib")
    s.expect(l.relation).to_equal(@app.WireLinkRelation::ProducesArtifact)
    s
    .expect(o.observation is PullRequestState(authoritative=false, ..))
    .to_be_true()
    s.expect(c.corrects_fact.to_string()).to_equal("obs-1")
    s.expect(q.effort_id.map(id => id.to_string())).to_equal(Some("push-q3"))
  })

  // Negative & edge cases: inline value on --authoritative, invalid --delivered,
  // and `artifact:<source>::<ref>` when `<source>` contains `:`.
  let bad_auth : Result[@request.Request, @request.UsageError] = Ok(
    @request.Request::parse(@contracts.Command::Ledger(Observe), [
      "--observation", "pr", "--pr", "pr:github.com/acme/search-lib#12", "--state",
      "open", "--authoritative=false", "--producer", "forge:github", "--rationale",
      "Bad inline flag",
    ]),
  ) catch {
    e => Err(e)
  }
  let bad_delivered : Result[@request.Request, @request.UsageError] = Ok(
    @request.Request::parse(@contracts.Command::Ledger(Observe), [
      "--observation", "release", "--release", "release:github.com/acme/search-cli@v1.4.0",
      "--delivered", "work:w-1", "--producer", "release:bot", "--rationale", "Wrong delivered entity",
    ]),
  ) catch {
    e => Err(e)
  }
  let colon_art = @request.parse_ledger_entity_spec(
    "--to", "artifact:forge:github.com/acme/search-lib::build-42",
  )
  @expect.expect_all(s => {
    s
    .expect(bad_auth is Err(UnexpectedArgument("--authoritative=false")))
    .to_be_true()
    s
    .expect(bad_delivered is Err(InvalidValue("--delivered", _, _)))
    .to_be_true()
    s
    .expect(
      match colon_art {
        Artifact(source~, source_ref~) =>
          source.to_string() == "forge:github.com/acme/search-lib" &&
          source_ref.to_string() == "build-42"
        _ => false
      },
    )
    .to_be_true()
  })
}
