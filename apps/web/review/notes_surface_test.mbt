///|
let notes_ws : @app.WorkspaceId = @app.WorkspaceId("urn:mc:ws:w-00000001") catch {
  _ => abort("test workspace id")
}

///|
fn surface_note(n : Int32, text : String) -> @app.WireNote {
  let suffix = n.to_string().pad_start(26, '0')
  {
    id: @app.NoteId("urn:mc:note:\{suffix}") catch {
      _ => abort("test note id")
    },
    by: "human:ana@example.org",
    at: "2026-12-06T14:03:11.250Z",
    text,
  }
}

///|
fn surface_notes() -> @app.WorkspaceNotes {
  {
    workspace: notes_ws,
    documents: [
      {
        path: "openspec/changes/add-audit/proposal.md",
        threads: [
          {
            state: Open,
            range: Some({
              exact: "immutable audit log",
              prefix: "",
              suffix: "",
              position: None,
            }),
            root: surface_note(1, "Why immutable?"),
            replies: [],
          },
        ],
      },
      {
        path: "docs/old-notes.md",
        threads: [
          {
            state: Resolved,
            range: None,
            root: surface_note(2, "Done."),
            replies: [],
          },
        ],
      },
    ],
    detached: [
      {
        resource: @app.ResourceId("urn:mc:res:00000000000000000000000009") catch {
          _ => abort("test resource id")
        },
        last_path: Some("openspec/changes/add-audit/old.md"),
        candidates: ["openspec/changes/add-audit/new.md"],
        threads: [
          {
            state: Open,
            range: None,
            root: surface_note(3, "Lost note."),
            replies: [],
          },
        ],
      },
    ],
    problems: ["One line of notes.jsonl is not valid."],
  }
}

///|
fn surface_intent(
  items~ : ReadOnlyArray[@app.WireIntentItem] = [],
) -> @app.WorkspaceIntent {
  { workspace: notes_ws, items, specs: [], diagnostics: [], }
}

///|
fn audit_item() -> @app.WireIntentItem {
  {
    id: "urn:mc:intent:add-audit-11111111",
    slug: "add-audit",
    title: "Add Audit Trail",
    adapter: @app.AdapterId::openspec(),
    stage: "propose",
    status: Active,
    origin_path: "openspec/changes/add-audit",
    task_progress: { completed: 0, total: 0, },
    packet: {
      documents: [
        {
          step: 0,
          role: Proposal,
          title: "Proposal",
          path: "openspec/changes/add-audit/proposal.md",
          summary: "",
          source_lines: ["# Proposal", "", "An immutable audit log."],
          requirements: [],
          tasks: [],
        },
      ],
    },
  }
}

///|
/// A model of a workspace whose intent and notes the server gave.
fn notes_model(
  intent : @app.WorkspaceIntent?,
  notes~ : @app.WorkspaceNotes? = Some(surface_notes()),
  intent_error? : String,
) -> @state.Model raise {
  let project = @app.ProjectId("urn:mc:proj:p-00000001")
  let w1 : @app.Workspace = {
    id: notes_ws,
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
  let msgs : Array[@state.Msg] = [
    ConnectionChanged(Connected),
    HashChanged(ProjectRoute(project)),
    WorkspacesListed(
      project,
      Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  ]
  if intent is Some(intent) {
    msgs.push(IntentListed(w1.id, intent))
  }
  if intent_error is Some(message) {
    msgs.push(IntentFailed(w1.id, message))
  }
  if notes is Some(notes) {
    msgs.push(NotesListed(w1.id, notes))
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
  model
}

///|
let no_emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)

///|
test "the Review landing page has a Notes entry with the counts of the workspace" {
  let intent = surface_intent(items=[audit_item()])
  let model = notes_model(Some(intent))
  let html = whole_html(@review.live_view(model, intent, Structured, no_emit))
  assert_true(html.contains("Open the notes of the workspace"))
  assert_true(html.contains("3 threads"))
  assert_true(html.contains("2 open"))
  assert_true(html.contains("1 detached resource"))
  assert_true(html.contains("Active Change Packets (1)"))
}

///|
test "the Notes entry stays with no OpenSpec changes and when the changes do not load" {
  let empty = surface_intent()
  let none_html = whole_html(
    @review.live_view(notes_model(Some(empty)), empty, Structured, no_emit),
  )
  assert_true(none_html.contains("Open the notes of the workspace"))
  assert_true(none_html.contains("3 threads"))
  let failed = notes_model(None, intent_error="no answer")
  let failed_html = whole_html(
    @review.intent_failed_view(failed, "no answer", no_emit),
  )
  assert_true(failed_html.contains("Open the notes of the workspace"))
  assert_true(failed_html.contains("Could not load workspace intent"))
  let loading = notes_model(Some(empty), notes=None)
  let loading_html = whole_html(
    @review.live_view(loading, empty, Structured, no_emit),
  )
  assert_true(loading_html.contains("Loading notes…"))
}

///|
test "the Notes surface links the paths that the view opens and shows the rest as text" {
  let intent = surface_intent(items=[audit_item()])
  let model = notes_model(Some(intent))
  let html = whole_html(@review.live_notes_surface(model, no_emit))
  assert_true(html.contains("3 threads, 2 open, 1 detached resource"))
  assert_true(
    html.contains(
      "title=\"Open in Review: openspec/changes/add-audit/proposal.md\"",
    ),
  )
  assert_true(
    html.contains("title=\"No perspective of this view opens this document\""),
  )
  assert_true(html.contains("docs/old-notes.md"))
  // A stored quote, with no anchor and no changed-text notice.
  assert_true(html.contains("immutable audit log"))
  assert_false(html.contains("The text changed."))
  assert_false(html.contains("Show this text in Source mode"))
  assert_true(html.contains("Resources with no document"))
  assert_true(html.contains("openspec/changes/add-audit/old.md"))
  assert_true(
    html.contains("Attach the notes to openspec/changes/add-audit/new.md"),
  )
  assert_true(html.contains("One line of notes.jsonl is not valid."))
  assert_eq(html.split("Reply to this thread").count() - 1, 3)
}

///|
test "the Notes surface of a workspace with no notes says how to add one" {
  let empty = surface_intent()
  let model = notes_model(
    Some(empty),
    notes=Some({
      workspace: notes_ws,
      documents: [],
      detached: [],
      problems: [],
    }),
  )
  let html = whole_html(@review.live_notes_surface(model, no_emit))
  assert_true(html.contains("This workspace has no notes yet."))
  assert_true(html.contains("0 threads, 0 open, 0 detached resources"))
}

///|
test "a detached resource with no path and no candidates explains itself" {
  let notes : @app.WorkspaceNotes = {
    ..surface_notes(),
    documents: [],
    detached: [
      { ..surface_notes().detached[0], last_path: None, candidates: [], },
    ],
    problems: [],
  }
  let empty = surface_intent()
  let html = whole_html(
    @review.live_notes_surface(
      notes_model(Some(empty), notes=Some(notes)),
      no_emit,
    ),
  )
  assert_true(html.contains("The path of this resource is not known."))
  assert_true(html.contains("No file can be its document."))
}
