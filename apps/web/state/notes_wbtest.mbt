// Tests of the notes in the state: loads, the text of Source mode, the drafts,
// the requests of the commands that write, and the links of the Notes surface.

///|
let proposal_path : String = "openspec/changes/add-thing/proposal.md"

///|
let proposal_text : String = "# Add thing\n\nThe floor SHALL be at least 80 percent.\n"

///|
fn note_id(n : Int32) -> @app.NoteId {
  let suffix = n.to_string().pad_start(26, '0')
  @app.NoteId("urn:mc:note:\{suffix}") catch {
    _ => abort("test note id")
  }
}

///|
fn resource_id(n : Int32) -> @app.ResourceId {
  let suffix = n.to_string().pad_start(26, '0')
  @app.ResourceId("urn:mc:res:\{suffix}") catch {
    _ => abort("test resource id")
  }
}

///|
fn wire_note(n : Int32, text : String) -> @app.WireNote {
  {
    id: note_id(n),
    by: "human:ana@example.org",
    at: "2026-12-06T14:03:11.250Z",
    text,
  }
}

///|
/// The code point range of `part` in `proposal_text`.
fn proposal_range(part : String) -> @text.TextRange {
  let start = proposal_text.find(part).unwrap()
  @text.TextRange(start~, end=start + part.length()) catch {
    _ => abort("test range")
  }
}

///|
/// A thread on `exact` of the proposal, with the prefix and the suffix that
/// the server keeps.
fn range_thread(n : Int32, exact : String) -> @app.WireNoteThread {
  {
    state: Open,
    range: Some({
      exact,
      prefix: "The floor ",
      suffix: " percent.",
      position: Some({ start: 23, end: 43, }),
    }),
    root: wire_note(n, "Is this floor too strict?"),
    replies: [],
  }
}

///|
fn document_thread(n : Int32) -> @app.WireNoteThread {
  {
    state: Resolved,
    range: None,
    root: wire_note(n, "Looks good."),
    replies: [wire_note(n + 1, "Agreed.")],
  }
}

///|
fn sample_notes(
  workspace : @app.WorkspaceId,
  threads : ReadOnlyArray[@app.WireNoteThread],
  detached~ : ReadOnlyArray[@app.WireDetachedResource] = [],
  problems~ : ReadOnlyArray[String] = [],
) -> @app.WorkspaceNotes {
  {
    workspace,
    documents: [{ path: proposal_path, threads, }],
    detached,
    problems,
  }
}

///|
fn notes_intent(workspace : @app.WorkspaceId) -> @app.WorkspaceIntent {
  {
    workspace,
    items: [
      {
        id: "urn:mc:intent:add-thing-11111111",
        slug: "add-thing",
        title: "Add thing",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/add-thing",
        task_progress: { completed: 0, total: 0, },
        packet: {
          documents: [
            {
              step: 1,
              role: Proposal,
              title: "Add thing",
              path: proposal_path,
              summary: "",
              source_lines: [
                "# Add thing", "", "The floor SHALL be at least 80 percent.",
              ],
              requirements: [],
              tasks: [],
            },
          ],
        },
      },
    ],
    specs: [
      {
        step: 1,
        role: MainSpec,
        title: "Commands",
        path: "openspec/specs/contracts/commands/spec.md",
        summary: "",
        source_lines: ["# Commands"],
        requirements: [],
        tasks: [],
      },
    ],
    diagnostics: [],
  }
}

///|
/// A view of the project `payments` with the proposal of `add-thing` open in
/// Review. The server answered each call of the notes and of the intent.
fn notes_view(
  threads~ : ReadOnlyArray[@app.WireNoteThread] = [
    range_thread(1, "SHALL be at least 80"),
  ],
  detached~ : ReadOnlyArray[@app.WireDetachedResource] = [],
) -> (TestView, @app.WorkspaceId) raise {
  let view = connected_view()
  let p1 = project(1, "/code/payments")
  let w1 = sample_workspace(1, "main", "/code/payments", branch="main")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
  )
  view.reply("list_workspace_intent", notes_intent(w1.id))
  view.reply("list_workspace_notes", sample_notes(w1.id, threads, detached~))
  view.send(ActionChosen(SetPerspective(Review)))
  view.send(LiveIntentSelected("urn:mc:intent:add-thing-11111111"))
  view.take_page() |> ignore
  (view, w1.id)
}

///|
fn TestView::reply_text(self : TestView, text : String) -> Unit raise {
  let reply : @app.DocumentText = {
    text,
    fingerprint: @text.fingerprint(@text.document_text(text)).as_str(),
  }
  self.reply("read_document_text", reply)
}

///|
fn TestView::request(self : TestView, command : String) -> Json raise {
  let index = self.app.calls.search_by(call => {
    call.route == @app.wire_name(command)
  })
  guard index is Some(index) else { fail("the view did not call \{command}") }
  @json.parse(self.app.calls[index].request)
}

///|
fn ready_panel(model : Model) -> @ui.NotesPanel raise {
  guard model.notes_section() is Some(NotesReady(panel)) else {
    fail("the Notes section is not ready")
  }
  panel
}

///|
test "a workspace loads its notes, and the Notes section shows the threads of the open document" {
  let (view, _) = notes_view(threads=[
    range_thread(1, "SHALL be at least 80"),
    document_thread(3),
  ])
  assert_eq(
    view.model.open_note_document() is Some(WorkspaceDocument({ path, .. })) &&
    path == proposal_path,
    true,
  )
  let panel = ready_panel(view.model)
  assert_eq(panel.path, proposal_path)
  assert_eq(panel.threads.length(), 2)
  assert_eq(panel.workspace_threads, 2)
  // The text has no answer yet: the range shows its quote.
  assert_eq(panel.threads[0].place, QuoteOnly)
  assert_eq(panel.threads[1].place, OnDocument)
}

///|
test "a thread on a range of the open document reads the text of the document in any mode" {
  let (view, _) = notes_view()
  // The proposal has a range thread, so Structured mode reads the text too,
  // for the changed-text notice.
  assert_eq(view.waiting().contains(@app.wire_name("read_document_text")), true)
  let request = view.request("read_document_text")
  assert_eq(request.stringify().contains(proposal_path), true)
}

///|
test "a document with no range threads reads its text only in Source mode" {
  let (view, _) = notes_view(threads=[document_thread(3)])
  assert_eq(
    view.waiting().contains(@app.wire_name("read_document_text")),
    false,
  )
  view.send(ReadModeChosen(Source))
  assert_eq(view.waiting().contains(@app.wire_name("read_document_text")), true)
  assert_eq(view.model.source_notes(), LinesOnly)
}

///|
test "Source mode shows the text of read_document_text with a mark for each anchored thread" {
  let (view, _) = notes_view()
  view.send(ReadModeChosen(Source))
  view.reply_text(proposal_text)
  guard view.model.source_notes() is RangesReady(text, marks, selection) else {
    fail("the Source view has no text")
  }
  assert_eq(text.as_str(), proposal_text)
  assert_eq(marks.length(), 1)
  assert_eq(marks[0].range, proposal_range("SHALL be at least 80"))
  assert_eq(marks[0].id.as_str(), note_id(1).to_string())
  assert_eq(selection, None)
  assert_eq(ready_panel(view.model).threads[0].place, OnRange(marks[0].range))
}

///|
test "an edited quote makes the thread orphaned with the changed-text place and no mark" {
  let (view, _) = notes_view()
  view.reply_text(proposal_text.replace(old="at least 80", new="at least 85"))
  let panel = ready_panel(view.model)
  assert_eq(panel.threads[0].place, TextChanged)
  assert_eq(view.model.open_document_marks().length(), 0)
}

///|
test "a refused read_document_text keeps the lines of the document, with no range control" {
  let (view, _) = notes_view()
  view.send(ReadModeChosen(Source))
  view.refuse("read_document_text", "The file is larger than 2 MiB.")
  assert_eq(
    view.model.source_notes(),
    RangesUnavailable("The file is larger than 2 MiB."),
  )
  assert_eq(view.model.open_document_marks().length(), 0)
  // A selection of the browser gives no range when the text is refused.
  view.send(NoteActionTaken(SourceSelectionChanged))
  assert_eq(view.take_page(), [])
}

///|
test "a selection in Source mode adds a note with a Range target in code points" {
  let (view, workspace) = notes_view(threads=[])
  view.send(ReadModeChosen(Source))
  // A non-BMP character before the range: UTF-16 columns and code points differ.
  let text = "# Add 🚀\n\nThe floor SHALL be at least 80 percent.\n"
  view.reply_text(text)
  view.send(NoteActionTaken(SourceSelectionChanged))
  assert_eq(view.take_page(), [ReadSourceSelection(source_view_root_id)])
  // The browser gives the line and the UTF-16 columns of "SHALL be at least 80".
  view.send(
    SourceSelectionRead(
      Some(
        @ui.SourceSelectionPoints::of_columns(
          start_line=2,
          start_column=10,
          end_line=2,
          end_column=30,
        ),
      ),
    ),
  )
  guard view.model.open_document_selection() is Some(range) else {
    fail("no selection")
  }
  // "# Add 🚀\n\n" has 9 code points, and "The floor " has 10.
  assert_eq((range.start(), range.end()), (19, 39))
  view.send(NoteActionTaken(RangeNoteStarted(range)))
  assert_eq(view.take_page().contains(FocusElementId(@ui.note_draft_id)), true)
  assert_eq(ready_panel(view.model).range_quote, Some("SHALL be at least 80"))
  view.send(NoteActionTaken(NewNoteTyped("Is this floor too strict?")))
  view.send(NoteActionTaken(NewNoteSubmitted))
  let request = view.request("add_note")
  let expected : @app.AddNote = {
    workspace: { project: id(1), workspace, },
    target: Range(
      path=proposal_path,
      start=19,
      end=39,
      exact="SHALL be at least 80",
    ),
    text: "Is this floor too strict?",
  }
  assert_eq(request, expected.to_json())
  assert_eq(ready_panel(view.model).writing, true)
  view.reply(
    "add_note",
    sample_notes(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  let panel = ready_panel(view.model)
  assert_eq(panel.draft, "")
  assert_eq(panel.range_quote, None)
  assert_eq(panel.writing, false)
  assert_eq(panel.threads.length(), 1)
}

///|
test "the text of read_document_text is taken as it is, so offsets agree with the server" {
  let (view, _) = notes_view(threads=[])
  view.send(ReadModeChosen(Source))
  // The file has `CR CR LF`. The server changed it one time, to `CR LF`, and a
  // second change would remove the `CR`.
  let text = @text.document_text(
    "# Add thing\r\r\nThe floor SHALL be at least 80 percent.\n",
  ).as_str()
  assert_eq(text, "# Add thing\r\nThe floor SHALL be at least 80 percent.\n")
  view.reply_text(text)
  guard view.model.source_notes() is RangesReady(shown, _, _) else {
    fail("the Source view has no text")
  }
  assert_eq(shown.as_str(), text)
  view.send(
    SourceSelectionRead(
      Some(
        @ui.SourceSelectionPoints::of_columns(
          start_line=1,
          start_column=10,
          end_line=1,
          end_column=30,
        ),
      ),
    ),
  )
  guard view.model.open_document_selection() is Some(range) else {
    fail("no selection")
  }
  // "# Add thing\r\n" has 13 code points, and "The floor " has 10.
  assert_eq((range.start(), range.end()), (23, 43))
  assert_eq(shown.slice(range), "SHALL be at least 80")
}

///|
test "a new note with no range is on the document" {
  let (view, workspace) = notes_view(threads=[])
  view.send(NoteActionTaken(NewNoteTyped("  Needs a diagram.  ")))
  view.send(NoteActionTaken(NewNoteSubmitted))
  let expected : @app.AddNote = {
    workspace: { project: id(1), workspace, },
    target: Document(path=proposal_path),
    text: "Needs a diagram.",
  }
  assert_eq(view.request("add_note"), expected.to_json())
}

///|
test "a note with only white space is not sent" {
  let (view, _) = notes_view(threads=[])
  view.send(NoteActionTaken(NewNoteTyped("   ")))
  view.send(NoteActionTaken(NewNoteSubmitted))
  assert_eq(view.waiting().contains(@app.wire_name("add_note")), false)
}

///|
test "a reply and a change of state go to the server, and a reply clears its draft" {
  let (view, workspace) = notes_view()
  let thread = note_id(1)
  view.send(NoteActionTaken(ReplyTyped(thread, "Yes, 80 is fine.")))
  assert_eq(view.model.notes.reply_draft(thread), "Yes, 80 is fine.")
  view.send(NoteActionTaken(ReplySubmitted(thread)))
  let reply : @app.AddNote = {
    workspace: { project: id(1), workspace, },
    target: Reply(note=thread),
    text: "Yes, 80 is fine.",
  }
  assert_eq(view.request("add_note"), reply.to_json())
  // One command that writes at a time.
  view.send(NoteActionTaken(ThreadStateChosen(thread, Resolved)))
  assert_eq(view.waiting().contains(@app.wire_name("set_thread_state")), false)
  view.reply(
    "add_note",
    sample_notes(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  assert_eq(view.model.notes.reply_draft(thread), "")
  view.send(NoteActionTaken(ThreadStateChosen(thread, Resolved)))
  let state : @app.SetThreadState = {
    workspace: { project: id(1), workspace, },
    thread,
    state: Resolved,
  }
  assert_eq(view.request("set_thread_state"), state.to_json())
}

///|
test "a draft that changes while the server saves it stays after the reply" {
  let (view, workspace) = notes_view()
  let thread = note_id(1)
  view.send(NoteActionTaken(NewNoteTyped("Needs a diagram.")))
  view.send(NoteActionTaken(NewNoteSubmitted))
  view.send(NoteActionTaken(NewNoteTyped("Needs a diagram. And a table.")))
  view.reply(
    "add_note",
    sample_notes(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  assert_eq(ready_panel(view.model).draft, "Needs a diagram. And a table.")
  view.send(NoteActionTaken(ReplyTyped(thread, "Yes.")))
  view.send(NoteActionTaken(ReplySubmitted(thread)))
  view.send(NoteActionTaken(ReplyTyped(thread, "Yes. 80 is fine.")))
  view.reply(
    "add_note",
    sample_notes(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  assert_eq(view.model.notes.reply_draft(thread), "Yes. 80 is fine.")
}

///|
test "a refused write shows the reason, keeps the draft and reads the text again" {
  let (view, _) = notes_view()
  view.reply_text(proposal_text)
  view.send(NoteActionTaken(NewNoteTyped("Too strict?")))
  view.send(NoteActionTaken(NewNoteSubmitted))
  view.refuse("add_note", "The document changed.")
  let panel = ready_panel(view.model)
  assert_eq(
    panel.error,
    Some("The server did not save the change: The document changed."),
  )
  assert_eq(panel.draft, "Too strict?")
  assert_eq(panel.writing, false)
  assert_eq(view.waiting().contains(@app.wire_name("read_document_text")), true)
}

///|
test "a detached resource attaches to the open document" {
  let detached : @app.WireDetachedResource = {
    resource: resource_id(9),
    last_path: None,
    candidates: [],
    threads: [document_thread(5)],
  }
  let (view, workspace) = notes_view(threads=[], detached=[detached])
  let panel = ready_panel(view.model)
  assert_eq(panel.detached.length(), 1)
  assert_eq(panel.workspace_threads, 1)
  view.send(NoteActionTaken(ResourceAttached(resource_id(9), proposal_path)))
  let expected : @app.AttachResource = {
    workspace: { project: id(1), workspace, },
    resource: resource_id(9),
    path: proposal_path,
  }
  assert_eq(view.request("attach_resource"), expected.to_json())
}

///|
test "a click on a mark shows its thread, and a click on a quote shows its mark in Source mode" {
  let (view, _) = notes_view()
  view.reply_text(proposal_text)
  let thread = note_id(1)
  view.send(
    NoteActionTaken(SourceMarkChosen(@ui.SourceMarkId(thread.to_string()))),
  )
  let element = @ui.note_thread_element_id(thread)
  assert_eq(view.take_page(), [ShowElement(element), FocusElementId(element)])
  assert_eq(ready_panel(view.model).threads[0].focused, true)
  assert_eq(view.model.read_mode, Structured)
  view.send(NoteActionTaken(QuoteChosen(thread)))
  assert_eq(view.model.read_mode, Source)
  assert_eq(view.take_page(), [
    ShowSourceMark(source_view_root_id, thread.to_string()),
  ])
  guard view.model.source_notes() is RangesReady(_, marks, _) else {
    fail("no marks")
  }
  assert_eq(marks[0].selected, true)
}

///|
test "the Notes surface link opens Review on the Notes surface" {
  let (view, _) = notes_view()
  view.send(ActionChosen(SetPerspective(Knowledge)))
  view.send(NoteActionTaken(NotesSurfaceOpened))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.review_surface, ReviewNotes)
  // The surface needs no open document.
  assert_eq(view.model.open_note_document(), None)
}

///|
test "paths of the Notes surface link only to documents that the view has" {
  let (view, _) = notes_view()
  assert_eq(
    view.model.note_document_link(proposal_path),
    Some(ReviewChangeDocument("urn:mc:intent:add-thing-11111111", 0)),
  )
  assert_eq(
    view.model.note_document_link("openspec/specs/contracts/commands/spec.md"),
    Some(ReviewSpecification(0)),
  )
  assert_eq(
    view.model.note_document_link(
      "openspec/changes/archive/2026-12-06-add-thing/proposal.md",
    ),
    None,
  )
  assert_eq(view.model.note_document_link("docs/guide.md"), None)
}

///|
fn kb_fixture(workspace : @app.WorkspaceId) -> @app.WorkspaceKnowledge raise {
  let in_tree : @app.BundleSource = {
    id: @app.SourceId("urn:mc:src:guides-11111111"),
    name: @app.SourceName("guides"),
    kind: Folder,
    container: Workspace,
    location: Subpath(@app.TreePath("docs/guides")),
    path: "/code/payments/docs/guides",
    access: ReadWrite,
    status: Available,
    found_by: [@app.StrategyId::declared()],
  }
  let mount_id = @app.SourceId("urn:mc:src:shared-22222222")
  let mounted : @app.BundleSource = {
    ..in_tree,
    id: mount_id,
    name: @app.SourceName("shared"),
    container: Mount(mount_id),
    location: Root,
    path: "/mnt/shared",
  }
  let doc = (id : String, bundle : @app.BundleSource, path : String) => {
    let doc : @app.WireKnowledgeDocument = {
      id,
      bundle_id: bundle.id,
      bundle_name: bundle.name,
      bundle_path: path,
      title: id,
      summary: "",
      kind: Document,
      concept_type: None,
      status: None,
      trust_tier: Unverified,
      tags: [],
      stale_after: None,
      body_lines: ["Text"],
      source_lines: ["Text"],
      headings: [],
      outgoing_links: [],
      incoming_links: [],
    }
    doc
  }
  {
    workspace,
    bundles: [
      { source: in_tree, title: "Guides", description: "", document_count: 1, },
      { source: mounted, title: "Shared", description: "", document_count: 1, },
    ],
    documents: [
      doc("intro", in_tree, "/intro.md"),
      doc("remote", mounted, "/remote.md"),
    ],
    problems: [],
  }
}

///|
test "a Knowledge Base document of the workspace has a path, and a mounted one has no notes" {
  let (view, workspace) = notes_view()
  view.reply("list_workspace_knowledge", kb_fixture(workspace))
  assert_eq(
    view.model.note_document_link("docs/guides/intro.md"),
    Some(KnowledgeDocument("intro")),
  )
  view.send(LiveKbDocOpened("intro"))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.knowledge_view, KnowledgeBase)
  assert_eq(view.model.kb_surface, KbReader)
  assert_eq(
    view.model.open_note_document(),
    Some(WorkspaceDocument({ workspace, path: "docs/guides/intro.md", })),
  )
  view.send(LiveKbDocSelected("remote"))
  assert_eq(view.model.open_note_document(), Some(MountedDocument))
  assert_eq(view.model.notes_section(), Some(NotesUnavailable))
}

///|
test "a lost connection forgets the loads that wait, and asks again after it" {
  let (view, _) = notes_view()
  view.send(ConnectionChanged(Reconnecting))
  view.app.calls.clear()
  assert_eq(
    view.model.document_text_load({ workspace: ws_id(1), path: proposal_path, }),
    None,
  )
  view.send(ConnectionChanged(Connected))
  assert_eq(view.waiting().contains(@app.wire_name("read_document_text")), true)
}

///|
test "the problems of the server are visible in the Notes section" {
  let view = connected_view()
  let p1 = project(1, "/code/payments")
  let w1 = sample_workspace(1, "main", "/code/payments", branch="main")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
  )
  view.reply("list_workspace_intent", notes_intent(w1.id))
  view.reply(
    "list_workspace_notes",
    sample_notes(w1.id, [], problems=["notes.jsonl is larger than 16 MiB."]),
  )
  view.send(ActionChosen(SetPerspective(Review)))
  view.send(LiveIntentSelected("urn:mc:intent:add-thing-11111111"))
  assert_eq(ready_panel(view.model).problems, [
    "notes.jsonl is larger than 16 MiB.",
  ])
}

///|
test "thread_place does not anchor a quote that breaks a rule" {
  let thread : @app.WireNoteThread = {
    ..range_thread(1, "x"),
    range: Some({ exact: "", prefix: "", suffix: "", position: None, }),
  }
  assert_eq(
    thread_place(Some(@text.document_text(proposal_text)), thread),
    TextChanged,
  )
  assert_eq(thread_place(None, thread), QuoteOnly)
}
