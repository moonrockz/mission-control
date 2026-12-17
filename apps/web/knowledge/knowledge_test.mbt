///|
/// The text of the two parts of a perspective: its panel for the secondary sidebar of
/// the shell, and its canvas.
fn whole_html(view : @ui.PerspectiveView) -> String {
  let nav = match view.navigation {
    Some(panel) => @html.div(panel.content).render_to_string()
    None => ""
  }
  let insp = view.inspector
    .iter()
    .map(panel => @html.div(panel.content).render_to_string())
    .collect()
    .join("")
  nav + view.canvas.render_to_string() + insp
}

///|
fn kb_test_project(id : @app.ProjectId) -> @app.Project raise {
  {
    id,
    name: "payments",
    title: @app.ProjectTitle("payments"),
    caption: None,
    demo: false,
    registration: None,
    parent: None,
    path: "/code/payments",
    folder: Present,
    backend: @app.BackendId::git(),
    added: @app.UnixMillis::zero(),
    opened: None,
  }
}

///|
test "knowledge view_switch and view render dictionary, knowledge base, and rules" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let pid = @app.ProjectId("urn:mc:proj:p-00000001")
  let base0 = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let base1 = @state.step(base0, ProjectsListed([kb_test_project(pid)])).0
  let base = @state.step(base1, HashChanged(ProjectRoute(pid))).0
  for kv in [@state.KnowledgeView::Dictionary, KnowledgeBase, Rules] {
    @knowledge.view_switch(kv, emit) |> ignore
    let (m, _) = @state.step(base, ActionChosen(SetKnowledgeView(kv)))
    @knowledge.view(m, ws, emit) |> ignore
  }
}

///|
test "the mockup Knowledge Base reader opens in Structured mode with section cards" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let pid = @app.ProjectId("urn:mc:proj:p-00000001")
  let base0 = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let base1 = @state.step(base0, ProjectsListed([kb_test_project(pid)])).0
  let base = @state.step(base1, HashChanged(ProjectRoute(pid))).0
  let (model, _) = @state.step(
    base,
    ActionChosen(SetKnowledgeView(KnowledgeBase)),
  )
  let canvas = @knowledge.view(model, ws, emit).canvas.render_to_string()
  guard canvas.find(">Structured<") is Some(structured_at) &&
    canvas.find(">Preview<") is Some(preview_at) &&
    canvas.find(">Source<") is Some(source_at) else {
    fail("the reading mode switch is not complete")
  }
  assert_true(structured_at < preview_at && preview_at < source_at)
  assert_true(canvas.contains("mc-struct-section"))
  // The cards have no frontmatter.
  assert_false(canvas.contains("trust: mounted-readonly"))
  assert_false(canvas.contains("status: accepted"))
  let (source, _) = @state.step(model, KbReadModeChosen(KbSource))
  let source_canvas = @knowledge.view(source, ws, emit).canvas.render_to_string()
  assert_true(
    source_canvas.contains("trust: mounted-readonly") ||
    source_canvas.contains("status: accepted"),
  )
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
      ProjectsListed([kb_test_project(project)]),
      HashChanged(ProjectRoute(project)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      ActionChosen(SetKnowledgeView(KnowledgeBase)),
      SourcesListed(w1.id, sources),
    ] {
    model = @state.step(model, msg).0
  }
  let html = whole_html(@knowledge.view(model, ws, emit))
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
      ProjectsListed([kb_test_project(project)]),
      HashChanged(ProjectRoute(project)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      ActionChosen(SetKnowledgeView(KnowledgeBase)),
      SourcesListed(w1.id, sources),
    ] {
    model = @state.step(model, msg).0
  }
  whole_html(@knowledge.view(model, @state.MockupWorkspace::seed(), emit))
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
    origin: Bundle,
    access: ReadOnly,
    pref_label: label,
    definition: "",
    alt_labels: [],
    deprecated: false,
    broader: [],
    narrower: [],
    related: [],
    exact_matches: [],
    different_from: [],
    builtin_ancestor: None,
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
    ambiguities: [],
    problems: [],
  }
  let msgs : Array[@state.Msg] = [
    ConnectionChanged(Connected),
    ProjectsListed([kb_test_project(project)]),
    HashChanged(ProjectRoute(project)),
    WorkspacesListed(
      project,
      Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
    ),
    DictionaryListed(w1.id, dict),
    ActionChosen(SetKnowledgeView(Dictionary)),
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
  whole_html(@knowledge.view(model, @state.MockupWorkspace::seed(), emit))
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

///|
test "live knowledge base renders navigable bundles, folders, inline links, and backlinks" {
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
  let bundle_id = @app.SourceId("urn:mc:src:acme-11111111")
  let bundle_name = @app.SourceName("acme-retail")
  let index_id = "urn:mc:src:acme-11111111:/index.md"
  let rev_id = "urn:mc:src:acme-11111111:/metrics/revenue.md"
  let kb : @app.WorkspaceKnowledge = {
    workspace: w1.id,
    bundles: [
      {
        source: {
          id: bundle_id,
          name: bundle_name,
          kind: Okf(version="0.3"),
          container: Workspace,
          location: Subpath(@app.TreePath("kb/acme")),
          path: "/code/payments/kb/acme",
          access: ReadWrite,
          status: Available,
          found_by: [@app.StrategyId::okf_scan()],
        },
        title: "Acme Retail",
        description: "Retail finance bundle.",
        document_count: 2,
      },
    ],
    documents: [
      {
        id: index_id,
        bundle_id,
        bundle_name,
        bundle_path: "/index.md",
        title: "Acme Retail",
        summary: "Retail finance bundle.",
        kind: RootIndex,
        concept_type: None,
        declared_type: None,
        builtin_type: None,
        status: None,
        trust_tier: Unverified,
        tags: [],
        stale_after: None,
        body_lines: [
          "# Subdirectories", "", "* [Revenue](metrics/revenue.md) - Headline revenue.",
        ],
        source_lines: ["---", "okf_version: \"0.3\"", "---", "# Subdirectories"],
        headings: [
          { level: 1, text: "Subdirectories", slug: "subdirectories", line: 4, },
        ],
        outgoing_links: [
          {
            label: "Revenue",
            destination: "metrics/revenue.md",
            target_doc_id: Some(rev_id),
            target_title: Some("Revenue"),
            broken: false,
          },
        ],
        incoming_links: [],
      },
      {
        id: rev_id,
        bundle_id,
        bundle_name,
        bundle_path: "/metrics/revenue.md",
        title: "Revenue",
        summary: "Recognized revenue.",
        kind: Concept,
        concept_type: Some("Metric"),
        declared_type: None,
        builtin_type: None,
        status: Some("stable"),
        trust_tier: HumanReviewed,
        tags: ["finance", "revenue"],
        stale_after: Some("2026-12-31"),
        body_lines: ["# Definition", "", "Sum of delivered net_amount."],
        source_lines: [
          "---", "type: Metric", "---", "# Definition", "", "Sum of delivered net_amount.",
        ],
        headings: [
          { level: 1, text: "Definition", slug: "definition", line: 4, },
        ],
        outgoing_links: [],
        incoming_links: [
          {
            source_doc_id: index_id,
            source_title: "Acme Retail",
            source_path: "/index.md",
            source_bundle_name: "acme-retail",
            label: "Revenue",
          },
        ],
      },
    ],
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
      ProjectsListed([kb_test_project(project)]),
      HashChanged(ProjectRoute(project)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      KnowledgeListed(w1.id, kb),
      ActionChosen(SetKnowledgeView(KnowledgeBase)),
    ] {
    model = @state.step(model, msg).0
  }
  // Initial Knowledge Base surface is the Landing Page showing bundles, sections, and entries.
  let landing = @knowledge.view(model, @state.MockupWorkspace::seed(), emit)
  // The landing page has no dock panels.
  assert_true(landing.navigation is None)
  assert_true(landing.inspector.is_empty())
  let landing_html = whole_html(landing)
  assert_true(landing_html.contains("Knowledge Bundles (1)"))
  assert_true(landing_html.contains("Acme Retail"))
  assert_true(landing_html.contains("metrics (1)"))
  assert_true(landing_html.contains("Metric (1)"))
  assert_true(landing_html.contains("Entries (2)"))
  assert_true(landing_html.contains("OKF 0.3"))
  assert_true(landing_html.contains("okf-scan"))

  // A document of a declared type is in the list of the built-in type too.
  let typed : @app.WorkspaceKnowledge = {
    ..kb,
    documents: ReadOnlyArray::from_iter(
      kb.documents
      .iter()
      .map(d => {
        if d.id == rev_id {
          {
            ..d,
            concept_type: Some("https://acme.example/terms#SupplierSuite"),
            declared_type: Some({
              iri: "https://acme.example/terms#SupplierSuite",
              label: "Supplier set",
            }),
            builtin_type: Some("Product Suite"),
          }
        } else {
          d
        }
      }),
    ),
  }
  let (with_types, _) = @state.step(model, KnowledgeListed(w1.id, typed))
  let shown_on_landing = fn(model : @state.Model) -> String {
    whole_html(@knowledge.view(model, @state.MockupWorkspace::seed(), emit))
  }
  let all_types = shown_on_landing(with_types)
  assert_true(all_types.contains("Supplier set (1)"))
  assert_true(all_types.contains("Product Suite (1)"))
  for
    msg in [
      @state.Msg::LiveKbTypeSelected(Some("Product Suite")),
      KbQueryChanged("product suite"),
    ] {
    let found = shown_on_landing(@state.step(with_types, msg).0)
    assert_true(found.contains("Entries (1)"))
  }
  let (opened, _) = @state.step(with_types, LiveKbDocSelected(rev_id))
  let opened_html = shown_on_landing(opened)
  assert_true(opened_html.contains(">Supplier set<"))
  assert_true(opened_html.contains(">Product Suite<"))

  // Opening a bundle transitions to the three-pane Reader at its root index.
  let (model1, _) = @state.step(model, LiveKbBundleOpened(bundle_id))
  let index = @knowledge.view(model1, @state.MockupWorkspace::seed(), emit)
  // The reader supplies icon-first navigation and inspector dock panels.
  guard index.navigation is Some(index_panel) else {
    fail("the reader has no navigation panel")
  }
  assert_eq(index_panel.id, "docs")
  assert_eq(index_panel.title, "Knowledge Base")
  assert_eq(index_panel.label, "Docs")
  guard index.inspector is [index_insp, ..] else {
    fail("the reader has no inspector panel")
  }
  assert_eq(index_insp.id, "links")
  assert_eq(index_insp.label, "Links")
  assert_eq(index_insp.title, "Link Neighborhood")
  assert_false(
    index.canvas.render_to_string().contains("All bundles &amp; entries"),
  )
  let index_html = whole_html(index)
  assert_false(index_html.contains("Knowledge base sidebar"))
  assert_true(index_html.contains("All bundles &amp; entries"))
  assert_true(index_html.contains("Acme Retail"))
  assert_true(index_html.contains("metrics"))
  assert_true(index_html.contains("mc-md-link-btn"))
  assert_true(index_html.contains("Outgoing Links (1)"))
  assert_true(index_html.contains("OKF 0.3"))
  assert_true(index_html.contains("okf-scan"))

  // Select Revenue document and verify tags, trust tier, backlinks, and Source mode.
  let (model2, _) = @state.step(model1, LiveKbDocSelected(rev_id))
  let rev_html = whole_html(
    @knowledge.view(model2, @state.MockupWorkspace::seed(), emit),
  )
  assert_true(rev_html.contains("Recognized revenue."))
  assert_true(rev_html.contains("Human-Reviewed"))
  assert_true(rev_html.contains("#finance"))
  assert_true(rev_html.contains("Incoming Backlinks (1)"))
  assert_true(rev_html.contains("Stale after 2026-12-31"))
  // A document of the workspace has a Comments tab after the Links tab.
  // A path link of the Comments surface opens the document in Knowledge.
  let (shown, _) = @state.step(model2, LiveKbDocOpened(rev_id))
  assert_eq(shown.perspective, Knowledge)
  assert_true(
    whole_html(@knowledge.view(shown, @state.MockupWorkspace::seed(), emit)).contains(
      "Loading comments…",
    ),
  )
  let comments : @app.WorkspaceComments = {
    workspace: w1.id,
    documents: [
      {
        path: "kb/acme/metrics/revenue.md",
        threads: [
          {
            state: Open,
            range: None,
            root: {
              id: @app.CommentId("urn:mc:comment:00000000000000000000000001"),
              by: "human:ana@example.org",
              at: "2026-12-06T14:03:11.250Z",
              text: "Which currency?",
            },
            preview: None,
            replies: [],
          },
        ],
      },
    ],
    detached: [],
    problems: [],
    notes_log: @app.NoNotesLog,
  }
  let (commented, _) = @state.step(shown, CommentsListed(w1.id, comments))
  guard @knowledge.view(commented, @state.MockupWorkspace::seed(), emit).inspector
    is [commented_links, commented_comments, commented_scoring] else {
    fail("the reader has no Links, Comments, and Scoring panels")
  }
  let links_html = @html.div(commented_links.content).render_to_string()
  let comments_html = @html.div(commented_comments.content).render_to_string()
  assert_eq(commented_links.id, "links")
  assert_eq(commented_comments.id, "comments")
  assert_eq(commented_scoring.id, "scoring")
  assert_eq(commented_scoring.label, "Scoring")
  assert_eq(commented_scoring.icon, Gauge)
  assert_eq(commented_comments.label, "Comments")
  assert_eq(commented_comments.icon, MessageSquare)
  // The tab shows the number of open threads.
  assert_eq(commented_comments.count, "1")
  // The comments are only in their own tab.
  assert_true(links_html.contains("Incoming Backlinks"))
  assert_false(links_html.contains("Which currency?"))
  assert_false(links_html.contains("mc-comments"))
  assert_true(comments_html.contains("Which currency?"))
  assert_true(comments_html.contains("All comments in Review (1 thread)"))
  // A resolved thread is not counted on the tab.
  let resolved = {
    ..comments,
    documents: comments.documents.map(document => {
      ..document,
      threads: document.threads.map(thread => { ..thread, state: Resolved, }),
    }),
  }
  let (closed, _) = @state.step(shown, CommentsListed(w1.id, resolved))
  guard @knowledge.view(closed, @state.MockupWorkspace::seed(), emit).inspector
    is [_, closed_comments, _] else {
    fail("the reader has no Comments panel")
  }
  assert_eq(closed_comments.count, "")
  // A thread on a range of the body has a highlight in Structured and in
  // Preview. Its line counts from the end of the frontmatter.
  let thread_id = "urn:mc:comment:00000000000000000000000001"
  let ranged = {
    ..comments,
    documents: comments.documents.map(document => {
      ..document,
      threads: document.threads.map(thread => {
        ..thread,
        range: Some({
          exact: "delivered",
          prefix: "",
          suffix: "",
          position: None,
        }),
      }),
    }),
  }
  let text = "---\ntype: Metric\n---\n# Definition\n\nSum of delivered net_amount.\n"
  let marked = @state.step(shown, CommentsListed(w1.id, ranged)).0
  let marked = @state.step(
      marked,
      DocumentTextRead(
        { workspace: w1.id, path: "kb/acme/metrics/revenue.md", },
        {
          text,
          fingerprint: @text.fingerprint(@text.document_text(text)).as_str(),
        },
      ),
    ).0
  for mode in [@state.KbReadMode::KbStructured, KbPreview] {
    let mode_canvas = @knowledge.view(
      @state.step(marked, KbReadModeChosen(mode)).0,
      @state.MockupWorkspace::seed(),
      emit,
    ).canvas.render_to_string()
    assert_true(
      mode_canvas.contains(
        "<mark data-mark-id=\"\{thread_id}\" data-selected=\"false\"",
      ),
    )
    assert_true(mode_canvas.contains("delivered</mark>"))
  }
  // A click on the highlight selects the Comments tab with the thread.
  let chosen = @state.step(
      marked,
      CommentActionTaken(SourceMarkChosen(@ui.SourceMarkId(thread_id))),
    ).0
  assert_eq(chosen.inspector_panel_id(), Some(@ui.comments_panel_id))
  assert_true(
    @knowledge.view(chosen, @state.MockupWorkspace::seed(), emit).canvas
    .render_to_string()
    .contains("<mark data-mark-id=\"\{thread_id}\" data-selected=\"true\""),
  )

  // Structured is the first mode of the switch and the default: section cards
  // over the body lines, with no frontmatter.
  assert_eq(model2.kb_read_mode, KbStructured)
  let canvas = @knowledge.view(model2, @state.MockupWorkspace::seed(), emit).canvas.render_to_string()
  guard canvas.find(">Structured<") is Some(structured_at) &&
    canvas.find(">Preview<") is Some(preview_at) &&
    canvas.find(">Source<") is Some(source_at) else {
    fail("the reading mode switch is not complete")
  }
  assert_true(structured_at < preview_at && preview_at < source_at)
  assert_true(canvas.contains("mc-struct-section"))
  assert_true(canvas.contains("mc-struct-heading"))
  // The first `#` title is the title of the document, so the text before the
  // first `##` title is the card `Overview`.
  assert_true(canvas.contains(">Overview<"))
  assert_true(canvas.contains("Sum of delivered net_amount."))
  assert_false(canvas.contains("type: Metric"))
  // Each section card of a document of the workspace has an add-comment
  // control, and the control opens the composer at the end of its card.
  assert_true(canvas.contains("mc-card-comment-btn"))
  let opened = @state.step(model2, LiveKbDocOpened(rev_id)).0
  let canvas = @knowledge.view(opened, @state.MockupWorkspace::seed(), emit).canvas.render_to_string()
  assert_true(canvas.contains("mc-card-comment-btn"))
  assert_true(
    canvas.contains(
      "aria-label=\"Add a comment on the document from Overview\"",
    ),
  )
  assert_false(canvas.contains("mc-card-composer"))
  let card = "kb-doc-\{rev_id}-card-0"
  let (composing, _) = @state.step(
    opened,
    CommentActionTaken(CardComposerOpened(card)),
  )
  let composing_canvas = @knowledge.view(
    composing,
    @state.MockupWorkspace::seed(),
    emit,
  ).canvas.render_to_string()
  guard composing_canvas.find("data-card=\"\{card}\"") is Some(card_at) &&
    composing_canvas.find("mc-card-composer") is Some(composer_at) else {
    fail("the card composer is not in its card")
  }
  assert_true(card_at < composer_at)
  assert_true(composing_canvas.contains("Write a comment on this document"))
  assert_true(composing_canvas.contains("aria-expanded=\"true\""))
  // A document from a mount outside the workspace has no add-comment control.
  let mounted = {
    ..kb,
    bundles: kb.bundles.map(bundle => {
      ..bundle,
      source: { ..bundle.source, container: Mount(bundle_id), },
    }),
  }
  let (mounted_model, _) = @state.step(opened, KnowledgeListed(w1.id, mounted))
  let mounted_canvas = @knowledge.view(
    mounted_model,
    @state.MockupWorkspace::seed(),
    emit,
  ).canvas.render_to_string()
  assert_true(mounted_canvas.contains("mc-struct-section"))
  assert_false(mounted_canvas.contains("mc-card-comment-btn"))
  // Preview has no section cards.
  let (previewed, _) = @state.step(model2, KbReadModeChosen(KbPreview))
  let preview_canvas = @knowledge.view(
    previewed,
    @state.MockupWorkspace::seed(),
    emit,
  ).canvas.render_to_string()
  assert_false(preview_canvas.contains("mc-struct-section"))
  assert_true(preview_canvas.contains("Sum of delivered net_amount."))
  // A diagram fence in a section card is a diagram with its zoom controls.
  let with_diagram = {
    ..kb,
    documents: kb.documents.map(document => {
      if document.id == rev_id {
        {
          ..document,
          body_lines: [
            "# Definition", "", "Sum of delivered net_amount.", "", "## Flow", "",
            "```mermaid", "flowchart LR", "  Order --> Revenue", "```",
          ],
        }
      } else {
        document
      }
    }),
  }
  let (diagrammed, _) = @state.step(
    model2,
    KnowledgeListed(w1.id, with_diagram),
  )
  let diagram_canvas = @knowledge.view(
    diagrammed,
    @state.MockupWorkspace::seed(),
    emit,
  ).canvas.render_to_string()
  assert_true(diagram_canvas.contains(">Flow<"))
  assert_true(diagram_canvas.contains("kb-doc-\{rev_id}-diag-"))
  assert_true(diagram_canvas.contains("mc-diagram-zoom-group"))

  let (model3, _) = @state.step(model2, KbReadModeChosen(KbSource))
  let src_html = whole_html(
    @knowledge.view(model3, @state.MockupWorkspace::seed(), emit),
  )
  assert_true(src_html.contains("type:"))

  // Returning to the Landing Page preserves a Resume shortcut to Revenue.
  let (model4, _) = @state.step(model3, KbSurfaceChosen(KbLanding))
  let back_html = whole_html(
    @knowledge.view(model4, @state.MockupWorkspace::seed(), emit),
  )
  assert_true(back_html.contains("Resume: Revenue"))

  // Collapsing Knowledge Bundles and Entries hides their bodies while keeping toggle headers.
  let (model5, _) = @state.step(model4, LandingSectionToggled(KbBundles))
  let (model6, _) = @state.step(model5, LandingSectionToggled(KbEntries))
  let collapsed_html = whole_html(
    @knowledge.view(model6, @state.MockupWorkspace::seed(), emit),
  )
  assert_true(collapsed_html.contains("Knowledge Bundles (1)"))
  assert_true(collapsed_html.contains("Entries (2)"))
  assert_false(collapsed_html.contains("mc-kb-bundle-grid"))
  assert_false(collapsed_html.contains("mc-kb-entry-list"))
}

///|
test "KB Structured mode from paired view places range mark with 4-line frontmatter, puts pin on card title, and shows symlinked binding log notice with Purpose tag" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project_id = @app.ProjectId("urn:mc:proj:p-00000001")
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let w1 : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main"),
    path: "/code/docs",
    position: OnLine(
      line=@app.LineName("main"),
      revision=@app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
  let raw_doc = "---\ntype: Guide\ntitle: Guide\n---\n# Guide\n\n## Purpose\n\nCalm goals.\n\n## Definition\n\nDelivered revenue amount.\n"
  let doc_text = @text.document_text(raw_doc)
  let doc_lines = ReadOnlyArray::from_array(doc_text.lines())
  let body_lines : ReadOnlyArray[String] = [
    "# Guide", "", "## Purpose", "", "Calm goals.", "", "## Definition", "", "Delivered revenue amount.",
  ]
  let bundle_id = @app.SourceId("urn:mc:src:docs-11111111")
  let bundle_name = @app.SourceName("docs")
  let doc_id = "urn:mc:src:docs-11111111:/guide.md"
  let doc_rel_path = "docs/guide.md"
  let wire_doc : @app.WireKnowledgeDocument = {
    id: doc_id,
    bundle_id,
    bundle_name,
    bundle_path: "/guide.md",
    title: "Guide",
    summary: "Calm goals.",
    kind: Concept,
    concept_type: Some("Guide"),
    declared_type: None,
    builtin_type: None,
    status: None,
    trust_tier: Unverified,
    tags: [],
    stale_after: None,
    body_lines,
    source_lines: doc_lines,
    headings: [
      { level: 1, text: "Guide", slug: "guide", line: 5, },
      { level: 2, text: "Purpose", slug: "purpose", line: 7, },
      { level: 2, text: "Definition", slug: "definition", line: 11, },
    ],
    outgoing_links: [],
    incoming_links: [],
  }
  let kb : @app.WorkspaceKnowledge = {
    workspace: ws_id,
    bundles: [
      {
        source: {
          id: bundle_id,
          name: bundle_name,
          kind: Okf(version="0.3"),
          container: Workspace,
          location: Subpath(@app.TreePath("docs")),
          path: "/code/docs/docs",
          access: ReadWrite,
          status: Available,
          found_by: [@app.StrategyId::okf_scan()],
        },
        title: "Docs",
        description: "Documentation bundle.",
        document_count: 1,
      },
    ],
    documents: [wire_doc],
    problems: [],
  }
  let def_word_start = raw_doc.find("revenue").unwrap()
  let def_heading_start = raw_doc.find("Definition").unwrap()
  let t1 : @app.WireCommentThread = {
    state: Open,
    range: Some({
      exact: "revenue",
      prefix: "Delivered ",
      suffix: " amount.",
      position: Some({ start: def_word_start, end: def_word_start + 7, }),
    }),
    root: {
      id: @app.CommentId("urn:mc:comment:00000000000000000000000001"),
      by: "human:ana",
      at: "2026-12-07T00:00:00Z",
      text: "Check metric.",
    },
    preview: None,
    replies: [],
  }
  let t2 : @app.WireCommentThread = {
    state: Open,
    range: Some({
      exact: "Definition",
      prefix: "## ",
      suffix: "\n",
      position: Some({ start: def_heading_start, end: def_heading_start + 10, }),
    }),
    root: {
      id: @app.CommentId("urn:mc:comment:00000000000000000000000002"),
      by: "human:ben",
      at: "2026-12-07T00:01:00Z",
      text: "Rename heading?",
    },
    preview: None,
    replies: [],
  }
  let comments_reply : @app.WorkspaceComments = {
    workspace: ws_id,
    documents: [{ path: doc_rel_path, threads: [t1, t2], }],
    detached: [],
    problems: [],
    notes_log: @app.NoNotesLog,
  }
  let h1_off = raw_doc.find("# Guide").unwrap()
  let purp_off = raw_doc.find("## Purpose").unwrap()
  let def_off = raw_doc.find("## Definition").unwrap()
  let view_reply : @app.ResourceViewReply = {
    subject: Unbound(at=InWorkspace(path=doc_rel_path)),
    fingerprint: @text.fingerprint(doc_text).as_str(),
    parts: [
      {
        key: "0",
        kind: Section(level=1),
        title: Some("Guide"),
        selector: TextSpan(start=h1_off, end=doc_text.length()),
      },
      {
        key: "0.0",
        kind: Section(level=2),
        title: Some("Purpose"),
        selector: TextSpan(start=purp_off, end=def_off),
      },
      {
        key: "0.1",
        kind: Section(level=2),
        title: Some("Definition"),
        selector: TextSpan(start=def_off, end=doc_text.length()),
      },
    ],
    facts: [
      {
        target: Part(key="0.0"),
        key: "type",
        value: "Purpose",
        origins: [BuiltIn],
        asserted: [],
      },
    ],
    problems: [
      InputNotUsed(
        path=".mission-control/resources.jsonl",
        reason="it is a link",
      ),
    ],
  }
  let key : @state.CommentDocKey = { workspace: ws_id, path: doc_rel_path, }
  let mut m = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      ProjectsListed([kb_test_project(project_id)]),
      HashChanged(ProjectRoute(project_id)),
      WorkspacesListed(
        project_id,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      KnowledgeListed(ws_id, kb),
      ActionChosen(SetKnowledgeView(KnowledgeBase)),
      LiveKbDocOpened(doc_id),
      CommentsListed(ws_id, comments_reply),
      DocumentTextRead(key, {
        text: raw_doc,
        fingerprint: @text.fingerprint(doc_text).as_str(),
      }),
      ResourceViewRead(key, view_reply),
    ] {
    m = @state.step(m, msg).0
  }
  let canvas = @knowledge.view(m, @state.MockupWorkspace::seed(), emit).canvas.render_to_string()
  // Notice names `.mission-control/resources.jsonl`, Purpose card has tag `Purpose`,
  // Definition card highlights `revenue`, and Definition title has a pin!
  assert_true(canvas.contains(".mission-control/resources.jsonl"))
  assert_true(canvas.contains("data-card=\"part-0.0\""))
  assert_true(canvas.contains("data-card=\"part-0.1\""))
  assert_true(canvas.contains(">Purpose<"))
  assert_true(
    canvas.contains(
      "data-mark-id=\"urn:mc:comment:00000000000000000000000001\"",
    ),
  )
  assert_true(canvas.contains("mc-prose-pin"))
  // Mark is inside part-0.1 (Definition), NOT inside part-0.0 (Purpose).
  let p0 = canvas.find("data-card=\"part-0.0\"").unwrap()
  let p1 = canvas.find("data-card=\"part-0.1\"").unwrap()
  let mark_pos = canvas
    .find("data-mark-id=\"urn:mc:comment:00000000000000000000000001\"")
    .unwrap()
  assert_true(p0 < p1 && p1 < mark_pos)
}

///|
test "KB Structured mode renders a proposed requirements specification as section cards with Delta Section tag and mounted doc without comment control or notice" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project_id = @app.ProjectId("urn:mc:proj:p-00000001")
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let w1 : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main"),
    path: "/code/docs",
    position: OnLine(
      line=@app.LineName("main"),
      revision=@app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
  let delta_raw = "# Delta\n\n## ADDED Requirements\n\n### Requirement: Score floor\nThe gate SHALL fail.\n"
  let delta_doc = @text.document_text(delta_raw)
  let delta_lines = ReadOnlyArray::from_array(delta_doc.lines())
  let ws_bundle_id = @app.SourceId("urn:mc:src:spec-11111111")
  let mount_bundle_id = @app.SourceId("urn:mc:src:mnt-22222222")
  let delta_id = "urn:mc:src:spec-11111111:/spec.md"
  let mount_doc_id = "urn:mc:src:mnt-22222222:/remote.md"
  let delta_rel = "openspec/changes/c/specs/a/spec.md"
  let kb : @app.WorkspaceKnowledge = {
    workspace: ws_id,
    bundles: [
      {
        source: {
          id: ws_bundle_id,
          name: @app.SourceName("spec"),
          kind: Folder,
          container: Workspace,
          location: Subpath(@app.TreePath("openspec/changes/c/specs/a")),
          path: "/code/docs/openspec/changes/c/specs/a",
          access: ReadWrite,
          status: Available,
          found_by: [@app.StrategyId::declared()],
        },
        title: "Spec",
        description: "",
        document_count: 1,
      },
      {
        source: {
          id: mount_bundle_id,
          name: @app.SourceName("shared"),
          kind: Folder,
          container: Mount(mount_bundle_id),
          location: Root,
          path: "/mnt/shared",
          access: ReadOnly,
          status: Available,
          found_by: [@app.StrategyId::declared()],
        },
        title: "Shared",
        description: "",
        document_count: 1,
      },
    ],
    documents: [
      {
        id: delta_id,
        bundle_id: ws_bundle_id,
        bundle_name: @app.SourceName("spec"),
        bundle_path: "/spec.md",
        title: "Delta",
        summary: "",
        kind: Document,
        concept_type: None,
        declared_type: None,
        builtin_type: None,
        status: None,
        trust_tier: Unverified,
        tags: [],
        stale_after: None,
        body_lines: delta_lines,
        source_lines: delta_lines,
        headings: [],
        outgoing_links: [],
        incoming_links: [],
      },
      {
        id: mount_doc_id,
        bundle_id: mount_bundle_id,
        bundle_name: @app.SourceName("shared"),
        bundle_path: "/remote.md",
        title: "Remote",
        summary: "",
        kind: Document,
        concept_type: None,
        declared_type: None,
        builtin_type: None,
        status: None,
        trust_tier: Unverified,
        tags: [],
        stale_after: None,
        body_lines: ["# Remote", "", "## Overview", "", "Read-only guide."],
        source_lines: ["# Remote", "", "## Overview", "", "Read-only guide."],
        headings: [],
        outgoing_links: [],
        incoming_links: [],
      },
    ],
    problems: [],
  }
  let added_off = delta_raw.find("## ADDED").unwrap()
  let req_off = delta_raw.find("### Requirement: Score floor").unwrap()
  let view_reply : @app.ResourceViewReply = {
    subject: Unbound(at=InWorkspace(path=delta_rel)),
    fingerprint: @text.fingerprint(delta_doc).as_str(),
    parts: [
      {
        key: "0",
        kind: Section(level=1),
        title: Some("Delta"),
        selector: TextSpan(start=0, end=delta_doc.length()),
      },
      {
        key: "0.0",
        kind: Section(level=2),
        title: Some("ADDED Requirements"),
        selector: TextSpan(start=added_off, end=delta_doc.length()),
      },
      {
        key: "0.0.0",
        kind: Section(level=3),
        title: Some("Requirement: Score floor"),
        selector: TextSpan(start=req_off, end=delta_doc.length()),
      },
    ],
    facts: [
      {
        target: Part(key="0.0"),
        key: "type",
        value: "Delta Section",
        origins: [BuiltIn],
        asserted: [],
      },
      {
        target: Part(key="0.0.0"),
        key: "type",
        value: "Requirement",
        origins: [BuiltIn],
        asserted: [],
      },
      {
        target: Part(key="0.0.0"),
        key: "name",
        value: "Score floor",
        origins: [BuiltIn],
        asserted: [],
      },
    ],
    problems: [],
  }
  let key : @state.CommentDocKey = { workspace: ws_id, path: delta_rel, }
  let mut m = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      ProjectsListed([kb_test_project(project_id)]),
      HashChanged(ProjectRoute(project_id)),
      WorkspacesListed(
        project_id,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      KnowledgeListed(ws_id, kb),
      ActionChosen(SetKnowledgeView(KnowledgeBase)),
      LiveKbDocOpened(delta_id),
      DocumentTextRead(key, {
        text: delta_raw,
        fingerprint: @text.fingerprint(delta_doc).as_str(),
      }),
      ResourceViewRead(key, view_reply),
    ] {
    m = @state.step(m, msg).0
  }
  let delta_canvas = @knowledge.view(m, @state.MockupWorkspace::seed(), emit).canvas.render_to_string()
  // KB renders section cards with Delta Section tag, NOT Review requirement cards!
  assert_true(delta_canvas.contains("data-card=\"part-0.0\""))
  assert_true(delta_canvas.contains(">Delta Section<"))
  assert_false(delta_canvas.contains("mc-spec-req"))
  assert_false(delta_canvas.contains("data-card=\"part-0.0.0\""))

  // Mounted document: no add-comment button, no view notice.
  let (mounted_m, _) = @state.step(m, LiveKbDocOpened(mount_doc_id))
  let mounted_canvas = @knowledge.view(
    mounted_m,
    @state.MockupWorkspace::seed(),
    emit,
  ).canvas.render_to_string()
  assert_false(mounted_canvas.contains("mc-card-comment-btn"))
  assert_false(mounted_canvas.contains("mc-view-notice"))
}

///|
test "Knowledge Base inspector tab order is Links, Comments, Scoring with Links selected initially" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = @app.ProjectId("urn:mc:proj:p-00000004")
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000004")
  let w1 : @app.Workspace = {
    id: ws_id,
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
  let bundle_id = @app.SourceId("urn:mc:src:kb-44444444")
  let bundle_name = @app.SourceName("kb")
  let doc_id = "urn:mc:src:kb-44444444:/guide.md"
  let kb : @app.WorkspaceKnowledge = {
    workspace: ws_id,
    bundles: [
      {
        source: {
          id: bundle_id,
          name: bundle_name,
          kind: Okf(version="0.3"),
          container: Workspace,
          location: Subpath(@app.TreePath("kb")),
          path: "/code/payments/kb",
          access: ReadWrite,
          status: Available,
          found_by: [@app.StrategyId::okf_scan()],
        },
        title: "KB",
        description: "Guides.",
        document_count: 1,
      },
    ],
    documents: [
      {
        id: doc_id,
        bundle_id,
        bundle_name,
        bundle_path: "/guide.md",
        title: "Guide",
        summary: "Guide summary.",
        kind: Concept,
        concept_type: None,
        declared_type: None,
        builtin_type: None,
        status: None,
        trust_tier: HumanReviewed,
        tags: [],
        stale_after: None,
        body_lines: ["# Guide", "", "Body text."],
        source_lines: ["# Guide", "", "Body text."],
        headings: [{ level: 1, text: "Guide", slug: "guide", line: 1, }],
        outgoing_links: [],
        incoming_links: [],
      },
    ],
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
      ProjectsListed([kb_test_project(project)]),
      HashChanged(ProjectRoute(project)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      KnowledgeListed(ws_id, kb),
      ActionChosen(SetKnowledgeView(KnowledgeBase)),
      LiveKbDocOpened(doc_id),
    ] {
    model = @state.step(model, msg).0
  }
  let view = @knowledge.view(model, @state.MockupWorkspace::seed(), emit)
  assert_eq(view.inspector.map(p => (p.id, p.label)), [
    ("links", "Links"),
    ("comments", "Comments"),
    ("scoring", "Scoring"),
  ])
  assert_eq(
    model.selected_inspector_panel(view.inspector).map(p => p.id),
    Some("links"),
  )
}

///|
test "KB reader enables Enlist agent for writable workspace docs and disables mounted external docs with zero RPC" {
  let project_id = @app.ProjectId("urn:mc:proj:kb-enlist-01")
  let ws_id = @app.WorkspaceId("urn:mc:ws:kb-enlist-01")
  let ws_bundle_id = @app.SourceId("urn:mc:src:local-kb-01")
  let mount_bundle_id = @app.SourceId("urn:mc:src:mount-kb-02")
  let w1 : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main"),
    path: "/code/docs",
    position: Unversioned,
    backend: @app.BackendId::folder(),
    folder: Present,
    opened: None,
  }
  let kb : @app.WorkspaceKnowledge = {
    workspace: ws_id,
    bundles: [
      {
        source: {
          id: ws_bundle_id,
          name: @app.SourceName("local-kb"),
          kind: Folder,
          container: Workspace,
          location: Subpath(@app.TreePath("docs/kb")),
          path: "/code/docs/docs/kb",
          access: ReadWrite,
          status: Available,
          found_by: [@app.StrategyId::declared()],
        },
        title: "Local KB",
        description: "",
        document_count: 1,
      },
      {
        source: {
          id: mount_bundle_id,
          name: @app.SourceName("mounted-kb"),
          kind: Folder,
          container: Mount(mount_bundle_id),
          location: Root,
          path: "/mnt/shared-kb",
          access: ReadOnly,
          status: Available,
          found_by: [@app.StrategyId::declared()],
        },
        title: "Mounted KB",
        description: "",
        document_count: 1,
      },
    ],
    documents: [
      {
        id: "local-doc",
        bundle_id: ws_bundle_id,
        bundle_name: @app.SourceName("local-kb"),
        bundle_path: "/guide.md",
        title: "Local Guide",
        summary: "",
        kind: Document,
        concept_type: None,
        declared_type: None,
        builtin_type: None,
        status: None,
        trust_tier: Unverified,
        tags: [],
        stale_after: None,
        body_lines: ["# Local Guide"],
        source_lines: ["# Local Guide"],
        headings: [],
        outgoing_links: [],
        incoming_links: [],
      },
      {
        id: "mounted-doc",
        bundle_id: mount_bundle_id,
        bundle_name: @app.SourceName("mounted-kb"),
        bundle_path: "/ext.md",
        title: "External Guide",
        summary: "",
        kind: Document,
        concept_type: None,
        declared_type: None,
        builtin_type: None,
        status: None,
        trust_tier: Unverified,
        tags: [],
        stale_after: None,
        body_lines: ["# External Guide"],
        source_lines: ["# External Guide"],
        headings: [],
        outgoing_links: [],
        incoming_links: [],
      },
    ],
    problems: [],
  }
  let mut m = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      ProjectsListed([kb_test_project(project_id)]),
      HashChanged(WorkspaceRoute(project_id, ws_id)),
      WorkspacesListed(
        project_id,
        Populated(@app.WorkspaceSet([w1], default_id=ws_id)),
      ),
      KnowledgeListed(ws_id, kb),
      ActionChosen(SetKnowledgeView(KnowledgeBase)),
      LiveKbDocOpened("local-doc"),
    ] {
    m = @state.step(m, msg).0
  }
  let ws = @state.MockupWorkspace::seed()
  let local_html = @knowledge.view(m, ws, @cmd.Emit(_ => @cmd.none)).canvas.render_to_string()
  assert_true(local_html.contains("data-enlist-kb-doc=\"docs/kb/guide.md\""))
  assert_false(local_html.contains("data-enlist-kb-disabled"))

  // Switching to mounted external KB doc disables Enlist agent with exact tooltip and emits zero AuthorDocument!
  let m_mounted = @state.step(m, LiveKbDocOpened("mounted-doc")).0
  let mut saw_enlist_msg = false
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(msg => {
    if msg is ActionChosen(EnlistDocument(..)) {
      saw_enlist_msg = true
    }
    @cmd.none
  })
  let mounted_html = @knowledge.view(m_mounted, ws, emit).canvas.render_to_string()
  assert_true(mounted_html.contains("data-enlist-kb-disabled=\"mounted\""))
  assert_true(
    mounted_html.contains(
      "Mounted documents are read-only; start a General session to inspect",
    ),
  )
  assert_false(mounted_html.contains("data-enlist-kb-doc="))
  assert_false(saw_enlist_msg)
  // Command palette EnlistAgent on mounted doc falls back safely to General (never binds mounted path).
  assert_eq(m_mounted.active_contextual_enlist_target().0, General)
}

///|
test "Data Dictionary hides Intrinsic graph by default and shows Show intrinsic (N) toggle in graph bar and empty state" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = @app.ProjectId("urn:mc:proj:p-00000001")
  let w1 : @app.Workspace = {
    id: @app.WorkspaceId("urn:mc:ws:w-00000001"),
    name: @app.WorkspaceName("main"),
    path: "/code/payments",
    position: Unversioned,
    backend: @app.BackendId::folder(),
    folder: Present,
    opened: None,
  }
  let intrinsic_concept : @app.WireDictionaryConcept = {
    iri: "urn:mc:vocab#Product",
    kind: Class,
    source_graph: Some("urn:mc:dict:intrinsic"),
    graph_id: "urn:mc:dict:intrinsic",
    graph_name: "Mission Control Intrinsic",
    origin: Intrinsic,
    access: ReadOnly,
    pref_label: "Product",
    definition: "A managed product.",
    alt_labels: [],
    deprecated: false,
    broader: [],
    narrower: [],
    related: [],
    exact_matches: [],
    different_from: [],
    builtin_ancestor: None,
    constraints: [],
    turtle: "@prefix mc: <urn:mc:vocab#> .",
    jsonld: "{}",
  }
  let dict : @app.WorkspaceDictionary = {
    workspace: w1.id,
    graphs: [
      {
        id: "urn:mc:dict:intrinsic",
        name: "Mission Control Intrinsic",
        origin: Intrinsic,
        access: ReadOnly,
        origin_path: "builtin:mc",
        concept_count: 1,
      },
    ],
    concepts: [intrinsic_concept],
    findings: [],
    ambiguities: [],
    problems: [],
  }
  let mut m = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      ProjectsListed([kb_test_project(project)]),
      HashChanged(ProjectRoute(project)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      DictionaryListed(w1.id, dict),
      ActionChosen(SetKnowledgeView(Dictionary)),
    ] {
    m = @state.step(m, msg).0
  }
  let ws = @state.MockupWorkspace::seed()
  // Default: show_intrinsic == false -> hides intrinsic graph & concept, shows quick toggle in nav & empty canvas.
  let hidden_view = @knowledge.view(m, ws, emit)
  let nav_hidden = hidden_view.navigation
    .map(p => @html.div(p.content).render_to_string())
    .unwrap_or("")
  let canvas_hidden = hidden_view.canvas.render_to_string()
  assert_false(nav_hidden.contains("Mission Control Intrinsic (RO)"))
  assert_true(nav_hidden.contains("Show intrinsic (1)"))
  assert_true(
    canvas_hidden.contains("No dictionary concepts in this workspace yet"),
  )
  assert_true(canvas_hidden.contains("Show intrinsic (1)"))
  assert_false(canvas_hidden.contains("urn:mc:vocab#Product"))

  // Enabled: intrinsic graph & concept become visible with Intrinsic badge.
  let m_shown = @state.step(m, QuickToggleIntrinsicConcepts).0
  let shown_view = @knowledge.view(m_shown, ws, emit)
  let nav_shown = shown_view.navigation
    .map(p => @html.div(p.content).render_to_string())
    .unwrap_or("")
  let canvas_shown = shown_view.canvas.render_to_string()
  assert_true(nav_shown.contains("Mission Control Intrinsic (RO)"))
  assert_true(nav_shown.contains("Show intrinsic (1)"))
  assert_true(canvas_shown.contains("urn:mc:vocab#Product"))
  assert_true(canvas_shown.contains("Intrinsic"))
}
