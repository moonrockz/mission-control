///|
fn close_button(id : String) -> @html.Html {
  @html.button(
    attrs=@html.Attrs::build()
      .aria_label("Close")
      .autofocus(true)
      .attribute("popovertarget", id)
      .attribute("popovertargetaction", "hide"),
    @assets.decorative_icon(Close),
  )
}

///|
fn preferences(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let style = model.reading_style
  let option = (label : String, selected : Bool, action : @state.FocusAction) => {
    @html.button(
      attrs=@html.Attrs::build().aria_pressed(selected.to_string()),
      on_click=emit(FocusChanged(action)),
      label,
    )
  }
  @html.div(
    id="mc-reading-type",
    class="mc-reader-pop",
    attrs=@html.Attrs::build()
      .popover("auto")
      .role("dialog")
      .aria_label("Reading preferences"),
    [
      @html.div(class="mc-type-row", [
        @html.strong("Reading preferences"),
        close_button("mc-reading-type"),
      ]),
      @html.div(class="mc-type-row", [
        @html.span("Typeface"),
        @html.div(class="mc-seg", [
          option("Serif", style.serif, Typeface(serif=true)),
          option("Sans serif", !style.serif, Typeface(serif=false)),
        ]),
      ]),
      @html.div(class="mc-type-row", [
        @html.span("Text size"),
        @html.div(class="mc-seg", [
          @html.button(
            attrs=@ui.enabled_attrs(style.size > 15).aria_label("Smaller text"),
            on_click=emit(FocusChanged(Smaller)),
            "−",
          ),
          @html.span("\{style.size} px"),
          @html.button(
            attrs=@ui.enabled_attrs(style.size < 24).aria_label("Larger text"),
            on_click=emit(FocusChanged(Larger)),
            "+",
          ),
        ]),
      ]),
      @html.div(class="mc-type-row", [
        @html.span("Line width"),
        @html.div(class="mc-seg", [
          option("Narrow", style.width is Narrow, Width(Narrow)),
          option("Standard", style.width is Medium, Width(Medium)),
          option("Wide", style.width is Wide, Width(Wide)),
        ]),
      ]),
      @html.button(
        on_click=emit(FocusChanged(ResetText)),
        "Reset text settings",
      ),
    ],
  )
}

///|
fn transport(
  model : @state.Model,
  script : @ui.SpeechScript,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  guard model.voice_narration.is_enabled() else { return @html.nothing }
  let status = model.narration_view_status(script.doc_key())
  let (label, icon, action, prev, next) : (
    String,
    @assets.Icon,
    @state.Msg,
    Bool,
    Bool,
  ) = match status {
    Idle =>
      (
        "Read aloud",
        Volume2,
        NarrationStartRequested(script, FromDocument),
        false,
        false,
      )
    Speaking(section_pos~, section_total~, ..) =>
      (
        "Pause",
        Pause,
        NarrationPauseRequested,
        section_pos > 1,
        section_pos < section_total,
      )
    Paused(section_pos~, section_total~, ..) =>
      (
        "Resume",
        Play,
        NarrationResumeRequested,
        section_pos > 1,
        section_pos < section_total,
      )
  }
  let available = model.narration.can_speak() && !script.is_empty()
  let step = (
    name : String,
    icon : @assets.Icon,
    enabled : Bool,
    msg : @state.Msg,
  ) => {
    @html.button(
      title=name,
      attrs=@ui.enabled_attrs(enabled).aria_label(name),
      on_click=if enabled { emit(msg) } else { @cmd.none },
      @assets.decorative_icon(icon),
    )
  }
  @html.div(
    class="mc-reader-audio",
    attrs=@html.Attrs::build().role("group").aria_label("Read aloud controls"),
    [
      step(
        "Previous section",
        ChevronLeft,
        prev,
        NarrationStepSection(Previous),
      ),
      @html.button(
        id=@ui.reader_listen_button_id,
        class="mc-speak",
        attrs=@ui.enabled_attrs(available).aria_label(label),
        on_click=if available { emit(action) } else { @cmd.none },
        [@assets.decorative_icon(icon), @html.span(label)],
      ),
      step("Stop reading", Square, !(status is Idle), NarrationStopRequested),
      step("Next section", ChevronRight, next, NarrationStepSection(Next)),
      @html.button(
        attrs=@html.Attrs::build().aria_label(
          "Playback speed \{model.speech_rate.label()}",
        ),
        on_click=emit(SpeechRateChosen(model.speech_rate.next())),
        model.speech_rate.label(),
      ),
    ],
  )
}

///|
/// A document in the order shown in the perspective's filtered list.
pub struct Entry {
  title : String
  current : Bool
  select : @cmd.Cmd
}

///|
/// Create a navigation entry with the existing document selection command.
pub fn Entry::Entry(title : String, current : Bool, select : @cmd.Cmd) -> Entry {
  { title, current, select, }
}

///|
/// Shared read-only layout for Review and Knowledge Base. All document
/// selection and resource resolution stay with the originating perspective.
pub fn view(
  model : @state.Model,
  reading : @ui.DocumentReading,
  entries : Array[Entry],
  emit : @cmd.Emit[@state.Msg],
  diagram_host~ : @diagrams.DiagramHost = @diagrams.DiagramHost::noop(),
  on_link~ : (String) -> @cmd.Cmd? = _ => None,
  image_source~ : (String) -> String? = _ => None,
) -> @html.Html {
  let script = reading.script()
  let style = model.reading_style
  let active = match model.narration.playback.chunk_index() {
    Some(chunk) if !(model.narration_view_status(script.doc_key()) is Idle) =>
      script.chunk(chunk.as_int())
    _ => None
  }
  let mut position = None
  let toc = [
    @html.div(class="mc-type-row", [
      @html.strong("Contents"),
      close_button("mc-reading-toc"),
    ]),
  ]
  let sections = () => {
    for sec in reading.sections() {
      toc.push(
        @html.button(
          class="mc-toc-section",
          attrs=@html.Attrs::build().data_set(
            "jump",
            "mc-section-\{sec.index().as_int()}",
          ),
          @ui.clean_spoken_markdown_text(sec.title()),
        ),
      )
    }
  }
  for i, entry in entries {
    toc.push(
      @html.button(
        attrs=@html.Attrs::build().aria_current(entry.current.to_string()),
        on_click=entry.select,
        entry.title,
      ),
    )
    if entry.current {
      position = Some(i)
      sections()
    }
  }
  if position is None {
    toc.push(@html.strong(script.doc_title()))
    sections()
  }
  let neighbor = (offset : Int32, name : String) => {
    let entry = match position {
      Some(i) => entries.get(i + offset)
      None => None
    }
    @html.button(
      attrs=@ui.enabled_attrs(entry is Some(_)).aria_label(name),
      title=entry.map(e => e.title).unwrap_or(name),
      on_click=entry.map(e => e.select).unwrap_or(@cmd.none),
      [
        if offset < 0 {
          @assets.decorative_icon(ChevronLeft)
        } else {
          @html.nothing
        },
        @html.span(
          class="mc-cut",
          entry
          .map(e => e.title)
          .unwrap_or(if offset < 0 { "Previous" } else { "Next" }),
        ),
        if offset > 0 {
          @assets.decorative_icon(ChevronRight)
        } else {
          @html.nothing
        },
      ],
    )
  }
  let reason = match model.narration.availability {
    Unavailable(error) => Some(error.message())
    _ if script.is_empty() => Some("This document has no readable text.")
    _ => model.narration.last_error.map(e => e.message())
  }
  let measure = match style.width {
    Narrow => 51
    Medium => 65
    Wide => 80
  }
  @html.div(
    class="mc-reader",
    attrs=@html.Attrs::build().data_set("document", script.doc_key().as_str()),
    [
      @html.header(class="mc-reader-head", [
        @html.button(
          attrs=@html.Attrs::build().attribute(
            "popovertarget", "mc-reading-toc",
          ),
          [@assets.decorative_icon(List), @html.span("Contents")],
        ),
        @html.span(class="mc-reader-title mc-cut", script.doc_title()),
        transport(model, script, emit),
        @html.button(
          attrs=@html.Attrs::build()
            .aria_label("Reading preferences")
            .attribute("popovertarget", "mc-reading-type"),
          [@html.strong("Aa"), @html.span("Text")],
        ),
        @html.button(
          attrs=@html.Attrs::build().aria_label("Exit reading"),
          on_click=emit(FocusChanged(Leave)),
          [@assets.decorative_icon(Close), @html.span("Exit reading")],
        ),
      ]),
      if model.voice_narration.is_enabled() && reason is Some(message) {
        @html.div(
          class="mc-narration-notice",
          attrs=@html.Attrs::build().role("status"),
          message,
        )
      } else {
        @html.nothing
      },
      @html.div(
        class="mc-reader-progress",
        attrs=@html.Attrs::build()
          .role("progressbar")
          .aria_label("Reading progress"),
        @html.span(""),
      ),
      @html.div(
        id="mc-reading-scroll",
        attrs=@html.Attrs::build()
          .attribute("tabindex", "0")
          .aria_label("Reading")
          .role("region"),
        style=[
          "--mc-measure:\{measure}ch",
          "font-size:\{style.size}px",
          "font-family:" +
          (if style.serif { "Georgia,serif" } else { "var(--rui-font-sans)" }),
        ],
        @ui.focused_prose(
          reading,
          active,
          model.word_wrap,
          emit(WordWrapToggled),
          (src, id) => emit(CopyCodeRequested(src, id)),
          model.appearance,
          id => model.diagram_zoom(id),
          (id, z) => emit(DiagramZoomChanged(id, z)),
          ov => emit(DiagramOverlayOpened(ov)),
          diagram_host,
          on_link,
          image_source,
        ),
      ),
      @html.div(class="mc-reader-foot", [
        neighbor(-1, "Previous document"),
        @html.span([
          @html.span(
            match position {
              Some(i) => "\{i+1} of \{entries.length()} · "
              None => ""
            },
          ),
          @html.span(id="mc-reading-percent", ""),
        ]),
        neighbor(1, "Next document"),
      ]),
      @html.div(
        id="mc-reading-toc",
        class="mc-reader-pop",
        attrs=@html.Attrs::build()
          .popover("auto")
          .role("dialog")
          .aria_label("Contents"),
        toc,
      ),
      preferences(model, emit),
    ],
  )
}
