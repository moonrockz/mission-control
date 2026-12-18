// The Roadmaps and Milestones views of Delivery.

///|
fn roadmap_document(title : String, path : String) -> @app.PlanningDocument {
  {
    title,
    name: "kb:\{path}",
    bundle_label: "kb",
    document_path: path,
    owner: Some("Billing team"),
    declared_type: None,
  }
}

///|
fn roadmap_milestone(
  title : String,
  id : String?,
  path : String,
  status~ : @app.MilestoneStatus = Open,
  work~ : @app.PlanningWork = Counted({
    efforts: [],
    work_items: 0,
    pull_requests: 0,
    merged_pull_requests: 0,
  }),
  declared_type~ : @app.DeclaredType? = None,
) -> @app.PlanningMilestone {
  {
    document: { ..roadmap_document(title, path), declared_type, },
    id,
    target: Some("2027-02"),
    conditions: ["One customer pays."],
    workstream: None,
    products: [],
    roadmaps: ["kb:/2027.md"],
    status,
    outcome: None,
    work,
    counterparts: [],
    attached: [],
  }
}

///|
fn roadmap_report(
  milestones : ReadOnlyArray[@app.PlanningMilestone],
  ledger~ : @app.PlanningLedger = Read(
    missing=[],
    shared_has_records=false,
    set_aside_records=0,
    set_aside_discoveries=0,
  ),
) -> @app.PlanningReport {
  {
    workspace: {
      project: try! @app.ProjectId("urn:mc:proj:p-00000001"),
      workspace: mk_ws(),
    },
    scope: Private,
    today: "2026-12-16",
    ledger,
    roadmaps: if milestones.is_empty() {
      []
    } else {
      [
        {
          document: roadmap_document("Billing 2027", "/2027.md"),
          entries: milestones.map(item => {
            milestone: {
              path: item.document.document_path,
              target: Some({
                title: item.document.title,
                name: item.document.name,
                bundle_label: "kb",
                document_path: item.document.document_path,
                archived: false,
              }),
            },
            confidence: Some("medium"),
          }),
        },
      ]
    },
    milestones,
    workstreams: [],
    subtypes: [],
    problems: [],
  }
}

///|
/// The text of the view for a plan. `open` is the name of a milestone document.
fn roadmap_html(
  report : @app.PlanningReport,
  open~ : String? = None,
  filter~ : @state.AttachedFilter = WorkItems,
) -> String raise {
  let start = products_test_model(Unavailable("not used"))
  let shown = @state.step(start, ActionChosen(SetProductsMode(Roadmap))).0
  let mut model = shown
  for read in shown.roadmap.reads {
    model = @state.step(
        model,
        Roadmap(
          PlanningListed(
            read.workspace,
            read.scope,
            read.request,
            Ok(Available(report)),
          ),
        ),
      ).0
  }
  if open is Some(name) {
    model = @state.step(
        model,
        Roadmap(ShowMilestone(report.workspace, name, roadmap=None)),
      ).0
    model = @state.step(model, Roadmap(FilterWork(filter))).0
  }
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  @products.roadmap_view(model, emit).render_to_string()
}

///|
test "the roadmap shows each status with a word, the declared type and the way to link work" {
  let html = roadmap_html(
    roadmap_report([
      roadmap_milestone("Risk", Some("risk"), "/risk.md", status=Reached),
      roadmap_milestone("Edits", Some("edits"), "/edits.md", status=Overdue),
      roadmap_milestone(
        "Beta",
        Some("beta"),
        "/beta.md",
        declared_type=Some({
          iri: "https://acme.example/terms#Gate",
          label: "Release Gate",
        }),
      ),
    ]),
  )
  for
    text in [
      "Billing 2027", ">Reached<", ">Overdue<", ">Open<", ">Release Gate<", "No work linked",
      "View milestone", "Feb 2027", "16 Dec 2026 (UTC)",
    ] {
    assert_true(html.contains(text), msg=text)
  }
  assert_false(html.contains("%"))
}

///|
test "records that cannot be read make the work unknown, and nobody can write to them" {
  let report = roadmap_report(
    [
      roadmap_milestone(
        "Beta",
        Some("beta"),
        "/beta.md",
        status=Unknown,
        work=Unknown("Record 4 is damaged."),
      ),
    ],
    ledger=Unread(
      fault=Damaged,
      reason="Record 4 is damaged. The command `mission-control ledger links` shows it.",
    ),
  )
  let list = roadmap_html(report)
  assert_true(list.contains("The work and the results are unknown."))
  assert_true(list.contains("<code>mission-control ledger links</code>"))
  assert_true(list.contains("Nobody can add links or results"))
  assert_false(list.contains("No work linked"))
  let detail = roadmap_html(report, open=Some("kb:/beta.md"))
  assert_true(detail.contains("The result is unknown."))
  assert_false(detail.contains("id=\"\{@state.roadmap_link_button_id}\""))
  assert_false(detail.contains("id=\"\{@state.roadmap_result_button_id}\""))
}

///|
test "a milestone without work has the link panel, the agent and the command" {
  let html = roadmap_html(
    roadmap_report([roadmap_milestone("Beta", Some("beta"), "/beta.md")]),
    open=Some("kb:/beta.md"),
  )
  for
    text in [
      "Nobody has recorded a result.",
      "One customer pays.",
      "Confidence in Billing 2027",
      "No work is linked",
      "id=\"\{@state.roadmap_link_button_id}\"",
      "id=\"\{@state.roadmap_agent_button_id}\"",
      "id=\"\{@state.roadmap_result_button_id}\"",
      "Use the command instead",
    ] {
    assert_true(html.contains(text), msg=text)
  }
  // Without an id, no record can point to the milestone.
  let bare = roadmap_html(
    roadmap_report([roadmap_milestone("Beta", None, "/beta.md")]),
    open=Some("kb:/beta.md"),
  )
  assert_true(bare.contains("This milestone has no id."))
  assert_false(bare.contains("id=\"\{@state.roadmap_link_button_id}\""))
}

///|
test "a project without a plan shows how to write the first milestone" {
  let html = roadmap_html(roadmap_report([]))
  assert_true(html.contains("type: Milestone"))
  assert_true(html.contains("mc-rm-copy-milestone"))
}

///|
test "two documents with one id say why nobody can record a result" {
  let reason = "The id \"beta\" is also the id of kb:/old.md."
  let html = roadmap_html(
    roadmap_report([
      roadmap_milestone(
        "Beta",
        Some("beta"),
        "/beta.md",
        status=Unknown,
        work=Unknown(reason),
      ),
    ]),
    open=Some("kb:/beta.md"),
  )
  assert_true(html.contains("The result is unknown."))
  assert_true(html.contains("is also the id of kb:/old.md."))
  assert_false(html.contains("id=\"\{@state.roadmap_result_button_id}\""))
  assert_false(html.contains("id=\"\{@state.roadmap_link_button_id}\""))
}

///|
test "a summary prefers open work and detail filters sources without guessing unknown states" {
  let item : @app.AttachedWork = {
    title: "Edit address",
    reference: "#42",
    source: "GitHub milestone",
    status: Open,
    pull_request: false,
    url: Some("https://github.com/acme/billing/issues/42"),
  }
  let base = roadmap_milestone("Invoice", Some("invoice"), "/invoice.md")
  let report = roadmap_report([
    {
      ..base,
      work: Counted({
        efforts: [],
        work_items: 3,
        pull_requests: 1,
        merged_pull_requests: 1,
      }),
      attached: [
        {
          ..item,
          title: "Keep history",
          reference: "#39",
          status: Closed,
          url: None,
        },
        {
          ..item,
          title: "Compute tax",
          reference: "NW-24",
          status: Unknown,
          source: "Local",
          url: Some("javascript:void(0)"),
        },
        item,
        {
          ..item,
          title: "Merge changes",
          reference: "#44",
          status: Merged,
          pull_request: true,
          url: None,
        },
      ],
    },
  ])
  let summary = roadmap_html(report)
  assert_true(summary.contains("1 pull request, all merged"))
  assert_true(summary.contains("View all 3 work items"))
  assert_true(summary.contains("Edit address"))
  assert_false(summary.contains("Compute tax"))
  assert_false(summary.contains("of 3 items closed"))
  let open = Some(base.document.name)
  let all = roadmap_html(report, open~)
  assert_true(all.contains("Compute tax"))
  assert_true(all.contains("Status unknown"))
  assert_true(all.contains("Keep history"))
  assert_true(all.contains("https://github.com/acme/billing/issues/42"))
  assert_false(all.contains("javascript:"))
  assert_false(all.contains("Merge changes"))
  let active = roadmap_html(report, open~, filter=OpenItems)
  assert_true(active.contains("Edit address"))
  assert_false(active.contains("Keep history"))
  assert_false(active.contains("Compute tax"))
  let prs = roadmap_html(report, open~, filter=Pulls)
  assert_true(prs.contains("Merge changes"))
  assert_true(prs.contains("Merged"))
  assert_false(prs.contains("Edit address"))
}
