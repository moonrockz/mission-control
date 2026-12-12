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

///|
test "review landing page renders active changes, spec domains, and transitions to reader" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: "urn:mc:intent:add-audit-11111111",
        slug: "add-audit",
        title: "Add Audit Trail",
        adapter: @app.AdapterId::openspec(),
        stage: "propose",
        status: Active,
        origin_path: "openspec/changes/add-audit",
        task_progress: { completed: 1, total: 3, },
        packet: {
          documents: [
            {
              step: 0,
              role: Proposal,
              title: "Proposal",
              path: "openspec/changes/add-audit/proposal.md",
              summary: "Track every state change in an immutable audit log.",
              review: None,
              source_lines: ["# Proposal", "", "Track every state change."],
              requirements: [],
              tasks: [],
            },
            {
              step: 1,
              role: Design,
              title: "Design",
              path: "openspec/changes/add-audit/design.md",
              summary: "Append-only ring buffer.",
              review: None,
              source_lines: ["# Design", "", "Append-only ring buffer."],
              requirements: [],
              tasks: [],
            },
          ],
        },
      },
    ],
    specs: [
      {
        review: None,
        step: 0,
        role: RequirementsSpecification(Current),
        title: "Workspace Shell",
        path: "openspec/specs/app/workspace-shell/spec.md",
        summary: "Calm adaptive workspace shell.",
        source_lines: ["# Workspace Shell", "", "## Purpose", "", "Calm shell."],
        requirements: [
          {
            change: None,
            title: "Activity perspectives",
            text: "The UI SHALL switch perspectives cleanly.",
            scenarios: [
              {
                title: "Switch to Review",
                when_text: "a user activates Review",
                then_text: "the Review landing page opens",
              },
            ],
          },
        ],
        tasks: [],
      },
      {
        step: 1,
        role: RequirementsSpecification(Current),
        title: "Launch CLI",
        path: "openspec/specs/cli/launch/spec.md",
        summary: "Launch Mission Control from the terminal.",
        review: None,
        source_lines: ["# Launch CLI"],
        requirements: [],
        tasks: [],
      },
    ],
    diagnostics: [],
  }
  let base = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let landing = @review.live_view(base, intent, Structured, emit)
  // The landing page has no dock panels.
  assert_true(landing.navigation is None)
  assert_true(landing.inspector.is_empty())
  let landing_html = whole_html(landing)
  assert_true(landing_html.contains("Active Change Packets (1)"))
  assert_true(landing_html.contains("Add Audit Trail"))
  assert_true(landing_html.contains("Specification Domains (2)"))
  assert_true(landing_html.contains("Current specifications (2)"))
  assert_true(landing_html.contains("Workspace Shell"))
  assert_true(landing_html.contains("Launch CLI"))

  // Collapsing Review landing sections hides their bodies while keeping toggle headers.
  let (c1, _) = @state.step(base, LandingSectionToggled(ReviewChanges))
  let (c2, _) = @state.step(c1, LandingSectionToggled(ReviewDomains))
  let (c3, _) = @state.step(c2, LandingSectionToggled(ReviewSpecs))
  let collapsed_html = whole_html(
    @review.live_view(c3, intent, Structured, emit),
  )
  assert_true(collapsed_html.contains("Active Change Packets (1)"))
  assert_true(collapsed_html.contains("Specification Domains (2)"))
  assert_true(collapsed_html.contains("Current specifications (2)"))
  assert_false(collapsed_html.contains("mc-kb-bundle-grid"))
  assert_false(collapsed_html.contains("mc-kb-entry-list"))

  // Domain filter narrows specifications cleanly.
  let (filtered_model, _) = @state.step(
    base,
    ReviewLandingDomainSelected(Some("cli")),
  )
  let filtered_html = whole_html(
    @review.live_view(filtered_model, intent, Structured, emit),
  )
  assert_true(filtered_html.contains("Current specifications (1)"))
  assert_true(filtered_html.contains("Launch CLI"))
  assert_false(
    filtered_html.contains("openspec/specs/app/workspace-shell/spec.md"),
  )

  // Opening a spec enters the reader with back-to-landing controls.
  let (spec_model, _) = @state.step(base, LiveSpecOpened(0))
  let spec = @review.live_view(spec_model, intent, Structured, emit)
  // The reader supplies icon-first navigation and inspector dock panels.
  guard spec.navigation is Some(spec_panel) else {
    fail("the reader has no navigation panel")
  }
  assert_eq(spec_panel.id, "specs")
  assert_eq(spec_panel.title, "Current specifications")
  assert_eq(spec_panel.label, "Specs")
  guard spec.inspector is [spec_insp, ..] else {
    fail("the reader has no inspector panel")
  }
  assert_eq(spec_insp.id, "metadata")
  assert_eq(spec_insp.label, "Metadata")
  assert_eq(spec_insp.title, "Specification Metadata")
  let spec_canvas = spec.canvas.render_to_string()
  assert_false(spec_canvas.contains("All reviews"))
  assert_false(spec_canvas.contains("sidebar"))
  let spec_html = whole_html(spec)
  assert_false(spec_html.contains("Collapse Reading Packet sidebar"))
  assert_true(spec_html.contains("All reviews"))
  assert_true(spec_html.contains("Workspace Shell"))

  // Opening a change artifact enters the packet reader at that artifact.
  let (packet_model, _) = @state.step(
    base,
    LivePacketOpened("urn:mc:intent:add-audit-11111111", 1),
  )
  let packet = @review.live_view(packet_model, intent, Structured, emit)
  guard packet.navigation is Some(packet_panel) else {
    fail("the packet reader has no navigation panel")
  }
  assert_eq(packet_panel.id, "packet")
  assert_eq(packet_panel.title, "Reading Packet")
  assert_eq(packet_panel.label, "Packet")
  guard packet.inspector is [packet_insp, ..] else {
    fail("the packet reader has no inspector panel")
  }
  assert_eq(packet_insp.id, "metadata")
  assert_eq(packet_insp.label, "Metadata")
  let packet_html = whole_html(packet)
  assert_true(packet_html.contains("All reviews"))
  assert_true(packet_html.contains("Append-only ring buffer"))

  // Returning to the landing page shows Resume shortcut.
  let (back_model, _) = @state.step(
    packet_model,
    ReviewSurfaceChosen(ReviewLanding),
  )
  let back_html = whole_html(
    @review.live_view(back_model, intent, Structured, emit),
  )
  assert_true(back_html.contains("Resume: Add Audit Trail"))
}

///|
test "Review shows the role Requirements specification with the baseline of the document" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let item_id = "urn:mc:intent:add-thing-11111111"
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: item_id,
        slug: "add-thing",
        title: "Add Thing",
        adapter: @app.AdapterId::openspec(),
        stage: "propose",
        status: Active,
        origin_path: "openspec/changes/add-thing",
        task_progress: { completed: 0, total: 0, },
        packet: {
          documents: [
            {
              step: 0,
              role: Proposal,
              title: "Proposal",
              path: "openspec/changes/add-thing/proposal.md",
              summary: "Add the thing.",
              review: None,
              source_lines: ["# Proposal", "", "Add the thing."],
              requirements: [],
              tasks: [],
            },
            // A proposed specification with no requirement.
            {
              step: 1,
              role: RequirementsSpecification(Proposed),
              title: "Gates",
              path: "openspec/changes/add-thing/specs/app/gates/spec.md",
              summary: "",
              review: None,
              source_lines: ["# Gates", "", "## ADDED Requirements"],
              requirements: [],
              tasks: [],
            },
          ],
        },
      },
    ],
    specs: [
      {
        step: 0,
        role: RequirementsSpecification(Current),
        title: "Gates",
        path: "openspec/specs/app/gates/spec.md",
        summary: "Gates of a change.",
        review: None,
        source_lines: ["# Gates", "", "## Purpose", "", "Gates."],
        requirements: [],
        tasks: [],
      },
    ],
    diagnostics: [],
  }
  let base = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  // The proposed specification of the live change, in Review.
  let (packet_model, _) = @state.step(base, LivePacketOpened(item_id, 1))
  let proposed_html = whole_html(
    @review.live_view(packet_model, intent, Structured, emit),
  )
  assert_true(proposed_html.contains("Role: "))
  assert_true(proposed_html.contains(">Requirements specification<"))
  assert_true(proposed_html.contains("Baseline: "))
  assert_true(proposed_html.contains(">Proposed<"))
  assert_false(proposed_html.contains(">Current<"))
  // The row of a proposed specification with no requirement.
  assert_true(proposed_html.contains("Requirements specification · app/gates"))
  assert_false(proposed_html.contains("Spec delta"))
  assert_false(proposed_html.contains("Spec Delta"))
  assert_false(proposed_html.contains("Main Spec"))

  // The current specification, which a user opens from Plan.
  let (spec_model, _) = @state.step(base, LiveSpecOpened(0))
  let current_html = whole_html(
    @review.live_view(spec_model, intent, Structured, emit),
  )
  assert_true(current_html.contains("Role: "))
  assert_true(current_html.contains(">Requirements specification<"))
  assert_true(current_html.contains("Baseline: "))
  assert_true(current_html.contains(">Current<"))
  assert_false(current_html.contains(">Proposed<"))
  assert_false(current_html.contains("Main Spec"))
}

///|
test "Review with the mockup data names its EARS documents Requirements specification" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let ws = @state.MockupWorkspace::seed()
  let model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  assert_eq(
    @state.DocKind::RequirementsSpecDoc.label(),
    "Requirements specification",
  )
  for mode in [@state.ReadMode::Structured, Preview, Source] {
    let html = whole_html(@review.mockup_view(model, ws, Spec, mode, emit))
    // The row of the reading packet and the header of the document.
    assert_true(html.contains("Requirements specification · "))
    assert_false(html.contains("Spec Delta"))
  }
  // The selected item has an EARS document, and its title has the neutral name.
  let ears_docs = ws
    .docs()
    .iter()
    .filter(doc => doc.kind == RequirementsSpecDoc)
    .collect()
  assert_true(ears_docs.length() > 0)
  for doc in ws.docs() {
    assert_false(doc.title.contains("Spec Delta"))
  }
}

///|
/// A Review model with the current specification `Workspace Shell` open and one open and
/// one resolved thread on it. With `range`, the open thread is on that range,
/// there is no resolved thread, and the server returned the lines of the spec
/// as the text of the document.
fn commented_spec_model(
  source_lines : ReadOnlyArray[String],
  requirements : ReadOnlyArray[@app.WireRequirement],
  range? : @app.WireRangeSelectors,
) -> (@state.Model, @app.WorkspaceIntent) raise {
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
  let path = "openspec/specs/app/workspace-shell/spec.md"
  let intent : @app.WorkspaceIntent = {
    workspace: w1.id,
    items: [],
    specs: [
      {
        review: None,
        step: 0,
        role: RequirementsSpecification(Current),
        title: "Workspace Shell",
        path,
        summary: "Calm adaptive workspace shell.",
        source_lines,
        requirements,
        tasks: [],
      },
    ],
    diagnostics: [],
  }
  let thread : @app.WireCommentThread = {
    state: Open,
    range,
    root: {
      id: @app.CommentId("urn:mc:comment:00000000000000000000000001"),
      by: "human:ana@example.org",
      at: "2026-12-06T14:03:11.250Z",
      text: "Is the shell calm enough?",
    },
    preview: None,
    replies: [],
  }
  let comments : @app.WorkspaceComments = {
    workspace: w1.id,
    documents: [
      {
        path,
        threads: if range is Some(_) {
          [thread]
        } else {
          [thread, { ..thread, state: Resolved, }]
        },
      },
    ],
    detached: [],
    problems: [],
    notes_log: @app.NoNotesLog,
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
      IntentListed(w1.id, intent),
      ActionChosen(SetPerspective(Review)),
      LiveSpecOpened(0),
      CommentsListed(w1.id, comments),
    ] {
    model = @state.step(model, msg).0
  }
  if range is Some(_) {
    let text = source_lines.iter().collect().join("\n") + "\n"
    model = @state.step(
        model,
        DocumentTextRead({ workspace: w1.id, path, }, {
          text,
          fingerprint: @text.fingerprint(@text.document_text(text)).as_str(),
        }),
      ).0
  }
  (model, intent)
}

///|
test "a Review document of the workspace has a Comments tab after the Metadata tab" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let (model, intent) = commented_spec_model(["# Workspace Shell"], [])
  assert_eq(model.perspective, Review)
  for mode in [@state.ReadMode::Structured, Preview, Source] {
    let view = @review.live_view(model, intent, mode, emit)
    guard view.inspector is [metadata, comments_panel, scoring_panel] else {
      fail("the reader has no Metadata, Comments, and Scoring panels")
    }
    let metadata_html = @html.div(metadata.content).render_to_string()
    let comments_html = @html.div(comments_panel.content).render_to_string()
    assert_eq(metadata.id, "metadata")
    assert_eq(comments_panel.id, "comments")
    assert_eq(comments_panel.label, "Comments")
    assert_eq(scoring_panel.id, "scoring")
    assert_eq(scoring_panel.label, "Scoring")
    assert_eq(scoring_panel.icon, Gauge)
    // Only the open thread is counted on the tab.
    assert_eq(comments_panel.count, "1")
    assert_true(metadata_html.contains("Requirements: "))
    assert_false(metadata_html.contains("mc-comments"))
    assert_true(comments_html.contains("Is the shell calm enough?"))
  }
}

///|
test "each card of a Review spec has a Comment button that opens the composer in its card" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let requirement : @app.WireRequirement = {
    change: None,
    title: "Activity perspectives",
    text: "The UI SHALL switch perspectives cleanly.",
    scenarios: [],
  }
  let lines : ReadOnlyArray[String] = [
    "# Workspace Shell", "", "## Purpose", "Calm adaptive workspace shell.", "",
    "## Requirements", "", "### Requirement: Activity perspectives", "The UI SHALL switch perspectives cleanly.",
  ]
  let (model, intent) = commented_spec_model(lines, [requirement])
  let raw = lines.iter().join("\n")
  let doc = @text.document_text(raw)
  let fp = @text.fingerprint(doc).as_str()
  let path = "openspec/specs/app/workspace-shell/spec.md"
  let key : @state.CommentDocKey = { workspace: intent.workspace, path, }
  let purpose_start = raw.find("## Purpose").unwrap()
  let reqs_start = raw.find("## Requirements").unwrap()
  let req_start = raw.find("### Requirement:").unwrap()
  let reply : @app.ResourceViewReply = {
    subject: Unbound(at=InWorkspace(path~)),
    fingerprint: fp,
    parts: [
      {
        key: "0",
        kind: Section(level=1),
        title: Some("Workspace Shell"),
        selector: TextSpan(start=0, end=doc.length()),
      },
      {
        key: "0.0",
        kind: Section(level=2),
        title: Some("Purpose"),
        selector: TextSpan(start=purpose_start, end=reqs_start),
      },
      {
        key: "0.1",
        kind: Section(level=2),
        title: Some("Requirements"),
        selector: TextSpan(start=reqs_start, end=doc.length()),
      },
      {
        key: "0.1.0",
        kind: Section(level=3),
        title: Some("Requirement: Activity perspectives"),
        selector: TextSpan(start=req_start, end=doc.length()),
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
      {
        target: Part(key="0.1.0"),
        key: "type",
        value: "Requirement",
        origins: [BuiltIn],
        asserted: [],
      },
      {
        target: Part(key="0.1.0"),
        key: "name",
        value: "Activity perspectives",
        origins: [BuiltIn],
        asserted: [],
      },
    ],
    problems: [],
  }
  let (model, _) = @state.step(
    model,
    DocumentTextRead(key, { text: raw, fingerprint: fp, }),
  )
  let (model, _) = @state.step(model, ResourceViewRead(key, reply))
  let canvas = @review.live_view(model, intent, Structured, emit).canvas.render_to_string()
  // The Purpose section card and the requirement card each have a button.
  assert_true(canvas.contains("Add a comment on the document from Purpose"))
  assert_true(
    canvas.contains("Add a comment on the document from Activity perspectives"),
  )
  assert_true(canvas.contains("data-card=\"part-0.0\""))
  assert_true(canvas.contains("data-card=\"part-0.1.0\""))
  assert_false(canvas.contains("mc-card-composer"))
  // The button of the requirement opens the composer at the end of its card.
  let (composing, _) = @state.step(
    model,
    CommentActionTaken(CardComposerOpened("part-0.1.0")),
  )
  let canvas = @review.live_view(composing, intent, Structured, emit).canvas.render_to_string()
  guard canvas.find("data-card=\"part-0.1.0\"") is Some(card) else {
    fail("no requirement card")
  }
  guard canvas.find("mc-card-composer") is Some(composer) else {
    fail("no card composer")
  }
  assert_true(card < composer)
  assert_true(canvas.contains("aria-expanded=\"true\""))
}

///|
test "a click on a highlight of Preview or Structured selects the Comments tab with the thread" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let thread_id = "urn:mc:comment:00000000000000000000000001"
  let (model, intent) = commented_spec_model(
    ["# Workspace Shell", "", "## Purpose", "Calm adaptive workspace shell."],
    [],
    range={ exact: "adaptive", prefix: "", suffix: "", position: None, },
  )
  for mode in [@state.ReadMode::Preview, Structured] {
    let canvas = @review.live_view(model, intent, mode, emit).canvas.render_to_string()
    assert_true(
      canvas.contains(
        "<mark data-mark-id=\"\{thread_id}\" data-selected=\"false\"",
      ),
    )
    assert_true(canvas.contains("adaptive</mark>"))
  }
  assert_eq(model.inspector_panel_id(), None)
  // The click of the mark sends the message of a Source mark.
  let (chosen, _) = @state.step(
    model,
    CommentActionTaken(SourceMarkChosen(@ui.SourceMarkId(thread_id))),
  )
  assert_eq(chosen.inspector_panel_id(), Some(@ui.comments_panel_id))
  let view = @review.live_view(chosen, intent, Preview, emit)
  assert_true(
    view.canvas
    .render_to_string()
    .contains("<mark data-mark-id=\"\{thread_id}\" data-selected=\"true\""),
  )
  guard chosen.selected_inspector_panel(view.inspector) is Some(panel) else {
    fail("no inspector panel")
  }
  assert_eq(panel.id, @ui.comments_panel_id)
}

///|
test "mixed ADDED Requirements and generic Requirements render each requirement once, and Preview marks implicit Overview section 0" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let reqs : ReadOnlyArray[@app.WireRequirement] = [
    {
      change: None,
      title: "Alpha",
      text: "The system SHALL enforce Alpha.",
      scenarios: [],
    },
    {
      change: None,
      title: "Beta",
      text: "The system SHALL enforce Beta.",
      scenarios: [],
    },
  ]
  let (model, intent) = commented_spec_model(
    [
      "Introductory overview paragraph.", "", "## ADDED Requirements", "", "### Requirement: Alpha",
      "The system SHALL enforce Alpha.", "", "## Requirements", "", "### Requirement: Beta",
      "The system SHALL enforce Beta.",
    ],
    reqs,
    range={ exact: "Alpha", prefix: "", suffix: "", position: None, },
  )
  let (ready_model, _) = @state.step(
    model,
    SpeechAvailabilityReported(Available([])),
  )
  let struct_html = @review.live_view(ready_model, intent, Structured, emit).canvas.render_to_string()
  guard struct_html.find("enforce Alpha.") is Some(first_alpha) else {
    fail("expected Alpha requirement")
  }
  assert_eq(
    struct_html[first_alpha + 1:].to_owned().find("enforce Alpha."),
    None,
  )
  assert_true(struct_html.contains("enforce Beta."))
  assert_true(struct_html.contains("ADDED Requirements"))
  assert_true(struct_html.contains("Requirements"))

  // Preview mode wraps the implicit leading Overview in `data-speech-section="0"`.
  let preview_html = @review.live_view(ready_model, intent, Preview, emit).canvas.render_to_string()
  assert_true(preview_html.contains("data-speech-section=\"0\""))
  assert_true(preview_html.contains("mc-preview-overview"))
}

///|
test "table immediately before pipe-containing requirement heading keeps requirements in their exact sections" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let reqs : ReadOnlyArray[@app.WireRequirement] = [
    {
      change: None,
      title: "A | B",
      text: "The system SHALL enforce A | B.",
      scenarios: [],
    },
    {
      change: None,
      title: "C",
      text: "The system SHALL enforce C.",
      scenarios: [],
    },
  ]
  let (model, intent) = commented_spec_model(
    [
      "## ADDED Requirements", "| Key | Value |", "| --- | --- |", "| x | y |", "### Requirement: A | B",
      "The system SHALL enforce A | B.", "", "## Requirements", "### Requirement: C",
      "The system SHALL enforce C.",
    ],
    reqs,
    range={ exact: "enforce", prefix: "", suffix: "", position: None, },
  )
  let struct_html = @review.live_view(model, intent, Structured, emit).canvas.render_to_string()
  guard struct_html.find(">ADDED Requirements<") is Some(added_pos) else {
    fail("expected ADDED Requirements section")
  }
  guard struct_html.find("Requirement: A | B") is Some(ab_pos) else {
    fail("expected Requirement: A | B heading")
  }
  guard struct_html.find(">Requirements<") is Some(req_pos) else {
    fail("expected Requirements section")
  }
  guard struct_html.find("enforce C.") is Some(c_pos) else {
    fail("expected C requirement")
  }
  assert_true(added_pos < ab_pos && ab_pos < req_pos && req_pos < c_pos)
}

///|
test "structured checklist cards include Add comment controls with stable card IDs" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = @app.ProjectId("urn:mc:proj:p-00000002")
  let w1 : @app.Workspace = {
    id: @app.WorkspaceId("urn:mc:ws:w-00000002"),
    name: @app.WorkspaceName("main"),
    path: "/code/demo",
    position: OnLine(
      line=@app.LineName("main"),
      revision=@app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
  let path = "openspec/changes/demo/tasks.md"
  let task_doc : @app.WirePacketDocument = {
    step: 0,
    role: Tasks,
    title: "Tasks",
    path,
    summary: "Checklist tasks",
    review: None,
    source_lines: ["## Setup", "", "- [ ] 1.1 Configure workspace"],
    requirements: [],
    tasks: [{ code: "1.1", label: "Configure workspace", completed: false, }],
  }
  let item : @app.WireIntentItem = {
    id: "urn:mc:intent:demo-22222222",
    slug: "demo",
    title: "Demo Change",
    adapter: @app.AdapterId::openspec(),
    stage: "apply",
    status: Active,
    origin_path: "openspec/changes/demo",
    task_progress: { completed: 0, total: 1, },
    packet: { documents: [task_doc], },
  }
  let intent : @app.WorkspaceIntent = {
    workspace: w1.id,
    items: [item],
    specs: [],
    diagnostics: [],
  }
  let comments : @app.WorkspaceComments = {
    workspace: w1.id,
    documents: [],
    detached: [],
    problems: [],
    notes_log: @app.NoNotesLog,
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
      IntentListed(w1.id, intent),
      CommentsListed(w1.id, comments),
      LivePacketOpened(item.id, 0),
    ] {
    model = @state.step(model, msg).0
  }
  let canvas = @review.live_view(model, intent, Structured, emit).canvas.render_to_string()
  let expected_card = "mc-live-review-tasks-openspec-changes-demo-tasks-md-card-0"
  assert_true(canvas.contains("data-card=\"\{expected_card}\""))
  assert_true(canvas.contains("Add a comment on the document from Setup"))
  assert_false(canvas.contains("mc-card-composer"))
  let (composing, _) = @state.step(
    model,
    CommentActionTaken(CardComposerOpened(expected_card)),
  )
  let composing_html = @review.live_view(composing, intent, Structured, emit).canvas.render_to_string()
  assert_true(composing_html.contains("mc-card-composer"))
  assert_true(composing_html.contains("aria-expanded=\"true\""))
}

///|
test "Review inspector tab order is Metadata, Comments, Scoring for both change documents and current specifications" {
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let project = @app.ProjectId("urn:mc:proj:p-00000003")
  let w1 : @app.Workspace = {
    id: @app.WorkspaceId("urn:mc:ws:w-00000003"),
    name: @app.WorkspaceName("main"),
    path: "/code/orders",
    position: OnLine(
      line=@app.LineName("main"),
      revision=@app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    backend: @app.BackendId::git(),
    folder: Present,
    opened: None,
  }
  let change_doc : @app.WirePacketDocument = {
    step: 0,
    role: Proposal,
    title: "Proposal",
    path: "openspec/changes/add-orders/proposal.md",
    summary: "Order service proposal.",
    review: None,
    source_lines: ["# Proposal", "", "Add order tracking."],
    requirements: [],
    tasks: [],
  }
  let spec_doc : @app.WirePacketDocument = {
    step: 0,
    role: RequirementsSpecification(Current),
    title: "Orders Spec",
    path: "openspec/specs/orders/spec.md",
    summary: "Orders specification.",
    review: None,
    source_lines: ["# Orders", "", "## Requirements"],
    requirements: [],
    tasks: [],
  }
  let item : @app.WireIntentItem = {
    id: "urn:mc:intent:add-orders-33333333",
    slug: "add-orders",
    title: "Add Orders",
    adapter: @app.AdapterId::openspec(),
    stage: "propose",
    status: Active,
    origin_path: "openspec/changes/add-orders",
    task_progress: { completed: 0, total: 1, },
    packet: { documents: [change_doc], },
  }
  let intent : @app.WorkspaceIntent = {
    workspace: w1.id,
    items: [item],
    specs: [spec_doc],
    diagnostics: [],
  }
  let mut base = @state.Model(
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
      IntentListed(w1.id, intent),
      ActionChosen(SetPerspective(Review)),
    ] {
    base = @state.step(base, msg).0
  }

  // Change document inspector tab order: Metadata, Comments, Scoring.
  let (change_model, _) = @state.step(base, LivePacketOpened(item.id, 0))
  let change_view = @review.live_view(change_model, intent, Structured, emit)
  assert_eq(change_view.inspector.map(p => (p.id, p.label)), [
    ("metadata", "Metadata"),
    ("comments", "Comments"),
    ("scoring", "Scoring"),
  ])
  assert_eq(
    change_model.selected_inspector_panel(change_view.inspector).map(p => p.id),
    Some("metadata"),
  )

  // Current specification inspector tab order: Metadata, Comments, Scoring.
  let (spec_model, _) = @state.step(base, LiveSpecOpened(0))
  let spec_view = @review.live_view(spec_model, intent, Structured, emit)
  assert_eq(spec_view.inspector.map(p => (p.id, p.label)), [
    ("metadata", "Metadata"),
    ("comments", "Comments"),
    ("scoring", "Scoring"),
  ])
  assert_eq(
    spec_model.selected_inspector_panel(spec_view.inspector).map(p => p.id),
    Some("metadata"),
  )
}
