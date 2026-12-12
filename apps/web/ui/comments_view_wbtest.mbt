///|
fn test_comment(n : Int32, text : String) -> @app.WireComment {
  let suffix = n.to_string().pad_start(26, '0')
  let id = @app.CommentId("urn:mc:comment:\{suffix}") catch {
    _ => abort("test comment id")
  }
  { id, by: "human:ana@example.org", at: "2026-12-06T14:03:11.250Z", text, }
}

///|
fn test_thread(
  n : Int32,
  state~ : @app.ThreadState = Open,
  exact? : String,
) -> @app.WireCommentThread {
  {
    state,
    range: exact.map(exact => { exact, prefix: "", suffix: "", position: None, }),
    root: test_comment(n, "Is this floor too strict?"),
    preview: None,
    replies: [test_comment(n + 1, "Yes.")],
  }
}

///|
fn test_panel(
  threads~ : ReadOnlyArray[CommentThreadView] = [],
  detached~ : ReadOnlyArray[DetachedChoice] = [],
  problems~ : ReadOnlyArray[String] = [],
  notes_log~ : @app.NotesLog = NoNotesLog,
  error? : String,
  writing~ : Bool = false,
) -> CommentsPanel {
  {
    path: "openspec/changes/add-thing/proposal.md",
    threads,
    draft: "",
    workspace_threads: 3,
    preview_snapshot: None,
    detached,
    problems,
    notes_log,
    error,
    writing,
  }
}

///|
fn section_html(section : CommentsSection) -> String {
  comments_section(section, _ => @cmd.none).render_to_string()
}

///|
test "the Comments section with no comments shows its empty text, the form and the link to Review" {
  let html = section_html(CommentsReady(test_panel()))
  assert_true(html.contains("aria-label=\"Comments\""))
  assert_true(html.contains("This document has no comments yet."))
  assert_true(html.contains("Write a comment on this document"))
  assert_true(html.contains("Add comment"))
  assert_true(html.contains("All comments in Review (3 threads)"))
  assert_false(html.contains("mc-comment-thread\""))
  assert_false(html.contains("have no document"))
}

///|
test "the Comments section shows threads with their states, quotes and reply forms" {
  let html = section_html(
    CommentsReady(
      test_panel(threads=[
        {
          thread: test_thread(1, exact="SHALL be at least 80"),
          place: QuoteOnly,
          reply_draft: "",
          focused: false,
        },
        {
          thread: test_thread(3, state=Resolved, exact="removed text"),
          place: TextChanged,
          reply_draft: "Draft",
          focused: true,
        },
        {
          thread: test_thread(5),
          place: OnDocument,
          reply_draft: "",
          focused: false,
        },
      ]),
    ),
  )
  assert_eq(count_of(html, ">Open<"), 2)
  assert_eq(count_of(html, ">Resolved<"), 1)
  assert_eq(count_of(html, ">Resolve<"), 2)
  assert_eq(count_of(html, ">Reopen<"), 1)
  assert_true(html.contains("SHALL be at least 80"))
  // Only an anchored quote leads to its mark.
  assert_false(html.contains("Show this text in Source mode"))
  let anchored = comment_thread_card(
    {
      thread: test_thread(1, exact="SHALL be at least 80"),
      place: OnRange(range_of(23, 43)),
      reply_draft: "",
      focused: false,
    },
    _ => @cmd.none,
  ).render_to_string()
  assert_true(anchored.contains("Show this text in Source mode"))
  assert_eq(
    count_of(html, "The text changed. The document no longer has this quote."),
    1,
  )
  assert_eq(count_of(html, "Reply to this thread"), 3)
  assert_true(html.contains("Is this floor too strict?"))
  assert_true(html.contains("ana@example.org"))
  assert_true(html.contains("2026-12-06 14:03 UTC"))
  assert_false(html.contains("This document has no comments yet."))
}

///|
test "the range composer shows the quote, Cancel and Add comment, and a write disables it" {
  let actions : Array[CommentAction] = []
  let on = action => {
    actions.push(action)
    @cmd.none
  }
  let range_view : ComposerView = {
    quote: Some("SHALL be at least 80"),
    text: "Too strict?",
    error: None,
    writing: false,
  }
  let range_html = inline_composer(range_view, on).render_to_string()
  let card_html = inline_composer(
    {
      ..range_view,
      quote: None,
      error: Some("The server did not save the change: no"),
    },
    on,
  ).render_to_string()
  let writing_html = inline_composer({ ..range_view, writing: true, }, on).render_to_string()
  assert_true(range_html.contains("SHALL be at least 80"))
  assert_true(range_html.contains("Write a comment on the selected text"))
  assert_true(range_html.contains(">Cancel<"))
  assert_true(range_html.contains(">Add comment<"))
  assert_true(range_html.contains("id=\"\{composer_input_id}\""))
  assert_true(actions.contains(RangeCommentSubmitted))
  assert_true(actions.contains(ComposerCancelled))
  assert_false(card_html.contains("mc-comment-quote"))
  assert_true(card_html.contains("Write a comment on this document"))
  assert_true(card_html.contains("The server did not save the change: no"))
  assert_true(actions.contains(NewCommentSubmitted))
  assert_true(writing_html.contains("Saving…"))
  // The form of the `Comments` tab is only for the whole document.
  let tab_html = section_html(CommentsReady(test_panel(writing=true)))
  assert_true(tab_html.contains("Write a comment on this document"))
  assert_false(tab_html.contains("selected text"))
  assert_true(tab_html.contains("Saving…"))
}

///|
test "detached resources and problems are visible in the Comments section" {
  let resource = @app.ResourceId("urn:mc:res:00000000000000000000000009") catch {
    _ => abort("test resource id")
  }
  let html = section_html(
    CommentsReady(
      test_panel(detached=[{ resource, last_path: None, thread_count: 2, }], problems=[
        "comments.jsonl is larger than 16 MiB.",
      ]),
    ),
  )
  assert_true(html.contains("1 resource with comments has no document."))
  assert_true(html.contains("Its path is not known."))
  assert_true(html.contains("Attach to this document"))
  assert_true(html.contains("1 problem with the comments"))
  assert_true(html.contains("comments.jsonl is larger than 16 MiB."))
}

///|
test "only a notes log that is a regular file has the Convert control" {
  let found = test_panel(
    problems=["Use Convert for .mission-control/notes.jsonl."],
    notes_log=NotesLogFound,
  )
  let found_html = section_html(CommentsReady(found))
  let writing_html = section_html(CommentsReady({ ..found, writing: true, }))
  let refused_html = section_html(
    CommentsReady({
      ..found,
      error: Some("The server did not save the change: no space"),
    }),
  )
  let blocked_html = section_html(
    CommentsReady(
      test_panel(
        problems=[".mission-control/notes.jsonl is not a regular file."],
        notes_log=NotesLogBlocked,
      ),
    ),
  )
  let none_html = section_html(CommentsReady(test_panel()))
  let actions : Array[CommentAction] = []
  let _ = notes_log_control(NotesLogFound, writing=false, action => {
    actions.push(action)
    @cmd.none
  })
  assert_true(found_html.contains("mc-notes-log-convert"))
  assert_true(found_html.contains(">Convert<"))
  assert_true(
    found_html.contains("Use Convert for .mission-control/notes.jsonl."),
  )
  assert_eq(actions, [NotesLogConvertChosen])
  // A write that waits disables the control.
  assert_true(writing_html.contains("mc-notes-log-convert"))
  assert_true(writing_html.contains("disabled"))
  // A refusal keeps the control and shows the message.
  assert_true(refused_html.contains(">Convert<"))
  assert_true(
    refused_html.contains("The server did not save the change: no space"),
  )
  // A path of another kind has its problem and no control.
  assert_true(blocked_html.contains("is not a regular file."))
  assert_false(blocked_html.contains("mc-notes-log-convert"))
  assert_false(none_html.contains("mc-notes-log-convert"))
}

///|
test "the Comments section explains a mounted document, a load and a failure" {
  assert_true(
    section_html(CommentsUnavailable).contains(
      "Comments are not available for this document, because it is from a mount outside the workspace.",
    ),
  )
  assert_true(section_html(CommentsLoading).contains("Loading comments…"))
  assert_true(
    section_html(CommentsFailed("no answer")).contains(
      "The comments did not load: no answer",
    ),
  )
  assert_true(
    source_ranges_unavailable_notice("The file is too large.")
    .render_to_string()
    .contains(
      "Comments on a range of text are not available for this document. The file is too large.",
    ),
  )
}

///|
test "source_kept_lines keeps every line of a short text" {
  assert_eq(source_kept_lines(501, [450], Some(450)), None)
}

///|
test "source_kept_lines keeps the head, the tail and the context of marks in a long text" {
  guard source_kept_lines(1000, [450, 0], Some(700)) is Some(kept) else {
    fail("a long text is clamped")
  }
  assert_true(kept[399])
  assert_false(kept[400])
  assert_false(kept[447])
  for line in 448..<=452 {
    assert_true(kept[line])
  }
  assert_false(kept[453])
  for line in 698..<=702 {
    assert_true(kept[line])
  }
  assert_false(kept[703])
  assert_false(kept[899])
  assert_true(kept[900])
  assert_true(kept[999])
}

///|
test "a mark in the skipped region of a long text stays in the Source view" {
  let source = Array::makei(620, i => "- line \{i}").join("\n")
  let text = @text.document_text(source)
  let start = text.position_of(line=450, utf16_column=2) catch {
    _ => abort("start")
  }
  let html = view_html(text, marks=[
    SourceMark(id=SourceMarkId("thread-1"), range=range_of(start, start + 4)),
  ])
  assert_true(html.contains("data-mark-id=\"thread-1\""))
  assert_true(html.contains("data-line=\"450\""))
  assert_true(html.contains("data-line=\"448\""))
  assert_false(html.contains("data-line=\"447\""))
  assert_true(html.contains("48 lines skipped"))
  assert_true(html.contains("67 lines skipped"))
}

///|
test "a refusal shows next to the Convert control while the notes log is there" {
  let threads : ReadOnlyArray[CommentThreadView] = [
    {
      thread: test_thread(1),
      place: OnDocument,
      reply_draft: "",
      focused: false,
    },
  ]
  let message = "The server did not save the change: no space"
  let found = section_html(
    CommentsReady(test_panel(threads~, notes_log=NotesLogFound, error=message)),
  )
  guard found.find("Convert the notes log") is Some(convert) &&
    found.find(message) is Some(error) &&
    found.find("mc-comment-threads") is Some(list) else {
    fail("the control, the refusal or the threads are missing")
  }
  assert_true(convert < error && error < list)
  // With no old log, the refusal stays after the threads, next to the form.
  let plain = section_html(CommentsReady(test_panel(threads~, error=message)))
  guard plain.find(message) is Some(error) &&
    plain.find("mc-comment-threads") is Some(list) else {
    fail("the refusal or the threads are missing")
  }
  assert_true(list < error)
}
