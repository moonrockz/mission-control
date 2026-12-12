// The views of the comments of a workspace: the `Comments` section of an inspector
// panel and the thread cards that the `Comments` surface of Review also shows.
// Zero browser FFI: each control gives a `CommentAction` to an injected callback.

///|
/// What a person does with the comments. The shell changes each action into a
/// message of the state.
#derive(Eq, Debug)
pub(all) enum CommentAction {
  /// The text of the new comment changed.
  NewCommentTyped(String)
  /// The person sends the new comment on the whole open document, from the
  /// form of the `Comments` tab or from a card composer.
  NewCommentSubmitted
  /// The text of the range composer changed.
  RangeCommentTyped(String)
  /// The person sends the comment of the range composer.
  RangeCommentSubmitted
  /// The person cancels the open inline composer.
  ComposerCancelled
  /// The person opens the composer of the card with this id.
  CardComposerOpened(String)
  /// The text of the reply to a thread changed.
  ReplyTyped(@app.CommentId, String)
  /// The person sends the reply to a thread.
  ReplySubmitted(@app.CommentId)
  /// The person resolves a thread or opens it again.
  ThreadStateChosen(@app.CommentId, @app.ThreadState)
  /// The person attaches a detached resource to the file at the path.
  ResourceAttached(@app.ResourceId, String)
  /// The person clicks the quote of a thread, to see its mark in Source mode.
  QuoteChosen(@app.CommentId)
  /// The person opens the `Comments` surface of Review.
  CommentsSurfaceOpened
  /// The selection in the Source view can have changed.
  SourceSelectionChanged
  /// The person asks for a comment on the selected range of the Source view.
  RangeCommentStarted(@text.TextRange)
  /// The person clicks a mark of the Source view.
  SourceMarkChosen(SourceMarkId)
  /// The person converts the old notes log of Mission Control 0.9.
  NotesLogConvertChosen
}

///|
pub extend CommentAction with Eq::{equal, not_equal}

///|
pub extend CommentAction with @debug.Debug::{to_repr}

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
  OtherPreview
}

///|
pub extend ThreadPlace with Eq::{equal, not_equal}

///|
pub extend ThreadPlace with @debug.Debug::{to_repr}

///|
/// A thread as a card shows it.
#derive(Eq, Debug)
pub(all) struct CommentThreadView {
  thread : @app.WireCommentThread
  place : ThreadPlace
  /// The text of the reply that the person writes.
  reply_draft : String
  /// The person came to this thread from its mark.
  focused : Bool
}

///|
pub extend CommentThreadView with Eq::{equal, not_equal}

///|
pub extend CommentThreadView with @debug.Debug::{to_repr}

///|
/// A detached resource that the `Comments` section can attach to the open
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
/// The content of the `Comments` section of a document in the workspace tree.
#derive(Eq, Debug)
pub(all) struct CommentsPanel {
  preview_snapshot : String?
  /// The path of the open document, relative to the workspace root.
  path : String
  threads : ReadOnlyArray[CommentThreadView]
  /// The text of the new comment on the whole document.
  draft : String
  /// The number of threads of the workspace, for the link to the surface.
  workspace_threads : Int32
  detached : ReadOnlyArray[DetachedChoice]
  /// What the server could not read or use.
  problems : ReadOnlyArray[String]
  /// The state of the old notes log of Mission Control 0.9.
  notes_log : @app.NotesLog
  /// The failure of the last command, as text for people.
  error : String?
  /// A command of the comments waits for the server.
  writing : Bool
}

///|
pub extend CommentsPanel with Eq::{equal, not_equal}

///|
pub extend CommentsPanel with @debug.Debug::{to_repr}

///|
/// The state of the `Comments` section of the open document.
#derive(Eq, Debug)
pub(all) enum CommentsSection {
  /// The document is from a mount outside the workspace tree.
  CommentsUnavailable
  /// The comments of the workspace are not loaded yet.
  CommentsLoading
  /// The comments of the workspace did not load.
  CommentsFailed(String)
  CommentsReady(CommentsPanel)
}

///|
pub extend CommentsSection with Eq::{equal, not_equal}

///|
pub extend CommentsSection with @debug.Debug::{to_repr}

///|
/// The DOM id of the field of a new comment.
pub let comment_draft_id : String = "mc-comment-draft"

///|
/// The DOM id of the card of a thread.
pub fn comment_thread_element_id(thread : @app.CommentId) -> String {
  "mc-comment-thread-\{thread}"
}

///|
/// The DOM id of the reply field of a thread.
fn comment_reply_id(thread : @app.CommentId) -> String {
  "mc-comment-reply-\{thread}"
}

///|
/// The name of an actor for people: the part after its scheme, such as
/// `ana@example.org` for `human:ana@example.org`.
pub fn comment_actor_label(actor : String) -> String {
  match actor.find(":") {
    Some(at) if at + 1 < actor.length() => actor[at + 1:].to_owned()
    _ => actor
  }
}

///|
/// An RFC 3339 UTC time such as `2026-12-06T14:03:11.250Z` as
/// `2026-12-06 14:03 UTC`. Other text stays as it is.
pub fn comment_time_label(at : String) -> String {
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
fn comment_entry(comment : @app.WireComment, reply~ : Bool) -> @html.Html {
  @html.div(
    class=if reply { "mc-comment mc-comment-reply" } else { "mc-comment" },
    [
      @html.div(class="mc-comment-meta", [
        @html.strong(comment_actor_label(comment.by)),
        @html.time(datetime=comment.at, comment_time_label(comment.at)),
      ]),
      @html.p(class="mc-comment-body", comment.text),
    ],
  )
}

///|
/// The quote of a range thread. An anchored quote is a button that shows its
/// mark in Source mode.
fn comment_quote(
  thread : @app.WireCommentThread,
  place : ThreadPlace,
  on : (CommentAction) -> @cmd.Cmd,
) -> @html.Html {
  guard thread.range is Some(range) else { return @html.nothing }
  let quote = @html.blockquote(class="mc-comment-quote", range.exact)
  match place {
    OnRange(_) =>
      @html.button(
        type_="button",
        class="mc-comment-quote-btn",
        title="Show this text in Source mode",
        attrs=@html.Attrs::build().aria_label(
          "Show the quoted text in Source mode",
        ),
        on_click=on(QuoteChosen(thread.id())),
        quote,
      )
    TextChanged =>
      @html.div(class="mc-comment-quote-changed", [
        quote,
        @html.p(class="mc-comment-changed", [
          @assets.decorative_icon(Warning, size=Xs),
          @html.span("The text changed. The document no longer has this quote."),
        ]),
      ])
    OnDocument | QuoteOnly | OtherPreview => quote
  }
}

///|
/// The card of one thread: its state, its quote, its comments, a reply field and
/// the control that resolves the thread or opens it again.
pub fn comment_thread_card(
  view : CommentThreadView,
  on : (CommentAction) -> @cmd.Cmd,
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
    class="mc-comment-form",
    on_submit=if can_reply { on(ReplySubmitted(id)) } else { @cmd.none },
    [
      @rui.textarea(
        id=comment_reply_id(id),
        class="mc-comment-input",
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
  let entries = [comment_entry(thread.root, reply=false)]
  for reply in thread.replies {
    entries.push(comment_entry(reply, reply=true))
  }
  let class_name = match (resolved, view.focused) {
    (true, true) => "mc-comment-thread resolved focused"
    (true, false) => "mc-comment-thread resolved"
    (false, true) => "mc-comment-thread focused"
    (false, false) => "mc-comment-thread"
  }
  @html.article(
    id=comment_thread_element_id(id),
    class=class_name,
    attrs=@html.Attrs::build()
      .data_set("thread-state", if resolved { "resolved" } else { "open" })
      .tabindex(-1),
    [
      @html.div(class="mc-comment-thread-head", [
        state_pill,
        if thread.range is Some(_) {
          @html.span(class="mc-chip-tag", "Text range")
        } else {
          @html.span(class="mc-chip-tag", "Document")
        },
        @html.span(class="mc-comment-thread-spacer", @html.nothing),
        toggle,
      ]),
      match thread.preview {
        None => @html.nothing
        Some(page) => {
          let label = if view.place is OtherPreview {
            "Other revision or referring document"
          } else {
            "Preview"
          }
          @html.p(
            class="mc-review-file-id",
            "\{label} · \{page.page} from \{page.document} · \{page.snapshot}",
          )
        }
      },
      comment_quote(thread, view.place, on),
      @html.fragment(entries),
      reply_form,
    ],
  )
}

///|
/// The list of problems of a reply of the comments commands.
pub fn comment_problems(problems : ReadOnlyArray[String]) -> @html.Html {
  guard !problems.is_empty() else { return @html.nothing }
  @html.div(
    class="mc-comment-problems",
    attrs=@html.Attrs::build().role("status"),
    [
      @html.span(
        class="mc-comment-problems-title",
        if problems.length() == 1 {
          "1 problem with the comments"
        } else {
          "\{problems.length()} problems with the comments"
        },
      ),
      @html.ul(problems.iter().map(problem => @html.li(problem)).to_array()),
    ],
  )
}

///|
/// The `Convert` control of the old notes log of Mission Control 0.9, next to
/// the problem of the server that names it. Only a regular file
/// (`NotesLogFound`) can be converted: for a path of another kind, the problem
/// says how to remove or replace it.
pub fn notes_log_control(
  notes_log : @app.NotesLog,
  writing~ : Bool,
  on : (CommentAction) -> @cmd.Cmd,
) -> @html.Html {
  guard notes_log is NotesLogFound else { return @html.nothing }
  @html.div(class="mc-notes-log-convert", [
    @html.p(
      "This workspace has the notes log of Mission Control 0.9. Convert it to show its comments and to add new ones.",
    ),
    @rui.button(
      variant=Outline,
      size=Sm,
      type_="button",
      attrs=enabled_attrs(!writing).aria_label(
        "Convert the notes log into the comment log",
      ),
      on_click=if writing { @cmd.none } else { on(NotesLogConvertChosen) },
      [@assets.decorative_icon(Refresh, size=Xs), @html.span("Convert")],
    ),
  ])
}

///|
fn new_comment_form(
  panel : CommentsPanel,
  on : (CommentAction) -> @cmd.Cmd,
) -> @html.Html {
  let can_send = !panel.writing && !panel.draft.trim().is_empty()
  @html.form(
    class="mc-comment-form mc-comment-new",
    on_submit=if can_send { on(NewCommentSubmitted) } else { @cmd.none },
    [
      @rui.textarea(
        id=comment_draft_id,
        class="mc-comment-input",
        rows=2,
        value=panel.draft,
        placeholder="Write a comment on this document",
        attrs=@html.Attrs::build().aria_label("New comment on this document"),
        on_input=@cmd.Emit(text => on(NewCommentTyped(text))),
      ),
      @html.div(class="mc-comment-form-row", [
        @rui.button(
          size=Sm,
          type_="submit",
          attrs=enabled_attrs(can_send),
          if panel.writing {
            "Saving…"
          } else {
            "Add comment"
          },
        ),
      ]),
    ],
  )
}

///|
fn detached_rows(
  panel : CommentsPanel,
  on : (CommentAction) -> @cmd.Cmd,
) -> @html.Html {
  guard !panel.detached.is_empty() else { return @html.nothing }
  let count = panel.detached.length()
  @html.div(class="mc-comment-detached", [
    @html.p(
      class="mc-comment-detached-title",
      if count == 1 {
        "1 resource with comments has no document."
      } else {
        "\{count} resources with comments have no document."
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
          @html.div(class="mc-comment-detached-text", [
            where_,
            @html.span(
              class="mc-comment-detached-count",
              thread_count_label(choice.thread_count),
            ),
          ]),
          @rui.button(
            variant=Outline,
            size=Sm,
            type_="button",
            attrs=enabled_attrs(!panel.writing).aria_label(
              "Attach the comments of \{choice.last_path.unwrap_or("a resource with no path")} to this document",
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
/// The id of the `Comments` panel of the inspector.
pub let comments_panel_id : String = "comments"

///|
/// The number of open threads of `section`, as the badge of the `Comments` tab,
/// or "" when the section has no open thread.
pub fn open_thread_count(section : CommentsSection) -> String {
  guard section is CommentsReady(panel) else { return "" }
  let open = panel.threads
    .iter()
    .filter(view => view.thread.state is Open)
    .count()
  if open == 0 {
    ""
  } else {
    open.to_string()
  }
}

///|
/// The `Comments` panel of the inspector: its own tab, so that the comments of
/// the open document do not share a panel with `Links` or `Metadata`.
pub fn comments_dock_panel(
  section : CommentsSection,
  on : (CommentAction) -> @cmd.Cmd,
) -> DockPanel {
  {
    id: comments_panel_id,
    icon: MessageSquare,
    label: "Comments",
    title: "Comments of the document",
    count: open_thread_count(section),
    content: [
      @html.div(class="mc-companion-body", [comments_section(section, on)]),
    ],
  }
}

///|
/// The content of the `Comments` panel: the threads of the open document, a
/// field for a new comment, the problems of the server, the detached resources
/// and a link to the `Comments` surface of Review.
pub fn comments_section(
  section : CommentsSection,
  on : (CommentAction) -> @cmd.Cmd,
) -> @html.Html {
  let body : Array[@html.Html] = match section {
    CommentsUnavailable =>
      [
        @html.p(
          class="mc-comment-empty",
          "Comments are not available for this document, because it is from a mount outside the workspace.",
        ),
      ]
    CommentsLoading =>
      [@html.p(class="mc-comment-empty", "Loading comments…")]
    CommentsFailed(message) =>
      [
        @html.p(
          class="mc-comment-error",
          attrs=@html.Attrs::build().role("alert"),
          "The comments did not load: \{message}",
        ),
      ]
    CommentsReady(panel) => {
      let error = match panel.error {
        Some(message) =>
          @html.p(
            class="mc-comment-error",
            attrs=@html.Attrs::build().role("alert"),
            message,
          )
        None => @html.nothing
      }
      // While the old notes log blocks the writes, a refusal is about it, so it
      // shows next to the `Convert` control.
      let near_convert = panel.notes_log is NotesLogFound
      let items : Array[@html.Html] = [
        @html.button(
          type_="button",
          class="mc-comment-surface-link",
          on_click=on(CommentsSurfaceOpened),
          "All comments in Review (\{thread_count_label(panel.workspace_threads)})",
        ),
        comment_problems(panel.problems),
        notes_log_control(panel.notes_log, writing=panel.writing, on),
        if near_convert {
          error
        } else {
          @html.nothing
        },
      ]
      if panel.threads.is_empty() {
        items.push(
          @html.p(
            class="mc-comment-empty",
            "This document has no comments yet.",
          ),
        )
      } else {
        items.push(
          @html.div(
            class="mc-comment-threads",
            panel.threads
            .iter()
            .map(view => comment_thread_card(view, on, writing=panel.writing))
            .to_array(),
          ),
        )
      }
      if !near_convert {
        items.push(error)
      }
      // Keep a textarea's native input state with the draft that owns it.
      let key = panel.path + ":" + panel.preview_snapshot.unwrap_or("")
      items.push(@html.div(Map([(key, new_comment_form(panel, on))])))
      items.push(detached_rows(panel, on))
      items
    }
  }
  @html.section(
    class="mc-comments",
    attrs=@html.Attrs::build().aria_label("Comments"),
    body,
  )
}

///|
/// The notice above a Source view whose text the server refused: comments on a
/// range are not available for the document. `reason` is the text of the
/// server.
pub fn source_ranges_unavailable_notice(reason : String) -> @html.Html {
  @html.p(class="mc-source-notice", attrs=@html.Attrs::build().role("status"), [
    @assets.decorative_icon(Warning, size=Xs),
    @html.span(
      "Comments on a range of text are not available for this document. \{reason}",
    ),
  ])
}
