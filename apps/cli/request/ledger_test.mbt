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

///|
test "parse ledger publish preview, confirm, sync, and status requests" {
  let prev = @request.Request::parse(
    @contracts.Command::Ledger(Publish(Preview)),
    ["--discovery", "offline-search", "--format", "jsonl"],
  )
  guard prev is LedgerPublishPreview(p) else {
    fail("expected LedgerPublishPreview")
  }
  let digest_str = "sha256:" + "a".repeat(64)
  let conf = @request.Request::parse(
    @contracts.Command::Ledger(Publish(Confirm)),
    [
      "--digest", digest_str, "--branch", "workflow-ledger", "--queue-only", "--attempts",
      "4",
    ],
  )
  guard conf is LedgerPublishConfirm(c) else {
    fail("expected LedgerPublishConfirm")
  }
  let sync = @request.Request::parse(
    @contracts.Command::Ledger(Publish(Sync)),
    ["--attempts", "2"],
  )
  guard sync is LedgerPublishSync(sy) else {
    fail("expected LedgerPublishSync")
  }
  let stat = @request.Request::parse(
    @contracts.Command::Ledger(Publish(Status)),
    ["--format", "jsonl"],
  )
  guard stat is LedgerPublishStatus(st) else {
    fail("expected LedgerPublishStatus")
  }
  let reserved_branch : Result[@request.Request, @request.UsageError] = Ok(
    @request.Request::parse(@contracts.Command::Ledger(Publish(Confirm)), [
      "--digest", digest_str, "--branch", "factory-ledger",
    ]),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s.expect(p.selection is Discoveries(..)).to_be_true()
    s.expect(c.expected_digest.to_string()).to_equal(digest_str)
    s.expect(c.branch.to_string()).to_equal("workflow-ledger")
    s.expect(c.queue_only).to_be_true()
    s.expect(c.attempts.map(a => a.to_int())).to_equal(Some(4))
    s.expect(sy.attempts.map(a => a.to_int())).to_equal(Some(2))
    s.expect(st.instance.format).to_equal(@request.OutputFormat::Jsonl)
    s.expect(reserved_branch is Err(_)).to_be_true()
  })
}

///|
test "ledger report request parser handles handoffs, progress, outcomes, history, and rebuild-index" {
  let ho = @request.Request::parse(
    @contracts.Command::Ledger(Report(Handoffs)),
    [
      "--scope", "published", "--discovery", "offline-search", "--format", "jsonl",
    ],
  )
  guard ho is LedgerReportHandoffs(h) else {
    fail("expected LedgerReportHandoffs")
  }
  let prog = @request.Request::parse(
    @contracts.Command::Ledger(Report(Progress)),
    ["--effort", "push-q3"],
  )
  guard prog is LedgerReportProgress(p) else {
    fail("expected LedgerReportProgress")
  }
  let out = @request.Request::parse(
    @contracts.Command::Ledger(Report(Outcomes)),
    ["--release", "v1.0.0", "--effort", "push-q3", "--scope", "private"],
  )
  guard out is LedgerReportOutcomes(o) else {
    fail("expected LedgerReportOutcomes")
  }
  let hist = @request.Request::parse(
    @contracts.Command::Ledger(Report(History)),
    ["--discovery", "offline-search", "--effort", "push-q3"],
  )
  guard hist is LedgerReportHistory(hi) else {
    fail("expected LedgerReportHistory")
  }
  let reb = @request.Request::parse(
    @contracts.Command::Ledger(Report(RebuildIndex)),
    ["--scope", "published", "--format", "jsonl"],
  )
  guard reb is LedgerReportRebuildIndex(r) else {
    fail("expected LedgerReportRebuildIndex")
  }
  let bad_scope : Result[@request.Request, @request.UsageError] = Ok(
    @request.Request::parse(@contracts.Command::Ledger(Report(Handoffs)), [
      "--scope", "bogus",
    ]),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s.expect(h.scope).to_equal(@app.WireReportScope::Published)
    s
    .expect(h.discovery_id.map(d => d.to_string()))
    .to_equal(Some("offline-search"))
    s.expect(h.instance.format).to_equal(@request.OutputFormat::Jsonl)
    s.expect(p.scope).to_equal(@app.WireReportScope::Private)
    s.expect(p.effort_id.map(e => e.to_string())).to_equal(Some("push-q3"))
    s.expect(o.release.map(r => r.to_string())).to_equal(Some("v1.0.0"))
    s.expect(o.effort_id.map(e => e.to_string())).to_equal(Some("push-q3"))
    s
    .expect(hi.discovery_id.map(d => d.to_string()))
    .to_equal(Some("offline-search"))
    s.expect(hi.effort_id.map(e => e.to_string())).to_equal(Some("push-q3"))
    s.expect(r.scope).to_equal(@app.WireReportScope::Published)
    s.expect(r.instance.format).to_equal(@request.OutputFormat::Jsonl)
    s.expect(bad_scope is Err(_)).to_be_true()
  })
}

///|
test "ledger archive request parser handles complete, hold, preview, confirm, compact, show, and restore" {
  let complete = @request.Request::parse(
    @contracts.Command::Ledger(Archive(Complete)),
    [
      "--effort", "camp-search", "--disposition", "delivered", "--producer", "pm:alex",
      "--rationale", "Campaign goals met", "--format", "jsonl",
    ],
  )
  guard complete is LedgerArchiveComplete(c) else {
    fail("expected LedgerArchiveComplete")
  }
  let hold = @request.Request::parse(
    @contracts.Command::Ledger(Archive(Hold)),
    [
      "place", "hold-audit-1", "--effort", "camp-search", "--producer", "legal:pat",
      "--rationale", "Pending quarterly audit",
    ],
  )
  guard hold is LedgerArchiveHold(h) else { fail("expected LedgerArchiveHold") }
  let preview = @request.Request::parse(
    @contracts.Command::Ledger(Archive(Preview)),
    [
      "--scope", "private", "--detail-class", "local-attempt-detail", "--effort",
      "camp-search", "--format", "jsonl",
    ],
  )
  guard preview is LedgerArchivePreview(p) else {
    fail("expected LedgerArchivePreview")
  }
  let digest_str = "sha256:" + "a".repeat(64)
  let confirm = @request.Request::parse(
    @contracts.Command::Ledger(Archive(Confirm)),
    [
      "--effort", "camp-search", "--scope", "private", "--expected-digest", digest_str,
      "--retain-snapshot",
    ],
  )
  guard confirm is LedgerArchiveConfirm(cf) else {
    fail("expected LedgerArchiveConfirm")
  }
  let compact = @request.Request::parse(
    @contracts.Command::Ledger(Archive(Compact)),
    [
      "arc-eff-camp-search-11223344", "--detail-class", "local-attempt-detail", "--expected-digest",
      digest_str,
    ],
  )
  guard compact is LedgerArchiveCompact(cp) else {
    fail("expected LedgerArchiveCompact")
  }
  let show = @request.Request::parse(
    @contracts.Command::Ledger(Archive(Show)),
    ["arc-eff-camp-search-11223344", "--include-attempts", "--format", "jsonl"],
  )
  guard show is LedgerArchiveShow(sh) else {
    fail("expected LedgerArchiveShow")
  }
  let restore = @request.Request::parse(
    @contracts.Command::Ledger(Archive(Restore)),
    ["arc-eff-camp-search-11223344"],
  )
  guard restore is LedgerArchiveRestore(rs) else {
    fail("expected LedgerArchiveRestore")
  }
  let conflict_subject : Result[@request.Request, @request.UsageError] = Ok(
    @request.Request::parse(@contracts.Command::Ledger(Archive(Complete)), [
      "--effort", "camp-search", "--discovery", "offline-search", "--disposition",
      "delivered", "--producer", "pm:alex", "--rationale", "Conflicting subjects",
    ]),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s.expect(c.subject.key()).to_equal("effort:camp-search")
    s.expect(c.disposition).to_equal(@app.WireDisposition::Delivered)
    s.expect(c.instance.format).to_equal(@request.OutputFormat::Jsonl)
    s.expect(h.hold_id.to_string()).to_equal("hold-audit-1")
    s.expect(h.action).to_equal(@app.WireRetentionHoldAction::Place)
    s.expect(p.scope).to_equal(@app.WireReportScope::Private)
    s
    .expect(p.detail_class)
    .to_equal(@app.WireRetentionDetailClass::LocalAttemptDetail)
    s
    .expect(p.subject.map(sub => sub.key()))
    .to_equal(Some("effort:camp-search"))
    s.expect(cf.expected_digest.to_string()).to_equal(digest_str)
    s.expect(cf.retain_snapshot).to_be_true()
    s.expect(cp.archive_id.to_string()).to_equal("arc-eff-camp-search-11223344")
    s.expect(cp.expected_digest.to_string()).to_equal(digest_str)
    s
    .expect(sh.archive_id.map(id => id.to_string()))
    .to_equal(Some("arc-eff-camp-search-11223344"))
    s.expect(sh.include_attempts).to_be_true()
    s.expect(rs.archive_id.to_string()).to_equal("arc-eff-camp-search-11223344")
    s
    .expect(conflict_subject is Err(Conflict("--discovery", "--effort")))
    .to_be_true()
  })
}

///|
fn parse_effort_entity(text : String) -> (String, String) raise {
  guard @request.parse_ledger_entity_spec("--to", text)
    is Effort(effort_id~, effort_kind~) else {
    fail("expected an effort")
  }
  (effort_kind.to_json().stringify(), effort_id.to_string())
}

///|
test "the last colon of an effort reference divides the kind and the identifier" {
  let rows : ReadOnlyArray[(String, String)] = [
    ("effort:urn:acme:track:E1", "\"urn:acme:track\""),
    (
      "effort:https://acme.example/terms#Track:E1", "\"https://acme.example/terms#Track\"",
    ),
    ("effort:Discovery Track:E1", "\"Discovery Track\""),
    ("effort:Epik:E1", "\"Epik\""),
    ("effort:epic:E1", "\"Epic\""),
    ("effort:Feature-Push:E1", "\"FeaturePush\""),
  ]
  @expect.expect_all(s => {
    for row in rows {
      let (text, kind) = row
      s.expect(parse_effort_entity(text)).to_equal((kind, "E1"))
    }
  })
  for text in ["effort:E1", "effort::E1", "effort:epic:", "effort:epic:E 1"] {
    let refused = Some(@request.parse_ledger_entity_spec("--to", text)) catch {
      InvalidValue("--to", _, _) => None
      err => raise err
    }
    assert_true(refused is None)
  }
}

///|
test "the command sends another name of a kind as it is" {
  let effort = @request.Request::parse(@contracts.Command::Ledger(Effort), [
    "E1", "--effort-kind", "Discovery Track", "--title", "Offline Search", "--producer",
    "pm:alex", "--rationale", "Find out what people need",
  ])
  guard effort is LedgerEffort(e) else { fail("expected LedgerEffort") }
  assert_eq(e.effort_kind.to_json().stringify(), "\"Discovery Track\"")
}

///|
test "a milestone reference has the identifier of its document" {
  guard @request.parse_ledger_entity_spec("--to", "milestone:traceable-intake")
    is Milestone(milestone_id~) else {
    fail("expected a milestone")
  }
  assert_eq(milestone_id.to_string(), "traceable-intake")
  let refused : ReadOnlyArray[(String, String)] = [
    ("milestone:", "the milestone id \"\" is invalid"),
    ("milestone:kb/plans/beta.md", "the milestone id"),
    ("milestone:a b", "the milestone id"),
    ("mile:beta", "artifact, or milestone"),
    ("beta", "milestone:<id>"),
  ]
  for row in refused {
    let (text, reason) = row
    let found = Some(@request.parse_ledger_entity_spec("--to", text)) catch {
      InvalidValue("--to", _, detail) => {
        assert_true(detail.contains(reason), msg=detail)
        None
      }
      err => raise err
    }
    assert_true(found is None)
  }
}

///|
test "ledger check reads a project, an instance and a format" {
  let parse = args => {
    @request.Request::parse(@contracts.Command::Ledger(Check), args)
  }
  for
    args in [
      ["search", "--format", "jsonl"],
      ["--project=search", "--format=jsonl"],
    ] {
    guard parse(args) is LedgerCheck(r) else { fail("expected LedgerCheck") }
    assert_eq(r.project, Some("search"))
    assert_true(r.instance.format is Jsonl)
  }
  guard parse([])
    is LedgerCheck({ project: None, instance: { format: Text, .. }, }) else {
    fail("expected the project of the current folder")
  }
  let refused = args => {
    try parse(args) catch {
      err => Some(err)
    } noraise {
      _ => None
    }
  }
  assert_true(refused(["--repair"]) is Some(UnknownOption("--repair")))
  assert_true(refused(["a", "b"]) is Some(UnexpectedArgument("b")))
}

///|
test "ledger repair preview, confirm, and undo parse per-record choices and digest" {
  let digest = "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let preview = @request.Request::parse(
    @contracts.Command::Ledger(Repair(Preview)),
    [
      "search", "--choice", "g_links.jsonl:12=set-aside", "--choice", "g_links.jsonl@14=restore",
      "--choice", "manifest.json=rebuild", "--choice", "g_links.jsonl:20=keep:21",
      "--choice", "g_links.jsonl:25=force-set-aside", "--producer", "pm:alex", "--reason",
      "Lost line", "--format", "jsonl",
    ],
  )
  guard preview is LedgerRepairPreview(p) else {
    fail("expected LedgerRepairPreview")
  }
  assert_eq(p.project, Some("search"))
  assert_eq(p.producer.to_string(), "pm:alex")
  assert_eq(p.choices.length(), 5)
  assert_true(p.choices[0].target is StreamLine(file="g_links.jsonl", line=12))
  assert_true(p.choices[0].decision is SetAside(..))
  assert_true(p.choices[1].target is MissingPosition(file="g_links.jsonl", ..))
  assert_true(p.choices[1].decision is Restore)
  assert_true(p.choices[2].target is LedgerFile(file="manifest.json"))
  assert_true(p.choices[2].decision is Rebuild)
  assert_true(p.choices[3].decision is KeepLine(line=21))
  assert_true(p.choices[4].treat_newer_as_damaged)
  assert_true(p.instance.format is Jsonl)

  let confirm = @request.Request::parse(
    @contracts.Command::Ledger(Repair(Confirm)),
    [
      "search", "--digest", digest, "--choice", "g_links.jsonl:12=set-aside", "--producer",
      "pm:alex",
    ],
  )
  guard confirm is LedgerRepairConfirm(c) else {
    fail("expected LedgerRepairConfirm")
  }
  assert_eq(c.expected_digest.to_string(), digest)
  assert_eq(c.choices.length(), 1)

  let missing_digest : Result[@request.Request, @request.UsageError] = Ok(
    @request.Request::parse(@contracts.Command::Ledger(Repair(Confirm)), [
      "search",
    ]),
  ) catch {
    err => Err(err)
  }
  assert_true(missing_digest is Err(MissingArgument("--digest")))

  let undo = @request.Request::parse(@contracts.Command::Ledger(Repair(Undo)), [
    "rep-1", "search", "--producer", "pm:alex",
  ])
  guard undo is LedgerRepairUndo(u) else { fail("expected LedgerRepairUndo") }
  assert_eq(u.repair_id.to_string(), "rep-1")
  assert_eq(u.project, Some("search"))
  assert_eq(u.producer.to_string(), "pm:alex")
}
