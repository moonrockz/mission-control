///|
fn sample_project() -> @app.Project {
  let id = try! @app.ProjectId("urn:mc:proj:plan-00000001")
  let title = try! @app.ProjectTitle("Plan Demo")
  {
    id,
    path: "/code/plan-demo",
    name: "plan-demo",
    demo: false,
    registration: None,
    parent: Some("/code"),
    title,
    caption: None,
    backend: @app.BackendId::folder(),
    folder: Present,
    added: try! @app.UnixMillis(1L),
    opened: None,
  }
}

///|
fn empty_intent() -> @app.WorkspaceIntent {
  {
    workspace: try! @app.WorkspaceId("urn:mc:ws:w-00000001"),
    items: [],
    specs: [],
    diagnostics: [],
  }
}

///|
test "plan view_switch and mockup_view render across Board, Intents and Specs" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = sample_project()
  let ws = @state.MockupWorkspace::seed()
  for mode in [@state.PlanView::Board, Intents, Specs] {
    let controls = @plan.view_switch(mode, emit).render_to_string()
    assert_false(controls.contains("State Machine"))
    assert_false(controls.contains("BPMN 2.0"))
    @plan.mockup_view(project, ws, mode, emit) |> ignore
  }
}

///|
test "plan live_view renders empty live intent across all plan views" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = sample_project()
  let ws = @state.MockupWorkspace::seed()
  let model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let intent = empty_intent()
  for mode in [@state.PlanView::Board, Intents, Specs] {
    @plan.live_view(project, ws, intent, model, mode, emit) |> ignore
  }
}

///|
fn sample_specs_intent() -> @app.WorkspaceIntent {
  let make_spec = (step : Int32, path : String, title : String) => {
    let req : @app.WireRequirement = {
      change: None,
      title: "Requirement for \{title}",
      text: "The system SHALL honor \{title}.",
      scenarios: [
        {
          title: "Primary scenario",
          when_text: "the operator opens \{title}",
          then_text: "the view displays its requirements",
        },
      ],
    }
    let doc : @app.WirePacketDocument = {
      step,
      role: RequirementsSpecification(Current),
      title,
      path,
      summary: "Summary for \{title}",
      review: None,
      source_lines: ["# \{title}", "Line 2"],
      requirements: [req],
      tasks: [],
    }
    doc
  }
  {
    workspace: try! @app.WorkspaceId("urn:mc:ws:w-00000001"),
    items: [],
    specs: [
      make_spec(1, "openspec/specs/app/ui/spec.md", "app/ui Specification"),
      make_spec(
        2, "openspec/specs/cli/launch/spec.md", "cli/launch Specification",
      ),
      make_spec(
        3, "openspec/specs/rego/engine/spec.md", "rego/engine Specification",
      ),
      make_spec(
        4, "openspec/specs/okf/documents/spec.md", "okf/documents Specification",
      ),
      make_spec(5, "openspec/specs/rdf/core/spec.md", "rdf/core Specification"),
      make_spec(
        6, "openspec/specs/ears/parsing/spec.md", "ears/parsing Specification",
      ),
      make_spec(
        7, "openspec/specs/contracts/commands/spec.md", "contracts/commands Specification",
      ),
      make_spec(
        8, "openspec/specs/tooling/ci/spec.md", "tooling/ci Specification",
      ),
      make_spec(
        9, "openspec/specs/intent/canonical-model/spec.md", "intent/canonical-model Specification",
      ),
    ],
    diagnostics: [],
  }
}

///|
test "plan live_view renders Specifications across SmallCards, DataGrid, and 1/2/3 CardPanels" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = sample_project()
  let ws = @state.MockupWorkspace::seed()
  let intent = sample_specs_intent()
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let layouts : Array[@state.SpecsLayout] = [
    SmallCards,
    DataGrid,
    CardPanels(OneCol),
    CardPanels(TwoCols),
    CardPanels(ThreeCols),
  ]
  for layout in layouts {
    let (next, _) = @state.step(model, PlanSpecsLayoutChosen(layout))
    model = next
    assert_eq(model.plan_specs_layout, layout)
    let specs_html = @plan.live_view(project, ws, intent, model, Specs, emit).render_to_string()
    // The title of the list has the word `current` for the baseline.
    assert_true(specs_html.contains("Current specifications (9)"))
    assert_false(specs_html.contains("Main Spec"))
    if layout is DataGrid {
      // The column of the table has the neutral name of the kind.
      assert_true(specs_html.contains(">Requirements specification<"))
    }
  }
  // Switching back to SmallCards preserves the last chosen panel column count.
  let (back_to_cards, _) = @state.step(model, PlanSpecsLayoutChosen(SmallCards))
  assert_eq(back_to_cards.plan_specs_layout, SmallCards)
  assert_eq(back_to_cards.plan_specs_panel_cols, ThreeCols)

  // Board summary bar renders the spec count as a link without the redundant Specifications button.
  let board_html = @plan.live_view(project, ws, intent, model, Board, emit).render_to_string()
  assert_true(board_html.contains("mc-md-link-btn"))
  assert_true(board_html.contains("9 current specification(s)"))
  assert_false(board_html.contains("Specifications (9)"))
  assert_false(board_html.contains("main spec"))

  // A workspace with no current specification has the empty state.
  let empty_html = @plan.live_view(
    project,
    ws,
    { ..intent, specs: [], },
    model,
    Specs,
    emit,
  ).render_to_string()
  assert_true(empty_html.contains("No current specifications"))
}

///|
fn sample_active_intents() -> @app.WorkspaceIntent {
  let make_item = (id : String, slug : String, title : String, stage : String) => {
    let doc : @app.WirePacketDocument = {
      step: 1,
      role: Proposal,
      title: "Proposal",
      path: "openspec/changes/\{slug}/proposal.md",
      summary: "Intent summary for \{title}",
      review: None,
      source_lines: ["# \{title}", "Line 2"],
      requirements: [],
      tasks: [],
    }
    let item : @app.WireIntentItem = {
      id,
      slug,
      title,
      adapter: @app.AdapterId::openspec(),
      stage,
      status: Active,
      origin_path: "openspec/changes/\{slug}",
      task_progress: { completed: 3, total: 5, },
      packet: { documents: [doc], },
    }
    item
  }
  {
    workspace: try! @app.WorkspaceId("urn:mc:ws:w-00000001"),
    items: [
      make_item(
        "urn:mc:intent:dock-1", "workbench-dock", "Workbench Dock Layout", "implement",
      ),
      make_item(
        "urn:mc:intent:audit-2", "audit-trail", "Audit Trail Governance", "verify-gate",
      ),
    ],
    specs: sample_specs_intent().specs,
    diagnostics: [],
  }
}

///|
test "plan Board links active changes to Intents and renders SmallCards, DataGrid, and 1/2/3 CardPanels" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = sample_project()
  let ws = @state.MockupWorkspace::seed()
  let intent = sample_active_intents()
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  // Board summary bar renders active changes as a clickable link alongside the current specifications.
  let board_html = @plan.live_view(project, ws, intent, model, Board, emit).render_to_string()
  assert_true(board_html.contains("2 active change(s)"))
  assert_true(board_html.contains("9 current specification(s)"))

  // View switcher includes Intents.
  let switch_html = @plan.view_switch(Intents, emit).render_to_string()
  assert_true(switch_html.contains("Intents"))

  // All 3 layouts and panel column counts render cleanly and preserve panel columns.
  let layouts : Array[@state.SpecsLayout] = [
    SmallCards,
    DataGrid,
    CardPanels(OneCol),
    CardPanels(TwoCols),
    CardPanels(ThreeCols),
  ]
  for layout in layouts {
    let (next, _) = @state.step(model, PlanIntentsLayoutChosen(layout))
    model = next
    assert_eq(model.plan_intents_layout, layout)
    let html = @plan.live_view(project, ws, intent, model, Intents, emit).render_to_string()
    assert_true(html.contains("Active Intents &amp; Changes (2)"))
    assert_true(html.contains("Workbench Dock Layout"))
    assert_true(html.contains("Audit Trail Governance"))
  }
  let (back_to_cards, _) = @state.step(
    model,
    PlanIntentsLayoutChosen(SmallCards),
  )
  assert_eq(back_to_cards.plan_intents_layout, SmallCards)
  assert_eq(back_to_cards.plan_intents_panel_cols, ThreeCols)

  // Filtering narrows the Intents catalog by stage, slug, or title.
  let (filtered, _) = @state.step(
    back_to_cards,
    PlanIntentsQueryTyped("verify"),
  )
  let filtered_html = @plan.live_view(
    project,
    ws,
    intent,
    filtered,
    Intents,
    emit,
  ).render_to_string()
  assert_true(filtered_html.contains("Audit Trail Governance"))
  assert_false(filtered_html.contains("Workbench Dock Layout"))
}

///|
test "plan Board truncates 89.99 to B · 89.9 and shows No score for unscored items" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = sample_project()
  let ws_mock = @state.MockupWorkspace::seed()
  let intent = sample_active_intents()
  let ws_id = intent.workspace
  let ws_summary : @app.Workspace = {
    id: ws_id,
    name: try! @app.WorkspaceName("main"),
    path: "/tmp/demo",
    position: OnLine(
      line=try! @app.LineName("main"),
      revision=try! @app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
  let sdlc : @app.WorkspaceSdlc = {
    workspace: ws_id,
    rollup_outcome: Scored(score=try! @numerics.Decimal("89.99"), grade=B),
    workflow: {
      preset: "openspec-sdlc-v1",
      min_scorecard: 85,
      require_security_gate: false,
      source_origin: "default",
    },
    effective_workflow: openspec_workflow(),
    evaluations: [
      {
        item_id: "urn:mc:intent:dock-1",
        slug: "workbench-dock",
        stage: "implement",
        next_stage: Some("verify-gate"),
        outcome: Scored(score=try! @numerics.Decimal("89.99"), grade=B),
        lowest_member_score: Some(try! @numerics.Decimal("89.99")),
        member_count: 1,
        error_findings: 0,
        rule_problems: 0,
        rubric_digest: "sha256:test",
        documents: [],
        gates: [],
        gates_passed: true,
        contract: StageNotInWorkflow,
        gate_facts: None,
      },
      {
        item_id: "urn:mc:intent:audit-2",
        slug: "audit-trail",
        stage: "verify-gate",
        next_stage: Some("archived"),
        outcome: Unscored,
        lowest_member_score: None,
        member_count: 0,
        error_findings: 0,
        rule_problems: 0,
        rubric_digest: "sha256:test",
        documents: [],
        gates: [],
        gates_passed: true,
        contract: StageNotInWorkflow,
        gate_facts: None,
      },
    ],
    policy_notes: [],
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  model = @state.step(model, ProjectsListed([project])).0
  model = @state.step(
      model,
      WorkspacesListed(
        project.id,
        Populated(try! @app.WorkspaceSet([ws_summary], default_id=ws_id)),
      ),
    ).0
  model = @state.step(
      model,
      HashChanged(@state.WorkspaceRoute(project.id, ws_id)),
    ).0
  // While the workflow loads, the board has no lanes, because a card of a first lane
  // moves when all lanes come. The links to the work are there.
  let board = (model : @state.Model) => {
    @plan.live_view(project, ws_mock, intent, model, Board, emit).render_to_string()
  }
  let connected = @state.step(model, ConnectionChanged(Connected)).0
  let loading = @state.step(connected, IntentListed(ws_id, intent)).0
  assert_eq(loading.active_sdlc_load(), Loading)
  let loading_html = board(loading)
  assert_true(loading_html.contains("Loading the workflow stages"))
  assert_true(loading_html.contains("2 active change(s)"))
  assert_false(loading_html.contains("mc-zen-card"))
  // After a lost connection, the work is in lanes with the names of its stages.
  let lost_html = board(@state.step(loading, ConnectionChanged(Reconnecting)).0)
  assert_false(lost_html.contains("Loading the workflow stages"))
  assert_true(lost_html.contains("mc-zen-card"))
  model = @state.step(model, SdlcEvaluated(ws_id, sdlc)).0
  let board_html = board(model)
  assert_true(board_html.contains("B · 89.9"))
  assert_false(board_html.contains("89.99"))
  assert_false(board_html.contains("90"))
  assert_true(board_html.contains("No score"))
}
