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
  type SecondarySidebarWidth,
  default_concept_card,
  doc_content,
  live_eval_for,
  live_stage_of,
  live_status_label,
  max_secondary_width,
  min_secondary_width,
  secondary_splitter_key,
}

///|
using @ui {
  type CodeLanguage,
  type MdSection,
  type WordWrap,
  enabled_attrs,
  grade_badge_class,
  render_md_inline_text,
  split_spec_narrative_sections,
  status_notice_card,
}

///|
using @diagrams {sanitize_svg_id_prefix}

///|
fn companion_collapse_button(
  title~ : String,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @ui.companion_collapse_btn(title~, on_collapse=emit(CompanionPanelToggled))
}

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
fn secondary_splitter_view(
  width : SecondarySidebarWidth,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @ui.vertical_splitter(
    id=@state.SecondarySplitterId,
    extra_class="mc-secondary-splitter",
    title="Drag to resize navigation panel · Double-click to reset",
    aria_label="Resize secondary sidebar",
    min_px=min_secondary_width,
    max_px=max_secondary_width,
    now_px=width.pixels(),
    on_keydown=event => {
      match
        secondary_splitter_key(key=event.key(), shift=event.shift_key(), width) {
        Some(msg) => emit(msg)
        None => @cmd.none
      }
    },
  )
}

///|
fn secondary_sidebar_shell(
  model : Model,
  title~ : String,
  count~ : String,
  emit : @cmd.Emit[Msg],
  header_extras : Array[@html.Html],
  body : Array[@html.Html],
) -> @html.Html {
  @ui.secondary_sidebar_pane(
    shown=model.secondary_sidebar is SecondaryShown,
    title~,
    count~,
    splitter=secondary_splitter_view(model.secondary_sidebar_width, emit),
    on_toggle=emit(SecondarySidebarToggled),
    header_extras~,
    body~,
  )
}

///|
fn companion_panel_shell(
  model : Model,
  title~ : String,
  emit : @cmd.Emit[Msg],
  content : Array[@html.Html],
) -> @html.Html {
  @ui.companion_panel(
    shown=model.companion_panel is CompanionShown,
    title~,
    on_expand=emit(CompanionPanelToggled),
    content~,
  )
}

///|
fn copy_handler(emit : @cmd.Emit[Msg]) -> (String, String) -> @cmd.Cmd {
  (text, btn_id) => emit(CopyCodeRequested(text, btn_id))
}

///|
fn code_viewer(
  text : String,
  lang~ : CodeLanguage,
  label~ : String,
  copy_id~ : String,
  word_wrap~ : WordWrap,
  on_toggle_wrap~ : @cmd.Cmd,
  emit : @cmd.Emit[Msg],
  fill~ : Bool = false,
) -> @html.Html {
  @ui.code_viewer(
    text,
    lang~,
    label~,
    copy_id~,
    word_wrap~,
    on_toggle_wrap~,
    on_copy=copy_handler(emit),
    fill~,
  )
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
