///|
fn test_note(n : Int32, text : String) -> @app.WireNote {
  let suffix = n.to_string().pad_start(26, '0')
  let id = @app.NoteId("urn:mc:note:\{suffix}") catch {
    _ => abort("test note id")
  }
  { id, by: "human:ana@example.org", at: "2026-12-06T14:03:11.250Z", text, }
}

///|
fn test_thread(
  n : Int32,
  state~ : @app.ThreadState = Open,
  exact? : String,
) -> @app.WireNoteThread {
  {
    state,
    range: exact.map(exact => { exact, prefix: "", suffix: "", position: None, }),
    root: test_note(n, "Is this floor too strict?"),
    replies: [test_note(n + 1, "Yes.")],
  }
}

///|
fn test_panel(
  threads~ : ReadOnlyArray[NoteThreadView] = [],
  detached~ : ReadOnlyArray[DetachedChoice] = [],
  problems~ : ReadOnlyArray[String] = [],
  range_quote? : String,
  writing~ : Bool = false,
) -> NotesPanel {
  {
    path: "openspec/changes/add-thing/proposal.md",
    threads,
    draft: "",
    range_quote,
    workspace_threads: 3,
    detached,
    problems,
    error: None,
    writing,
  }
}

///|
fn section_html(section : NotesSection) -> String {
  notes_section(section, _ => @cmd.none).render_to_string()
}

///|
test "the Notes section with no notes shows its empty text, the form and the link to Review" {
  let html = section_html(NotesReady(test_panel()))
  assert_true(html.contains(">Notes<"))
  assert_true(html.contains("This document has no notes yet."))
  assert_true(html.contains("Write a note on this document"))
  assert_true(html.contains("Add note"))
  assert_true(html.contains("All notes in Review (3 threads)"))
  assert_false(html.contains("mc-note-thread\""))
  assert_false(html.contains("have no document"))
}

///|
test "the Notes section shows threads with their states, quotes and reply forms" {
  let html = section_html(
    NotesReady(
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
  let anchored = note_thread_card(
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
  assert_false(html.contains("This document has no notes yet."))
}

///|
test "a range draft changes the form, and a write disables it" {
  let html = section_html(
    NotesReady(test_panel(range_quote="SHALL be at least 80", writing=true)),
  )
  assert_true(html.contains("Write a note on the selected text"))
  assert_true(html.contains("Note on the whole document"))
  assert_true(html.contains("Saving…"))
}

///|
test "detached resources and problems are visible in the Notes section" {
  let resource = @app.ResourceId("urn:mc:res:00000000000000000000000009") catch {
    _ => abort("test resource id")
  }
  let html = section_html(
    NotesReady(
      test_panel(detached=[{ resource, last_path: None, thread_count: 2, }], problems=[
        "notes.jsonl is larger than 16 MiB.",
      ]),
    ),
  )
  assert_true(html.contains("1 resource with notes has no document."))
  assert_true(html.contains("Its path is not known."))
  assert_true(html.contains("Attach to this document"))
  assert_true(html.contains("1 problem with the notes"))
  assert_true(html.contains("notes.jsonl is larger than 16 MiB."))
}

///|
test "the Notes section explains a mounted document, a load and a failure" {
  assert_true(
    section_html(NotesUnavailable).contains(
      "Notes are not available for this document, because it is from a mount outside the workspace.",
    ),
  )
  assert_true(section_html(NotesLoading).contains("Loading notes…"))
  assert_true(
    section_html(NotesFailed("no answer")).contains(
      "The notes did not load: no answer",
    ),
  )
  assert_true(
    source_ranges_unavailable_notice("The file is too large.")
    .render_to_string()
    .contains(
      "Notes on a range of text are not available for this document. The file is too large.",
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
