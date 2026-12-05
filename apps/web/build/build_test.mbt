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
