///|
let comments_ws : @app.WorkspaceId = @app.WorkspaceId("urn:mc:ws:w-00000001") catch {
  _ => abort("test workspace id")
}

///|
fn surface_comment(n : Int32, text : String) -> @app.WireComment {
  let suffix = n.to_string().pad_start(26, '0')
  {
    id: @app.CommentId("urn:mc:comment:\{suffix}") catch {
      _ => abort("test comment id")
    },
    by: "human:ana@example.org",
    at: "2026-12-06T14:03:11.250Z",
    text,
  }
}

///|
fn surface_comments() -> @app.WorkspaceComments {
  {
    workspace: comments_ws,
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
            root: surface_comment(1, "Why immutable?"),
            preview: None,
            replies: [],
          },
        ],
      },
      {
        path: "docs/old-comments.md",
        threads: [
          {
            state: Resolved,
            range: None,
            root: surface_comment(2, "Done."),
            preview: None,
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
            root: surface_comment(3, "Lost comment."),
            preview: None,
            replies: [],
          },
        ],
      },
    ],
    problems: ["One line of comments.jsonl is not valid."],
    notes_log: @app.NoNotesLog,
  }
}

///|
fn surface_intent(
  items~ : ReadOnlyArray[@app.WireIntentItem] = [],
) -> @app.WorkspaceIntent {
  { workspace: comments_ws, items, specs: [], diagnostics: [], }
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
          review: None,
          source_lines: ["# Proposal", "", "An immutable audit log."],
          requirements: [],
          tasks: [],
        },
      ],
    },
  }
}

///|
/// A model of a workspace whose intent and comments the server gave.
fn comments_model(
  intent : @app.WorkspaceIntent?,
  comments~ : @app.WorkspaceComments? = Some(surface_comments()),
  intent_error? : String,
) -> @state.Model raise {
  let project = @app.ProjectId("urn:mc:proj:p-00000001")
  let w1 : @app.Workspace = {
    id: comments_ws,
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
  if comments is Some(comments) {
    msgs.push(CommentsListed(w1.id, comments))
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
test "the Review landing page has a Comments entry with the counts of the workspace" {
  let intent = surface_intent(items=[audit_item()])
  let model = comments_model(Some(intent))
  let html = whole_html(@review.live_view(model, intent, Structured, no_emit))
  assert_true(html.contains("Open the comments of the workspace"))
  assert_true(html.contains("3 threads"))
  assert_true(html.contains("2 open"))
  assert_true(html.contains("1 detached resource"))
  assert_true(html.contains("Active Change Packets (1)"))
}

///|
test "the Comments entry stays with no OpenSpec changes and when the changes do not load" {
  let empty = surface_intent()
  let none_html = whole_html(
    @review.live_view(comments_model(Some(empty)), empty, Structured, no_emit),
  )
  assert_true(none_html.contains("Open the comments of the workspace"))
  assert_true(none_html.contains("3 threads"))
  let failed = comments_model(None, intent_error="no answer")
  let failed_html = whole_html(
    @review.intent_failed_view(failed, "no answer", no_emit),
  )
  assert_true(failed_html.contains("Open the comments of the workspace"))
  assert_true(failed_html.contains("Could not load workspace intent"))
  let loading = comments_model(Some(empty), comments=None)
  let loading_html = whole_html(
    @review.live_view(loading, empty, Structured, no_emit),
  )
  assert_true(loading_html.contains("Loading comments…"))
}

///|
test "the Comments surface links the paths that the view opens and shows the rest as text" {
  let intent = surface_intent(items=[audit_item()])
  let model = comments_model(Some(intent))
  let html = whole_html(@review.live_comments_surface(model, no_emit))
  assert_true(html.contains("3 threads, 2 open, 1 detached resource"))
  assert_true(
    html.contains(
      "title=\"Open in Review: openspec/changes/add-audit/proposal.md\"",
    ),
  )
  assert_true(
    html.contains("title=\"No perspective of this view opens this document\""),
  )
  assert_true(html.contains("docs/old-comments.md"))
  // A stored quote, with no anchor and no changed-text notice.
  assert_true(html.contains("immutable audit log"))
  assert_false(html.contains("The text changed."))
  assert_false(html.contains("Show this text in Source mode"))
  assert_true(html.contains("Resources with no document"))
  assert_true(html.contains("openspec/changes/add-audit/old.md"))
  assert_true(
    html.contains("Attach the comments to openspec/changes/add-audit/new.md"),
  )
  assert_true(html.contains("One line of comments.jsonl is not valid."))
  assert_eq(html.split("Reply to this thread").count() - 1, 3)
}

///|
test "the Comments surface of a workspace with no comments says how to add one" {
  let empty = surface_intent()
  let model = comments_model(
    Some(empty),
    comments=Some({
      workspace: comments_ws,
      documents: [],
      detached: [],
      problems: [],
      notes_log: @app.NoNotesLog,
    }),
  )
  let html = whole_html(@review.live_comments_surface(model, no_emit))
  assert_true(html.contains("This workspace has no comments yet."))
  assert_true(html.contains("0 threads, 0 open, 0 detached resources"))
}

///|
test "a detached resource with no path and no candidates explains itself" {
  let comments : @app.WorkspaceComments = {
    ..surface_comments(),
    documents: [],
    detached: [
      { ..surface_comments().detached[0], last_path: None, candidates: [], },
    ],
    problems: [],
  }
  let empty = surface_intent()
  let html = whole_html(
    @review.live_comments_surface(
      comments_model(Some(empty), comments=Some(comments)),
      no_emit,
    ),
  )
  assert_true(html.contains("The path of this resource is not known."))
  assert_true(html.contains("No file can be its document."))
}

///|
test "the Comments surface has the Convert control only for a notes log that is a regular file" {
  let empty = surface_intent()
  let html = notes_log => {
    let comments : @app.WorkspaceComments = {
      ..surface_comments(),
      problems: ["The old notes log .mission-control/notes.jsonl is here."],
      notes_log,
    }
    whole_html(
      @review.live_comments_surface(
        comments_model(Some(empty), comments=Some(comments)),
        no_emit,
      ),
    )
  }
  let found = html(@app.NotesLogFound)
  let blocked = html(@app.NotesLogBlocked)
  let none = html(@app.NoNotesLog)
  assert_true(found.contains("mc-notes-log-convert"))
  assert_true(found.contains(">Convert<"))
  assert_true(found.contains(".mission-control/notes.jsonl is here."))
  assert_true(blocked.contains(".mission-control/notes.jsonl is here."))
  assert_false(blocked.contains("mc-notes-log-convert"))
  assert_false(none.contains("mc-notes-log-convert"))
}
