///|
fn review_image(model : Model, href : String) -> String? {
  guard model.review_files.linked_file(href) is Some(file) &&
    file.media_type.has_prefix("image/") &&
    file.content is Some(bytes) else {
    return None
  }
  Some("data:\{file.media_type};base64,\{bytes}")
}

///|
fn review_link(
  model : Model,
  href : String,
  emit : @cmd.Emit[Msg],
) -> @cmd.Cmd? {
  guard model.review_files.linked_file(href) is Some(file) &&
    (file.media_type == "text/html" || file.media_type.has_prefix("image/")) else {
    return None
  }
  Some(emit(OpenReviewAttachment(href)))
}

///|
fn review_file_notice(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let notices : Array[@html.Html] = []
  match model.review_files.load {
    NoDocument => return @html.nothing
    Fetching(_) => return @html.span("Loading review files…")
    Unavailable(reason) => notices.push(@html.span(reason))
    Available(manifest) =>
      for link in manifest.links {
        if link.from_path == manifest.document &&
          link.description == "Related design" &&
          link.target is Some(_) &&
          model.review_files.attachment is None {
          notices.push(
            @html.button(
              type_="button",
              class="mc-md-link mc-md-link-btn",
              on_click=emit(OpenReviewAttachment(link.destination)),
              "Related design · \{link.destination}",
            ),
          )
        }
        if link.problem is Some(reason) {
          let label = if link.description.is_empty() {
            link.destination
          } else {
            link.description
          }
          notices.push(@html.span("\{label} — \{reason}"))
        }
      }
  }
  guard !notices.is_empty() else { return @html.nothing }
  notices.push(
    @rui.button(
      variant=Outline,
      size=Sm,
      on_click=emit(RefreshReviewFiles),
      "Refresh files",
    ),
  )
  @html.div(
    class="mc-review-file-notice",
    attrs=@html.Attrs::build().attribute("role", "status"),
    notices,
  )
}

///|
fn review_captures(model : Model, manifest : @app.ReviewFiles) -> @html.Html {
  let figures : Array[@html.Html] = []
  let seen : Map[String, Bool] = Map([])
  for link in manifest.links {
    if link.from_path == manifest.document &&
      link.target is Some(path) &&
      !seen.contains(path) &&
      review_image(model, link.destination) is Some(src) {
      seen[path] = true
      let label = if link.description.is_empty() {
        link.destination
      } else {
        link.description
      }
      figures.push(
        @html.figure([
          @html.img(src~, alt=label, style=["width:100%;height:auto"]),
          @html.figcaption(label),
        ]),
      )
    }
  }
  if figures.is_empty() {
    @html.nothing
  } else {
    @html.div(class="mc-review-captures", figures)
  }
}

///|
/// Only the browser adapter mounts a page in the frame host. The surrounding
/// controls, status, source and captures remain in the reader.
fn review_example(
  model : Model,
  doc : @app.WirePacketDocument,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  guard model.review_files.load is Available(manifest) else {
    return @html.nothing
  }
  let controls : Array[@html.Html] = []
  let (path, body) = match model.review_files.attachment {
    Some(page) => {
      controls.push(
        @rui.button(
          id="mc-example-back",
          variant=Outline,
          size=Sm,
          on_click=emit(CloseReviewAttachment),
          "Back to document",
        ),
      )
      let file = page.file
      if file.media_type == "text/html" {
        controls.push(
          @rui.button(
            variant=Outline,
            size=Sm,
            on_click=emit(ToggleAttachmentSource),
            if page.mode is Source {
              "Preview"
            } else {
              "Source"
            },
          ),
        )
      }
      let body = if file.media_type.has_prefix("image/") &&
        file.content is Some(data) {
        @html.img(src="data:\{file.media_type};base64,\{data}", alt=file.path, style=[
          "max-width:100%;height:auto",
        ])
      } else if page.mode is Source {
        match page.source {
          None => @html.span("The source is unavailable.")
          Some(source) if file.media_type == "text/html" =>
            source_view(
              source,
              lang=Html,
              label="Line-numbered example source",
              copy_id="mc-example-source",
              word_wrap=model.word_wrap,
              on_toggle_wrap=emit(WordWrapToggled),
              model,
              emit,
            )
          Some(source) =>
            @ui.source_view(
              @text.document_text(source),
              lang=if file.media_type == "text/markdown" {
                Markdown
              } else {
                Html
              },
              label="Line-numbered example source",
              copy_id="mc-example-source",
              word_wrap=model.word_wrap,
              on_toggle_wrap=emit(WordWrapToggled),
              on_copy=copy_handler(emit),
            )
        }
      } else {
        preview_host(
          model,
          manifest,
          emit,
          scripts=page.source is Some(text) &&
            text.to_lower().contains("<script"),
        )
      }
      (file.path, body)
    }
    None if doc.path.has_suffix("/design.html") =>
      (
        doc.path,
        preview_host(
          model,
          manifest,
          emit,
          scripts=doc.source_lines
            .iter()
            .any(line => line.to_lower().contains("<script")),
        ),
      )
    None => return @html.nothing
  }
  controls.push(
    @html.span(
      class="mc-review-file-id",
      title=manifest.snapshot,
      "\{path} · \{manifest.snapshot}",
    ),
  )
  @html.div(id="mc-review-example", [
    @html.div(class="mc-review-file-controls", controls),
    body,
  ])
}

///|
fn preview_host(
  model : Model,
  manifest : @app.ReviewFiles,
  emit : @cmd.Emit[Msg],
  scripts~ : Bool,
) -> @html.Html {
  let status = match model.review_files.interaction {
    Checking(_) => "Checking access to this revision…"
    Starting(_) => "Starting the example…"
    Interactive(_) =>
      "Interactive example. Actions here affect only this preview."
    Failed(reason) => reason
    Static if model.surface is Desktop =>
      "Static preview. Interactive examples are unavailable in the desktop shell."
    Static =>
      "Static preview. Scripts are off. Use Source to inspect the original HTML."
  }
  let controls : Array[@html.Html] = []
  if scripts && !(model.surface is Desktop) {
    match model.review_files.interaction {
      Interactive(_) =>
        controls.push(
          @rui.button(
            size=Sm,
            variant=Outline,
            on_click=emit(StartReviewInteraction),
            "Reset",
          ),
        )
      Static | Failed(_) =>
        controls.push(
          @rui.button(
            size=Sm,
            variant=Outline,
            on_click=emit(StartReviewInteraction),
            "Start interactive preview",
          ),
        )
      _ => ()
    }
    if model.review_files.interaction
      is (Checking(_) | Starting(_) | Interactive(_)) {
      controls.push(
        @rui.button(
          size=Sm,
          variant=Outline,
          on_click=emit(StopReviewInteraction),
          "Close",
        ),
      )
    }
  }
  @html.div([
    if controls.is_empty() {
      @html.nothing
    } else {
      @html.div(class="mc-review-file-controls", controls)
    },
    @html.section(
      id="mc-example-frame",
      class=if model.review_files.expanded { "expanded" } else { "" },
      @html.nothing,
    ),
    @rui.button(
      variant=Outline,
      size=Sm,
      on_click=emit(TogglePreviewSize),
      if model.review_files.expanded {
        "Restore preview size"
      } else {
        "Expand preview"
      },
    ),
    @html.p(attrs=@html.Attrs::build().attribute("role", "status"), status),
    if model.review_files.interaction is Interactive(_) {
      @html.nothing
    } else {
      review_captures(model, manifest)
    },
  ])
}
