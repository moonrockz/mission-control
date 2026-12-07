// The `Notes` surface of Review: the notes of the workspace, with no open
// document, and its entry on the Review landing page. The surface uses only
// the notes and the documents that the view already loaded. It starts no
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
/// The three counts of the notes of a workspace, as text for people.
fn notes_counts_text(notes : @app.WorkspaceNotes) -> String {
  let threads = notes.threads().length()
  let open = notes.open_thread_count()
  let detached = notes.detached.length()
  "\{plural(threads, "thread", "threads")}, \{open} open, \{plural(detached, "detached resource", "detached resources")}"
}

///|
/// The entry of the `Notes` surface on the Review landing page, with the
/// counts of the threads, of the open threads and of the detached resources.
fn notes_landing_entry(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let (detail, counts) : (String, Array[@html.Html]) = match
    model.active_notes_load() {
    Ready(notes) => {
      let threads = notes.threads().length()
      let open = notes.open_thread_count()
      let detached = notes.detached.length()
      (
        if threads == 0 {
          "No notes yet. Add a note in the Notes section of a document."
        } else {
          "The threads on the documents of this workspace, also on documents that Review does not open."
        },
        [
          @html.span(
            class="mc-pill-brand",
            plural(threads, "thread", "threads"),
          ),
          @html.span(
            class=if open > 0 { "mc-pill-warn" } else { "mc-pill-good" },
            "\{open} open",
          ),
          @html.span(
            class=if detached > 0 { "mc-pill-warn" } else { "mc-chip-tag" },
            plural(detached, "detached resource", "detached resources"),
          ),
        ],
      )
    }
    Failed(message) => ("The notes did not load: \{message}", [])
    Idle | Loading => ("Loading notes…", [])
  }
  @html.section(class="mc-notes-entry", [
    @html.button(
      type_="button",
      class="mc-kb-bundle-open mc-notes-entry-btn",
      attrs=@html.Attrs::build().aria_label("Open the notes of the workspace"),
      on_click=emit(ReviewSurfaceChosen(ReviewNotes)),
      [
        @html.span(class="mc-notes-entry-title", [
          @assets.decorative_icon(FileText, size=Sm),
          @html.span("Notes"),
        ]),
        @html.span(class="mc-notes-entry-detail", detail),
        if counts.is_empty() {
          @html.nothing
        } else {
          @html.span(class="mc-notes-entry-counts", counts)
        },
      ],
    ),
  ])
}

///|
/// The Review landing page when the load of the OpenSpec changes failed: the
/// failure, and the entry of the `Notes` surface, which needs only the notes.
pub fn intent_failed_view(
  model : Model,
  message : String,
  emit : @cmd.Emit[Msg],
) -> PerspectiveView {
  PerspectiveView::of_canvas(
    @html.div(class="mc-kb-landing", [
      @html.div(class="mc-kb-landing-inner", [
        notes_landing_entry(model, emit),
        live_intent_status_view("Could not load workspace intent", message),
      ]),
    ]),
  )
}

///|
/// The path of a document of the surface: a link when a perspective of the
/// view opens the document, else text.
fn note_document_path(
  model : Model,
  path : String,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let open = match model.note_document_link(path) {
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
        class="mc-note-path mc-note-path-link",
        title="\{where_}: \{path}",
        on_click~,
        path,
      )
    None =>
      @html.span(
        class="mc-note-path",
        title="No perspective of this view opens this document",
        path,
      )
  }
}

///|
fn surface_thread_cards(
  model : Model,
  threads : ReadOnlyArray[@app.WireNoteThread],
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let on = (action : @ui.NoteAction) => emit(NoteActionTaken(action))
  @html.div(
    class="mc-note-threads",
    threads
    .iter()
    .map(thread => {
      @ui.note_thread_card(
        {
          thread,
          place: @state.thread_place(None, thread),
          reply_draft: model.notes.reply_draft(thread.id()),
          focused: false,
        },
        on,
        writing=model.notes.writing,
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
  let writing = model.notes.writing
  let candidates = if resource.candidates.is_empty() {
    @html.p(
      class="mc-note-empty",
      "No file can be its document. Open a document and attach the resource in its Notes section.",
    )
  } else {
    @html.div(class="mc-note-candidates", [
      @html.span(
        class="mc-note-candidates-title",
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
                "Attach the notes to \{path}",
              ),
              on_click=if writing {
                @cmd.none
              } else {
                emit(NoteActionTaken(ResourceAttached(resource.resource, path)))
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
  @html.article(class="mc-note-document mc-note-detached-resource", [
    @html.header(class="mc-note-document-head", [
      match resource.last_path {
        Some(path) =>
          @html.span(
            class="mc-note-path",
            title="The last path of the resource",
            path,
          )
        None =>
          @html.span(
            class="mc-note-path-unknown",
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
fn notes_surface_body(
  model : Model,
  notes : @app.WorkspaceNotes,
  emit : @cmd.Emit[Msg],
) -> Array[@html.Html] {
  let body : Array[@html.Html] = [
    @html.p(class="mc-notes-surface-summary", notes_counts_text(notes)),
    @ui.note_problems(notes.problems),
  ]
  if model.notes.error is Some(message) {
    body.push(
      @html.p(
        class="mc-note-error",
        attrs=@html.Attrs::build().role("alert"),
        message,
      ),
    )
  }
  if notes.documents.is_empty() && notes.detached.is_empty() {
    body.push(
      @html.div(class="mc-surface-card mc-notes-surface-empty", [
        @html.p(
          "This workspace has no notes yet. Open a document in Review or in the Knowledge Base, and add a note in the Notes section of its inspector panel.",
        ),
      ]),
    )
    return body
  }
  for document in notes.documents {
    body.push(
      @html.article(class="mc-note-document", [
        @html.header(class="mc-note-document-head", [
          note_document_path(model, document.path, emit),
          @html.span(
            class="mc-chip-tag",
            plural(document.threads.length(), "thread", "threads"),
          ),
        ]),
        surface_thread_cards(model, document.threads, emit),
      ]),
    )
  }
  if !notes.detached.is_empty() {
    body.push(
      @html.h3(class="mc-notes-surface-subtitle", "Resources with no document"),
    )
    for resource in notes.detached {
      body.push(detached_card(model, resource, emit))
    }
  }
  body
}

///|
/// The `Notes` surface of Review: each document of the workspace that has
/// notes, each detached resource and the problems of the server. A person
/// replies to a thread, resolves it or opens it again here, with no open
/// document.
pub fn live_notes_surface(
  model : Model,
  emit : @cmd.Emit[Msg],
) -> PerspectiveView {
  let body = match model.active_notes_load() {
    Ready(notes) => notes_surface_body(model, notes, emit)
    Failed(message) =>
      [live_intent_status_view("The notes did not load", message)]
    Idle | Loading => [@html.p(class="mc-note-empty", "Loading notes…")]
  }
  PerspectiveView::of_canvas(
    @html.div(class="mc-kb-landing", [
      @html.div(class="mc-kb-landing-inner mc-notes-surface", [
        @html.div(class="mc-notes-surface-head", [
          @html.button(
            type_="button",
            class="mc-kb-crumb-btn",
            on_click=emit(ReviewSurfaceChosen(ReviewLanding)),
            "Review",
          ),
          @html.span(class="mc-notes-surface-sep", "/"),
          @html.h2(class="mc-notes-surface-title", "Notes"),
        ]),
        @html.fragment(body),
      ]),
    ]),
  )
}
