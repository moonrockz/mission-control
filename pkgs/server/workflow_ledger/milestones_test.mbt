// Milestones and workstreams in the ledger (`add-planning-concepts`, design
// LED-1 to LED-4).

///|
fn milestone_ref(id : String) -> @workflow_ledger.LedgerEntityRef raise {
  Milestone(
    project=kind_project(),
    milestone_id=@workflow_ledger.MilestoneId(id),
  )
}

///|
fn work_ref(id : String) -> @workflow_ledger.LedgerEntityRef raise {
  WorkItem(
    project=kind_project(),
    work_item_id=@workflow_ledger.WorkItemKey(id),
  )
}

///|
fn pull_request_ref(number : Int32) -> @workflow_ledger.PullRequestRef raise {
  @workflow_ledger.PullRequestRef(
    project=kind_project(),
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-lib"),
    number=@workflow_ledger.PullRequestNumber(number),
  )
}

///|
fn link(
  id : String,
  from_ref : @workflow_ledger.LedgerEntityRef,
  to_ref : @workflow_ledger.LedgerEntityRef,
  relation~ : @workflow_ledger.LinkRelation = ContributesTo,
) -> @workflow_ledger.LedgerLinkCommand raise {
  AddLink(
    fact_id=@workflow_ledger.FactId("f-\{id}"),
    link_id=@workflow_ledger.LinkId(id),
    from_ref~,
    to_ref~,
    relation~,
    provenance=mk_prov(),
  )
}

///|
fn outcome(
  fact : String,
  subject : @workflow_ledger.LedgerEntityRef,
) -> @workflow_ledger.LedgerLinkCommand raise {
  RecordObservation(
    fact_id=@workflow_ledger.FactId(fact),
    observation=OutcomeAssessed(
      subject~,
      status=Achieved,
      summary=@workflow_ledger.Rationale("Each condition is true"),
    ),
    provenance=mk_prov(),
  )
}

///|
/// Documents of milestones, each with its identifier and an archived mark.
fn documents(
  entries : ReadOnlyArray[(String, Bool)],
) -> @workflow_ledger.MilestoneDocuments {
  @workflow_ledger.MilestoneDocuments(
    documents=ReadOnlyArray::from_array(
      entries
      .iter()
      .mapi((index, entry) => @workflow_ledger.MilestoneDocument::{
        id: try! @workflow_ledger.MilestoneId(entry.0),
        name: "kb/plans:/\{entry.0}-\{index}.md",
        archived: entry.1,
      })
      .collect(),
    ),
  )
}

///|
fn answer(
  state : @workflow_ledger.LedgerLinkState,
  command : @workflow_ledger.LedgerLinkCommand,
  milestones : @workflow_ledger.MilestoneDocuments,
) -> String {
  match @workflow_ledger.decide_links(state, command, milestones~) {
    Ok(events) => "\{events.length()} recorded"
    Err(rejection) => {
      let code = @workflow_ledger.link_rejection_to_wire_code(rejection)
      "\{code.label()}: \{rejection.message()}"
    }
  }
}

///|
/// The state after commands that the ledger accepts. Each milestone that they
/// name has a document.
fn state_after(
  commands : ArrayView[@workflow_ledger.LedgerLinkCommand],
) -> @workflow_ledger.LedgerLinkState raise {
  let state = Ref(@workflow_ledger.LedgerLinkState::initial(kind_project()))
  let milestones = documents([("beta", false), ("launch", false)])
  for command in commands {
    match @workflow_ledger.decide_links(state.val, command, milestones~) {
      Ok(events) => state.val = apply_link_events(state.val, events)
      Err(rejection) => fail(rejection.message())
    }
  }
  state.val
}

///|
test "a link and an outcome of a milestone have a fixed stored, published and wire form" {
  let provenance = "\"provenance\":{\"producer\":\"mission-control-test\",\"source\":\"github.com\",\"source_revision\":\"rev-1\",\"observed_at\":\"1700000000000\",\"rationale\":\"recorded in test\"}"
  let milestone = "{\"Milestone\":{\"project\":\"urn:mc:proj:search-11223344\",\"milestone_id\":\"beta\"}}"
  let work = "{\"WorkItem\":{\"project\":\"urn:mc:proj:search-11223344\",\"work_item_id\":\"bead-1\"}}"
  let link_body = "\"fact_id\":\"f-l-1\",\"link_id\":\"l-1\",\"from_ref\":\{work},\"to_ref\":\{milestone},\"relation\":\"ContributesTo\",\{provenance}"
  let outcome_body = "\"fact_id\":\"o-1\",\"observation\":{\"OutcomeAssessed\":{\"subject\":\{milestone},\"status\":\"Achieved\",\"summary\":\"Each condition is true\"}},\{provenance}"
  let rows : ReadOnlyArray[(@workflow_ledger.LedgerLinkCommand, String, String)] = [
    (
      link("l-1", work_ref("bead-1"), milestone_ref("beta")),
      "{\"LinkAdded\":{\{link_body}}}",
      "{\"LinkAddedPublished\":{\{link_body}}}",
    ),
    (
      outcome("o-1", milestone_ref("beta")),
      "{\"ObservationRecorded\":{\{outcome_body}}}",
      "{\"ObservationPublished\":{\{outcome_body}}}",
    ),
  ]
  let milestones = documents([("beta", false)])
  for row in rows {
    let (command, stored, published) = row
    guard @workflow_ledger.decide_links(
        @workflow_ledger.LedgerLinkState::initial(kind_project()),
        command,
        milestones~,
      )
      is Ok([event]) else {
      fail("the ledger refused a valid record")
    }
    let text = "{\"schema_version\":1,\"event\":\{stored}}"
    assert_eq(@workflow_ledger.encode_link_event_json(event).stringify(), text)
    assert_eq(@workflow_ledger.decode_link_event_json(@json.parse(text)), event)
    guard @workflow_ledger.project_link_event_for_export(event) is Ok(fact) else {
      fail("the ledger does not publish the record")
    }
    let bytes = @workflow_ledger.encode_shareable_fact_bytes(fact)
    assert_eq(
      @utf8.decode(bytes),
      "{\"schema_version\":1,\"fact\":\{published}}",
    )
    assert_eq(@workflow_ledger.decode_shareable_fact_bytes(bytes), fact)
  }
  let wire : @app.WireLedgerEntityRef = @json.from_json(@json.parse(milestone))
  assert_eq(wire.to_json().stringify(), milestone)
  assert_eq(wire.display(), "milestone:beta")
  assert_eq(milestone_ref("beta").display(), "milestone:beta")
}

///|
test "work contributes to a milestone, and each other link of it is refused" {
  let empty = @workflow_ledger.LedgerLinkState::initial(kind_project())
  let milestones = documents([("beta", false)])
  let beta = milestone_ref("beta")
  let release : @workflow_ledger.LedgerEntityRef = Release(
    project=kind_project(),
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/search-lib"),
    tag=@workflow_ledger.ReleaseTag("v1.0.0"),
  )
  let run : @workflow_ledger.LedgerEntityRef = LiveRun(
    project=kind_project(),
    run_id=@app.LiveRunId("run-1"),
  )
  let revision : @workflow_ledger.LedgerEntityRef = DiscoveryRevision(
    project=kind_project(),
    discovery_id=@workflow_ledger.DiscoveryId("intake"),
    revision=@workflow_ledger.RevisionNumber(1),
  )
  let artifact : @workflow_ledger.LedgerEntityRef = Artifact(
    project=kind_project(),
    source=@workflow_ledger.SourceAuthorityId("ci"),
    source_ref=@workflow_ledger.SourceRef("report.html"),
  )
  let campaign = effort_ref("c", Campaign)
  let sources = [
    campaign,
    work_ref("bead-1"),
    pull_request_ref(1).to_entity_ref(),
    release,
  ]
  for source in sources {
    assert_eq(
      answer(empty, link("l-1", source, beta), milestones),
      "1 recorded",
    )
  }
  for source in [run, revision, artifact] {
    let text = answer(empty, link("l-1", source, beta), milestones)
    assert_true(text.has_prefix("InvalidInput: '\{source.display()}' cannot"))
  }
  let relations : ReadOnlyArray[@workflow_ledger.LinkRelation] = [
    DeliversRevision,
    ExecutesFor,
    ProducesArtifact,
    FeedbackFrom,
    Corrects,
  ]
  for relation in relations {
    let text = answer(empty, link("l-1", campaign, beta, relation~), milestones)
    assert_true(text.contains("Use the relation 'contributes-to'"))
  }
  for target in [campaign, work_ref("bead-1"), beta] {
    for relation in [@workflow_ledger.LinkRelation::ContributesTo, ..relations] {
      let text = answer(empty, link("l-1", beta, target, relation~), milestones)
      assert_true(text.contains("Work contributes to a milestone"))
    }
  }
  assert_eq(answer(empty, outcome("o-1", beta), milestones), "1 recorded")
}

///|
test "a new record needs exactly one active document of the milestone" {
  let empty = @workflow_ledger.LedgerLinkState::initial(kind_project())
  let unread = @workflow_ledger.MilestoneDocuments(
    unread="the folder is missing",
  )
  let many = documents(
    ReadOnlyArray::makei(23, index => ("m-\{index + 100}", false)),
  )
  let rows : ReadOnlyArray[
    (@workflow_ledger.MilestoneDocuments, ReadOnlyArray[String]),
  ] = [
    (
      documents([("traceable-intake", false), ("old", true)]),
      ["'beta'", "The milestones are: traceable-intake."],
    ),
    (documents([]), ["no active milestone document"]),
    (documents([("beta", true)]), ["is archived in 'kb/plans:/beta-0.md'"]),
    (
      documents([("beta", true), ("beta", false)]),
      ["'kb/plans:/beta-0.md' (archived), 'kb/plans:/beta-1.md'"],
    ),
    (
      documents([("beta", false), ("beta", false)]),
      ["'kb/plans:/beta-0.md', 'kb/plans:/beta-1.md'"],
    ),
    (unread, ["the folder is missing"]),
    (many, ["m-119, 3 more."]),
  ]
  for row in rows {
    for
      command in [
        link("l-1", work_ref("bead-1"), milestone_ref("beta")),
        outcome("o-1", milestone_ref("beta")),
      ] {
      let text = answer(empty, command, row.0)
      assert_true(text.has_prefix("InvalidInput: "))
      for part in row.1 {
        assert_true(text.contains(part), msg="\{text} has no \{part}")
      }
    }
  }
  // The profile and the case of the letters have no effect on an identifier.
  assert_true(
    answer(
      empty,
      link("l-1", work_ref("bead-1"), milestone_ref("Beta")),
      documents([("beta", false)]),
    ).contains("The milestones are: beta."),
  )
}

///|
test "a recorded milestone needs no document for a repetition, a removal or a correction" {
  let added = link("l-1", work_ref("bead-1"), milestone_ref("beta"))
  let achieved = outcome("o-1", milestone_ref("beta"))
  let state = state_after([added, achieved])
  let none = documents([])
  let removal : @workflow_ledger.LedgerLinkCommand = RemoveLink(
    fact_id=@workflow_ledger.FactId("r-1"),
    link_id=@workflow_ledger.LinkId("l-1"),
    provenance=mk_prov(),
  )
  let retraction : @workflow_ledger.LedgerLinkCommand = CorrectFact(
    fact_id=@workflow_ledger.FactId("c-1"),
    corrects_fact=@workflow_ledger.FactId("o-1"),
    resolution=Retracted,
    provenance=mk_prov(),
  )
  @expect.expect_all(s => {
    s.expect(answer(state, added, none)).to_equal("0 recorded")
    s.expect(answer(state, achieved, none)).to_equal("0 recorded")
    s.expect(answer(state, removal, none)).to_equal("1 recorded")
    s.expect(answer(state, retraction, none)).to_equal("1 recorded")
    s
    .expect(
      answer(
        state,
        try! link("l-2", try! work_ref("bead-2"), try! milestone_ref("beta")),
        none,
      ),
    )
    .to_contain("no active milestone document")
  })
}

///|
/// The numbers of efforts, work items, pull requests and merged pull requests.
fn counts(
  state : @workflow_ledger.LedgerLinkState,
  entity : @workflow_ledger.LedgerEntityRef,
) -> (Int32, Int32, Int32, Int32) {
  let work = state.contributing_work([entity])[0]
  (
    work.efforts.length(),
    work.work_items.length(),
    work.pull_requests.length(),
    work.merged_pull_requests.length(),
  )
}

///|
test "a milestone counts its work one time through each path" {
  let beta = milestone_ref("beta")
  let first = effort_ref("first", Campaign)
  let second = effort_ref("second", Campaign)
  let shared = pull_request_ref(12)
  let commands = [
    link("a", first, beta),
    link("b", second, beta),
    // The two campaigns are in a circle, and no registration names them.
    link("c", first, second),
    link("d", second, first),
    link("e", shared.to_entity_ref(), first),
    link("f", shared.to_entity_ref(), second),
    link("g", pull_request_ref(13).to_entity_ref(), second),
    link("h", work_ref("bead-1"), beta),
    link("i", work_ref("bead-2"), milestone_ref("launch")),
    RecordObservation(
      fact_id=@workflow_ledger.FactId("o-pr"),
      observation=PullRequestStateObserved(
        pr=shared,
        state=Merged,
        authoritative=true,
      ),
      provenance=mk_prov(),
    ),
  ]
  let state = state_after(commands[:])
  let withdrawn = state_after(
    [
      ..commands,
      RemoveLink(
        fact_id=@workflow_ledger.FactId("r-a"),
        link_id=@workflow_ledger.LinkId("a"),
        provenance=mk_prov(),
      ),
      RemoveLink(
        fact_id=@workflow_ledger.FactId("r-b"),
        link_id=@workflow_ledger.LinkId("b"),
        provenance=mk_prov(),
      ),
    ],
  )
  @expect.expect_all(s => {
    s.expect(counts(state, beta)).to_equal((2, 1, 2, 1))
    s.expect(counts(state, try! milestone_ref("launch"))).to_equal((0, 1, 0, 0))
    s.expect(counts(withdrawn, beta)).to_equal((0, 1, 0, 0))
    // Only an outcome says that a milestone is reached.
    s.expect(state.goal_outcome_for(beta)).to_equal(Unknown)
  })
}

///|
test "two spellings of one repository are one pull request" {
  let beta = milestone_ref("beta")
  let first = effort_ref("first", Campaign)
  let second = effort_ref("second", Campaign)
  let pull_request = (repository : String) => {
    @workflow_ledger.PullRequestRef(
      project=kind_project(),
      forge=@workflow_ledger.ForgeHost("github.com"),
      repository=@workflow_ledger.RepositorySlug(repository),
      number=@workflow_ledger.PullRequestNumber(7),
    )
  }
  let observe = (
    fact : String,
    repository : String,
    state : @workflow_ledger.PullRequestObservedState,
  ) => {
    @workflow_ledger.LedgerLinkCommand::RecordObservation(
      fact_id=@workflow_ledger.FactId(fact),
      observation=PullRequestStateObserved(
        pr=pull_request(repository),
        state~,
        authoritative=true,
      ),
      provenance=mk_prov(),
    )
  }
  let commands = [
    link("a", first, beta),
    link("b", second, beta),
    link("c", pull_request("Acme/Platform").to_entity_ref(), first),
    link("d", pull_request("acme/platform").to_entity_ref(), second),
    observe("o-1", "ACME/platform", Merged),
  ]
  assert_eq(counts(state_after(commands[:]), beta), (2, 0, 1, 1))
  // The latest observation decides, also with a different spelling.
  let reopened = state_after(
    [..commands, observe("o-2", "acme/Platform", Open)],
  )
  assert_eq(counts(reopened, beta), (2, 0, 1, 0))
}

///|
test "a workstream counts the work of its campaigns" {
  let campaign = effort_ref("github-intake", Campaign)
  let stream = effort_ref("work-intake", Workstream)
  let platform = declared_kind(
    "https://acme.example/terms#PlatformStream",
    "Platform Stream",
    ancestor=Workstream,
  )
  let state = state_after([
    register("work-intake", Workstream),
    register("github-intake", Campaign),
    link("a", campaign, stream),
    link("b", work_ref("bead-1"), campaign),
  ])
  let declared = decide_with(
    @workflow_ledger.LedgerLinkState::initial(kind_project()),
    register("platform", named("Platform Stream")),
    dictionary([("Platform Stream", platform)]),
  )
  assert_eq(stream.display(), "effort:workstream:work-intake")
  assert_eq(counts(state, stream), (1, 1, 0, 0))
  assert_eq(work_items(state, "work-intake"), ("Workstream", 1))
  guard declared.efforts()[0].kind() is Declared(kind) else {
    fail("the kind is not a declared kind")
  }
  assert_eq(kind.ancestor(), @app.EffortKindAncestor::Workstream)
  assert_eq(kind.label(), "Platform Stream")
}

///|
test "the ledger accepts no new feature push and keeps each recorded one" {
  let empty = @workflow_ledger.LedgerLinkState::initial(kind_project())
  let none = @workflow_ledger.EffortKinds()
  let push = effort_ref("s", FeaturePush)
  let by_label = dictionary([("Feature push", FeaturePush)])
  let commands = [
    register("s", FeaturePush),
    link("a", work_ref("bead-1"), push),
    link("a", push, effort_ref("e", Epic)),
    outcome("o", push),
  ]
  for command in commands {
    let text = refusal(empty, command, none)
    assert_true(
      text.has_prefix("InvalidInput: The kind 'feature-push' accepts"),
    )
    assert_true(
      text.contains("Use 'epic' or 'campaign'. The accepted kinds are: Epic,"),
    )
  }
  assert_true(
    refusal(empty, register("s", named("Feature push")), by_label).contains(
      "accepts no new effort",
    ),
  )
  // A registration after a refused link starts with correct links.
  let epic = state_after([
    register("s", Epic),
    link("a", work_ref("bead-1"), effort_ref("s", Epic)),
  ])
  assert_eq(work_items(epic, "s"), ("Epic", 1))
  assert_true(
    refusal(epic, link("b", work_ref("bead-2"), push), none).contains(
      "has the kind 'Epic'",
    ),
  )
  // An earlier version recorded a registration, or a link or an outcome only.
  let kinds = @app.WireEffortKind::FeaturePush
  let recorded : ReadOnlyArray[@workflow_ledger.LedgerLinkEvent] = [
    EffortRegistered(
      fact_id=@workflow_ledger.FactId("f-s"),
      project=kind_project(),
      effort_id=@workflow_ledger.EffortId("s"),
      kind=@workflow_ledger.EffortKind::of_wire(kinds),
      title=@workflow_ledger.DiscoveryTitle("Offline Search"),
      provenance=mk_prov(),
    ),
    LinkAdded(
      fact_id=@workflow_ledger.FactId("f-z"),
      link_id=@workflow_ledger.LinkId("z"),
      from_ref=work_ref("bead-0"),
      to_ref=push,
      relation=ContributesTo,
      provenance=mk_prov(),
    ),
    ObservationRecorded(
      fact_id=@workflow_ledger.FactId("f-o"),
      observation=OutcomeAssessed(
        subject=push,
        status=NotAchieved,
        summary=@workflow_ledger.Rationale("Not yet"),
      ),
      provenance=mk_prov(),
    ),
  ]
  for event in recorded {
    let state = apply_link_events(empty, [event])
    for command in commands {
      assert_eq(
        answer(state, command, documents([])),
        if event is EffortRegistered(..) && command is RegisterEffort(..) {
          "0 recorded"
        } else {
          "1 recorded"
        },
      )
    }
  }
  // A class that a team declared below the feature push stays valid.
  let launch = declared_kind(
    "https://acme.example/terms#LaunchPush",
    "Launch Push",
    ancestor=FeaturePush,
  )
  let state = decide_with(
    empty,
    register("launch", named("Launch Push")),
    dictionary([("Launch Push", launch)]),
  )
  assert_eq(work_items(state, "launch"), ("Launch Push", 0))
}

///|
test "a published removal that comes before its link withdraws the link" {
  let empty = @workflow_ledger.LedgerLinkState::initial(kind_project())
  let added = (fact : String) => {
    @workflow_ledger.LedgerLinkEvent::LinkAdded(
      fact_id=@workflow_ledger.FactId(fact),
      link_id=@workflow_ledger.LinkId("l-1"),
      from_ref=work_ref("bead-1"),
      to_ref=milestone_ref("beta"),
      relation=ContributesTo,
      provenance=mk_prov(),
    )
  }
  let removed : @workflow_ledger.LedgerLinkEvent = LinkRemoved(
    fact_id=@workflow_ledger.FactId("f-r"),
    link_id=@workflow_ledger.LinkId("l-1"),
    provenance=mk_prov(),
  )
  let reversed = apply_link_events(empty, [removed, added("f-1")])
  let ordered = apply_link_events(empty, [added("f-1"), removed])
  assert_eq(reversed.active_links().length(), 0)
  assert_eq(reversed.links(), ordered.links())
  assert_eq(counts(reversed, milestone_ref("beta")), (0, 0, 0, 0))
  // One removal is for one link.
  let again = apply_link_events(reversed, [added("f-2")])
  assert_eq(again.active_links().length(), 1)
}

///|
test "the panel for links has each link that counts" {
  let beta = milestone_ref("beta")
  let release : @workflow_ledger.LedgerEntityRef = Release(
    project=kind_project(),
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/platform"),
    tag=@workflow_ledger.ReleaseTag("v1"),
  )
  let other : @workflow_ledger.LedgerEntityRef = Release(
    project=kind_project(),
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("acme/platform"),
    tag=@workflow_ledger.ReleaseTag("v2"),
  )
  let disputed : @workflow_ledger.LedgerLinkCommand = CorrectFact(
    fact_id=@workflow_ledger.FactId("c-1"),
    corrects_fact=@workflow_ledger.FactId("f-l-1"),
    resolution=Disputed(authoritative_fact=None),
    provenance=mk_prov(),
  )
  let state = state_after([
    link("l-1", work_ref("bead-1"), beta),
    link("l-2", release, beta),
    link("l-3", other, effort_ref("first", Campaign)),
    disputed,
  ])
  assert_eq(counts(state, beta), (0, 1, 0, 0))
  let linked = state
    .linkable_work()
    .iter()
    .filter(work => !work.links.is_empty())
    .map(work => work.entity)
    .collect()
  assert_eq(linked, [work_ref("bead-1"), release])
  assert_false(state.linkable_work().iter().any(work => work.entity == other))
}
