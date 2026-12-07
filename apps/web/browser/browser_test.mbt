///|
test "browser adapters safely handle headless environment without DOM" {
  assert_eq(@browser.page_origin(), "")
  assert_eq(@browser.surface_mark(), "")
  assert_eq(@browser.instance_mark(), "")
  assert_eq(@browser.read_page_icon_href(), None)
  assert_eq(@browser.read_source_selection("mc-missing-source"), None)
  @browser.read_source_selection_cmd("mc-missing-source", _ => @cmd.none)
  |> ignore
  assert_eq(@browser.stored_text("missing-key"), "")
  @browser.store_text("test-key", "value")
  @browser.copy_code_text("hello", "missing-btn")
  @browser.diagram_host() |> ignore
  @browser.sync_diagram_pan_cmd() |> ignore
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  @browser.sync_sidebar_splitter_cmd(emit) |> ignore
  @browser.sync_diagnostics_splitter_cmd(emit) |> ignore
  let model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=@browser.window_size(),
  )
  @browser.sync_studio_editor(model, _ => ())
  @browser.sync_studio_editor_cmd(model, emit) |> ignore
}
