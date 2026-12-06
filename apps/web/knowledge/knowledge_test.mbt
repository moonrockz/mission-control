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

///|
fn kb_bundle(
  slug : String,
  kind : @app.BundleKind,
  found_by : ReadOnlyArray[@app.StrategyId],
) -> @app.WorkspaceSource raise {
  Bundle({
    id: @app.SourceId("urn:mc:src:\{slug}-11111111"),
    name: @app.SourceName(slug),
    kind,
    container: Workspace,
    location: Subpath(@app.TreePath("kb/\{slug}")),
    path: "/code/payments/kb/\{slug}",
    access: ReadWrite,
    status: Available,
    found_by,
  })
}

///|
test "knowledge base cards show kind and strategies" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let project = @app.ProjectId("urn:mc:proj:p-00000001")
  let w1 : @app.Workspace = {
    id: @app.WorkspaceId("urn:mc:ws:w-00000001"),
    name: @app.WorkspaceName("main"),
    path: "/code/payments",
    position: OnLine(
      line=@app.LineName("main"),
      revision=@app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
  let sources : @app.WorkspaceSources = {
    workspace: w1.id,
    sources: [
      kb_bundle("bundles-x", Okf(version="0.3"), [@app.StrategyId::okf_scan()]),
      kb_bundle("glossary", Folder, [@app.StrategyId::declared()]),
    ],
    problems: [],
  }
  let base = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let mut model = base
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      HashChanged(ProjectRoute(project)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      SourcesListed(w1.id, sources),
      KnowledgeViewChosen(KnowledgeBase),
    ] {
    model = @state.step(model, msg).0
  }
  let html = @knowledge.view(model, ws, emit).render_to_string()
  inspect(html.contains("OKF 0.3"), content="true")
  inspect(html.contains("okf-scan"), content="true")
  inspect(html.contains("Folder"), content="true")
  inspect(html.contains("declared"), content="true")
}
