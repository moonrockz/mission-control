///|
test "build mockup_view and live_view render without error" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  @build.mockup_view(ws, emit) |> ignore
  let empty_intent : @app.WorkspaceIntent = {
    workspace: try! @app.WorkspaceId("urn:mc:ws:w-00000001"),
    items: [],
    specs: [],
    diagnostics: [],
  }
  @build.live_view(ws, empty_intent, model, emit) |> ignore
}

///|
test "build live_view uses the word current for the specifications with the baseline current" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let spec : @app.WirePacketDocument = {
    step: 0,
    role: RequirementsSpecification(Current),
    title: "Gates",
    path: "openspec/specs/app/gates/spec.md",
    summary: "Gates of a change.",
    review: None,
    source_lines: ["# Gates"],
    requirements: [],
    tasks: [],
  }
  let intent : @app.WorkspaceIntent = {
    workspace: try! @app.WorkspaceId("urn:mc:ws:w-00000001"),
    items: [],
    specs: [spec, { ..spec, step: 1, path: "openspec/specs/app/ui/spec.md", }],
    diagnostics: [],
  }
  let html = @build.live_view(ws, intent, model, emit).render_to_string()
  assert_true(html.contains("2 current specification(s)"))
  assert_true(html.contains("Browse current specifications in Review"))
  assert_false(html.contains("main spec"))
  assert_false(html.contains("Main Spec"))
}
