// Package-local bridges connecting pure `@state`, `@ui`, and `@diagrams`
// primitives for the Review perspective.

///|
using @state {
  type ConceptId,
  type Grade,
  type MockupWorkspace,
  type Model,
  type Msg,
  type ProseSpan,
  type ReadMode,
  type ReviewDocId,
  default_concept_card,
  doc_content,
  live_eval_for,
  live_stage_of,
  live_status_label,
  lower_case,
}

///|
using @ui {
  type CodeLanguage,
  type DockPanel,
  type MdSection,
  type PerspectiveView,
  type WordWrap,
  enabled_attrs,
  grade_badge_class,
  render_md_inline_text,
  side_panel_header,
  status_notice_card,
}

///|
using @diagrams {sanitize_svg_id_prefix}

///|
fn grade_class(grade : Grade) -> String {
  grade_badge_class(grade.label())
}

///|
fn live_grade_class(grade : String) -> String {
  grade_badge_class(grade)
}

///|
fn live_intent_status_view(title : String, detail : String) -> @html.Html {
  status_notice_card(title, detail)
}

///|
fn copy_handler(emit : @cmd.Emit[Msg]) -> (String, String) -> @cmd.Cmd {
  (text, btn_id) => emit(CopyCodeRequested(text, btn_id))
}

///|
fn review_md_preview(
  lines : ReadOnlyArray[String],
  id_prefix : String,
  model : Model,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
) -> @html.Html {
  @ui.render_md_preview(
    lines,
    id_prefix,
    word_wrap=model.word_wrap,
    on_toggle_wrap=emit(WordWrapToggled),
    on_copy=copy_handler(emit),
    appearance=model.appearance,
    diagram_zoom=id => model.diagram_zoom(id),
    on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
    on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
    diagram_host~,
    marks?=review_prose_marks(model, emit, lines),
  )
}

///|
/// The section cards of `sections`, which come from the lines `rendered` of the
/// open document.
fn review_md_section_cards(
  sections : ReadOnlyArray[MdSection],
  id_prefix : String,
  model : Model,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
  rendered~ : ReadOnlyArray[String],
) -> Array[@html.Html] {
  @ui.render_md_section_cards(
    sections,
    id_prefix,
    word_wrap=model.word_wrap,
    on_toggle_wrap=emit(WordWrapToggled),
    on_copy=copy_handler(emit),
    appearance=model.appearance,
    diagram_zoom=id => model.diagram_zoom(id),
    on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
    on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
    diagram_host~,
    card_comments?=review_card_comments(model, emit),
    marks?=review_prose_marks(model, emit, rendered),
  )
}

///|
fn review_md_structured(
  lines : ReadOnlyArray[String],
  id_prefix : String,
  model : Model,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
) -> @html.Html {
  @ui.render_md_structured(
    lines,
    id_prefix,
    word_wrap=model.word_wrap,
    on_toggle_wrap=emit(WordWrapToggled),
    on_copy=copy_handler(emit),
    appearance=model.appearance,
    diagram_zoom=id => model.diagram_zoom(id),
    on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
    on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
    diagram_host~,
    card_comments?=review_card_comments(model, emit),
    marks?=review_prose_marks(model, emit, lines),
  )
}

///|
/// Renders Structured mode of Review from the paired `(text, view)` when
/// available, or from the payload lines with any UI-5 notice when unavailable.
fn review_structured_doc(
  source_lines : ReadOnlyArray[String],
  id_prefix : String,
  model : Model,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
) -> @html.Html {
  match model.structured_view_state() {
    Paired(pair) =>
      render_review_structured_from_pair(
        pair, id_prefix, model, emit, diagram_host,
      )
    FallbackWithNotice(notice) =>
      @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
        @ui.render_view_notice(notice.message()),
        review_md_structured(source_lines, id_prefix, model, emit, diagram_host),
      ])
    FallbackOnly =>
      review_md_structured(source_lines, id_prefix, model, emit, diagram_host)
  }
}

///|
/// The Source view of the open document. For a document of the workspace
/// tree it shows the text of `read_document_text`, with the marks of the
/// threads and the control that adds a comment on the selection. Else it shows
/// `lines`, the lines that came with the document, and says when the server
/// refused the text.
fn source_view(
  lines : String,
  lang~ : CodeLanguage,
  label~ : String,
  copy_id~ : String,
  word_wrap~ : WordWrap,
  on_toggle_wrap~ : @cmd.Cmd,
  model : Model,
  emit : @cmd.Emit[Msg],
  fill~ : Bool = false,
) -> @html.Html {
  let on_copy = (src, btn_id) => emit(CopyCodeRequested(src, btn_id))
  let comment = (action : @ui.CommentAction) => emit(CommentActionTaken(action))
  let plain = () => {
    @ui.source_view(
      @text.document_text(lines),
      lang~,
      label~,
      copy_id~,
      word_wrap~,
      on_toggle_wrap~,
      on_copy~,
      fill~,
    )
  }
  match model.source_comments() {
    RangesReady(text, marks, selection) =>
      @ui.source_view(
        text,
        lang~,
        label~,
        copy_id~,
        word_wrap~,
        on_toggle_wrap~,
        on_copy~,
        fill~,
        root_id=@state.source_view_root_id,
        marks~,
        on_mark_click=id => comment(SourceMarkChosen(id)),
        on_selection_change=comment(SourceSelectionChanged),
        selection?,
        on_add_comment=range => comment(RangeCommentStarted(range)),
        composer?=model
          .range_composer()
          .map(pair => (pair.0, @ui.inline_composer(pair.1, comment))),
      )
    RangesUnavailable(reason) =>
      @html.fragment([@ui.source_ranges_unavailable_notice(reason), plain()])
    LinesOnly => plain()
  }
}

///|
/// The panels of the inspector: `first`, and the `Comments` panel when a
/// document is open.
fn with_comments_panel(
  model : Model,
  emit : @cmd.Emit[Msg],
  first : DockPanel,
) -> ReadOnlyArray[DockPanel] {
  match model.comments_section() {
    Some(section) =>
      [
        first,
        @ui.comments_dock_panel(section, action => {
          emit(CommentActionTaken(action))
        }),
      ]
    None => [first]
  }
}

///|
/// The add-comment controls of the cards of the open document.
fn review_card_comments(
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @ui.CardComments? {
  @ui.card_comments(
    model.card_composer(),
    enabled=model.open_document_has_comments(),
    action => emit(CommentActionTaken(action)),
  )
}

///|
/// The highlights and pins of the threads of the open document in a
/// Structured or Preview view that renders `lines`, or `None` with no marks.
fn review_prose_marks(
  model : Model,
  emit : @cmd.Emit[Msg],
  lines : ReadOnlyArray[String],
) -> @ui.ProseMarks? {
  let marks = model.prose_marks(lines)
  guard !marks.is_empty() else { return None }
  Some({
    marks,
    on_click: id => emit(CommentActionTaken(SourceMarkChosen(id))),
  })
}
