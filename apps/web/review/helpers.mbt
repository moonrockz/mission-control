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
fn review_section_narration(
  reading : @ui.DocumentReading,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @ui.SectionNarration {
  let script = reading.script()
  if !model.voice_narration.is_enabled() ||
    !model.narration.can_speak() ||
    script.is_empty() {
    Hidden
  } else {
    Ready(
      active_section=model.active_narration_section(script.doc_key()),
      speakable_sections=script.speakable_sections(),
      on_read_section=sec_idx => {
        emit(NarrationStartRequested(script, FromSection(sec_idx)))
      },
    )
  }
}

///|
fn review_reading_controls(
  reading : @ui.DocumentReading,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let estimate = reading.estimate()
  let script = reading.script()
  let status = model.narration_view_status(script.doc_key())
  @ui.reading_controls_bar(
    estimate,
    show_section_times=model.section_reading_time,
    on_toggle_section_times=emit(
      ActionChosen(ToggleSectionReadingTime(model.section_reading_time.other())),
    ),
    voice_narration=model.voice_narration,
    speech_availability=model.narration.availability,
    narration_status=status,
    narration_error=model.narration.last_error,
    rate=model.speech_rate,
    has_speakable_content=!script.is_empty(),
    on_start=emit(NarrationStartRequested(script, FromDocument)),
    on_pause=emit(NarrationPauseRequested),
    on_resume=emit(NarrationResumeRequested),
    on_stop=emit(NarrationStopRequested),
    on_prev_section=emit(NarrationStepSection(Previous)),
    on_next_section=emit(NarrationStepSection(Next)),
    on_cycle_rate=emit(SpeechRateChosen(model.speech_rate.next())),
  )
}

///|
fn review_md_preview(
  reading : @ui.DocumentReading,
  lines : ReadOnlyArray[String],
  id_prefix : String,
  narration~ : @ui.SectionNarration,
  model : Model,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
) -> @html.Html {
  @ui.render_md_preview_reading(
    reading,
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
    show_section_times=model.section_reading_time,
    narration~,
  )
}

///|
/// The section cards of `sections`, which come from the lines `rendered` of the
/// open document.
fn review_md_section_cards(
  sections : ReadOnlyArray[MdSection],
  id_prefix : String,
  narration~ : @ui.SectionNarration,
  section_estimate_map~ : Map[Int32, @ui.SectionEstimate],
  speakable_section_set~ : Map[Int32, Unit],
  card_comments? : @ui.CardComments,
  marks? : @ui.ProseMarks,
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
    card_comments?,
    marks?,
    show_section_times=model.section_reading_time,
    narration~,
    section_estimate_map~,
    speakable_section_set~,
  )
}

///|
/// Renders a specification or spec-delta document in exact source section
/// order, pairing each requirements section (`Requirements`, `ADDED`,
/// `MODIFIED`, `REMOVED`, `RENAMED`) with its own typed section index,
/// reading-time badge, and narration control.
fn render_structured_spec_sheet(
  reading : @ui.DocumentReading,
  reqs : ReadOnlyArray[@app.WireRequirementDelta],
  is_delta~ : Bool,
  rendered~ : ReadOnlyArray[String],
  copy_prefix~ : String,
  narration~ : @ui.SectionNarration,
  model : Model,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
) -> @html.Html {
  let estimates = reading.estimate().sections()
  let est_by_idx : Map[Int32, @ui.SectionEstimate] = Map([])
  for est in estimates {
    est_by_idx[est.index().as_int()] = est
  }
  let speakable_set = narration.speakable_set()
  let card_comments = review_card_comments(model, emit)
  let prose_marks = review_prose_marks(model, emit, rendered)
  let parts : Array[@html.Html] = []
  let used : Array[Bool] = Array::make(reqs.length(), false)
  let indices_by_title : Map[String, Array[Int32]] = Map([])
  for idx = 0; idx < reqs.length(); idx = idx + 1 {
    match indices_by_title.get(reqs[idx].title) {
      Some(list) => list.push(idx)
      None => indices_by_title[reqs[idx].title] = [idx]
    }
  }
  let mut req_card_offset = 0
  let total_parsed_reqs = reading
    .sections()
    .iter()
    .filter(s => @ui.is_requirements_section_heading(s.title()))
    .fold(init=0, (acc, s) => acc + s.requirement_count())
  let mut narrative_group = 0
  let mut pending_narrative : Array[MdSection] = []
  fn flush_narrative() -> Unit {
    if !pending_narrative.is_empty() {
      let cards = review_md_section_cards(
        ReadOnlyArray::from_array(pending_narrative),
        "\{copy_prefix}-narr-\{narrative_group}",
        narration~,
        section_estimate_map=est_by_idx,
        speakable_section_set=speakable_set,
        card_comments?,
        marks?=prose_marks,
        model,
        emit,
        diagram_host,
      )
      parts.push(@html.fragment(cards))
      narrative_group = narrative_group + 1
      pending_narrative = []
    }
  }
  fn take_for_section(
    sec : MdSection,
  ) -> ReadOnlyArray[@app.WireRequirementDelta] {
    let expected_kind = @ui.requirements_heading_delta_kind(sec.title())
    let titles = sec.requirement_titles()
    if !titles.is_empty() {
      let required_kind : @app.WireRequirementDeltaKind = expected_kind.unwrap_or(
        Added,
      )
      let slice : Array[@app.WireRequirementDelta] = []
      for title in titles {
        if indices_by_title.get(title) is Some(candidates) {
          for idx in candidates {
            if !used[idx] && reqs[idx].kind == required_kind {
              used[idx] = true
              slice.push(reqs[idx])
              break
            }
          }
        }
      }
      return ReadOnlyArray::from_array(slice)
    }
    if total_parsed_reqs > 0 {
      return []
    }
    let slice : Array[@app.WireRequirementDelta] = []
    for idx = 0; idx < reqs.length(); idx = idx + 1 {
      if !used[idx] {
        let matches = match expected_kind {
          Some(k) => reqs[idx].kind == k
          None => true
        }
        if matches {
          used[idx] = true
          slice.push(reqs[idx])
        }
      }
    }
    ReadOnlyArray::from_array(slice)
  }
  for sec in reading.sections() {
    if @ui.is_requirements_section_heading(sec.title()) {
      flush_narrative()
      let sec_duration = match est_by_idx.get(sec.index().as_int()) {
        Some(est) => est.duration()
        None => @ui.ReadingDuration::zero()
      }
      let matching_reqs = take_for_section(sec)
      parts.push(
        render_structured_spec_requirements(
          matching_reqs,
          heading_title=sec.title(),
          is_delta~,
          card_offset=req_card_offset,
          card_comments?,
          show_section_times=model.section_reading_time,
          req_duration=sec_duration,
          narration~,
          section_index=sec.index(),
          is_speakable=speakable_set.contains(sec.index().as_int()),
        ),
      )
      req_card_offset = req_card_offset + matching_reqs.length()
    } else {
      pending_narrative.push(sec)
    }
  }
  flush_narrative()
  let remaining : Array[@app.WireRequirementDelta] = []
  for idx = 0; idx < reqs.length(); idx = idx + 1 {
    if !used[idx] {
      remaining.push(reqs[idx])
    }
  }
  if !remaining.is_empty() {
    parts.push(
      render_structured_spec_requirements(
        ReadOnlyArray::from_array(remaining),
        is_delta~,
        card_offset=req_card_offset,
        card_comments?,
        show_section_times=model.section_reading_time,
        narration=Hidden,
      ),
    )
  }
  @html.div(class="mc-spec-sheet", parts)
}

///|
/// Renders one checklist task row (`Done`/`Open` pill, optional code, inline label).
fn render_checklist_task_row(task : @app.WireTaskItem) -> @html.Html {
  @html.div(
    style=[
      "display:flex;align-items:center;gap:0.5rem;padding:0.5rem 0.75rem;border:1px solid var(--rui-border);border-radius:0.5rem;font-size:0.8125rem",
    ],
    [
      @html.span(
        class=if task.completed { "mc-pill-good" } else { "mc-pill-warn" },
        if task.completed {
          "Done"
        } else {
          "Open"
        },
      ),
      if !task.code.is_empty() {
        @html.span(
          style=[
            "font-family:var(--mc-mono);font-size:0.75rem;color:var(--rui-muted-foreground)",
          ],
          task.code,
        )
      } else {
        @html.nothing
      },
      @html.span(render_md_inline_text(task.label)),
    ],
  )
}

///|
/// Renders a checklist document (`tasks.md`) grouped by its analyzed Markdown
/// sections so every section shows its reading-time badge, per-section Read
/// aloud button, and active narration highlight. Uses parsed section checklist
/// counts so fenced code samples and commented-out tasks never misalign rows.
fn render_structured_task_sheet(
  reading : @ui.DocumentReading,
  tasks : ReadOnlyArray[@app.WireTaskItem],
  progress : @app.WireTaskProgress,
  copy_prefix~ : String,
  narration~ : @ui.SectionNarration,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let estimates = reading.estimate().sections()
  let est_by_idx : Map[Int32, @ui.SectionEstimate] = Map([])
  for est in estimates {
    est_by_idx[est.index().as_int()] = est
  }
  let speakable_set = narration.speakable_set()
  let card_comments = review_card_comments(model, emit)
  let sections = reading.sections()
  let cards : Array[@html.Html] = [
    @html.p(
      style=["margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)"],
      "\{progress.completed}/\{progress.total} tasks completed (\{progress.percent()}%)",
    ),
  ]
  let used : Array[Bool] = Array::make(tasks.length(), false)
  let task_key = (completed : Bool, code : String, label : String) => {
    "\{if completed { 1 } else { 0 }}\u{0}\{code}\u{0}\{label}"
  }
  let indices_by_task : Map[String, Array[Int32]] = Map([])
  for idx = 0; idx < tasks.length(); idx = idx + 1 {
    let key = task_key(tasks[idx].completed, tasks[idx].code, tasks[idx].label)
    match indices_by_task.get(key) {
      Some(list) => list.push(idx)
      None => indices_by_task[key] = [idx]
    }
  }
  let total_parsed_tasks = sections
    .iter()
    .fold(init=0, (acc, s) => acc + s.checklist_item_count())
  for sec in sections {
    let sec_idx = sec.index()
    let is_speaking = match narration {
      Ready(active_section=Some(active), ..) => active == sec_idx
      _ => false
    }
    let badge_node : @html.Html = if model.section_reading_time.is_shown() {
      match est_by_idx.get(sec_idx.as_int()) {
        Some(est) => {
          let lbl = est.duration().section_label()
          if lbl.is_empty() {
            @html.nothing
          } else {
            @html.span(class="mc-section-time-badge", [
              @assets.decorative_icon(Clock, size=Xs),
              @html.span(lbl),
            ])
          }
        }
        None => @html.nothing
      }
    } else {
      @html.nothing
    }
    let listen_btn : @html.Html = match narration {
      Ready(on_read_section~, ..) if speakable_set.contains(sec_idx.as_int()) =>
        @html.button(
          type_="button",
          class=if is_speaking {
            "mc-section-speak-btn active"
          } else {
            "mc-section-speak-btn"
          },
          title=if is_speaking {
            "Reading \"\{sec.title()}\" aloud"
          } else {
            "Read \"\{sec.title()}\" aloud"
          },
          attrs=@html.Attrs::build().aria_label(
            if is_speaking {
              "Reading \{sec.title()} aloud"
            } else {
              "Read \{sec.title()} aloud"
            },
          ),
          on_click=on_read_section(sec_idx),
          @assets.decorative_icon(
            if is_speaking {
              Volume2
            } else {
              Play
            },
            size=Xs,
          ),
        )
      _ => @html.nothing
    }
    let row_nodes : Array[@html.Html] = []
    let parsed_tasks = sec.checklist_tasks()
    if !parsed_tasks.is_empty() {
      for parsed in parsed_tasks {
        let key = task_key(parsed.completed(), parsed.code(), parsed.label())
        if indices_by_task.get(key) is Some(candidates) {
          for idx in candidates {
            if !used[idx] {
              used[idx] = true
              row_nodes.push(render_checklist_task_row(tasks[idx]))
              break
            }
          }
        }
      }
    } else if total_parsed_tasks == 0 {
      for idx = 0; idx < tasks.length(); idx = idx + 1 {
        if !used[idx] {
          used[idx] = true
          row_nodes.push(render_checklist_task_row(tasks[idx]))
        }
      }
    }
    let card = "\{copy_prefix}-card-\{sec_idx.as_int()}"
    let comment_button = match card_comments {
      Some(comments) => @ui.card_comment_button(comments, card, sec.title())
      None => @html.nothing
    }
    let base_attrs = @html.Attrs::build()
      .data_set("card", card)
      .data_set("speech-section", "\{sec_idx.as_int()}")
    let card_attrs = if is_speaking {
      base_attrs.aria_current("true")
    } else {
      base_attrs
    }
    cards.push(
      @html.section(
        class=if is_speaking {
          "mc-struct-section speaking"
        } else {
          "mc-struct-section"
        },
        attrs=card_attrs,
        [
          @html.div(class="mc-struct-heading-row", [
            @html.h3(
              class="mc-struct-heading-title",
              render_md_inline_text(sec.title()),
            ),
            @html.span(class="mc-struct-heading-tools", [
              badge_node, listen_btn, comment_button,
            ]),
          ]),
          if row_nodes.is_empty() {
            @html.nothing
          } else {
            @html.div(
              style=["display:flex;flex-direction:column;gap:0.5rem"],
              row_nodes,
            )
          },
          match card_comments {
            Some(comments) => @ui.card_composer(comments, card)
            None => @html.nothing
          },
        ],
      ),
    )
  }
  for idx = 0; idx < tasks.length(); idx = idx + 1 {
    if !used[idx] {
      cards.push(render_checklist_task_row(tasks[idx]))
    }
  }
  @html.div(style=["display:flex;flex-direction:column;gap:0.75rem"], cards)
}

///|
fn review_md_structured(
  reading : @ui.DocumentReading,
  lines : ReadOnlyArray[String],
  id_prefix : String,
  narration~ : @ui.SectionNarration,
  model : Model,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
) -> @html.Html {
  @ui.render_md_structured_sections(
    reading.sections(),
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
    show_section_times=model.section_reading_time,
    narration~,
    section_estimates=reading.estimate().sections(),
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
