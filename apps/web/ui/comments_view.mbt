// The views of the notes of a workspace: the `Notes` section of an inspector
// panel and the thread cards that the `Notes` surface of Review also shows.
// Zero browser FFI: each control gives a `NoteAction` to an injected callback.

///|
/// What a person does with the notes. The shell changes each action into a
/// message of the state.
#derive(Eq, Debug)
pub(all) enum NoteAction {
  /// The text of the new note changed.
  NewNoteTyped(String)
  /// The person sends the new note: on the range of text that waits for a
  /// note, or else on the open document.
  NewNoteSubmitted
  /// The person removes the range of text from the new note, so that the
  /// note is on the full document.
  RangeNoteCleared
  /// The text of the reply to a thread changed.
  ReplyTyped(@app.NoteId, String)
  /// The person sends the reply to a thread.
  ReplySubmitted(@app.NoteId)
  /// The person resolves a thread or opens it again.
  ThreadStateChosen(@app.NoteId, @app.ThreadState)
  /// The person attaches a detached resource to the file at the path.
  ResourceAttached(@app.ResourceId, String)
  /// The person clicks the quote of a thread, to see its mark in Source mode.
  QuoteChosen(@app.NoteId)
  /// The person opens the `Notes` surface of Review.
  NotesSurfaceOpened
  /// The selection in the Source view can have changed.
  SourceSelectionChanged
  /// The person asks for a note on the selected range of the Source view.
  RangeNoteStarted(@text.TextRange)
  /// The person clicks a mark of the Source view.
  SourceMarkChosen(SourceMarkId)
}

///|
pub extend NoteAction with Eq::{equal, not_equal}

///|
pub extend NoteAction with @debug.Debug::{to_repr}

///|
/// Where a thread is in the open document.
#derive(Eq, Debug)
pub(all) enum ThreadPlace {
  /// The thread is on the full document.
  OnDocument
  /// The quote of the thread is at this range of the text that Source mode
  /// shows.
  OnRange(@text.TextRange)
  /// The quote of the thread is not in the text of the document now.
  TextChanged
  /// The thread is on a range, and the UI did not look for its quote: the
  /// document is not open, or its text is not loaded.
  QuoteOnly
}

///|
pub extend ThreadPlace with Eq::{equal, not_equal}

///|
pub extend ThreadPlace with @debug.Debug::{to_repr}

///|
/// A thread as a card shows it.
#derive(Eq, Debug)
pub(all) struct NoteThreadView {
  thread : @app.WireNoteThread
  place : ThreadPlace
  /// The text of the reply that the person writes.
  reply_draft : String
  /// The person came to this thread from its mark.
  focused : Bool
}

///|
pub extend NoteThreadView with Eq::{equal, not_equal}

///|
pub extend NoteThreadView with @debug.Debug::{to_repr}

///|
/// A detached resource that the `Notes` section can attach to the open
/// document.
#derive(Eq, Debug)
pub(all) struct DetachedChoice {
  resource : @app.ResourceId
  /// The last path of the resource, when the logs have one.
  last_path : String?
  /// The number of threads of the resource.
  thread_count : Int32
}

///|
pub extend DetachedChoice with Eq::{equal, not_equal}

///|
pub extend DetachedChoice with @debug.Debug::{to_repr}

///|
/// The content of the `Notes` section of a document in the workspace tree.
#derive(Eq, Debug)
pub(all) struct NotesPanel {
  /// The path of the open document, relative to the workspace root.
  path : String
  threads : ReadOnlyArray[NoteThreadView]
  /// The text of the new note.
  draft : String
  /// The text of the range that waits for a new note, when there is one.
  range_quote : String?
  /// The number of threads of the workspace, for the link to the surface.
  workspace_threads : Int32
  detached : ReadOnlyArray[DetachedChoice]
  /// What the server could not read or use.
  problems : ReadOnlyArray[String]
  /// The failure of the last command, as text for people.
  error : String?
  /// A command of the notes waits for the server.
  writing : Bool
}

///|
pub extend NotesPanel with Eq::{equal, not_equal}

///|
pub extend NotesPanel with @debug.Debug::{to_repr}

///|
/// The state of the `Notes` section of the open document.
#derive(Eq, Debug)
pub(all) enum NotesSection {
  /// The document is from a mount outside the workspace tree.
  NotesUnavailable
  /// The notes of the workspace are not loaded yet.
  NotesLoading
  /// The notes of the workspace did not load.
  NotesFailed(String)
  NotesReady(NotesPanel)
}

///|
pub extend NotesSection with Eq::{equal, not_equal}

///|
pub extend NotesSection with @debug.Debug::{to_repr}

///|
/// The DOM id of the field of a new note.
pub let note_draft_id : String = "mc-note-draft"

///|
/// The DOM id of the card of a thread.
pub fn note_thread_element_id(thread : @app.NoteId) -> String {
  "mc-note-thread-\{thread}"
}

///|
/// The DOM id of the reply field of a thread.
fn note_reply_id(thread : @app.NoteId) -> String {
  "mc-note-reply-\{thread}"
}

///|
/// The name of an actor for people: the part after its scheme, such as
/// `ana@example.org` for `human:ana@example.org`.
pub fn note_actor_label(actor : String) -> String {
  match actor.find(":") {
    Some(at) if at + 1 < actor.length() => actor[at + 1:].to_owned()
    _ => actor
  }
}

///|
/// An RFC 3339 UTC time such as `2026-12-06T14:03:11.250Z` as
/// `2026-12-06 14:03 UTC`. Other text stays as it is.
pub fn note_time_label(at : String) -> String {
  let chars = at.to_array()
  guard chars.length() >= 16 && chars[10] == 'T' && chars[13] == ':' else {
    return at
  }
  let date = String::from_array(chars[0:10])
  let time = String::from_array(chars[11:16])
  "\{date} \{time} UTC"
}

///|
fn thread_count_label(count : Int32) -> String {
  if count == 1 {
    "1 thread"
  } else {
    "\{count} threads"
  }
}

///|
fn note_entry(note : @app.WireNote, reply~ : Bool) -> @html.Html {
  @html.div(class=if reply { "mc-note mc-note-reply" } else { "mc-note" }, [
    @html.div(class="mc-note-meta", [
      @html.strong(note_actor_label(note.by)),
      @html.time(datetime=note.at, note_time_label(note.at)),
    ]),
    @html.p(class="mc-note-body", note.text),
  ])
}

///|
/// The quote of a range thread. An anchored quote is a button that shows its
/// mark in Source mode.
fn note_quote(
  thread : @app.WireNoteThread,
  place : ThreadPlace,
  on : (NoteAction) -> @cmd.Cmd,
) -> @html.Html {
  guard thread.range is Some(range) else { return @html.nothing }
  let quote = @html.blockquote(class="mc-note-quote", range.exact)
  match place {
    OnRange(_) =>
      @html.button(
        type_="button",
        class="mc-note-quote-btn",
        title="Show this text in Source mode",
        attrs=@html.Attrs::build().aria_label(
          "Show the quoted text in Source mode",
        ),
        on_click=on(QuoteChosen(thread.id())),
        quote,
      )
    TextChanged =>
      @html.div(class="mc-note-quote-changed", [
        quote,
        @html.p(class="mc-note-changed", [
          @assets.decorative_icon(Warning, size=Xs),
          @html.span("The text changed. The document no longer has this quote."),
        ]),
      ])
    OnDocument | QuoteOnly => quote
  }
}

///|
/// The card of one thread: its state, its quote, its notes, a reply field and
/// the control that resolves the thread or opens it again.
pub fn note_thread_card(
  view : NoteThreadView,
  on : (NoteAction) -> @cmd.Cmd,
  writing~ : Bool = false,
) -> @html.Html {
  let thread = view.thread
  let id = thread.id()
  let resolved = thread.state is Resolved
  let state_pill = if resolved {
    @html.span(class="mc-pill-good", "Resolved")
  } else {
    @html.span(class="mc-pill-warn", "Open")
  }
  let toggle = @rui.button(
    variant=Ghost,
    size=Sm,
    type_="button",
    attrs=enabled_attrs(!writing),
    on_click=if writing {
      @cmd.none
    } else {
      on(ThreadStateChosen(id, if resolved { Open } else { Resolved }))
    },
    if resolved {
      [@assets.decorative_icon(RotateCcw, size=Xs), @html.span("Reopen")]
    } else {
      [@assets.decorative_icon(Check, size=Xs), @html.span("Resolve")]
    },
  )
  let can_reply = !writing && !view.reply_draft.trim().is_empty()
  let reply_form = @html.form(
    class="mc-note-form",
    on_submit=if can_reply { on(ReplySubmitted(id)) } else { @cmd.none },
    [
      @rui.textarea(
        id=note_reply_id(id),
        class="mc-note-input",
        rows=1,
        value=view.reply_draft,
        placeholder="Reply",
        attrs=@html.Attrs::build().aria_label("Reply to this thread"),
        on_input=@cmd.Emit(text => on(ReplyTyped(id, text))),
      ),
      @rui.button(
        variant=Outline,
        size=Sm,
        type_="submit",
        attrs=enabled_attrs(can_reply),
        "Reply",
      ),
    ],
  )
  let entries = [note_entry(thread.root, reply=false)]
  for reply in thread.replies {
    entries.push(note_entry(reply, reply=true))
  }
  let class_name = match (resolved, view.focused) {
    (true, true) => "mc-note-thread resolved focused"
    (true, false) => "mc-note-thread resolved"
    (false, true) => "mc-note-thread focused"
    (false, false) => "mc-note-thread"
  }
  @html.article(
    id=note_thread_element_id(id),
    class=class_name,
    attrs=@html.Attrs::build()
      .data_set("thread-state", if resolved { "resolved" } else { "open" })
      .tabindex(-1),
    [
      @html.div(class="mc-note-thread-head", [
        state_pill,
        if thread.range is Some(_) {
          @html.span(class="mc-chip-tag", "Text range")
        } else {
          @html.span(class="mc-chip-tag", "Document")
        },
        @html.span(class="mc-note-thread-spacer", @html.nothing),
        toggle,
      ]),
      note_quote(thread, view.place, on),
      @html.fragment(entries),
      reply_form,
    ],
  )
}

///|
/// The list of problems of a reply of the notes commands.
pub fn note_problems(problems : ReadOnlyArray[String]) -> @html.Html {
  guard !problems.is_empty() else { return @html.nothing }
  @html.div(
    class="mc-note-problems",
    attrs=@html.Attrs::build().role("status"),
    [
      @html.span(
        class="mc-note-problems-title",
        if problems.length() == 1 {
          "1 problem with the notes"
        } else {
          "\{problems.length()} problems with the notes"
        },
      ),
      @html.ul(problems.iter().map(problem => @html.li(problem)).to_array()),
    ],
  )
}

///|
fn new_note_form(
  panel : NotesPanel,
  on : (NoteAction) -> @cmd.Cmd,
) -> @html.Html {
  let can_send = !panel.writing && !panel.draft.trim().is_empty()
  let (placeholder, label) = match panel.range_quote {
    Some(_) =>
      ("Write a note on the selected text", "New note on the selected text")
    None => ("Write a note on this document", "New note on this document")
  }
  @html.form(
    class="mc-note-form mc-note-new",
    on_submit=if can_send { on(NewNoteSubmitted) } else { @cmd.none },
    [
      match panel.range_quote {
        Some(quote) =>
          @html.div(class="mc-note-range", [
            @html.blockquote(class="mc-note-quote", quote),
            @rui.button(
              variant=Ghost,
              size=Sm,
              type_="button",
              on_click=on(RangeNoteCleared),
              "Note on the whole document",
            ),
          ])
        None => @html.nothing
      },
      @rui.textarea(
        id=note_draft_id,
        class="mc-note-input",
        rows=2,
        value=panel.draft,
        placeholder~,
        attrs=@html.Attrs::build().aria_label(label),
        on_input=@cmd.Emit(text => on(NewNoteTyped(text))),
      ),
      @html.div(class="mc-note-form-row", [
        @rui.button(
          size=Sm,
          type_="submit",
          attrs=enabled_attrs(can_send),
          if panel.writing {
            "Saving…"
          } else {
            "Add note"
          },
        ),
      ]),
    ],
  )
}

///|
fn detached_rows(
  panel : NotesPanel,
  on : (NoteAction) -> @cmd.Cmd,
) -> @html.Html {
  guard !panel.detached.is_empty() else { return @html.nothing }
  let count = panel.detached.length()
  @html.div(class="mc-note-detached", [
    @html.p(
      class="mc-note-detached-title",
      if count == 1 {
        "1 resource with notes has no document."
      } else {
        "\{count} resources with notes have no document."
      },
    ),
    @html.ul(
      panel.detached
      .iter()
      .map(choice => {
        let where_ = match choice.last_path {
          Some(path) => @html.code(path)
          None => @html.span("Its path is not known.")
        }
        @html.li([
          @html.div(class="mc-note-detached-text", [
            where_,
            @html.span(
              class="mc-note-detached-count",
              thread_count_label(choice.thread_count),
            ),
          ]),
          @rui.button(
            variant=Outline,
            size=Sm,
            type_="button",
            attrs=enabled_attrs(!panel.writing).aria_label(
              "Attach the notes of \{choice.last_path.unwrap_or("a resource with no path")} to this document",
            ),
            on_click=if panel.writing {
              @cmd.none
            } else {
              on(ResourceAttached(choice.resource, panel.path))
            },
            [
              @assets.decorative_icon(Link, size=Xs),
              @html.span("Attach to this document"),
            ],
          ),
        ])
      })
      .to_array(),
    ),
  ])
}

///|
/// The `Notes` section at the end of an inspector panel: the threads of the
/// open document, a field for a new note, the problems of the server, the
/// detached resources and a link to the `Notes` surface of Review.
pub fn notes_section(
  section : NotesSection,
  on : (NoteAction) -> @cmd.Cmd,
) -> @html.Html {
  let body : Array[@html.Html] = match section {
    NotesUnavailable =>
      [
        @html.p(
          class="mc-note-empty",
          "Notes are not available for this document, because it is from a mount outside the workspace.",
        ),
      ]
    NotesLoading => [@html.p(class="mc-note-empty", "Loading notes…")]
    NotesFailed(message) =>
      [
        @html.p(
          class="mc-note-error",
          attrs=@html.Attrs::build().role("alert"),
          "The notes did not load: \{message}",
        ),
      ]
    NotesReady(panel) => {
      let items : Array[@html.Html] = [
        @html.button(
          type_="button",
          class="mc-note-surface-link",
          on_click=on(NotesSurfaceOpened),
          "All notes in Review (\{thread_count_label(panel.workspace_threads)})",
        ),
        note_problems(panel.problems),
      ]
      if panel.threads.is_empty() {
        items.push(
          @html.p(class="mc-note-empty", "This document has no notes yet."),
        )
      } else {
        items.push(
          @html.div(
            class="mc-note-threads",
            panel.threads
            .iter()
            .map(view => note_thread_card(view, on, writing=panel.writing))
            .to_array(),
          ),
        )
      }
      if panel.error is Some(message) {
        items.push(
          @html.p(
            class="mc-note-error",
            attrs=@html.Attrs::build().role("alert"),
            message,
          ),
        )
      }
      items.push(new_note_form(panel, on))
      items.push(detached_rows(panel, on))
      items
    }
  }
  let count = match section {
    NotesReady(panel) if !panel.threads.is_empty() =>
      @html.span(
        class="mc-note-count",
        thread_count_label(panel.threads.length()),
      )
    _ => @html.nothing
  }
  @html.section(
    class="mc-notes",
    attrs=@html.Attrs::build().aria_labelledby("mc-notes-title"),
    [
      @html.div(class="mc-notes-head", [
        @html.h3(id="mc-notes-title", class="mc-notes-title", "Notes"),
        count,
      ]),
      @html.fragment(body),
    ],
  )
}

///|
/// The notice above a Source view whose text the server refused: notes on a
/// range are not available for the document. `reason` is the text of the
/// server.
pub fn source_ranges_unavailable_notice(reason : String) -> @html.Html {
  @html.p(class="mc-source-notice", attrs=@html.Attrs::build().role("status"), [
    @assets.decorative_icon(Warning, size=Xs),
    @html.span(
      "Notes on a range of text are not available for this document. \{reason}",
    ),
  ])
}
