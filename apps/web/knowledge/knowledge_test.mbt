///|
test "knowledge view_switch and view render dictionary and knowledge base" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let base = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for kv in [@state.KnowledgeView::Dictionary, KnowledgeBase] {
    @knowledge.view_switch(kv, emit) |> ignore
    let (m, _) = @state.step(base, KnowledgeViewChosen(kv))
    @knowledge.view(m, ws, emit) |> ignore
  }
}
