///|
test "review read_mode_switch, mockup_view, and live_view render across all modes" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let empty_intent : @app.WorkspaceIntent = {
    workspace: try! @app.WorkspaceId("urn:mc:ws:w-00000001"),
    items: [],
    specs: [],
    diagnostics: [],
  }
  for mode in [@state.ReadMode::Structured, Preview, Source] {
    @review.read_mode_switch(mode, emit) |> ignore
    @review.mockup_view(model, ws, Spec, mode, emit) |> ignore
    @review.live_view(model, empty_intent, mode, emit) |> ignore
  }
}
