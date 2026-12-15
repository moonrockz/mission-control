///|
/// Render the same Markdown blocks and diagrams as Preview. Group the
/// passages by the indices used by the speech script, including its preamble.
pub fn focused_prose(
  reading : DocumentReading,
  active : SpeechChunk?,
  word_wrap : WordWrap,
  on_toggle_wrap : @cmd.Cmd,
  on_copy : (String, String) -> @cmd.Cmd,
  appearance : @theme.Appearance,
  diagram_zoom : (String) -> @diagrams.DiagramZoom,
  on_diagram_zoom : (String, @diagrams.DiagramZoom) -> @cmd.Cmd,
  on_diagram_overlay : (@diagrams.DiagramOverlay) -> @cmd.Cmd,
  diagram_host : @diagrams.DiagramHost,
  on_link : (String) -> @cmd.Cmd?,
  image_source : (String) -> String?,
) -> @html.Html {
  let nodes = [@html.h1(reading.script().doc_title())]
  let chunks = reading.script().chunks()
  let mut cursor = 0
  for sec in reading.sections() {
    let index = sec.index.as_int()
    let passage_attrs = (block : Int32?) => {
      let start = cursor
      while chunks.get(cursor) is Some(chunk) &&
            chunk.section_index == sec.index &&
            chunk.block_index == block {
        cursor = cursor + 1
      }
      let attrs = @html.Attrs::build()
      if start == cursor {
        attrs
      } else {
        attrs.data_set("chunk", "\{start}")
      }
    }
    let mark = (block : Int32?) => {
      if active is Some(chunk) &&
        chunk.section_index == sec.index &&
        chunk.block_index == block {
        "mc-passage mc-spoken"
      } else {
        "mc-passage"
      }
    }
    let body : Array[@html.Html] = []
    if sec.title_line is Some(_) {
      body.push(
        @html.h2(
          class=mark(None),
          attrs=passage_attrs(None),
          render_md_inline_text(sec.title),
        ),
      )
    }
    for i, spanned in sec.blocks {
      let html = render_md_block(
        spanned.block,
        "focus-\{index}",
        i,
        word_wrap,
        on_toggle_wrap,
        on_copy,
        appearance,
        diagram_zoom,
        on_diagram_zoom,
        on_diagram_overlay,
        diagram_host,
        on_link~,
        image_source~,
      )
      body.push(
        @html.div(class=mark(Some(i)), attrs=passage_attrs(Some(i)), html),
      )
    }
    nodes.push(
      @html.section(
        id="mc-section-\{index}",
        attrs=@html.Attrs::build().data_set("speech-section", "\{index}"),
        body,
      ),
    )
  }
  @html.article(class="mc-focused-prose", nodes)
}
