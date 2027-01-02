// Tests of the comments in the state: loads, the text of Source mode, the drafts,
// the requests of the commands that write, and the links of the Comments surface.

///|
let proposal_path : String = "openspec/changes/add-thing/proposal.md"

///|
let proposal_text : String = "# Add thing\n\nThe floor SHALL be at least 80 percent.\n"

///|
fn comment_id(n : Int32) -> @app.CommentId {
  let suffix = n.to_string().pad_start(26, '0')
  @app.CommentId("urn:mc:comment:\{suffix}") catch {
    _ => abort("test comment id")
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
fn wire_comment(n : Int32, text : String) -> @app.WireComment {
  {
    id: comment_id(n),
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
fn range_thread(n : Int32, exact : String) -> @app.WireCommentThread {
  {
    state: Open,
    range: Some({
      exact,
      prefix: "The floor ",
      suffix: " percent.",
      position: Some({ start: 23, end: 43, }),
    }),
    root: wire_comment(n, "Is this floor too strict?"),
    preview: None,
    replies: [],
  }
}

///|
fn document_thread(n : Int32) -> @app.WireCommentThread {
  {
    state: Resolved,
    range: None,
    root: wire_comment(n, "Looks good."),
    preview: None,
    replies: [wire_comment(n + 1, "Agreed.")],
  }
}

///|
fn sample_comments(
  workspace : @app.WorkspaceId,
  threads : ReadOnlyArray[@app.WireCommentThread],
  detached~ : ReadOnlyArray[@app.WireDetachedResource] = [],
  problems~ : ReadOnlyArray[String] = [],
  notes_log~ : @app.NotesLog = NoNotesLog,
) -> @app.WorkspaceComments {
  {
    workspace,
    documents: [{ path: proposal_path, threads, }],
    detached,
    problems,
    notes_log,
  }
}

///|
fn comments_intent(workspace : @app.WorkspaceId) -> @app.WorkspaceIntent {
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
              review: None,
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
        role: RequirementsSpecification(Current),
        title: "Commands",
        path: "openspec/specs/contracts/commands/spec.md",
        summary: "",
        review: None,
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
/// Review. The server answered each call of the comments and of the intent.
fn comments_view(
  threads~ : ReadOnlyArray[@app.WireCommentThread] = [
    range_thread(1, "SHALL be at least 80"),
  ],
  detached~ : ReadOnlyArray[@app.WireDetachedResource] = [],
  notes_log~ : @app.NotesLog = NoNotesLog,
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
  view.reply("list_workspace_intent", comments_intent(w1.id))
  view.send(ActionChosen(SetPerspective(Review)))
  view.reply(
    "list_workspace_comments",
    sample_comments(w1.id, threads, detached~, notes_log~),
  )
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
fn ready_panel(model : Model) -> @ui.CommentsPanel raise {
  guard model.comments_section() is Some(CommentsReady(panel)) else {
    fail("the Comments section is not ready")
  }
  panel
}

///|
test "a workspace loads its comments, and the Comments section shows the threads of the open document" {
  let (view, _) = comments_view(threads=[
    range_thread(1, "SHALL be at least 80"),
    document_thread(3),
  ])
  assert_eq(
    view.model.open_comment_document() is Some(WorkspaceDocument({ path, .. })) &&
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
  let (view, _) = comments_view()
  // The proposal has a range thread, so Structured mode reads the text too,
  // for the changed-text notice.
  assert_eq(view.waiting().contains(@app.wire_name("read_document_text")), true)
  let request = view.request("read_document_text")
  assert_eq(request.stringify().contains(proposal_path), true)
}

///|
test "a document with no range threads reads its text in Structured and Source mode, not in Preview mode" {
  let (view, _) = comments_view(threads=[document_thread(3)])
  // Structured mode requests both text and resource view (UI-2).
  assert_eq(view.waiting().contains(@app.wire_name("read_document_text")), true)
  assert_eq(view.waiting().contains(@app.wire_name("read_resource_view")), true)
  view.send(ReadModeChosen(Source))
  assert_eq(view.model.source_comments(), LinesOnly)
}

///|
test "Source mode shows the text of read_document_text with a mark for each anchored thread" {
  let (view, _) = comments_view()
  view.send(ReadModeChosen(Source))
  view.reply_text(proposal_text)
  guard view.model.source_comments() is RangesReady(text, marks, selection) else {
    fail("the Source view has no text")
  }
  assert_eq(text.as_str(), proposal_text)
  assert_eq(marks.length(), 1)
  assert_eq(marks[0].range, proposal_range("SHALL be at least 80"))
  assert_eq(marks[0].id.as_str(), comment_id(1).to_string())
  assert_eq(selection, None)
  assert_eq(ready_panel(view.model).threads[0].place, OnRange(marks[0].range))
}

///|
test "an edited quote makes the thread orphaned with the changed-text place and no mark" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text.replace(old="at least 80", new="at least 85"))
  let panel = ready_panel(view.model)
  assert_eq(panel.threads[0].place, TextChanged)
  assert_eq(view.model.open_document_marks().length(), 0)
}

///|
test "a refused read_document_text keeps the lines of the document, with no range control" {
  let (view, _) = comments_view()
  view.send(ReadModeChosen(Source))
  view.refuse("read_document_text", "The file is larger than 2 MiB.")
  assert_eq(
    view.model.source_comments(),
    RangesUnavailable("The file is larger than 2 MiB."),
  )
  assert_eq(view.model.open_document_marks().length(), 0)
  // A selection of the browser gives no range when the text is refused.
  view.send(CommentActionTaken(SourceSelectionChanged))
  assert_eq(view.take_page(), [])
}

///|
test "a selection from before the text of the document comes is read with the text" {
  let (view, _) = comments_view()
  view.send(ReadModeChosen(Source))
  view.take_page() |> ignore
  view.reply_text(proposal_text)
  assert_eq(view.take_page(), [ReadSourceSelection(source_view_root_id)])
  // Structured mode has no such selection.
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  assert_false(
    view.take_page().contains(ReadSourceSelection(source_view_root_id)),
  )
}

///|
test "a selection in Source mode adds a comment with a Range target in code points" {
  let (view, workspace) = comments_view(threads=[])
  view.send(ReadModeChosen(Source))
  // A non-BMP character before the range: UTF-16 columns and code points differ.
  let text = "# Add 🚀\n\nThe floor SHALL be at least 80 percent.\n"
  view.reply_text(text)
  view.take_page() |> ignore
  view.send(CommentActionTaken(SourceSelectionChanged))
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
  view.send(CommentActionTaken(RangeCommentStarted(range)))
  assert_eq(
    view.take_page().contains(FocusElementId(@ui.composer_input_id)),
    true,
  )
  // The composer opens in the document, and the inspector keeps its tab.
  assert_eq(view.model.comments.drafts.composer, RangeComposer)
  assert_eq(view.model.inspector_panel_id(), None)
  assert_eq(
    view.model.range_composer().map(composer => composer.1.quote),
    Some(Some("SHALL be at least 80")),
  )
  view.send(CommentActionTaken(RangeCommentTyped("Is this floor too strict?")))
  // The text of the range composer is not the text of the document form.
  assert_eq(ready_panel(view.model).draft, "")
  view.send(CommentActionTaken(RangeCommentSubmitted))
  let request = view.request("add_comment")
  let expected : @app.AddComment = {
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
    "add_comment",
    sample_comments(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  let panel = ready_panel(view.model)
  assert_eq(view.model.comments.drafts.range, None)
  assert_eq(view.model.comments.drafts.composer, NoComposer)
  assert_eq(view.model.range_composer(), None)
  assert_eq(panel.writing, false)
  assert_eq(panel.threads.length(), 1)
}

///|
test "the text of read_document_text is taken as it is, so offsets agree with the server" {
  let (view, _) = comments_view(threads=[])
  view.send(ReadModeChosen(Source))
  // The file has `CR CR LF`. The server changed it one time, to `CR LF`, and a
  // second change would remove the `CR`.
  let text = @text.document_text(
    "# Add thing\r\r\nThe floor SHALL be at least 80 percent.\n",
  ).as_str()
  assert_eq(text, "# Add thing\r\nThe floor SHALL be at least 80 percent.\n")
  view.reply_text(text)
  guard view.model.source_comments() is RangesReady(shown, _, _) else {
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
test "a new comment with no range is on the document" {
  let (view, workspace) = comments_view(threads=[])
  view.send(CommentActionTaken(NewCommentTyped("  Needs a diagram.  ")))
  view.send(CommentActionTaken(NewCommentSubmitted))
  let expected : @app.AddComment = {
    workspace: { project: id(1), workspace, },
    target: Document(path=proposal_path),
    text: "Needs a diagram.",
  }
  assert_eq(view.request("add_comment"), expected.to_json())
}

///|
test "a comment with only white space is not sent" {
  let (view, _) = comments_view(threads=[])
  view.send(CommentActionTaken(NewCommentTyped("   ")))
  view.send(CommentActionTaken(NewCommentSubmitted))
  assert_eq(view.waiting().contains(@app.wire_name("add_comment")), false)
}

///|
test "a reply and a change of state go to the server, and a reply clears its draft" {
  let (view, workspace) = comments_view()
  let thread = comment_id(1)
  view.send(CommentActionTaken(ReplyTyped(thread, "Yes, 80 is fine.")))
  assert_eq(view.model.comments.reply_draft(thread), "Yes, 80 is fine.")
  view.send(CommentActionTaken(ReplySubmitted(thread)))
  let reply : @app.AddComment = {
    workspace: { project: id(1), workspace, },
    target: Reply(comment=thread),
    text: "Yes, 80 is fine.",
  }
  assert_eq(view.request("add_comment"), reply.to_json())
  // One command that writes at a time.
  view.send(CommentActionTaken(ThreadStateChosen(thread, Resolved)))
  assert_eq(view.waiting().contains(@app.wire_name("set_thread_state")), false)
  view.reply(
    "add_comment",
    sample_comments(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  assert_eq(view.model.comments.reply_draft(thread), "")
  view.send(CommentActionTaken(ThreadStateChosen(thread, Resolved)))
  let state : @app.SetThreadState = {
    workspace: { project: id(1), workspace, },
    thread,
    state: Resolved,
  }
  assert_eq(view.request("set_thread_state"), state.to_json())
}

///|
test "a draft that changes while the server saves it stays after the reply" {
  let (view, workspace) = comments_view()
  let thread = comment_id(1)
  view.send(CommentActionTaken(NewCommentTyped("Needs a diagram.")))
  view.send(CommentActionTaken(NewCommentSubmitted))
  view.send(
    CommentActionTaken(NewCommentTyped("Needs a diagram. And a table.")),
  )
  view.reply(
    "add_comment",
    sample_comments(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  assert_eq(ready_panel(view.model).draft, "Needs a diagram. And a table.")
  view.send(CommentActionTaken(ReplyTyped(thread, "Yes.")))
  view.send(CommentActionTaken(ReplySubmitted(thread)))
  view.send(CommentActionTaken(ReplyTyped(thread, "Yes. 80 is fine.")))
  view.reply(
    "add_comment",
    sample_comments(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  assert_eq(view.model.comments.reply_draft(thread), "Yes. 80 is fine.")
}

///|
test "a refused write shows the reason, keeps the draft and reads the text again" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  view.send(CommentActionTaken(NewCommentTyped("Too strict?")))
  view.send(CommentActionTaken(NewCommentSubmitted))
  view.refuse("add_comment", "The document changed.")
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
  let (view, workspace) = comments_view(threads=[], detached=[detached])
  let panel = ready_panel(view.model)
  assert_eq(panel.detached.length(), 1)
  assert_eq(panel.workspace_threads, 1)
  view.send(CommentActionTaken(ResourceAttached(resource_id(9), proposal_path)))
  let expected : @app.AttachResource = {
    workspace: { project: id(1), workspace, },
    resource: resource_id(9),
    path: proposal_path,
  }
  assert_eq(view.request("attach_resource"), expected.to_json())
}

///|
test "a click on a mark shows its thread, and a click on a quote shows its mark in Source mode" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  let thread = comment_id(1)
  view.send(
    CommentActionTaken(SourceMarkChosen(@ui.SourceMarkId(thread.to_string()))),
  )
  let element = @ui.comment_thread_element_id(thread)
  assert_eq(view.take_page(), [ShowElement(element), FocusElementId(element)])
  assert_eq(ready_panel(view.model).threads[0].focused, true)
  assert_eq(view.model.read_mode, Structured)
  view.send(CommentActionTaken(QuoteChosen(thread)))
  assert_eq(view.model.read_mode, Source)
  assert_eq(view.take_page(), [
    ShowSourceMark(source_view_root_id, thread.to_string()),
  ])
  guard view.model.source_comments() is RangesReady(_, marks, _) else {
    fail("no marks")
  }
  assert_eq(marks[0].selected, true)
}

///|
test "a click on a mark selects the Comments tab and opens a hidden inspector" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  view.send(InspectorPanelChosen(Inspector, "metadata"))
  view.send(ActionChosen(ToggleInspectorPane(CompanionHidden)))
  assert_eq(view.model.companion_panel, CompanionHidden)
  view.take_page() |> ignore
  let thread = comment_id(1)
  view.send(
    CommentActionTaken(SourceMarkChosen(@ui.SourceMarkId(thread.to_string()))),
  )
  assert_eq(view.model.companion_panel, CompanionShown)
  assert_eq(view.model.slot_active_role(Inspector), Some(InspectorRole))
  assert_eq(view.model.inspector_panel_id(), Some(@ui.comments_panel_id))
  assert_true(view.take_page().contains(StoreCompanionPanel(CompanionShown)))
}

///|
test "a click on a mark opens a hidden slot that the inspector shares with Project" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  view.send(PanelDockSlotChosen(InspectorRole, Secondary))
  view.send(DockSlotTabChosen(Secondary, ProjectRole))
  view.send(SecondarySidebarSet(SecondaryHidden))
  assert_eq(view.model.slot_active_role(Secondary), Some(ProjectRole))
  view.take_page() |> ignore
  let thread = comment_id(1)
  view.send(
    CommentActionTaken(SourceMarkChosen(@ui.SourceMarkId(thread.to_string()))),
  )
  assert_eq(view.model.secondary_sidebar, SecondaryShown)
  assert_eq(view.model.slot_active_role(Secondary), Some(InspectorRole))
  assert_eq(view.model.inspector_panel_id(), Some(@ui.comments_panel_id))
  assert_true(view.take_page().contains(StoreSecondarySidebar(SecondaryShown)))
}

///|
test "a click on a mark opens a hidden navigation slot that has the inspector" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  view.send(PanelDockSlotChosen(InspectorRole, Navigation))
  view.send(NavigationPaneSet(NavigationHidden))
  view.take_page() |> ignore
  let thread = comment_id(1)
  view.send(
    CommentActionTaken(SourceMarkChosen(@ui.SourceMarkId(thread.to_string()))),
  )
  assert_eq(view.model.navigation_pane, NavigationShown)
  assert_eq(view.model.slot_active_role(Navigation), Some(InspectorRole))
  assert_eq(view.model.inspector_panel_id(), Some(@ui.comments_panel_id))
}

///|
test "Convert sends convert_notes_log, and its reply removes the control" {
  let (view, w1) = comments_view(notes_log=NotesLogFound)
  assert_eq(ready_panel(view.model).notes_log, NotesLogFound)
  view.send(CommentActionTaken(NotesLogConvertChosen))
  assert_eq(ready_panel(view.model).writing, true)
  let expected : @app.WorkspaceRef = {
    project: project(1, "/code/payments").id,
    workspace: w1,
  }
  assert_eq(view.request("convert_notes_log"), expected.to_json())
  view.reply(
    "convert_notes_log",
    sample_comments(w1, [range_thread(1, "SHALL be at least 80")]),
  )
  let panel = ready_panel(view.model)
  assert_eq(panel.notes_log, NoNotesLog)
  assert_eq(panel.writing, false)
  assert_eq(panel.error, None)
}

///|
test "a refused conversion keeps the Convert control with the message" {
  let (view, _) = comments_view(notes_log=NotesLogFound)
  view.send(CommentActionTaken(NotesLogConvertChosen))
  view.refuse("convert_notes_log", "The notes log is larger than 16 MiB.")
  let panel = ready_panel(view.model)
  assert_eq(panel.notes_log, NotesLogFound)
  assert_eq(panel.writing, false)
  assert_eq(
    panel.error,
    Some(
      "The server did not save the change: The notes log is larger than 16 MiB.",
    ),
  )
}

///|
test "the Comments panel has the state of the notes log of each reply" {
  for notes_log in [@app.NoNotesLog, NotesLogFound, NotesLogBlocked] {
    let (view, _) = comments_view(notes_log~)
    assert_eq(ready_panel(view.model).notes_log, notes_log)
  }
}

///|
test "the Comments surface link opens Review on the Comments surface" {
  let (view, _) = comments_view()
  view.send(ActionChosen(SetPerspective(Knowledge)))
  view.send(CommentActionTaken(CommentsSurfaceOpened))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.review_surface, ReviewComments)
  // The surface needs no open document.
  assert_eq(view.model.open_comment_document(), None)
}

///|
test "paths of the Comments surface link only to documents that the view has" {
  let (view, _) = comments_view()
  assert_eq(
    view.model.comment_document_link(proposal_path),
    Some(ReviewChangeDocument("urn:mc:intent:add-thing-11111111", 0)),
  )
  assert_eq(
    view.model.comment_document_link(
      "openspec/specs/contracts/commands/spec.md",
    ),
    Some(ReviewSpecification(0)),
  )
  assert_eq(
    view.model.comment_document_link(
      "openspec/changes/archive/2026-12-06-add-thing/proposal.md",
    ),
    None,
  )
  assert_eq(view.model.comment_document_link("docs/guide.md"), None)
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
      declared_type: None,
      builtin_type: None,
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
test "a Knowledge Base document of the workspace has a path, and a mounted one has no comments" {
  let (view, workspace) = comments_view()
  view.send(ActionChosen(SetPerspective(Knowledge)))
  view.send(ActionChosen(SetKnowledgeView(KnowledgeBase)))
  view.reply("list_workspace_knowledge", kb_fixture(workspace))
  assert_eq(
    view.model.comment_document_link("docs/guides/intro.md"),
    Some(KnowledgeDocument("intro")),
  )
  view.send(LiveKbDocOpened("intro"))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.knowledge_view, KnowledgeBase)
  assert_eq(view.model.kb_surface, KbReader)
  assert_eq(
    view.model.open_comment_document(),
    Some(WorkspaceDocument({ workspace, path: "docs/guides/intro.md", })),
  )
  view.send(LiveKbDocSelected("remote"))
  assert_eq(view.model.open_comment_document(), Some(MountedDocument))
  assert_eq(view.model.comments_section(), Some(CommentsUnavailable))
}

///|
test "a lost connection forgets the loads that wait, and asks again after it" {
  let (view, _) = comments_view()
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
test "the problems of the server are visible in the Comments section" {
  let view = connected_view()
  let p1 = project(1, "/code/payments")
  let w1 = sample_workspace(1, "main", "/code/payments", branch="main")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([w1], default_id=w1.id)),
  )
  view.reply("list_workspace_intent", comments_intent(w1.id))
  view.send(ActionChosen(SetPerspective(Review)))
  view.reply(
    "list_workspace_comments",
    sample_comments(w1.id, [], problems=[
      "comments.jsonl is larger than 16 MiB.",
    ]),
  )
  view.send(ActionChosen(SetPerspective(Review)))
  view.send(LiveIntentSelected("urn:mc:intent:add-thing-11111111"))
  assert_eq(ready_panel(view.model).problems, [
    "comments.jsonl is larger than 16 MiB.",
  ])
}

///|
test "thread_place does not anchor a quote that breaks a rule" {
  let thread : @app.WireCommentThread = {
    ..range_thread(1, "x"),
    range: Some({ exact: "", prefix: "", suffix: "", position: None, }),
  }
  assert_eq(
    thread_place(Some(@text.document_text(proposal_text)), thread),
    TextChanged,
  )
  assert_eq(thread_place(None, thread), QuoteOnly)
}

///|
/// The text of the card composer of the open document, or `None` when it is
/// closed.
fn card_text(model : Model) -> String? {
  model.card_composer().map(composer => composer.1.text)
}

///|
/// Opens the composer of the card `card`, types `text` and sends it.
fn TestView::send_card_comment(
  self : TestView,
  card : String,
  text : String,
) -> Unit {
  self.send(CommentActionTaken(CardComposerOpened(card)))
  self.send(CommentActionTaken(NewCommentTyped(text)))
  self.send(CommentActionTaken(NewCommentSubmitted))
}

///|
test "a card composer moves with its text, and only one composer is open" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  view.send(CommentActionTaken(CardComposerOpened("section-0")))
  assert_true(view.take_page().contains(FocusElementId(@ui.composer_input_id)))
  view.send(CommentActionTaken(NewCommentTyped("Is this step still needed?")))
  view.send(CommentActionTaken(CardComposerOpened("section-1")))
  assert_eq(
    view.model.card_composer().map(composer => composer.0),
    Some("section-1"),
  )
  assert_eq(card_text(view.model), Some("Is this step still needed?"))
  // The card text is also the text of the form of the Comments tab.
  assert_eq(ready_panel(view.model).draft, "Is this step still needed?")
  // The range composer closes the card composer, and each keeps its draft.
  let range = @text.TextRange(start=19, end=39)
  view.send(CommentActionTaken(RangeCommentStarted(range)))
  view.send(CommentActionTaken(RangeCommentTyped("Too strict?")))
  assert_eq(view.model.card_composer(), None)
  assert_eq(view.model.comments.drafts.composer, RangeComposer)
  view.send(CommentActionTaken(CardComposerOpened("section-0")))
  assert_eq(view.model.range_composer(), None)
  assert_eq(card_text(view.model), Some("Is this step still needed?"))
  assert_eq(
    view.model.comments.drafts.range.map(draft => draft.text),
    Some("Too strict?"),
  )
}

///|
test "Cancel closes the composer, clears its text and calls no command" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  view.send(CommentActionTaken(CardComposerOpened("section-0")))
  view.send(CommentActionTaken(NewCommentTyped("Needs a diagram.")))
  view.send(CommentActionTaken(ComposerCancelled))
  assert_eq(view.model.card_composer(), None)
  assert_eq(ready_panel(view.model).draft, "")
  let range = @text.TextRange(start=19, end=39)
  view.send(CommentActionTaken(RangeCommentStarted(range)))
  view.send(CommentActionTaken(RangeCommentTyped("Too strict?")))
  view.send(CommentActionTaken(ComposerCancelled))
  assert_eq(view.model.range_composer(), None)
  assert_eq(view.model.comments.drafts.range, None)
  assert_eq(view.waiting().contains(@app.wire_name("add_comment")), false)
}

///|
test "a reply keeps a card draft that was cancelled and typed again with the same text" {
  let (view, workspace) = comments_view()
  view.reply_text(proposal_text)
  view.send_card_comment("section-0", "Is this step still needed?")
  view.send(CommentActionTaken(ComposerCancelled))
  view.send(CommentActionTaken(CardComposerOpened("section-0")))
  view.send(CommentActionTaken(NewCommentTyped("Is this step still needed?")))
  view.reply(
    "add_comment",
    sample_comments(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  assert_eq(card_text(view.model), Some("Is this step still needed?"))
}

///|
test "a reply keeps a card draft that changed only in white space" {
  let (view, workspace) = comments_view()
  view.reply_text(proposal_text)
  view.send_card_comment("section-0", "Needs a diagram.")
  view.send(CommentActionTaken(NewCommentTyped("Needs a diagram. ")))
  view.reply(
    "add_comment",
    sample_comments(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  assert_eq(card_text(view.model), Some("Needs a diagram. "))
}

///|
test "a reply of a card comment closes its composer and clears its text" {
  let (view, workspace) = comments_view()
  view.reply_text(proposal_text)
  view.send_card_comment("section-0", "Needs a diagram.")
  let expected : @app.AddComment = {
    workspace: { project: id(1), workspace, },
    target: Document(path=proposal_path),
    text: "Needs a diagram.",
  }
  assert_eq(view.request("add_comment"), expected.to_json())
  view.reply(
    "add_comment",
    sample_comments(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  assert_eq(view.model.card_composer(), None)
  assert_eq(ready_panel(view.model).draft, "")
}

///|
test "the reply of a range comment does not close a card composer" {
  let (view, workspace) = comments_view()
  view.reply_text(proposal_text)
  let range = @text.TextRange(start=19, end=39)
  view.send(CommentActionTaken(RangeCommentStarted(range)))
  view.send(CommentActionTaken(RangeCommentTyped("Is this floor too strict?")))
  view.send(CommentActionTaken(RangeCommentSubmitted))
  view.send(CommentActionTaken(CardComposerOpened("section-0")))
  view.send(CommentActionTaken(NewCommentTyped("And a table.")))
  view.reply(
    "add_comment",
    sample_comments(workspace, [range_thread(1, "SHALL be at least 80")]),
  )
  assert_eq(card_text(view.model), Some("And a table."))
  // The range draft had the sent revision, so the reply cleared it.
  assert_eq(view.model.comments.drafts.range, None)
}

///|
test "a refused range comment keeps the composer open with its text and the message" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  let range = @text.TextRange(start=19, end=39)
  view.send(CommentActionTaken(RangeCommentStarted(range)))
  view.send(CommentActionTaken(RangeCommentTyped("Is this floor too strict?")))
  view.send(CommentActionTaken(RangeCommentSubmitted))
  view.refuse("add_comment", "The text at the range changed.")
  guard view.model.range_composer() is Some((_, composer)) else {
    fail("the range composer closed")
  }
  assert_eq(composer.text, "Is this floor too strict?")
  assert_eq(
    composer.error,
    Some("The server did not save the change: The text at the range changed."),
  )
  assert_eq(ready_panel(view.model).error, None)
}

///|
test "a refusal after Cancel shows in the Comments tab and opens no composer" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  view.send_card_comment("section-0", "Needs a diagram.")
  view.send(CommentActionTaken(ComposerCancelled))
  view.refuse("add_comment", "The document changed.")
  assert_eq(view.model.comments.drafts.composer, NoComposer)
  assert_eq(view.model.comments.drafts.composer_error, None)
  assert_eq(
    ready_panel(view.model).error,
    Some("The server did not save the change: The document changed."),
  )
}

///|
test "a refusal after a move to another card shows in the Comments tab" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  view.send_card_comment("section-0", "Needs a diagram.")
  view.send(CommentActionTaken(CardComposerOpened("section-1")))
  view.refuse("add_comment", "The document changed.")
  guard view.model.card_composer() is Some((card, composer)) else {
    fail("the card composer closed")
  }
  assert_eq(card, "section-1")
  assert_eq(composer.error, None)
  assert_eq(composer.text, "Needs a diagram.")
  assert_eq(
    ready_panel(view.model).error,
    Some("The server did not save the change: The document changed."),
  )
}

///|
test "a refusal after a switch of document shows in the Comments tab" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  view.send_card_comment("section-0", "Needs a diagram.")
  view.send(LiveSpecOpened(0))
  guard view.model.open_comment_document() is Some(WorkspaceDocument(key)) else {
    fail("no open document")
  }
  assert_eq(key.path, "openspec/specs/contracts/commands/spec.md")
  view.refuse("add_comment", "The document changed.")
  assert_eq(view.model.comments.drafts.composer_error, None)
  assert_eq(
    ready_panel(view.model).error,
    Some("The server did not save the change: The document changed."),
  )
}

///|
/// A thread on `exact` with no position, so that `anchor` finds it by its
/// text.
fn quote_thread(n : Int32, exact : String) -> @app.WireCommentThread {
  {
    ..range_thread(n, exact),
    range: Some({ exact, prefix: "", suffix: "", position: None, }),
  }
}

///|
test "the marks of a Knowledge Base view count the lines after the frontmatter" {
  let source : ReadOnlyArray[String] = [
    "---", "title: Guide", "---", "# Guide", "", "Ana adds `commenting` here.",
  ]
  let body : ReadOnlyArray[String] = [
    "# Guide", "", "Ana adds `commenting` here.",
  ]
  let text = @text.document_text(source.iter().collect().join("\n") + "\n")
  assert_eq(frontmatter_offset(source, body), Some(3))
  // Lines that are not the end of the source have no offset.
  assert_eq(frontmatter_offset(source, ["# Other"]), None)
  let marks = prose_marks_of(
    text,
    [quote_thread(1, "`commenting`"), quote_thread(2, "title: Guide")],
    rendered=body,
    offset=3,
    focused=Some(comment_id(1)),
  )
  // The thread in the frontmatter has no mark.
  assert_eq(marks.length(), 1)
  assert_eq(marks[0].id.as_str(), comment_id(1).to_string())
  assert_eq(marks[0].line, 2)
  assert_eq(marks[0].quote, "`commenting`")
  assert_eq(marks[0].selected, true)
}

///|
test "rendered lines that are not the lines of the text give no marks" {
  let text = @text.document_text(proposal_text)
  let threads : ReadOnlyArray[@app.WireCommentThread] = [
    quote_thread(1, "SHALL be at least 80"),
  ]
  let lines : ReadOnlyArray[String] = [
    "# Add thing", "", "The floor SHALL be at least 80 percent.",
  ]
  let same = prose_marks_of(
    text,
    threads,
    rendered=lines,
    offset=0,
    focused=None,
  )
  assert_eq(same.length(), 1)
  assert_eq(same[0].line, 2)
  assert_eq(same[0].selected, false)
  // The file changed between the two loads.
  let changed : ReadOnlyArray[String] = [
    "# Add thing", "", "The floor SHALL be at least 85 percent.",
  ]
  assert_eq(
    prose_marks_of(text, threads, rendered=changed, offset=0, focused=None).length(),
    0,
  )
  // A CR at the end of each line and the last line break are the same lines.
  let crlf = @text.document_text(
    proposal_text.replace_all(old="\n", new="\r\n"),
  )
  assert_eq(
    prose_marks_of(crlf, threads, rendered=lines, offset=0, focused=None).length(),
    1,
  )
}

///|
test "a refused text gives no marks in Structured and Preview, and the Comments tab keeps the threads" {
  let (view, _) = comments_view()
  view.refuse("read_document_text", "The file is larger than 2 MiB.")
  let lines : ReadOnlyArray[String] = [
    "# Add thing", "", "The floor SHALL be at least 80 percent.",
  ]
  assert_eq(view.model.prose_marks(lines).length(), 0)
  assert_eq(ready_panel(view.model).threads.length(), 1)
  // With the text, the same view has the mark of the thread.
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  let marks = view.model.prose_marks(lines)
  assert_eq(marks.length(), 1)
  assert_eq(marks[0].quote, "SHALL be at least 80")
}

///|
test "a change of reading mode closes the composer, and a refusal then shows in the Comments tab" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  view.send_card_comment("section-0", "Needs a diagram.")
  view.send(ReadModeChosen(Preview))
  // Preview draws no card, so no composer is open. The draft keeps its text.
  assert_eq(view.model.comments.drafts.composer, NoComposer)
  assert_eq(view.model.comments.drafts.document, "Needs a diagram.")
  view.refuse("add_comment", "The document changed.")
  assert_eq(view.model.comments.drafts.composer_error, None)
  assert_eq(
    ready_panel(view.model).error,
    Some("The server did not save the change: The document changed."),
  )
}

///|
test "a click on a quote closes the card composer, and a refusal then shows in the Comments tab" {
  let (view, _) = comments_view()
  view.reply_text(proposal_text)
  view.send_card_comment("section-0", "Needs a diagram.")
  view.send(CommentActionTaken(QuoteChosen(comment_id(1))))
  assert_eq(view.model.read_mode, Source)
  // Source draws no card, so no composer is open. The draft keeps its text.
  assert_eq(view.model.comments.drafts.composer, NoComposer)
  assert_eq(view.model.comments.drafts.document, "Needs a diagram.")
  view.refuse("add_comment", "The document changed.")
  assert_eq(view.model.comments.drafts.composer_error, None)
  assert_eq(
    ready_panel(view.model).error,
    Some("The server did not save the change: The document changed."),
  )
}

///|
test "a click on a quote in Source mode keeps the range composer" {
  let (view, _) = comments_view()
  view.send(ReadModeChosen(Source))
  view.reply_text(proposal_text)
  let range = @text.TextRange(start=19, end=39)
  view.send(CommentActionTaken(RangeCommentStarted(range)))
  view.send(CommentActionTaken(RangeCommentTyped("Is this floor too strict?")))
  view.send(CommentActionTaken(QuoteChosen(comment_id(1))))
  guard view.model.range_composer() is Some((_, composer)) else {
    fail("no range composer")
  }
  assert_eq(composer.text, "Is this floor too strict?")
}

///|
test "a range composer closes when Source mode is left, and the same mode keeps it" {
  let (view, _) = comments_view()
  view.send(ReadModeChosen(Source))
  view.reply_text(proposal_text)
  let range = @text.TextRange(start=19, end=39)
  view.send(CommentActionTaken(RangeCommentStarted(range)))
  view.send(CommentActionTaken(RangeCommentTyped("Is this floor too strict?")))
  view.send(ReadModeChosen(Source))
  assert_true(view.model.range_composer() is Some(_))
  view.send(CommentActionTaken(RangeCommentSubmitted))
  view.send(ReadModeChosen(Structured))
  assert_eq(view.model.range_composer(), None)
  view.refuse("add_comment", "The text at the range changed.")
  assert_eq(
    ready_panel(view.model).error,
    Some("The server did not save the change: The text at the range changed."),
  )
  // The range draft keeps its text for the next composer on it. The refusal
  // read the text again.
  view.send(ReadModeChosen(Source))
  view.reply_text(proposal_text)
  view.send(CommentActionTaken(RangeCommentStarted(range)))
  guard view.model.range_composer() is Some((_, composer)) else {
    fail("no range composer")
  }
  assert_eq(composer.text, "Is this floor too strict?")
}
