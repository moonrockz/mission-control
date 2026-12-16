// The kinds of effort in stored records, in decisions and in the shared journal
// (`honor-declared-subtypes`, design LED-1, LED-2, LED-4 and LED-5).

///|
fn kind_project() -> @app.ProjectId raise {
  @app.ProjectId("urn:mc:proj:search-11223344")
}

///|
fn declared_kind(
  iri : String,
  label : String,
  ancestor~ : @app.EffortKindAncestor = Effort,
) -> @workflow_ledger.EffortKind raise {
  Declared(@app.DeclaredEffortKind(iri~, label~, ancestor~))
}

///|
let track_iri : String = "https://acme.example/terms#DiscoveryTrack"

///|
fn discovery_track() -> @workflow_ledger.EffortKind raise {
  declared_kind(track_iri, "Discovery Track")
}

///|
/// The kind of a command that gives this text.
fn named(text : String) -> @workflow_ledger.EffortKind raise {
  @workflow_ledger.EffortKind::of_wire(@app.WireEffortKind::of_text(text))
}

///|
fn register(
  effort : String,
  kind : @workflow_ledger.EffortKind,
  title~ : String = "Offline Search",
) -> @workflow_ledger.LedgerLinkCommand raise {
  RegisterEffort(
    fact_id=@workflow_ledger.FactId("f-\{effort}"),
    project=kind_project(),
    effort_id=@workflow_ledger.EffortId(effort),
    kind~,
    title=@workflow_ledger.DiscoveryTitle(title),
    provenance=mk_prov(),
  )
}

///|
fn effort_ref(
  effort : String,
  kind : @workflow_ledger.EffortKind,
) -> @workflow_ledger.LedgerEntityRef raise {
  Effort(
    project=kind_project(),
    effort_id=@workflow_ledger.EffortId(effort),
    kind~,
  )
}

///|
/// Links a work item to the effort.
fn contribute(
  link : String,
  effort : String,
  kind : @workflow_ledger.EffortKind,
) -> @workflow_ledger.LedgerLinkCommand raise {
  AddLink(
    fact_id=@workflow_ledger.FactId("f-\{link}"),
    link_id=@workflow_ledger.LinkId(link),
    from_ref=WorkItem(
      project=kind_project(),
      work_item_id=@workflow_ledger.WorkItemKey("bead-\{link}"),
    ),
    to_ref=effort_ref(effort, kind),
    relation=ContributesTo,
    provenance=mk_prov(),
  )
}

///|
fn assess(
  effort : String,
  kind : @workflow_ledger.EffortKind,
) -> @workflow_ledger.LedgerLinkCommand raise {
  RecordObservation(
    fact_id=@workflow_ledger.FactId("o-\{effort}"),
    observation=OutcomeAssessed(
      subject=effort_ref(effort, kind),
      status=Achieved,
      summary=@workflow_ledger.Rationale("The goal is achieved"),
    ),
    provenance=mk_prov(),
  )
}

///|
/// A dictionary that gives the kind for each name.
fn dictionary(
  names : ReadOnlyArray[(String, @workflow_ledger.EffortKind)],
  declared~ : ReadOnlyArray[String] = ["Discovery Track"],
) -> @workflow_ledger.EffortKinds {
  let answers : Map[String, Result[@workflow_ledger.EffortKind, String]] = Map([])
  for entry in names {
    answers[entry.0] = Ok(entry.1)
  }
  @workflow_ledger.EffortKinds(answers~, declared~)
}

///|
fn decide_with(
  state : @workflow_ledger.LedgerLinkState,
  command : @workflow_ledger.LedgerLinkCommand,
  kinds : @workflow_ledger.EffortKinds,
) -> @workflow_ledger.LedgerLinkState raise {
  match @workflow_ledger.decide_links(state, command, kinds~) {
    Ok(events) => apply_link_events(state, events)
    Err(rejection) => fail(rejection.message())
  }
}

///|
fn refusal(
  state : @workflow_ledger.LedgerLinkState,
  command : @workflow_ledger.LedgerLinkCommand,
  kinds : @workflow_ledger.EffortKinds,
) -> String {
  match @workflow_ledger.decide_links(state, command, kinds~) {
    Ok(_) => "accepted"
    Err(rejection) => {
      let code = @workflow_ledger.link_rejection_to_wire_code(rejection)
      "\{@debug.to_string(code)}: \{rejection.message()}"
    }
  }
}

///|
/// The number of work items that the progress of the effort counts.
fn work_items(
  state : @workflow_ledger.LedgerLinkState,
  effort : String,
) -> (String, Int32) raise {
  let view = @workflow_ledger.link_state_to_wire_view(
    state,
    verified_at=@app.UnixMillis(1_700_000_000_000L),
  )
  for record in view.efforts {
    if record.effort_id.to_string() == effort {
      return (record.effort_kind.label(), record.distinct_work_item_count)
    }
  }
  fail("no effort \{effort}")
}

///|
/// The JSON forms of LED-1 and the kind that each one gives.
fn kind_forms() -> ReadOnlyArray[(String, @workflow_ledger.EffortKind)] raise {
  let planned : @app.WireEffortKind = @json.from_json(
    @json.parse("{\"Planned\":{\"quarter\":4}}"),
  )
  [
    ("\"Epic\"", Epic),
    ("\"Sprint\"", Sprint),
    ("\"Spree\"", Spree),
    ("\"FeaturePush\"", FeaturePush),
    ("\"Campaign\"", Campaign),
    (
      "{\"Declared\":{\"iri\":\"https://acme.example/terms#DiscoveryTrack\",\"label\":\"Discovery Track\",\"ancestor\":\"Effort\"}}",
      discovery_track(),
    ),
    ("\"Roadmap\"", named("Roadmap")),
    (
      "{\"Planned\":{\"quarter\":4}}",
      @workflow_ledger.EffortKind::of_wire(planned),
    ),
  ]
}

///|
/// The events that hold a kind: a registration, a link and an observation.
fn events_with(
  kind : @workflow_ledger.EffortKind,
) -> ReadOnlyArray[@workflow_ledger.LedgerLinkEvent] raise {
  [
    EffortRegistered(
      fact_id=@workflow_ledger.FactId("f-1"),
      project=kind_project(),
      effort_id=@workflow_ledger.EffortId("E1"),
      kind~,
      title=@workflow_ledger.DiscoveryTitle("Offline Search"),
      provenance=mk_prov(),
    ),
    LinkAdded(
      fact_id=@workflow_ledger.FactId("f-2"),
      link_id=@workflow_ledger.LinkId("l-1"),
      from_ref=effort_ref("E2", kind),
      to_ref=effort_ref("E1", kind),
      relation=ContributesTo,
      provenance=mk_prov(),
    ),
    ObservationRecorded(
      fact_id=@workflow_ledger.FactId("f-3"),
      observation=OutcomeAssessed(
        subject=effort_ref("E1", kind),
        status=Achieved,
        summary=@workflow_ledger.Rationale("The goal is achieved"),
      ),
      provenance=mk_prov(),
    ),
  ]
}

///|
test "each kind has the same JSON in private events, references and the shared journal" {
  for form in kind_forms() {
    let (json, kind) = form
    let member_text = "\"effort_kind\":\{json}"
    for event in events_with(kind) {
      let stored = @workflow_ledger.encode_link_event_json(event).stringify()
      assert_true(stored.contains(member_text))
      let read = @workflow_ledger.decode_link_event_json(@json.parse(stored))
      assert_eq(read, event)
      assert_eq(
        @workflow_ledger.encode_link_event_json(read).stringify(),
        stored,
      )
      guard @workflow_ledger.project_link_event_for_export(event) is Ok(payload) else {
        fail("the event is not exported: \{stored}")
      }
      let shared = @workflow_ledger.encode_shareable_fact_bytes(payload)
      assert_true(@utf8.decode(shared).contains(member_text))
      let shared_again = @workflow_ledger.decode_shareable_fact_bytes(shared)
      assert_eq(
        @workflow_ledger.encode_shareable_fact_bytes(shared_again),
        shared,
      )
    }
  }
}

///|
test "a reply has the same JSON for each kind" {
  for form in kind_forms() {
    let (json, kind) = form
    let state = apply_link_events(
      @workflow_ledger.LedgerLinkState::initial(kind_project()),
      events_with(kind),
    )
    let view = @workflow_ledger.link_state_to_wire_view(
      state,
      verified_at=@app.UnixMillis(1_700_000_000_000L),
    )
    let text = view.to_json().stringify()
    assert_eq(text.split("\"effort_kind\":\{json}").count(), 5)
    let again : @app.WireLedgerLinksView = @json.from_json(@json.parse(text))
    assert_eq(again, view)
  }
}

///|
/// The private events that v0.18.0 wrote for a feature push, one on each line.
let v0_18_events : String =
  #|{"schema_version":1,"event":{"EffortRegistered":{"fact_id":"f-1","project":"urn:mc:proj:search-11223344","effort_id":"push-q3","effort_kind":"FeaturePush","title":"Q3 push","provenance":{"producer":"mission-control-test","source":"github.com","source_revision":"rev-1","observed_at":"1700000000000","rationale":"recorded in test"}}}}
  #|{"schema_version":1,"event":{"LinkAdded":{"fact_id":"f-2","link_id":"l-1","from_ref":{"WorkItem":{"project":"urn:mc:proj:search-11223344","work_item_id":"bead-1"}},"to_ref":{"Effort":{"project":"urn:mc:proj:search-11223344","effort_id":"push-q3","effort_kind":"FeaturePush"}},"relation":"ContributesTo","provenance":{"producer":"mission-control-test","source":"github.com","source_revision":"rev-1","observed_at":"1700000000000","rationale":"recorded in test"}}}}
  #|{"schema_version":1,"event":{"ObservationRecorded":{"fact_id":"f-3","observation":{"OutcomeAssessed":{"subject":{"Effort":{"project":"urn:mc:proj:search-11223344","effort_id":"push-q3","effort_kind":"FeaturePush"}},"status":"Achieved","summary":"Shipped"}},"provenance":{"producer":"mission-control-test","source":"github.com","source_revision":"rev-1","observed_at":"1700000000000","rationale":"recorded in test"}}}}

///|
/// The facts that v0.18.0 published for the same events.
let v0_18_facts : String =
  #|{"schema_version":1,"fact":{"EffortPublished":{"fact_id":"f-1","project":"urn:mc:proj:search-11223344","effort_id":"push-q3","effort_kind":"FeaturePush","title":"Q3 push","provenance":{"producer":"mission-control-test","source":"github.com","source_revision":"rev-1","observed_at":"1700000000000","rationale":"recorded in test"}}}}
  #|{"schema_version":1,"fact":{"LinkAddedPublished":{"fact_id":"f-2","link_id":"l-1","from_ref":{"WorkItem":{"project":"urn:mc:proj:search-11223344","work_item_id":"bead-1"}},"to_ref":{"Effort":{"project":"urn:mc:proj:search-11223344","effort_id":"push-q3","effort_kind":"FeaturePush"}},"relation":"ContributesTo","provenance":{"producer":"mission-control-test","source":"github.com","source_revision":"rev-1","observed_at":"1700000000000","rationale":"recorded in test"}}}}
  #|{"schema_version":1,"fact":{"ObservationPublished":{"fact_id":"f-3","observation":{"OutcomeAssessed":{"subject":{"Effort":{"project":"urn:mc:proj:search-11223344","effort_id":"push-q3","effort_kind":"FeaturePush"}},"status":"Achieved","summary":"Shipped"}},"provenance":{"producer":"mission-control-test","source":"github.com","source_revision":"rev-1","observed_at":"1700000000000","rationale":"recorded in test"}}}}

///|
test "the records of v0.18.0 read and write with the same bytes" {
  let state = Ref(@workflow_ledger.LedgerLinkState::initial(kind_project()))
  for line in v0_18_events.split("\n") {
    let text = line.to_owned()
    let event = @workflow_ledger.decode_link_event_json(@json.parse(text))
    assert_eq(@workflow_ledger.encode_link_event_json(event).stringify(), text)
    state.val = apply_link_events(state.val, [event])
  }
  assert_eq(work_items(state.val, "push-q3"), ("FeaturePush", 1))
  for line in v0_18_facts.split("\n") {
    let bytes = @utf8.encode(line)
    assert_eq(
      @workflow_ledger.encode_shareable_fact_bytes(
        @workflow_ledger.decode_shareable_fact_bytes(bytes),
      ),
      bytes,
    )
  }
}

///|
test "a damaged kind is a corrupt record" {
  let good = @workflow_ledger.encode_link_event_json(events_with(Epic)[0]).stringify()
  let damaged : ReadOnlyArray[String] = [
    "{\"Declared\":{\"label\":\"Track\",\"ancestor\":\"Effort\"}}",
    "{\"Declared\":{\"iri\":\"urn:a:b\",\"label\":\"\{"l".repeat(201)}\",\"ancestor\":\"Effort\"}}",
    "{\"Declared\":{\"iri\":\"urn:\{"i".repeat(2045)}\",\"label\":\"Track\",\"ancestor\":\"Effort\"}}",
    "\"\{"u".repeat(4097)}\"",
    "\"\"",
    "null",
    "{\"Planned\":1,\"Other\":2}",
  ]
  for kind in damaged {
    let text = good.replace(
      old="\"effort_kind\":\"Epic\"",
      new="\"effort_kind\":\{kind}",
    )
    assert_not_eq(text, good)
    let read = Some(@workflow_ledger.decode_link_event_json(@json.parse(text))) catch {
      @workflow_ledger.LedgerCodecError::MalformedEnvelope(reason~) => {
        assert_true(reason.contains("effort_kind"))
        None
      }
      err => fail("\{err}")
    }
    assert_true(read is None)
  }
}

///|
test "a registration stores the kind of the dictionary and refuses an unknown kind" {
  let empty = @workflow_ledger.LedgerLinkState::initial(kind_project())
  let kinds = dictionary([("discovery track", discovery_track())])
  let state = decide_with(
    empty,
    register("E1", named("discovery track")),
    kinds,
  )
  // The command cannot select another label or ancestor for a known IRI.
  let forged = declared_kind(track_iri, "Forged", ancestor=Epic)
  let resolved = decide_with(
    empty,
    register("E2", forged),
    dictionary([(track_iri, discovery_track())]),
  )
  @expect.expect_all(s => {
    s.expect(try! work_items(state, "E1")).to_equal(("Discovery Track", 0))
    s.expect(try! work_items(resolved, "E2")).to_equal(("Discovery Track", 0))
    s
    .expect(refusal(empty, try! register("E3", try! named("Epik")), kinds))
    .to_equal(
      "InvalidInput: The project has no kind of effort 'Epik'. The accepted kinds are: Epic, Sprint, Spree, FeaturePush, Campaign, Discovery Track.",
    )
    s
    .expect(
      refusal(
        empty,
        try! register("E3", try! discovery_track()),
        @workflow_ledger.EffortKinds(),
      ),
    )
    .to_contain("no kind of effort 'Discovery Track'")
  })
}

///|
test "a refusal says why a kind is not available and lists no more than 20 declared kinds" {
  let empty = @workflow_ledger.LedgerLinkState::initial(kind_project())
  let many : Array[String] = []
  for i in 0..<25 {
    many.push("Kind \{i}")
  }
  let answers : Map[String, Result[@workflow_ledger.EffortKind, String]] = Map([])
  answers["Long"] = Err("the label is too long")
  let listed = refusal(
    empty,
    register("E1", named("Epik")),
    @workflow_ledger.EffortKinds(
      declared=ReadOnlyArray::from_array(many),
      more_declared=3,
    ),
  )
  @expect.expect_all(s => {
    s.expect(listed).to_contain("Kind 19, 8 more.")
    s.expect(listed).not().to_contain("Kind 20")
    s
    .expect(
      refusal(
        empty,
        try! register("E1", try! named("Long")),
        @workflow_ledger.EffortKinds(answers~),
      ),
    )
    .to_contain("the label is too long")
    s
    .expect(
      refusal(
        empty,
        try! register("E1", try! named("Discovery Track")),
        @workflow_ledger.EffortKinds(unavailable="the folder is missing"),
      ),
    )
    .to_contain("the folder is missing")
  })
}

///|
test "a link and an observation store the kind of the registration" {
  let registered = decide_with(
    @workflow_ledger.LedgerLinkState::initial(kind_project()),
    register("E1", named("Discovery Track")),
    dictionary([("Discovery Track", discovery_track())]),
  )
  let renamed = declared_kind(track_iri, "Research Track", ancestor=Epic)
  let none = @workflow_ledger.EffortKinds()
  // Each row is a name for the same kind and the dictionary at that time.
  let names : ReadOnlyArray[
    (String, @workflow_ledger.EffortKind, @workflow_ledger.EffortKinds),
  ] = [
    ("the recorded label without a declaration", named("Discovery Track"), none),
    ("another case", named("discovery TRACK"), none),
    ("the IRI as text", named(track_iri), none),
    ("the recorded value", discovery_track(), none),
    ("the new value", renamed, none),
    (
      "the new label",
      named("Research Track"),
      dictionary([("Research Track", renamed)], declared=["Research Track"]),
    ),
    (
      "the old label, which another class now has",
      named("Discovery Track"),
      dictionary([
        ("Discovery Track", declared_kind("urn:acme:other", "Discovery Track")),
      ]),
    ),
    (
      "the old label when the dictionary is not available",
      named("Discovery Track"),
      @workflow_ledger.EffortKinds(unavailable="the folder is missing"),
    ),
  ]
  let mut state = registered
  let mut count = 0
  for row in names {
    let (_, kind, kinds) = row
    count += 1
    state = decide_with(state, contribute("l-\{count}", "E1", kind), kinds)
    assert_eq(work_items(state, "E1"), ("Discovery Track", count))
    // The stored text is the text of the registration and not of the command.
    let stored = state.links()[count - 1].to_ref()
    guard stored is Effort(kind=stored_kind, ..) else { fail("no effort") }
    assert_eq(
      stored_kind.to_wire().to_json().stringify(),
      discovery_track().to_wire().to_json().stringify(),
    )
    // A repeated command with another name for the same kind changes nothing.
    assert_eq(
      @workflow_ledger.decide_links(
        state,
        contribute("l-\{count}", "E1", discovery_track()),
      ),
      Ok([]),
    )
  }
  let assessed = decide_with(
    state,
    assess("E1", named("Discovery Track")),
    none,
  )
  guard assessed.observations()[0].observation()
    is OutcomeAssessed(subject=Effort(kind~, ..), ..) else {
    fail("no outcome")
  }
  assert_eq(kind.label(), "Discovery Track")
  // The same assessment with the IRI is a repeated command.
  assert_eq(
    @workflow_ledger.decide_links(assessed, assess("E1", named(track_iri))),
    Ok([]),
  )
}

///|
test "another kind than the kind of the registration is refused" {
  let kinds = dictionary([
    ("Discovery Track", discovery_track()),
    ("Support Track", declared_kind("urn:acme:support", "Support Track")),
  ])
  let mut state = @workflow_ledger.LedgerLinkState::initial(kind_project())
  state = decide_with(state, register("E1", Epic), kinds)
  state = decide_with(state, register("T1", named("Discovery Track")), kinds)
  @expect.expect_all(s => {
    s
    .expect(refusal(state, try! contribute("l-1", "E1", Sprint), kinds))
    .to_equal("InvalidInput: Effort 'E1' has the kind 'Epic' and not 'Sprint'.")
    s
    .expect(refusal(state, try! assess("E1", Sprint), kinds))
    .to_contain("has the kind 'Epic'")
    s
    .expect(
      refusal(
        state,
        try! contribute("l-1", "T1", try! named("Support Track")),
        kinds,
      ),
    )
    .to_contain("has the kind 'Discovery Track' and not 'Support Track'")
    s
    .expect(refusal(state, try! contribute("l-1", "T1", Epic), kinds))
    .to_contain("has the kind 'Discovery Track'")
    // Another effort needs an accepted kind.
    s
    .expect(refusal(state, try! contribute("l-1", "E9", Sprint), kinds))
    .to_equal("accepted")
    s
    .expect(
      refusal(
        state,
        try! contribute("l-1", "E9", try! named("Support Track")),
        kinds,
      ),
    )
    .to_equal("accepted")
    s
    .expect(
      refusal(state, try! contribute("l-1", "E9", try! named("Epik")), kinds),
    )
    .to_contain("no kind of effort 'Epik'")
  })
}

///|
test "a repeated registration stays accepted after the declaration is removed" {
  let state = decide_with(
    @workflow_ledger.LedgerLinkState::initial(kind_project()),
    register("E1", named("Discovery Track")),
    dictionary([("Discovery Track", discovery_track())]),
  )
  let none = @workflow_ledger.EffortKinds()
  assert_eq(
    @workflow_ledger.decide_links(
      state,
      register("E1", named("Discovery Track")),
      kinds=none,
    ),
    Ok([]),
  )
  assert_true(
    refusal(state, register("E1", Epic), none).has_prefix("EffortAlreadyExists"),
  )
}

///|
test "a command asks the dictionary only for names that are not built in" {
  let names = fn(command : @workflow_ledger.LedgerLinkCommand) {
    command.effort_kind_names()
  }
  assert_true(names(register("E1", Epic)).is_empty())
  assert_eq(names(register("E1", named("Discovery Track"))), ["Discovery Track"])
  assert_eq(names(assess("E1", discovery_track())), [track_iri])
  let both : @workflow_ledger.LedgerLinkCommand = AddLink(
    fact_id=@workflow_ledger.FactId("f-1"),
    link_id=@workflow_ledger.LinkId("l-1"),
    from_ref=effort_ref("E1", named("A")),
    to_ref=effort_ref("E2", named("A")),
    relation=ContributesTo,
    provenance=mk_prov(),
  )
  assert_eq(names(both), ["A"])
}

///|
test "a kind with a private path is not exported and its text is not in the preview" {
  let planned : @app.WireEffortKind = @json.from_json(
    @json.parse("{\"Planned\":{\"file\":\"/opt/canary/track\"}}"),
  )
  let private_kinds : ReadOnlyArray[@workflow_ledger.EffortKind] = [
    declared_kind("file:///home/alice/canary/track", "Track"),
    declared_kind("urn:acme:track", "C:\\Users\\alice\\canary"),
    declared_kind("urn:acme:track", "\\\\server\\canary\\track"),
    declared_kind("urn:acme:track", "~/canary/track"),
    named("/home/alice/canary/track"),
    @workflow_ledger.EffortKind::of_wire(planned),
  ]
  for kind in private_kinds {
    let plan = kind_plan(events_with(kind))
    assert_eq(plan.batches().length(), 0)
    assert_eq(plan.excluded().length(), 3)
    for notice in plan.excluded() {
      assert_eq(notice.reason(), PrivatePath)
      assert_false(notice.detail().contains("canary"))
    }
    let preview = @workflow_ledger.publication_plan_to_wire(
      plan,
      verified_at=@app.UnixMillis(1_700_000_000_000L),
    )
    assert_false(preview.to_json().stringify().contains("canary"))
  }
}

///|
test "a kind with a public IRI is in the exported bytes" {
  let plan = kind_plan(events_with(discovery_track()))
  assert_eq(plan.excluded().length(), 0)
  assert_eq(plan.batches().length(), 1)
  let events = plan.batches()[0].batch().events
  assert_eq(events.length(), 3)
  for event in events {
    assert_true(@utf8.decode(event.payload).contains(track_iri))
  }
}

///|
fn kind_plan(
  events : ReadOnlyArray[@workflow_ledger.LedgerLinkEvent],
) -> @workflow_ledger.PublicationPlan raise {
  let stored : Array[@workflow_ledger.StoredLinkEvent] = []
  for event in events {
    stored.push(
      @workflow_ledger.StoredLinkEvent(
        sequence=stored.length().to_int64() + 1L,
        recorded_at=@app.UnixMillis(1_700_000_000_000L),
        event~,
      ),
    )
  }
  @workflow_ledger.plan_publication(
    project=kind_project(),
    workspace=@app.WorkspaceId("urn:mc:ws:main-11223344"),
    branch=@workflow_ledger.JournalBranchName::default_branch(),
    selection=AllEligible,
    discoveries=[],
    links=ReadOnlyArray::from_array(stored),
    published_history=@journal.History::from_committed([]),
    pending_batches=[],
  )
}
