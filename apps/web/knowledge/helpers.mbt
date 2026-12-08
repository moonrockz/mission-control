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
  concept_matches_filter,
  default_concept_card,
  kb_doc_matches_filter,
  kb_document,
  kb_documents,
  live_kb_doc_matches,
  lower_case,
}

///|
using @ui {
  type CodeLanguage,
  type DockPanel,
  type PerspectiveView,
  type WordWrap,
  side_panel_header,
  status_notice_card,
}

///|
fn live_intent_status_view(title : String, detail : String) -> @html.Html {
  status_notice_card(title, detail)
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
  let focused_line = model.focused_source_line()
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
      root_id=@state.source_view_root_id,
      focused_line?,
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
        focused_line?,
      )
    RangesUnavailable(reason) =>
      @html.fragment([@ui.source_ranges_unavailable_notice(reason), plain()])
    LinesOnly => plain()
  }
}

///|
/// The panels of the inspector: `first`, `Comments`, and `Scoring` when a
/// document is open (UI-1).
fn with_comments_panel(
  model : Model,
  emit : @cmd.Emit[Msg],
  first : DockPanel,
) -> ReadOnlyArray[DockPanel] {
  let panels : Array[DockPanel] = [first]
  if model.comments_section() is Some(section) {
    panels.push(
      @ui.comments_dock_panel(section, action => {
        emit(CommentActionTaken(action))
      }),
    )
  }
  if model.scoring_section() is Some(section) {
    panels.push(
      @ui.scoring_dock_panel(section, action => emit(ScoringActionTaken(action))),
    )
  }
  ReadOnlyArray::from_array(panels[:])
}

///|
/// The highlights and pins of the threads of the open document in a
/// Structured or Preview view of `doc`, which renders the body lines of the
/// document, after its frontmatter. `None` with no marks.
fn kb_prose_marks(
  model : Model,
  emit : @cmd.Emit[Msg],
  doc : @app.WireKnowledgeDocument,
) -> @ui.ProseMarks? {
  guard @state.frontmatter_offset(doc.source_lines, doc.body_lines)
    is Some(offset) else {
    return None
  }
  let marks = model.prose_marks(doc.body_lines, offset~)
  guard !marks.is_empty() else { return None }
  Some({
    marks,
    on_click: id => emit(CommentActionTaken(SourceMarkChosen(id))),
  })
}

///|
/// The highlights and pins of the threads of the open document when rendering
/// from a paired `(text, view)` where the rendered lines are the full text
/// lines (frontmatter offset 0).
fn kb_pair_prose_marks(
  model : Model,
  emit : @cmd.Emit[Msg],
  lines : ReadOnlyArray[String],
) -> @ui.ProseMarks? {
  let marks = model.prose_marks(lines, offset=0)
  guard !marks.is_empty() else { return None }
  Some({
    marks,
    on_click: id => emit(CommentActionTaken(SourceMarkChosen(id))),
  })
}
