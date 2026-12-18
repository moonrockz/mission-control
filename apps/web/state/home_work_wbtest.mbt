// Whitebox state tests for Wave 5 Task 4.1:
// - Per-project `work_epoch` with 5 concurrent projects and out-of-order replies
// - Cross-project / multi-workspace deduplication of equal `(source_kind, external_id)`
// - Single fallback rule (configured work vs unconfigured open PRs) + outage/read-only notices
// - Seven Today personas preserving focused work & actor permissions
// - Focused work -> Products (`Capabilities` / `Catalog`) -> `< Back · <ID> in focus`
// - Direct PRD/ADR document opening in Knowledge with zero delivery runs

///|
fn registered_project(value : Int32, path : String) -> @app.Project raise {
  let base = project(value, path)
  {
    ..base,
    backend: @app.BackendId::git(),
    registration: Some({ count: 1, pending: false, revision: "rev-\{value}", }),
  }
}

///|
fn sample_work_item(
  id~ : String,
  title~ : String,
  source_kind~ : @app.WorkSourceKind = JiraFixture,
  external_id~ : String = id,
  updated_at~ : String? = Some("2026-12-12T10:00:00Z"),
  url~ : String? = None,
  product_path~ : String? = None,
  capability_path~ : String? = None,
  component_path~ : String? = None,
  linked_documents~ : ReadOnlyArray[String] = [],
  read_only~ : Bool = false,
) -> @app.WorkItem {
  {
    id,
    title,
    summary: "Summary for \{id}",
    kind: Task,
    status: "open",
    source_kind,
    external_id,
    url,
    assignee: Some("ada"),
    activity: Some("implement"),
    revision: Some("rev-1"),
    updated_at,
    read_only,
    github_node: None,
    linked_sources: [{ source_kind, external_id, url, }],
    product_path,
    capability_path,
    component_path,
    linked_documents,
    policy: None,
  }
}

///|
test "per-project work_epoch handles 5 concurrent projects and discards only stale replies" {
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let projects : Array[@app.Project] = [
    registered_project(1, "/code/p1"),
    registered_project(2, "/code/p2"),
    registered_project(3, "/code/p3"),
    registered_project(4, "/code/p4"),
    registered_project(5, "/code/p5"),
  ]
  view.send(ProjectsListed(ReadOnlyArray::from_array(projects)))
  // Load workspaces for all 5 projects so Home dispatches list_workspace_work per project.
  let workspaces : Array[@app.Workspace] = []
  for i in 1..<=5 {
    let ws = sample_workspace(i, "ws-\{i}", "/code/p\{i}", branch="main")
    workspaces.push(ws)
    view.send(
      WorkspacesListed(
        id(i),
        Populated(@app.WorkspaceSet([ws], default_id=ws.id)),
      ),
    )
  }
  for i in 1..<=5 {
    assert_eq(view.model.work_epoch(id(i)), 1)
    assert_true(view.model.work_load(id(i)) is Some(WorkWaiting(1, None)))
  }

  // Project 1 finishes epoch 1, then a Home refresh starts epoch 2 for project 1
  // while project 5 is STILL in flight on epoch 1!
  let p1_v1 : @app.WorkspaceWorkReport = {
    workspace: workspaces[0].id,
    configured: true,
    actor: ConfiguredActor(actor="ada"),
    sources: [
      {
        kind: JiraFixture,
        label: "Jira fixture",
        status: Available(item_count=1),
      },
    ],
    items: [sample_work_item(id="P1-OLD", title="Old item")],
    problems: [],
  }
  view.send(WorkListed(id(1), 1, p1_v1))
  assert_true(view.model.work_load(id(1)) is Some(WorkReady(1, _)))

  view.send(HomeRefreshDue)
  // Project 1 advances to epoch 2, while project 5 stays on epoch 1 (still waiting).
  assert_eq(view.model.work_epoch(id(1)), 2)
  assert_eq(view.model.work_epoch(id(5)), 1)

  // Project 1 receives epoch 2 reply, then a late stale epoch 1 reply arrives for project 1.
  let p1_v2 : @app.WorkspaceWorkReport = {
    ..p1_v1,
    items: [sample_work_item(id="P1-NEW", title="Fresh item")],
  }
  view.send(WorkListed(id(1), 2, p1_v2))
  view.send(WorkListed(id(1), 1, p1_v1)) // STALE -> MUST BE DISCARDED!

  // Project 5's valid epoch 1 reply now arrives and MUST NOT be discarded!
  let p5_v1 : @app.WorkspaceWorkReport = {
    workspace: workspaces[4].id,
    configured: true,
    actor: ConfiguredActor(actor="ada"),
    sources: [
      {
        kind: JiraFixture,
        label: "Jira fixture",
        status: Available(item_count=1),
      },
    ],
    items: [sample_work_item(id="P5-OK", title="Project 5 item")],
    problems: [],
  }
  view.send(WorkListed(id(5), 1, p5_v1))

  let ids = view.model.today().work_items.map(hw => hw.item.id)
  assert_true(ids.contains("P1-NEW"))
  assert_false(ids.contains("P1-OLD"))
  assert_true(ids.contains("P5-OK"))
}

///|
test "two workspaces of one repository deduplicate equal (source_kind, external_id) in Today" {
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let p1 = registered_project(1, "/code/repo-a")
  let p2 = registered_project(2, "/code/repo-b")
  view.send(ProjectsListed([p1, p2]))
  let w1 = sample_workspace(1, "main", "/code/repo-a", branch="main")
  let w2 = sample_workspace(2, "feat", "/code/repo-b", branch="feat")
  view.send(
    WorkspacesListed(
      p1.id,
      Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  )
  view.send(
    WorkspacesListed(
      p2.id,
      Populated(@app.WorkspaceSet([w2], default_id=w2.id)),
    ),
  )
  let older = sample_work_item(
    id="gh#42",
    title="Shared PR",
    source_kind=GitHub,
    external_id="gh#42",
    updated_at=Some("2026-12-11T10:00:00Z"),
    linked_documents=["kb/docs/prd.md"],
    url=Some("https://github.com/acme/demo/pull/42"),
  )
  let newer = sample_work_item(
    id="gh#42",
    title="Shared PR",
    source_kind=GitHub,
    external_id="gh#42",
    updated_at=Some("2026-12-12T15:00:00Z"),
    url=Some("https://github.com/acme/demo/pull/42"),
  )
  view.send(
    WorkListed(p1.id, 1, {
      workspace: w1.id,
      configured: true,
      actor: Authenticated(login="ada", sources=[GitHub]),
      sources: [
        { kind: GitHub, label: "GitHub", status: Available(item_count=1), },
      ],
      items: [sample_work_item(id="A", title="First"), older],
      problems: [],
    }),
  )
  view.send(TodayActionChosen(Work(GitHub, "gh#42")))
  view.send(
    WorkListed(p2.id, 1, {
      workspace: w2.id,
      configured: true,
      actor: Authenticated(login="ada", sources=[GitHub]),
      sources: [
        { kind: GitHub, label: "GitHub", status: Available(item_count=1), },
      ],
      items: [newer],
      problems: [],
    }),
  )
  let facts = view.model.today()
  assert_eq(facts.work_items.length(), 2)
  guard facts.selected_action is Some(ConnectedWork(selected)) else {
    fail("lost selected work")
  }
  assert_eq(selected.item.id, "gh#42")
  assert_eq(selected.project.id, p2.id)
  assert_eq(selected.item.updated_at, Some("2026-12-12T15:00:00Z"))
  assert_eq(selected.item.linked_documents, ["kb/docs/prd.md"])
  view.send(selected.resources[0].open(selected.item.id))
  assert_eq(
    view.model.active_workspace_ref(),
    Some({ project: p1.id, workspace: w1.id, }),
  )
  view.take_page() |> ignore
  view.send(ReturnToFocusedTodayWork)
  assert_eq(
    view.model.today().selected_action.map(a => a.key()),
    Some(Work(GitHub, "gh#42")),
  )
  assert_true(view.take_page().contains(Focus(TodaySelection)))
}

///|
test "single fallback rule, outages, persona switching with preserved focus, and Products/Knowledge round-trip" {
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let p1 = registered_project(1, "/code/demo")
  view.send(ProjectsListed([p1]))
  let w1 = sample_workspace(1, "main", "/code/demo", branch="main")
  view.send(
    WorkspacesListed(
      p1.id,
      Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  )
  // Provide a tracked run with an open PR + one OffPlan run.
  view.answer_runs(
    p1.id,
    report([branch_run("wild-run", OffPlan, lines=2500)], open=[
      pull_request(121, "feat/unconfigured-pr"),
    ]),
    at=minute(10L),
  )

  // 1. Before work is configured, open PR #121 appears in Action items (fallback).
  assert_true(
    view.model.today().action_items
    .iter()
    .any(a => a is ReviewPullRequest(_, _)),
  )

  // 2. Once personal work sources ARE configured (even with GitHub unavailable),
  //    Action items shows connected work + OffPlan run (NEVER falling back to #121).
  let item = sample_work_item(
    id="DEMO-42",
    title="Reuse policy card",
    capability_path=Some("/capabilities/policy.md"),
    product_path=Some("/products/demo/product.md"),
    linked_documents=["kb/docs/prd.md"],
    read_only=true,
  )
  view.send(
    WorkListed(p1.id, 1, {
      workspace: w1.id,
      configured: true,
      actor: ReadOnly(reason="gh unavailable"),
      sources: [
        {
          kind: GitHub,
          label: "GitHub",
          status: Unavailable(reason="gh offline"),
        },
        {
          kind: JiraFixture,
          label: "Jira fixture",
          status: Available(item_count=1),
        },
      ],
      items: [item],
      problems: [],
    }),
  )
  let facts1 = view.model.today()
  assert_true(facts1.work_configured)
  assert_false(
    facts1.action_items.iter().any(a => a is ReviewPullRequest(_, _)),
  )
  assert_true(facts1.action_items.iter().any(a => a is ConnectedWork(_)))
  assert_true(facts1.action_items.iter().any(a => a is ReplanRun(_, _)))
  assert_eq(facts1.work_outages.length(), 1)
  assert_eq(facts1.work_read_only_notices.length(), 1)

  let work = facts1.action_items
    .iter()
    .find_first(a => a is ConnectedWork(_))
    .unwrap()
  let off_plan = facts1.action_items
    .iter()
    .find_first(a => a is ReplanRun(_, _))
    .unwrap()
  assert_true(
    action_item_persona_rank(TeamLead, work) <
    action_item_persona_rank(TeamLead, off_plan),
  )
  assert_true(
    action_item_persona_rank(EngineeringLead, work) >
    action_item_persona_rank(EngineeringLead, off_plan),
  )
  guard work is ConnectedWork(hw) else { fail("expected assignment") }
  let linked = ActionItem::ConnectedWork({
    ..hw,
    item: { ..hw.item, product_path: Some("/products/a.md"), },
  })
  let other = ActionItem::ConnectedWork({
    ..hw,
    item: { ..hw.item, product_path: None, },
  })
  assert_true(
    action_item_persona_rank(ProductDirector, linked) <
    action_item_persona_rank(ProductDirector, off_plan),
  )
  assert_true(
    action_item_persona_rank(ProductDirector, other) >
    action_item_persona_rank(ProductDirector, off_plan),
  )
  // 3. Focus DEMO-42 and switch across personas: focus & permissions stay invariant!
  view.send(TodayActionChosen(Work(JiraFixture, "DEMO-42")))
  let actors_before = view.model.today().work_actors
  for persona in HomePersona::all() {
    view.send(ActionChosen(SetHomePersona(persona)))
    let f = view.model.today()
    assert_eq(f.persona, persona)
    assert_eq(
      f.selected_action.map(a => a.key()),
      Some(Work(JiraFixture, "DEMO-42")),
    )
    assert_eq(f.work_actors, actors_before)
  }
  assert_eq(
    HomePersona::Architect.question(),
    "Are our implementations consistent with our architecture?",
  )

  // 4. Follow DEMO-42 into Products Capabilities, then `< Back · DEMO-42 in focus` restores focus!
  let cap_report : @app.ProductsReport = {
    workspace: w1.id,
    products: [],
    standalone_components: [],
    capabilities: [
      {
        title: "Find reusable code",
        description: "Locate existing components before reimplementing.",
        bundle_label: "kb",
        document_path: "/capabilities/policy.md",
        access: ReadWrite,
        availability: Some(Proposed),
        components: [],
        source_paths: ["pkgs/okf/product"],
        linked_documents: [],
        attributes: [],
        policy: None,
        problem_count: 0,
        declared_type: None,
      },
    ],
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: None,
    trashed_items: [],
    writable_bundles: [],
    findings: [],
    problems: [],
  }
  view.send(
    TodayOpenWorkCapability(p1.id, w1.id, "DEMO-42", "/capabilities/policy.md"),
  )
  assert_eq(view.model.strip, Products)
  assert_eq(view.model.products_mode, Capabilities)
  assert_eq(view.model.return_to_today_work, Some("DEMO-42"))
  view.send(ProductsListed(w1.id, Available(cap_report)))
  assert_eq(
    view.model.products_selection,
    SelectedCapability("kb", "/capabilities/policy.md"),
  )
  assert_eq(
    view.model.selected_capability().map(c => c.title),
    Some("Find reusable code"),
  )

  view.take_page() |> ignore
  view.send(ReturnToFocusedTodayWork)
  assert_eq(view.model.strip, Home)
  assert_eq(view.model.today_selection, Some(Work(JiraFixture, "DEMO-42")))
  assert_eq(view.model.return_to_today_work, None)
  assert_eq(view.take_page(), [
    Focus(TodaySelection),
    ShowElement(FocusTarget::TodaySelection.id()),
    PushHash(HomeRoute),
  ])

  // 5. Open a linked PRD directly from Today in a workspace with zero delivery runs.
  let kb : @app.WorkspaceKnowledge = {
    workspace: w1.id,
    bundles: [],
    documents: [
      {
        id: "kb:docs/prd.md",
        bundle_id: @app.SourceId("urn:mc:src:kb-12345678"),
        bundle_name: @app.SourceName("kb"),
        bundle_path: "/docs/prd.md",
        title: "Product Requirements",
        summary: "PRD summary",
        kind: Document,
        concept_type: Some("PRD"),
        declared_type: None,
        builtin_type: None,
        status: None,
        trust_tier: HumanReviewed,
        tags: [],
        stale_after: None,
        body_lines: ["# PRD"],
        source_lines: ["# PRD"],
        headings: [],
        outgoing_links: [],
        incoming_links: [],
      },
    ],
    problems: [],
  }
  view.send(TodayOpenWorkDocument(p1.id, w1.id, "DEMO-42", "kb/docs/prd.md"))
  assert_eq(view.model.strip, Knowledge)
  assert_eq(view.model.knowledge_view, KnowledgeBase)
  assert_eq(view.model.kb_surface, KbReader)
  view.send(KnowledgeListed(w1.id, kb))
  assert_eq(view.model.selected_live_kb_doc, Some("kb:docs/prd.md"))
}

///|
test "WorkFailed does not trigger an immediate retry loop and preserves outage notice until refresh" {
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let p1 = registered_project(1, "/code/p1")
  let w1 = sample_workspace(1, "ws-1", "/code/p1", branch="main")
  view.send(ProjectsListed([p1]))
  view.send(
    WorkspacesListed(
      p1.id,
      Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  )
  let seq = view.model.work_epoch(p1.id)
  assert_true(seq > 0)
  let work_wire = @app.wire_name("list_workspace_work")
  // Drain the initial list_workspace_work request from the queue.
  let _ = view.take("list_workspace_work")
  assert_false(view.waiting().contains(work_wire))

  // Persistent RPC failure must NOT emit a replacement ReadWorkspaceWork in the same step.
  view.send(WorkFailed(p1.id, seq, "work RPC timed out"))
  assert_false(view.waiting().contains(work_wire))
  assert_true(
    view.model.work_load(p1.id)
    is Some(WorkFailed(_, "work RPC timed out", None)),
  )
  let today = view.model.today()
  assert_true(
    today.work_outages.iter().any(o => o.2.contains("work RPC timed out")),
  )

  // Explicit / scheduled HomeRefreshDue DOES retry the failed load.
  view.send(HomeRefreshDue)
  assert_true(view.waiting().contains(work_wire))

  // Once a configured report succeeds, a subsequent refresh failure MUST keep
  // work_configured=true, retain the last personal items and focused item,
  // avoid falling back to all open non-draft PRs, and still surface the outage.
  let seq2 = view.model.work_epoch(p1.id)
  let item = sample_work_item(
    id="JIRA-42",
    title="Keep connected mode across refresh failure",
  )
  view.answer_runs(
    p1.id,
    report([], open=[pull_request(99, "feat/unrelated-pr")]),
    at=minute(10L),
  )
  view.send(
    WorkListed(p1.id, seq2, {
      workspace: w1.id,
      configured: true,
      actor: ConfiguredActor(actor="ada"),
      sources: [
        {
          kind: JiraFixture,
          label: "Jira fixture",
          status: Available(item_count=1),
        },
      ],
      items: [item],
      problems: [],
    }),
  )
  view.send(TodayActionChosen(Work(JiraFixture, "JIRA-42")))
  let before_fail = view.model.today()
  assert_true(before_fail.work_configured)
  assert_eq(before_fail.work_items.length(), 1)
  assert_false(
    before_fail.action_items.iter().any(a => a is ReviewPullRequest(_, _)),
  )

  // Trigger refresh and fail it.
  view.send(HomeRefreshDue)
  let seq3 = view.model.work_epoch(p1.id)
  assert_true(seq3 > seq2)
  view.send(WorkFailed(p1.id, seq3, "transient rpc failure"))
  let after_fail = view.model.today()
  assert_true(after_fail.work_configured)
  assert_eq(after_fail.work_items.length(), 1)
  assert_eq(after_fail.work_items[0].item.id, "JIRA-42")
  assert_eq(view.model.today_selection, Some(Work(JiraFixture, "JIRA-42")))
  assert_false(
    after_fail.action_items.iter().any(a => a is ReviewPullRequest(_, _)),
  )
  assert_true(
    after_fail.work_outages
    .iter()
    .any(o => o.2.contains("transient rpc failure")),
  )
}

///|
test "ProductsOpenLinkedDocument preserves bundle_label when two bundles share /docs/prd.md and keyboard tabs emit Focus" {
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let p1 = registered_project(1, "/code/p1")
  let w1 = sample_workspace(1, "ws-1", "/code/p1", branch="main")
  view.send(ProjectsListed([p1]))
  view.send(
    WorkspacesListed(
      p1.id,
      Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  )
  view.send(ActionChosen(OpenProject(p1)))
  view.take_page() |> ignore

  // Keyboard tab transitions update state and emit Focus for roving focus.
  view.send(ProductsModeTabMoved(Capabilities))
  assert_eq(view.model.products_mode, Capabilities)
  assert_true(view.take_page().contains(Focus(ProductsModeTab(Capabilities))))

  // Duplicate `/docs/prd.md` across two bundles (`kb/alpha` and `kb/beta`):
  // opening `(Some("kb/beta"), "/docs/prd.md")` MUST select `kb/beta`'s doc,
  // both deferred (before KB loads) and immediately (after KB is ready).
  let alpha_id = @app.SourceId("urn:mc:src:alpha-12345678")
  let beta_id = @app.SourceId("urn:mc:src:beta-12345678")
  let alpha_bundle : @app.WireKnowledgeBundle = {
    source: {
      id: alpha_id,
      name: @app.SourceName("alpha"),
      kind: Okf(version="0.3"),
      container: Workspace,
      location: Subpath(@app.TreePath("kb/alpha")),
      path: "/code/p1/kb/alpha",
      access: ReadWrite,
      status: Available,
      found_by: [],
    },
    title: "Alpha Knowledge",
    description: "",
    document_count: 1,
  }
  let beta_bundle : @app.WireKnowledgeBundle = {
    source: {
      id: beta_id,
      name: @app.SourceName("beta"),
      kind: Okf(version="0.3"),
      container: Workspace,
      location: Subpath(@app.TreePath("kb/beta")),
      path: "/code/p1/kb/beta",
      access: ReadWrite,
      status: Available,
      found_by: [],
    },
    title: "Beta Knowledge",
    description: "",
    document_count: 1,
  }
  let kb : @app.WorkspaceKnowledge = {
    workspace: w1.id,
    bundles: [alpha_bundle, beta_bundle],
    documents: [
      {
        id: "alpha:docs/prd.md",
        bundle_id: alpha_id,
        bundle_name: @app.SourceName("alpha"),
        bundle_path: "/docs/prd.md",
        title: "Alpha PRD",
        summary: "Alpha",
        kind: Document,
        concept_type: Some("Requirements"),
        declared_type: None,
        builtin_type: None,
        status: None,
        trust_tier: HumanReviewed,
        tags: [],
        stale_after: None,
        body_lines: ["# Alpha PRD"],
        source_lines: ["# Alpha PRD"],
        headings: [],
        outgoing_links: [],
        incoming_links: [],
      },
      {
        id: "beta:docs/prd.md",
        bundle_id: beta_id,
        bundle_name: @app.SourceName("beta"),
        bundle_path: "/docs/prd.md",
        title: "Beta PRD",
        summary: "Beta",
        kind: Document,
        concept_type: Some("Requirements"),
        declared_type: None,
        builtin_type: None,
        status: None,
        trust_tier: HumanReviewed,
        tags: [],
        stale_after: None,
        body_lines: ["# Beta PRD"],
        source_lines: ["# Beta PRD"],
        headings: [],
        outgoing_links: [],
        incoming_links: [],
      },
    ],
    problems: [],
  }

  // Deferred path (KB not yet loaded, zero delivery runs):
  view.send(ProductsOpenLinkedDocument(Some("kb/beta"), "/docs/prd.md"))
  assert_eq(view.model.strip, Knowledge)
  view.send(KnowledgeListed(w1.id, kb))
  assert_eq(view.model.selected_live_kb_doc, Some("beta:docs/prd.md"))

  // Immediate path (KB already loaded):
  view.send(ProductsOpenLinkedDocument(Some("kb/alpha"), "/docs/prd.md"))
  assert_eq(view.model.selected_live_kb_doc, Some("alpha:docs/prd.md"))
}

///|
test "an authoritative refresh replaces a vanished selection even if the item returns" {
  let view = TestView(strip=Home)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  let p = registered_project(1, "/code/demo")
  let ws = sample_workspace(1, "main", "/code/demo", branch="main")
  view.send(ProjectsListed([p]))
  view.send(
    WorkspacesListed(p.id, Populated(@app.WorkspaceSet([ws], default_id=ws.id))),
  )
  let first = sample_work_item(id="A", title="First")
  let both : @app.WorkspaceWorkReport = {
    workspace: ws.id,
    configured: true,
    actor: ConfiguredActor(actor="ada"),
    sources: [],
    items: [first, sample_work_item(id="B", title="Second")],
    problems: [],
  }
  view.send(WorkListed(p.id, view.model.work_epoch(p.id), both))
  view.send(TodayActionChosen(Work(JiraFixture, "B")))
  view.send(HomeRefreshDue)
  view.send(WorkFailed(p.id, view.model.work_epoch(p.id), "offline"))
  assert_eq(
    view.model.today().selected_action.map(a => a.key()),
    Some(Work(JiraFixture, "B")),
  )
  for report in [{ ..both, items: [first], }, both] {
    view.send(HomeRefreshDue)
    view.send(WorkListed(p.id, view.model.work_epoch(p.id), report))
    assert_eq(
      view.model.today().selected_action.map(a => a.key()),
      Some(Work(JiraFixture, "A")),
    )
  }
}
