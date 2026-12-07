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
  split_spec_narrative_sections,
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
  )
}

///|
fn review_md_section_cards(
  sections : ReadOnlyArray[MdSection],
  id_prefix : String,
  model : Model,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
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
  )
}

///|
/// The Source view of a document, with the lines that came with it. No marks
/// and no selection control yet.
fn source_view(
  text : String,
  lang~ : CodeLanguage,
  label~ : String,
  copy_id~ : String,
  word_wrap~ : WordWrap,
  on_toggle_wrap~ : @cmd.Cmd,
  emit : @cmd.Emit[Msg],
  fill~ : Bool = false,
) -> @html.Html {
  @ui.source_view(
    @text.document_text(text),
    lang~,
    label~,
    copy_id~,
    word_wrap~,
    on_toggle_wrap~,
    on_copy=(src, btn_id) => emit(CopyCodeRequested(src, btn_id)),
    fill~,
  )
}
