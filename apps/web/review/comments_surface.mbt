// The `Comments` surface of Review: the comments of the workspace, with no open
// document, and its entry on the Review landing page. The surface uses only
// the comments and the documents that the view already loaded. It starts no
// load of documents and runs no `anchor`.

///|
fn plural(count : Int32, one : String, many : String) -> String {
  if count == 1 {
    "1 \{one}"
  } else {
    "\{count} \{many}"
  }
}

///|
/// The three counts of the comments of a workspace, as text for people.
fn comments_counts_text(comments : @app.WorkspaceComments) -> String {
  let threads = comments.threads().length()
  let open = comments.open_thread_count()
  let detached = comments.detached.length()
  "\{plural(threads, "thread", "threads")}, \{open} open, \{plural(detached, "detached resource", "detached resources")}"
}

///|
/// The entry of the `Comments` surface on the Review landing page, with the
/// counts of the threads, of the open threads and of the detached resources. A
/// workspace with none of them gets a sentence and no counters.
fn comments_landing_entry(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let (detail, counts) : (String, Array[@html.Html]) = match
    model.active_comments_load() {
    Ready(comments) => {
      let threads = comments.threads().length()
      let open = comments.open_thread_count()
      let detached = comments.detached.length()
      if threads == 0 && detached == 0 {
        (
          "No comments yet. Add a comment in the Comments tab of a document.",
          [],
        )
      } else {
        (
          "The threads on the documents of this workspace, also on documents that Review does not open.",
          [
            @html.span(
              class="mc-chip-tag",
              plural(threads, "thread", "threads"),
            ),
            @html.span(
              class=if open > 0 { "mc-pill-warn" } else { "mc-chip-tag" },
              "\{open} open",
            ),
            @html.span(
              class=if detached > 0 { "mc-pill-warn" } else { "mc-chip-tag" },
              plural(detached, "detached resource", "detached resources"),
            ),
          ],
        )
      }
    }
    Failed(message) => ("The comments did not load: \{message}", [])
    Idle | Loading => ("Loading comments…", [])
  }
  @html.section(class="mc-comments-entry", [
    @html.button(
      type_="button",
      class="mc-kb-bundle-open mc-comments-entry-btn",
      attrs=@html.Attrs::build().aria_label(
        "Open the comments of the workspace",
      ),
      on_click=emit(ReviewSurfaceChosen(ReviewComments)),
      [
        @html.span(class="mc-comments-entry-title", [
          @assets.decorative_icon(FileText, size=Sm),
          @html.span("Comments"),
        ]),
        @html.span(class="mc-comments-entry-detail", detail),
        if counts.is_empty() {
          @html.nothing
        } else {
          @html.span(class="mc-comments-entry-counts", counts)
        },
      ],
    ),
  ])
}

///|
/// The Review landing page when the load of the OpenSpec changes failed: the
/// failure, and the entry of the `Comments` surface, which needs only the comments.
pub fn intent_failed_view(
  model : Model,
  message : String,
  emit : @cmd.Emit[Msg],
) -> PerspectiveView {
  PerspectiveView::of_canvas(
    @html.div(class="mc-kb-landing", [
      @html.div(class="mc-kb-landing-inner", [
        comments_landing_entry(model, emit),
        live_intent_status_view("Could not load workspace intent", message),
      ]),
    ]),
  )
}

///|
/// The path of a document of the surface: a link when a perspective of the
/// view opens the document, else text.
fn comment_document_path(
  model : Model,
  path : String,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let open = match model.comment_document_link(path) {
    Some(ReviewChangeDocument(item, index)) =>
      Some((emit(LivePacketOpened(item, index)), "Open in Review"))
    Some(ReviewSpecification(index)) =>
      Some((emit(LiveSpecOpened(index)), "Open in Review"))
    Some(KnowledgeDocument(id)) =>
      Some((emit(LiveKbDocOpened(id)), "Open in the Knowledge Base"))
    None => None
  }
  match open {
    Some((on_click, where_)) =>
      @html.button(
        type_="button",
        class="mc-comment-path mc-comment-path-link",
        title="\{where_}: \{path}",
        on_click~,
        path,
      )
    None =>
      @html.span(
        class="mc-comment-path",
        title="No perspective of this view opens this document",
        path,
      )
  }
}

///|
fn surface_thread_cards(
  model : Model,
  threads : ReadOnlyArray[@app.WireCommentThread],
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let on = (action : @ui.CommentAction) => emit(CommentActionTaken(action))
  @html.div(
    class="mc-comment-threads",
    threads
    .iter()
    .map(thread => {
      @ui.comment_thread_card(
        {
          thread,
          place: @state.thread_place(None, thread),
          reply_draft: model.comments.reply_draft(thread.id()),
          focused: false,
        },
        on,
        writing=model.comments.writing,
      )
    })
    .to_array(),
  )
}

///|
fn detached_card(
  model : Model,
  resource : @app.WireDetachedResource,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let writing = model.comments.writing
  let candidates = if resource.candidates.is_empty() {
    @html.p(
      class="mc-comment-empty",
      "No file can be its document. Open a document and attach the resource in its Comments tab.",
    )
  } else {
    @html.div(class="mc-comment-candidates", [
      @html.span(
        class="mc-comment-candidates-title",
        "Files that can be its document",
      ),
      @html.ul(
        resource.candidates
        .iter()
        .map(path => {
          @html.li([
            @html.code(path),
            @rui.button(
              variant=Outline,
              size=Sm,
              type_="button",
              attrs=@ui.enabled_attrs(!writing).aria_label(
                "Attach the comments to \{path}",
              ),
              on_click=if writing {
                @cmd.none
              } else {
                emit(
                  CommentActionTaken(ResourceAttached(resource.resource, path)),
                )
              },
              [
                @assets.decorative_icon(Link, size=Xs),
                @html.span("Attach to this file"),
              ],
            ),
          ])
        })
        .to_array(),
      ),
    ])
  }
  @html.article(class="mc-comment-document mc-comment-detached-resource", [
    @html.header(class="mc-comment-document-head", [
      match resource.last_path {
        Some(path) =>
          @html.span(
            class="mc-comment-path",
            title="The last path of the resource",
            path,
          )
        None =>
          @html.span(
            class="mc-comment-path-unknown",
            "The path of this resource is not known.",
          )
      },
      @html.span(class="mc-pill-warn", "No document"),
    ]),
    candidates,
    surface_thread_cards(model, resource.threads, emit),
  ])
}

///|
fn comments_surface_body(
  model : Model,
  comments : @app.WorkspaceComments,
  emit : @cmd.Emit[Msg],
) -> Array[@html.Html] {
  let body : Array[@html.Html] = [
    @html.p(class="mc-comments-surface-summary", comments_counts_text(comments)),
    @ui.comment_problems(comments.problems),
    @ui.notes_log_control(comments.notes_log, writing=model.comments.writing, action => {
      emit(CommentActionTaken(action))
    }),
  ]
  if model.comments.error is Some(message) {
    body.push(
      @html.p(
        class="mc-comment-error",
        attrs=@html.Attrs::build().role("alert"),
        message,
      ),
    )
  }
  if comments.documents.is_empty() && comments.detached.is_empty() {
    body.push(
      @html.div(class="mc-surface-card mc-comments-surface-empty", [
        @html.p(
          "This workspace has no comments yet. Open a document in Review or in the Knowledge Base, and add a comment in the Comments tab of its inspector.",
        ),
      ]),
    )
    return body
  }
  for document in comments.documents {
    body.push(
      @html.article(class="mc-comment-document", [
        @html.header(class="mc-comment-document-head", [
          comment_document_path(model, document.path, emit),
          @html.span(
            class="mc-chip-tag",
            plural(document.threads.length(), "thread", "threads"),
          ),
        ]),
        surface_thread_cards(model, document.threads, emit),
      ]),
    )
  }
  if !comments.detached.is_empty() {
    body.push(
      @html.h3(
        class="mc-comments-surface-subtitle",
        "Resources with no document",
      ),
    )
    for resource in comments.detached {
      body.push(detached_card(model, resource, emit))
    }
  }
  body
}

///|
/// The `Comments` surface of Review: each document of the workspace that has
/// comments, each detached resource and the problems of the server. A person
/// replies to a thread, resolves it or opens it again here, with no open
/// document.
pub fn live_comments_surface(
  model : Model,
  emit : @cmd.Emit[Msg],
) -> PerspectiveView {
  let body = match model.active_comments_load() {
    Ready(comments) => comments_surface_body(model, comments, emit)
    Failed(message) =>
      [live_intent_status_view("The comments did not load", message)]
    Idle | Loading => [@html.p(class="mc-comment-empty", "Loading comments…")]
  }
  PerspectiveView::of_canvas(
    @html.div(class="mc-kb-landing", [
      @html.div(class="mc-kb-landing-inner mc-comments-surface", [
        @html.div(class="mc-comments-surface-head", [
          @html.button(
            type_="button",
            class="mc-kb-crumb-btn",
            on_click=emit(ReviewSurfaceChosen(ReviewLanding)),
            "Review",
          ),
          @html.span(class="mc-comments-surface-sep", "/"),
          @html.h2(class="mc-comments-surface-title", "Comments"),
        ]),
        @html.fragment(body),
      ]),
    ]),
  )
}
