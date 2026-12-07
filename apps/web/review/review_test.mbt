///|
/// The text of the two parts of a perspective: its panel for the secondary sidebar of
/// the shell, and its canvas.
fn whole_html(view : @ui.PerspectiveView) -> String {
  let nav = match view.navigation {
    Some(panel) => @html.div(panel.content).render_to_string()
    None => ""
  }
  let insp = match view.inspector {
    Some(panel) => @html.div(panel.content).render_to_string()
    None => ""
  }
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
        step: 0,
        role: MainSpec,
        title: "Workspace Shell",
        path: "openspec/specs/app/workspace-shell/spec.md",
        summary: "Calm adaptive workspace shell.",
        source_lines: ["# Workspace Shell", "", "## Purpose", "", "Calm shell."],
        requirements: [
          {
            kind: Added,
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
        role: MainSpec,
        title: "Launch CLI",
        path: "openspec/specs/cli/launch/spec.md",
        summary: "Launch Mission Control from the terminal.",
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
  assert_true(landing.inspector is None)
  let landing_html = whole_html(landing)
  assert_true(landing_html.contains("Active Change Packets (1)"))
  assert_true(landing_html.contains("Add Audit Trail"))
  assert_true(landing_html.contains("Specification Domains (2)"))
  assert_true(landing_html.contains("Main Specifications (2)"))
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
  assert_true(collapsed_html.contains("Main Specifications (2)"))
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
  assert_true(filtered_html.contains("Main Specifications (1)"))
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
  assert_eq(spec_panel.title, "Main Specifications")
  assert_eq(spec_panel.label, "Specs")
  guard spec.inspector is Some(spec_insp) else {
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
  guard packet.inspector is Some(packet_insp) else {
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
