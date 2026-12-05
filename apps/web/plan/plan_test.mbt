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
  for mode in [@state.PlanView::Board, StateMachine, Bpmn] {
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
  for mode in [@state.PlanView::Board, StateMachine, Bpmn] {
    @plan.live_view(project, ws, intent, model, mode, emit) |> ignore
  }
}
