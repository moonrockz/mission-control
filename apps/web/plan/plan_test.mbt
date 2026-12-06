///|
fn sample_project() -> @app.Project {
  let id = try! @app.ProjectId("urn:mc:proj:plan-00000001")
  let title = try! @app.ProjectTitle("Plan Demo")
  {
    id,
    path: "/code/plan-demo",
    name: "plan-demo",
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
test "plan view_switch and mockup_view render across Board, StateMachine, and Bpmn" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = sample_project()
  let ws = @state.MockupWorkspace::seed()
  for mode in [@state.PlanView::Board, Specs, StateMachine, Bpmn] {
    @plan.view_switch(mode, emit) |> ignore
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
  for mode in [@state.PlanView::Board, Specs, StateMachine, Bpmn] {
    @plan.live_view(project, ws, intent, model, mode, emit) |> ignore
  }
}

///|
fn sample_specs_intent() -> @app.WorkspaceIntent {
  let make_spec = (step : Int32, path : String, title : String) => {
    let req : @app.WireRequirementDelta = {
      kind: Added,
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
      role: MainSpec,
      title,
      path,
      summary: "Summary for \{title}",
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
    @plan.live_view(project, ws, intent, model, Specs, emit) |> ignore
  }
  // Switching back to SmallCards preserves the last chosen panel column count.
  let (back_to_cards, _) = @state.step(model, PlanSpecsLayoutChosen(SmallCards))
  assert_eq(back_to_cards.plan_specs_layout, SmallCards)
  assert_eq(back_to_cards.plan_specs_panel_cols, ThreeCols)
}
