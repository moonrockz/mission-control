// Tests of the rule that the Review reader shows each fact in one place, and of
// the order of the landing page (change `show-each-fact-once-in-home-and-review`).

///|
const ChangeFolder : String = "openspec/changes/add-audit"

///|
fn audit_document(
  role : @app.WireArtifactRole,
  title : String,
  file : String,
  lines : Array[String],
) -> @app.WirePacketDocument {
  {
    step: 0,
    role,
    title,
    path: "\{ChangeFolder}/\{file}",
    summary: "",
    review: None,
    source_lines: ReadOnlyArray::from_array(lines),
    requirements: match role {
      RequirementsSpecification(_) =>
        [
          {
            change: Some(Added),
            title: "Record writes",
            text: "The server SHALL record each write.",
            scenarios: [],
          },
        ]
      _ => []
    },
    tasks: match role {
      Tasks =>
        [
          { code: "1.1", label: "Define the record", completed: true, },
          { code: "1.2", label: "Write the record", completed: false, },
        ]
      _ => []
    },
  }
}

///|
/// A change with one document of each kind that the adapters make.
fn full_item() -> @app.WireIntentItem {
  {
    ..audit_item(),
    task_progress: { completed: 1, total: 2, },
    packet: {
      documents: [
        audit_document(Proposal, "Add Audit Trail", "proposal.md", [
          "# Add Audit Trail", "", "A log.",
        ]),
        audit_document(
          RequirementsSpecification(Proposed),
          "Audit",
          "specs/audit/spec.md",
          ["## ADDED Requirements"],
        ),
        audit_document(Tasks, "Tasks", "tasks.md", ["- [x] 1.1 Define"]),
        audit_document(Design, "Design", "design.html", ["<h1>Design</h1>"]),
      ],
    },
  }
}

///|
/// The reply of the evaluation of `full_item`, with one gate for each value.
fn audit_sdlc(gates : Array[Bool]) -> @app.WorkspaceSdlc raise {
  let name = @app.WireWorkflowName("openspec-sdlc-v1")
  {
    workspace: comments_ws,
    rollup_outcome: Scored(score=@numerics.Decimal("98"), grade=A),
    workflow: {
      preset: "openspec-sdlc-v1",
      min_scorecard: 85,
      require_security_gate: false,
      source_origin: "default",
    },
    effective_workflow: @app.WireEffectiveWorkflow(
      name~,
      title="OpenSpec SDLC v1",
      score_floor={
        value: @app.WireScoreFloor(85),
        overridable: true,
        steps: [
          {
            layer: Preset,
            source: BuiltIn(name),
            change: Defined,
            result: Applied,
          },
        ],
      },
      stages=[],
      transitions=[],
      gates=[],
      problems=[],
    ),
    evaluations: [
      {
        item_id: full_item().id,
        slug: "add-audit",
        stage: "propose",
        next_stage: None,
        outcome: Scored(score=@numerics.Decimal("98"), grade=A),
        lowest_member_score: None,
        member_count: 1,
        error_findings: 0,
        rule_problems: 0,
        rubric_digest: "sha256:test",
        documents: [],
        gates: ReadOnlyArray::from_array(
          gates.mapi((i, passed) => {
            let gate : @app.WireGateCheck = {
              name: "Gate \{i + 1}",
              source: "",
              passed,
              detail: "",
            }
            gate
          }),
        ),
        gates_passed: gates.all(passed => passed),
        contract: StageNotInWorkflow,
        gate_facts: None,
      },
    ],
    policy_notes: [],
  }
}

///|
/// The three parts of Review with the document `index` of the first change open.
fn review_parts(
  index : Int32,
  items~ : ReadOnlyArray[@app.WireIntentItem] = [full_item()],
  sdlc? : @app.WorkspaceSdlc,
) -> (String, String, String) raise {
  let intent = surface_intent(items~)
  let mut model = comments_model(Some(intent))
  if sdlc is Some(sdlc) {
    model = @state.step(model, SdlcEvaluated(comments_ws, sdlc)).0
  }
  model = @state.step(model, LivePacketOpened(items[0].id, index)).0
  let view = @review.live_view(model, intent, Structured, no_emit)
  guard view.navigation is Some(packet) && view.inspector is [metadata, ..] else {
    fail("Review has no packet list or no metadata")
  }
  let html = (nodes : Array[@html.Html]) => {
    nodes.iter().map(node => node.render_to_string()).join("")
  }
  (html(packet.content), view.canvas.render_to_string(), html(metadata.content))
}

///|
fn times(html : String, text : String) -> Int32 {
  html.split(text).count() - 1
}

///|
test "scenario Requirements document of a change: role in the header, path in Metadata" {
  let (packet, header, metadata) = review_parts(1)
  assert_true(header.contains("Requirements specification"))
  assert_true(header.contains("Proposed"))
  assert_false(metadata.contains("Requirements specification"))
  assert_false(metadata.contains("Proposed"))
  assert_eq(times(packet, "1 req"), 1)
  let path = "\{ChangeFolder}/specs/audit/spec.md"
  assert_true(metadata.contains(path))
  // The actions of the header keep the path in their attributes, not as text.
  assert_false(header.contains(">\{path}<"))
  assert_false(packet.contains(path))
  assert_false(header.contains("Live OpenSpec"))
}

///|
test "each kind of document has its role in the header and one line of facts in its row" {
  for index, label in ["Proposal", "Requirements specification", "Tasks"] {
    let (_, header, metadata) = review_parts(index)
    assert_true(header.contains(">\{label}<"))
    assert_false(metadata.contains(label))
    assert_false(metadata.contains("Reading time"))
  }
  let (packet, _, _) = review_parts(2)
  assert_eq(times(packet, "1/2 tasks done"), 1)
}

///|
test "scenario Design in HTML: Metadata keeps its reading time" {
  let (_, header, metadata) = review_parts(3)
  assert_false(header.contains("min read"))
  assert_true(metadata.contains("Reading time"))
  assert_true(metadata.contains("min read"))
}

///|
test "scenario Several changes: the picker compares the grades" {
  let other = { ..full_item(), id: "urn:mc:intent:other-22222222", }
  let intent = surface_intent(items=[full_item(), other])
  let mut model = comments_model(Some(intent))
  for
    msg in (
      [
        SdlcEvaluated(comments_ws, audit_sdlc([true])),
        LivePacketOpened(full_item().id, 0),
        ReviewChangePickerToggled,
      ] : Array[@state.Msg]) {
    model = @state.step(model, msg).0
  }
  guard @review.live_view(model, intent, Structured, no_emit).navigation
    is Some(packet) else {
    fail("Review has no packet list")
  }
  let html = packet.content.iter().map(node => node.render_to_string()).join("")
  assert_true(html.contains("Change 1 of 2"))
  assert_eq(times(html, "mc-grade "), 1)
}

///|
test "scenario One gate did not pass: only that gate has a badge" {
  let (_, _, metadata) = review_parts(
    0,
    sdlc=audit_sdlc([true, true, false, true, true]),
  )
  assert_eq(times(metadata, "mc-pill-warn"), 1)
  assert_eq(times(metadata, ">Open<"), 1)
  assert_eq(times(metadata, ">Pass<"), 4)
  assert_false(metadata.contains("mc-pill-good"))
}

///|
test "scenario Change without a live evaluation: no gates card" {
  let (_, _, metadata) = review_parts(0)
  assert_false(metadata.contains("Rego Gates"))
  assert_true(metadata.contains("Status"))
}

///|
test "scenario One active change: the change, then the tools, then the specifications" {
  let spec = {
    ..audit_document(RequirementsSpecification(Current), "Audit", "", [
      "# Audit",
    ]),
    path: "openspec/specs/audit/spec.md",
  }
  let intent = { ..surface_intent(items=[full_item()]), specs: [spec], }
  let html = @review.live_view(
    comments_model(Some(intent)),
    intent,
    Structured,
    no_emit,
  ).canvas.render_to_string()
  let place = text => html.find(text).unwrap_or(-1)
  let order = [
    place("Active Change Packets (1)"),
    place("Decision &amp; DRY"),
    place("Open the comments of the workspace"),
    place("Current specifications (1)"),
  ]
  assert_true(order[0] >= 0)
  for i in 1..<order.length() {
    assert_true(order[i - 1] < order[i])
  }
}

///|
test "scenario Entry of a workspace with no comments: a sentence and no counter" {
  let intent = surface_intent(items=[full_item()])
  let none : @app.WorkspaceComments = {
    workspace: comments_ws,
    documents: [],
    detached: [],
    problems: [],
    notes_log: @app.NoNotesLog,
  }
  let html = @review.live_view(
    comments_model(Some(intent), comments=Some(none)),
    intent,
    Structured,
    no_emit,
  ).canvas.render_to_string()
  assert_true(html.contains("No comments yet."))
  assert_false(html.contains("0 threads"))
  assert_false(html.contains("0 open"))
  assert_false(html.contains("detached"))
}
