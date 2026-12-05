// Package-local bridges connecting pure `@state` and `@ui` primitives for the
// Knowledge perspective (Data Dictionary and Knowledge Base).

///|
using @state {
  type ConceptId,
  type DictFormat,
  type KbReadMode,
  type KbSourceFilter,
  type KnowledgeView,
  type MockupWorkspace,
  type Model,
  type Msg,
  type NamedGraphFilter,
  type ProseSpan,
  type SecondarySidebarWidth,
  concept_matches_filter,
  default_concept_card,
  kb_doc_matches_filter,
  kb_document,
  kb_documents,
  lower_case,
  max_secondary_width,
  min_secondary_width,
  secondary_splitter_key,
}

///|
using @ui {
  type CodeLanguage,
  type WordWrap,
  ears_keyword_span,
  prose_term_button,
  status_notice_card,
}

///|
fn companion_collapse_button(
  title~ : String,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @ui.companion_collapse_btn(title~, on_collapse=emit(CompanionPanelToggled))
}

///|
fn live_intent_status_view(title : String, detail : String) -> @html.Html {
  status_notice_card(title, detail)
}

///|
fn render_prose_spans_with(
  spans : ReadOnlyArray[ProseSpan],
  on_term : (ConceptId) -> @cmd.Cmd,
) -> Array[@html.Html] {
  spans
  .iter()
  .map(span => {
    match span {
      Plain(text) => @html.text(text)
      Keyword(kw) => ears_keyword_span(kw)
      Term(concept, label, deprecated~) =>
        prose_term_button(label, deprecated~, on_click=on_term(concept))
    }
  })
  .to_array()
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
    on_copy=(src, btn_id) => emit(CopyCodeRequested(src, btn_id)),
    fill~,
  )
}
