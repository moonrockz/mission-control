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

///|
/// Renders the live Knowledge Base view for the workspace `/code/payments`
/// with `entries` as its source list.
fn live_kb_html(entries : ReadOnlyArray[@app.WorkspaceSource]) -> String raise {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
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
    sources: entries,
    problems: [],
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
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
  @knowledge.view(model, @state.MockupWorkspace::seed(), emit).render_to_string()
}

///|
fn resolved_mount(
  slug : String,
  role : @app.SourceRole,
  status : @app.ResolvedMountStatus,
) -> @app.WorkspaceSource raise {
  Mounted(
    Resolved({
      id: @app.SourceId("urn:mc:src:\{slug}-22222222"),
      name: @app.SourceName(slug),
      kind: @app.MountKind::folder(),
      role,
      target: "/org/\{slug}",
      resolved_path: "/org/\{slug}",
      access: ReadOnly,
      trust: UserMount,
      origin: @app.ConfigOrigin(
        "/home/ada/.config/mission-control/mission-control.toml",
      ),
      status,
    }),
  )
}

///|
test "knowledge base shows a knowledge-base mount that is not available" {
  let html = live_kb_html([
    resolved_mount("org-kb", KnowledgeBase, Missing),
    resolved_mount("team-kb", KnowledgeBase, Unavailable("permission denied")),
    resolved_mount("terms", Dictionary, Missing),
    Mounted(
      Refused({
        id: @app.SourceId("urn:mc:src:escape-33333333"),
        name: @app.SourceName("escape"),
        kind: Some(@app.MountKind::folder()),
        role: Some(KnowledgeBase),
        target: Some("../secrets"),
        trust: ProjectMount,
        origin: @app.ConfigOrigin("/code/payments/mission-control.toml"),
        reason: EscapesWorkspace,
      }),
    ),
  ])
  assert_true(html.contains("org-kb"))
  assert_true(html.contains("/org/org-kb"))
  assert_true(html.contains("Missing"))
  assert_true(html.contains("team-kb"))
  assert_true(html.contains("Unavailable: permission denied"))
  assert_true(html.contains("escape"))
  assert_true(html.contains("../secrets"))
  assert_true(html.contains("Refused: EscapesWorkspace"))
  assert_false(html.contains("/org/terms"))
  assert_true(html.contains("Workspace Knowledge Base Sources (3)"))
  assert_false(html.contains("No Knowledge Base sources configured"))
}

///|
test "knowledge base shows no status card for an available mount" {
  let html = live_kb_html([
    resolved_mount("org-kb", KnowledgeBase, Available),
    kb_bundle("glossary", Folder, [@app.StrategyId::declared()]),
  ])
  assert_false(html.contains("/org/org-kb"))
  assert_true(html.contains("Workspace Knowledge Base Sources (1)"))
  let empty = live_kb_html([resolved_mount("org-kb", KnowledgeBase, Available)])
  assert_true(empty.contains("No Knowledge Base sources configured"))
}

///|
fn dict_concept(
  iri : String,
  label : String,
  kind : @app.DictionaryTermKind,
  source_graph : String?,
) -> @app.WireDictionaryConcept {
  {
    iri,
    kind,
    source_graph,
    graph_id: "urn:mc:src:x-11111111",
    graph_name: "kb/x",
    access: ReadOnly,
    pref_label: label,
    definition: "",
    alt_labels: [],
    deprecated: false,
    broader: [],
    narrower: [],
    related: [],
    constraints: [],
    turtle: "",
    jsonld: "",
  }
}

///|
/// Renders the live Data Dictionary of the workspace `/code/payments` with
/// `concepts`, after the user selects `selected` when it is given.
fn live_dict_html(
  concepts : ReadOnlyArray[@app.WireDictionaryConcept],
  selected : String?,
) -> String raise {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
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
  let dict : @app.WorkspaceDictionary = {
    workspace: w1.id,
    graphs: [],
    concepts,
    findings: [],
    problems: [],
  }
  let msgs : Array[@state.Msg] = [
    ConnectionChanged(Connected),
    HashChanged(ProjectRoute(project)),
    WorkspacesListed(
      project,
      Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
    ),
    DictionaryListed(w1.id, dict),
    KnowledgeViewChosen(Dictionary),
  ]
  match selected {
    Some(iri) => msgs.push(LiveConceptSelected(iri))
    None => ()
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for msg in msgs {
    model = @state.step(model, msg).0
  }
  @knowledge.view(model, @state.MockupWorkspace::seed(), emit).render_to_string()
}

///|
test "dictionary shows the term kind in the concept list and the inspector" {
  let html = live_dict_html(
    [
      dict_concept("https://example.org/Loan", "Loan", Class, None),
      dict_concept("https://example.org/pan", "Account", Concept, None),
      dict_concept("https://example.org/amount", "Amount", Property, None),
    ],
    None,
  )
  assert_true(html.contains(">Class</span>"))
  assert_true(html.contains(">Concept</span>"))
  assert_true(html.contains(">Property</span>"))
  // Three list rows and one inspector header show a badge.
  assert_eq(html.split("mc-kind-badge").count(), 5)
}

///|
test "dictionary inspector shows the source graph only when the entry has one" {
  let concepts : ReadOnlyArray[@app.WireDictionaryConcept] = [
    dict_concept(
      "https://example.org/Loan",
      "Loan",
      Class,
      Some("https://example.org/lending"),
    ),
    dict_concept("https://example.org/pan", "Account", Concept, None),
  ]
  let with_graph = live_dict_html(concepts, Some("https://example.org/Loan"))
  assert_true(with_graph.contains("Source graph"))
  assert_true(with_graph.contains("https://example.org/lending"))
  let without = live_dict_html(concepts, Some("https://example.org/pan"))
  assert_false(without.contains("Source graph"))
  assert_false(without.contains("https://example.org/lending"))
}
