///|
test "settings overlay renders all tabs without JS FFI" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    tab in [
      @state.SettingsTab::Workflow,
      Studio,
      Appearance,
      Mounts,
      Adapters,
      Scorecards,
      Perspectives,
    ] {
    @settings.overlay(model, tab, emit) |> ignore
  }
}
