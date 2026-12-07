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
test "the mockup Knowledge Base reader opens in Structured mode with section cards" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let base = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let (model, _) = @state.step(base, KnowledgeViewChosen(KnowledgeBase))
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
      HashChanged(ProjectRoute(project)),
      WorkspacesListed(
        project,
        Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
      ),
      KnowledgeListed(w1.id, kb),
      KnowledgeViewChosen(KnowledgeBase),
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
    is [commented_links, commented_comments] else {
    fail("the reader has no Links and Comments panels")
  }
  let links_html = @html.div(commented_links.content).render_to_string()
  let comments_html = @html.div(commented_comments.content).render_to_string()
  assert_eq(commented_links.id, "links")
  assert_eq(commented_comments.id, "comments")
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
    is [_, closed_comments] else {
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
  assert_false(canvas.contains("mc-card-comment-btn"))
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
