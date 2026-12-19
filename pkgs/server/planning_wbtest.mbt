// The result and the target date of a milestone with a date that the test
// controls (`add-planning-concepts`, task 3.2).

///|
fn plan_project() -> @app.ProjectId raise {
  @app.ProjectId("urn:mc:proj:plans-11223344")
}

///|
fn plan_document(path : String) -> @app.PlanningDocument {
  {
    title: path,
    name: "kb:\{path}",
    bundle_label: "kb",
    document_path: path,
    owner: Some("Intake team"),
    declared_type: None,
  }
}

///|
fn plan_milestone(
  target : String?,
  id~ : String? = Some("beta"),
  path~ : String = "/beta.md",
  archived~ : Bool = false,
) -> @core.MilestoneRecord {
  {
    document: plan_document(path),
    id: id.bind(@planning.PlanningId::parse),
    archived,
    target,
    conditions: [],
    workstream: None,
    products: [],
    maps_to: [],
  }
}

///|
/// The facts after the events. Each event gets the next sequence.
fn plan_facts(
  events : Array[@workflow_ledger.LedgerLinkEvent],
) -> PlanningFactsResult raise {
  let at = @app.UnixMillis(1_801_000_000_000L)
  let stored : Array[@workflow_ledger.StoredLinkEvent] = []
  for i, event in events {
    stored.push(
      @workflow_ledger.StoredLinkEvent(
        sequence=(i + 1).to_int64(),
        recorded_at=at,
        event~,
      ),
    )
  }
  @workflow_ledger.ReportSourceBundle::PrivateSources(
    project=plan_project(),
    discoveries=[],
    links=ReadOnlyArray::from_array(stored),
    published_commit_id=None,
    published_history=None,
    pending_conflicts=[],
    repair_state=@workflow_ledger.PrivateRepairState::none(),
  )
  .planning_facts()
  .map_err(reason => (NotAvailable, reason))
}

///|
fn plan_provenance(
  producer : String,
) -> @workflow_ledger.ObservationProvenance raise {
  @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef(producer),
    source=@workflow_ledger.SourceAuthorityId("mission-control"),
    source_revision=@workflow_ledger.SourceRevision("local"),
    observed_at=@app.UnixMillis(1_801_000_000_000L),
    effective_at=None,
    rationale=@workflow_ledger.Rationale("Checked"),
  )
}

///|
fn plan_entity() -> @workflow_ledger.LedgerEntityRef raise {
  Milestone(
    project=plan_project(),
    milestone_id=@workflow_ledger.MilestoneId("beta"),
  )
}

///|
fn plan_outcome(
  fact : String,
  status : @workflow_ledger.GoalOutcomeStatus,
  producer~ : String = "pm:alex",
) -> @workflow_ledger.LedgerLinkEvent raise {
  ObservationRecorded(
    fact_id=@workflow_ledger.FactId(fact),
    observation=OutcomeAssessed(
      subject=plan_entity(),
      status~,
      summary=@workflow_ledger.Rationale("Each condition is true"),
    ),
    provenance=plan_provenance(producer),
  )
}

///|
fn plan_retraction(
  fact : String,
  of~ : String,
) -> @workflow_ledger.LedgerLinkEvent raise {
  FactCorrected(
    fact_id=@workflow_ledger.FactId(fact),
    corrects_fact=@workflow_ledger.FactId(of),
    resolution=Retracted,
    provenance=plan_provenance("pm:alex"),
  )
}

///|
/// The only active milestone of the planning data on the day `today`.
fn plan_shown(
  milestones : Array[@core.MilestoneRecord],
  facts : PlanningFactsResult,
  today : String,
) -> @app.PlanningMilestone raise {
  let report = planning_report(
    {
      attached: true,
      workspace: {
        project: plan_project(),
        workspace: @app.WorkspaceId("urn:mc:ws:plans-11223344"),
      },
      scope: Private,
    },
    {
      roadmaps: [],
      milestones: ReadOnlyArray::from_array(milestones),
      workstreams: [],
      subtypes: [],
      problems: [],
    },
    facts,
    today~,
  )
  guard report.milestones is [shown] else { fail("expected one milestone") }
  shown
}

///|
test "a milestone is overdue only after the day or the month of its target" {
  let none = plan_facts([])
  let cases : Array[(String?, String, @app.MilestoneStatus)] = [
    (Some("2027-01-31"), "2027-01-30", Open),
    (Some("2027-01-31"), "2027-01-31", Open),
    (Some("2027-01-31"), "2027-02-01", Overdue),
    (Some("2027-01"), "2027-01-31", Open),
    (Some("2027-01"), "2027-02-01", Overdue),
    (Some("2026-12"), "2027-01-01", Overdue),
    (None, "2999-12-31", Open),
  ]
  for item in cases {
    let (target, today, expected) = item
    let shown = plan_shown([plan_milestone(target)], none, today)
    @expect.expect(
      shown.status,
      label="\{@debug.to_string(target)} on \{today}",
    ).to_equal(expected)
  }
}

///|
test "the current date of the planning data is the date in UTC" {
  // 2027-01-31T23:59:59.999Z and the next millisecond.
  inspect(
    iso_date_from_unix_millis(@app.UnixMillis(1_801_439_999_999L)),
    content="2027-01-31",
  )
  inspect(
    iso_date_from_unix_millis(@app.UnixMillis(1_801_440_000_000L)),
    content="2027-02-01",
  )
}

///|
test "only the latest valid outcome reaches a milestone" {
  let late = [plan_milestone(Some("2027-01"))]
  let on = "2027-02-10"
  // A producer who is not the owner reaches it, and the view has both names.
  let reached = plan_shown(
    late,
    plan_facts([
      plan_outcome("f-1", NotAchieved),
      plan_outcome("f-2", Achieved, producer="pm:sam"),
    ]),
    on,
  )
  assert_eq(reached.status, Reached)
  guard reached.outcome is Some(outcome) else { fail("no outcome") }
  assert_eq(outcome.producer, "pm:sam")
  assert_eq(outcome.summary, "Each condition is true")
  assert_eq(reached.document.owner, Some("Intake team"))
  // The outcome before a retracted one counts again.
  let corrected = plan_shown(
    late,
    plan_facts([
      plan_outcome("f-1", PartiallyAchieved),
      plan_outcome("f-2", Achieved),
      plan_retraction("f-3", of="f-2"),
    ]),
    on,
  )
  assert_eq(corrected.status, Overdue)
  assert_eq(
    corrected.outcome.map(found => found.status),
    Some(PartiallyAchieved),
  )
  let only = plan_shown(
    late,
    plan_facts([plan_outcome("f-1", Achieved), plan_retraction("f-2", of="f-1")]),
    on,
  )
  assert_eq(only.status, Overdue)
  assert_eq(only.outcome, None)
}

///|
test "a milestone that the ledger cannot identify has no result" {
  let achieved = plan_facts([plan_outcome("f-1", Achieved)])
  // An archived document keeps its identifier, so the result is ambiguous.
  let shared = plan_shown(
    [
      plan_milestone(Some("2027-01")),
      plan_milestone(Some("2026-01"), path="/old.md", archived=true),
    ],
    achieved,
    "2027-02-10",
  )
  assert_eq(shared.status, Unknown)
  assert_eq(shared.outcome, None)
  assert_true(shared.work is Unknown(reason) && reason.contains("kb:/old.md"))
  // Nobody can record a result for a document with no identifier.
  let unnamed = plan_shown(
    [plan_milestone(Some("2027-01"), id=None)],
    achieved,
    "2027-02-10",
  )
  assert_eq(unnamed.status, Overdue)
  assert_true(unnamed.work is Unknown(_))
  // A ledger that cannot be read gives no number and no result.
  let unread = plan_shown(
    [plan_milestone(Some("2027-01"))],
    Err((Damaged, "The file is damaged.")),
    "2027-02-10",
  )
  assert_eq(unread.status, Unknown)
  assert_eq(unread.work, Unknown("The file is damaged."))
}

///|
test "tracked work and the same pull request from two sources are in the list one time" {
  let project = plan_project()
  let beta = @workflow_ledger.MilestoneId("beta")
  let pull_request : @workflow_ledger.LedgerEntityRef = PullRequest(
    project~,
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug("Acme/Platform"),
    number=@workflow_ledger.PullRequestNumber(7),
  )
  let event : @workflow_ledger.LedgerLinkEvent = LinkAdded(
    fact_id=@workflow_ledger.FactId("link-1"),
    link_id=@workflow_ledger.LinkId("l-1"),
    from_ref=pull_request,
    to_ref=plan_entity(),
    relation=ContributesTo,
    provenance=plan_provenance("pm:alex"),
  )
  let state = @workflow_ledger.LedgerLinkState::initial(project).apply_event(
    1L, event,
  )
  let item = (id : String, kind : @app.WorkItemKind, url : String?) => {
    let item : @app.WorkItem = {
      id,
      title: "Title of \{id}",
      summary: "",
      kind,
      status: "open",
      source_kind: GitHub,
      external_id: id,
      github_node: None,
      url,
      assignee: None,
      activity: None,
      revision: None,
      updated_at: None,
      read_only: true,
      linked_sources: [],
      product_path: None,
      capability_path: None,
      component_path: None,
      linked_documents: [],
      policy: None,
    }
    item
  }
  let tracked : @app.WorkView = {
    id: Some(@app.WorkItemRef("work-0a1b")),
    source: Discussion({
      url: "https://github.com/acme/platform/discussions/3",
      node_id: "D_3",
      title: "Which format?",
      answered: false,
    }),
    observed_at: @app.UnixMillis(1L),
    promotion: None,
    delivery: None,
  }
  let no_documents : @core.PlanningDocuments = {
    roadmaps: [],
    milestones: [],
    workstreams: [],
    subtypes: [],
    problems: [],
  }
  let found = link_candidates(
    project,
    beta,
    state,
    no_documents,
    tracked=[tracked],
    today=[
      item(
        "acme/platform#7",
        PullRequest,
        Some("https://github.com/acme/platform/pull/7"),
      ),
      // An open issue that nobody tracks has no identifier in the ledger.
      item("acme/platform#8", Issue, None),
      item(
        "acme/tools#2",
        PullRequest,
        Some("https://forge.acme.example/acme/tools/pull/2"),
      ),
    ],
  )
  assert_eq(
    found.map(candidate => {
      (
        candidate.entity.display(),
        candidate.label(),
        candidate.source.unwrap_or(""),
        candidate.links.length(),
      )
    }),
    [
      ("work:work-0a1b", "Which format?", "GitHub Discussion", 0),
      (
        "pr:github.com/Acme/Platform#7", "Title of acme/platform#7", "GitHub pull request",
        1,
      ),
      (
        "pr:forge.acme.example/acme/tools#2", "Title of acme/tools#2", "GitHub pull request",
        0,
      ),
    ],
  )
}
