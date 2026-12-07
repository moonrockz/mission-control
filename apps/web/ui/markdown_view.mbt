// Pure Markdown block, inline, and section parser + HTML renderer for Review
// and Knowledge views (`Structured` section cards and `Preview` prose view).

///|
priv enum MdInline {
  Plain(String)
  InlineCode(String)
  Strong(String)
  Em(String)
  Link(label~ : String, href~ : String)
  InternalLink(label~ : String, href~ : String)
}

///|
priv enum MdBlock {
  Heading(level~ : Int32, text~ : String)
  Paragraph(Array[MdInline])
  BulletList(Array[Array[MdInline]])
  OrderedList(Array[Array[MdInline]])
  Blockquote(Array[MdInline])
  CodeBlock(lang~ : String, code~ : String)
  Table(
    headers~ : Array[Array[MdInline]],
    rows~ : Array[Array[Array[MdInline]]],
  )
  ThematicBreak
}

///|
/// A parsed semantic Markdown section grouped under a `##` heading.
pub struct MdSection {
  priv title : String
  priv blocks : Array[MdBlock]
}

///|
/// Returns the heading text of this Markdown section.
pub fn MdSection::title(self : MdSection) -> String {
  self.title
}

///|
/// Returns the number of top-level blocks inside this section.
pub fn MdSection::block_count(self : MdSection) -> Int32 {
  self.blocks.length()
}

///|
fn is_safe_http_href(href : String) -> Bool {
  href.has_prefix("https://") || href.has_prefix("http://")
}

///|
fn is_safe_internal_href(href : String) -> Bool {
  !href.is_empty() && !href.contains(":")
}

///|
fn parse_md_inlines(text : String) -> Array[MdInline] {
  let out : Array[MdInline] = []
  let chars = text.to_array()
  let n = chars.length()
  let plain = StringBuilder()
  fn flush_plain() {
    let s = plain.to_string()
    if !s.is_empty() {
      out.push(Plain(s))
      plain.reset()
    }
  }
  let mut i = 0
  while i < n {
    let ch = chars[i]
    if ch == '`' {
      let mut j = i + 1
      while j < n && chars[j] != '`' {
        j = j + 1
      }
      if j < n && j > i + 1 {
        flush_plain()
        let code_buf = StringBuilder()
        for k = i + 1; k < j; k = k + 1 {
          code_buf.write_char(chars[k])
        }
        out.push(InlineCode(code_buf.to_string()))
        i = j + 1
        continue
      }
    }
    if ch == '*' && i + 1 < n && chars[i + 1] == '*' {
      let mut j = i + 2
      while j + 1 < n && !(chars[j] == '*' && chars[j + 1] == '*') {
        j = j + 1
      }
      if j + 1 < n && j > i + 2 {
        flush_plain()
        let buf = StringBuilder()
        for k = i + 2; k < j; k = k + 1 {
          buf.write_char(chars[k])
        }
        out.push(Strong(buf.to_string()))
        i = j + 2
        continue
      }
    }
    if ch == '*' && i + 1 < n && chars[i + 1] != ' ' && chars[i + 1] != '*' {
      let mut j = i + 1
      while j < n && chars[j] != '*' {
        j = j + 1
      }
      if j < n && j > i + 1 && chars[j - 1] != ' ' {
        flush_plain()
        let buf = StringBuilder()
        for k = i + 1; k < j; k = k + 1 {
          buf.write_char(chars[k])
        }
        out.push(Em(buf.to_string()))
        i = j + 1
        continue
      }
    }
    if ch == '[' {
      let mut close_b = i + 1
      while close_b < n && chars[close_b] != ']' {
        close_b = close_b + 1
      }
      if close_b + 1 < n && chars[close_b + 1] == '(' {
        let mut close_p = close_b + 2
        while close_p < n && chars[close_p] != ')' {
          close_p = close_p + 1
        }
        if close_p < n && close_b > i + 1 && close_p > close_b + 2 {
          let label_buf = StringBuilder()
          for k = i + 1; k < close_b; k = k + 1 {
            label_buf.write_char(chars[k])
          }
          let href_buf = StringBuilder()
          for k = close_b + 2; k < close_p; k = k + 1 {
            href_buf.write_char(chars[k])
          }
          let href = href_buf.to_string().trim().to_owned()
          if is_safe_http_href(href) {
            flush_plain()
            out.push(Link(label=label_buf.to_string(), href~))
            i = close_p + 1
            continue
          }
          if is_safe_internal_href(href) {
            flush_plain()
            out.push(InternalLink(label=label_buf.to_string(), href~))
            i = close_p + 1
            continue
          }
        }
      }
    }
    plain.write_char(ch)
    i = i + 1
  }
  flush_plain()
  out
}

///|
fn parse_heading_line(trimmed : String) -> (Int32, String)? {
  let mut level = 0
  for ch in trimmed {
    if ch == '#' && level < 6 {
      level = level + 1
    } else {
      break
    }
  }
  guard level > 0 else { return None }
  let rest = trimmed[level:].to_owned()
  guard rest.has_prefix(" ") else { return None }
  Some((level, rest.trim().to_owned()))
}

///|
fn strip_bullet_prefix(trimmed : String) -> String? {
  match trimmed.strip_prefix("- ") {
    Some(r) => Some(r.trim().to_owned())
    None =>
      match trimmed.strip_prefix("* ") {
        Some(r) => Some(r.trim().to_owned())
        None => None
      }
  }
}

///|
fn strip_ordered_prefix(trimmed : String) -> String? {
  let chars = trimmed.to_array()
  let mut i = 0
  while i < chars.length() && chars[i] is ('0'..<='9') {
    i = i + 1
  }
  guard i > 0 &&
    i + 1 < chars.length() &&
    chars[i] == '.' &&
    chars[i + 1] == ' ' else {
    return None
  }
  Some(trimmed[i + 2:].trim().to_owned())
}

///|
fn is_table_separator_line(trimmed : String) -> Bool {
  guard trimmed.contains("|") && trimmed.contains("-") else { return false }
  for ch in trimmed {
    guard ch is ('|' | '-' | ':' | ' ' | '\t') else { return false }
  }
  true
}

///|
fn parse_table_cells(trimmed : String) -> Array[Array[MdInline]] {
  let inner = match trimmed.strip_prefix("|") {
    Some(r) => r.to_owned()
    None => trimmed
  }
  let inner = match inner.strip_suffix("|") {
    Some(r) => r.to_owned()
    None => inner
  }
  let cells : Array[Array[MdInline]] = []
  for part in inner.split("|") {
    cells.push(parse_md_inlines(part.trim().to_owned()))
  }
  cells
}

///|
fn is_thematic_break(trimmed : String) -> Bool {
  trimmed == "---" || trimmed == "***" || trimmed == "___"
}

///|
fn parse_md_blocks(lines : ReadOnlyArray[String]) -> Array[MdBlock] {
  let blocks : Array[MdBlock] = []
  let n = lines.length()
  let mut i = 0
  while i < n {
    let raw = lines[i]
    let trimmed = raw.trim().to_owned()
    if trimmed.is_empty() {
      i = i + 1
      continue
    }
    if trimmed.strip_prefix("```") is Some(lang_view) {
      let lang = lang_view.trim().to_owned()
      let code_lines : Array[String] = []
      i = i + 1
      while i < n && !lines[i].trim().has_prefix("```") {
        code_lines.push(lines[i])
        i = i + 1
      }
      if i < n {
        i = i + 1
      }
      blocks.push(CodeBlock(lang~, code=code_lines.join("\n")))
      continue
    }
    if is_thematic_break(trimmed) {
      blocks.push(ThematicBreak)
      i = i + 1
      continue
    }
    if parse_heading_line(trimmed) is Some((level, text)) {
      blocks.push(Heading(level~, text~))
      i = i + 1
      continue
    }
    if trimmed.strip_prefix(">") is Some(_) {
      let q_lines : Array[String] = []
      while i < n {
        let t = lines[i].trim().to_owned()
        match t.strip_prefix(">") {
          Some(rest) => {
            q_lines.push(rest.trim().to_owned())
            i = i + 1
          }
          None => break
        }
      }
      blocks.push(Blockquote(parse_md_inlines(q_lines.join(" "))))
      continue
    }
    if trimmed.contains("|") &&
      i + 1 < n &&
      is_table_separator_line(lines[i + 1].trim().to_owned()) {
      let headers = parse_table_cells(trimmed)
      i = i + 2
      let rows : Array[Array[Array[MdInline]]] = []
      while i < n {
        let row_trimmed = lines[i].trim().to_owned()
        if row_trimmed.is_empty() || !row_trimmed.contains("|") {
          break
        }
        rows.push(parse_table_cells(row_trimmed))
        i = i + 1
      }
      blocks.push(Table(headers~, rows~))
      continue
    }
    if strip_bullet_prefix(trimmed) is Some(_) {
      let items : Array[Array[MdInline]] = []
      while i < n {
        let t = lines[i].trim().to_owned()
        match strip_bullet_prefix(t) {
          Some(item_text) => {
            let parts : Array[String] = [item_text]
            i = i + 1
            while i < n {
              let cont_raw = lines[i]
              let cont_t = cont_raw.trim().to_owned()
              if cont_t.is_empty() ||
                strip_bullet_prefix(cont_t) is Some(_) ||
                strip_ordered_prefix(cont_t) is Some(_) ||
                parse_heading_line(cont_t) is Some(_) ||
                cont_t.has_prefix("```") {
                break
              }
              if cont_raw.has_prefix("  ") || cont_raw.has_prefix("\t") {
                parts.push(cont_t)
                i = i + 1
              } else {
                break
              }
            }
            items.push(parse_md_inlines(parts.join(" ")))
          }
          None => break
        }
      }
      blocks.push(BulletList(items))
      continue
    }
    if strip_ordered_prefix(trimmed) is Some(_) {
      let items : Array[Array[MdInline]] = []
      while i < n {
        let t = lines[i].trim().to_owned()
        match strip_ordered_prefix(t) {
          Some(item_text) => {
            items.push(parse_md_inlines(item_text))
            i = i + 1
          }
          None => break
        }
      }
      blocks.push(OrderedList(items))
      continue
    }
    let p_lines : Array[String] = []
    while i < n {
      let t = lines[i].trim().to_owned()
      if t.is_empty() ||
        t.has_prefix("```") ||
        is_thematic_break(t) ||
        parse_heading_line(t) is Some(_) ||
        t.has_prefix(">") ||
        strip_bullet_prefix(t) is Some(_) ||
        strip_ordered_prefix(t) is Some(_) {
        break
      }
      p_lines.push(t)
      i = i + 1
    }
    if !p_lines.is_empty() {
      blocks.push(Paragraph(parse_md_inlines(p_lines.join(" "))))
    }
  }
  blocks
}

///|
/// Groups parsed Markdown blocks into named semantic sections split on `##`
/// headings, omitting a leading `#` title.
pub fn split_md_sections(
  lines : ReadOnlyArray[String],
) -> ReadOnlyArray[MdSection] {
  let blocks = parse_md_blocks(lines)
  let sections : Array[MdSection] = []
  let mut cur_title = "Overview"
  let mut cur_blocks : Array[MdBlock] = []
  let mut skipped_h1 = false
  for block in blocks {
    match block {
      Heading(level=1, ..) if !skipped_h1 &&
        sections.is_empty() &&
        cur_blocks.is_empty() => skipped_h1 = true
      Heading(level=2, text~) => {
        if !cur_blocks.is_empty() {
          sections.push({ title: cur_title, blocks: cur_blocks, })
        }
        cur_title = text
        cur_blocks = []
      }
      other => cur_blocks.push(other)
    }
  }
  if !cur_blocks.is_empty() {
    sections.push({ title: cur_title, blocks: cur_blocks, })
  }
  ReadOnlyArray::from_array(sections)
}

///|
/// Returns `true` when a `##` heading opens a requirements list rendered by
/// dedicated structured requirement cards.
pub fn is_requirements_section_heading(title : String) -> Bool {
  match title.trim().to_lower() {
    "requirements"
    | "added requirements"
    | "modified requirements"
    | "removed requirements"
    | "renamed requirements" => true
    _ => false
  }
}

///|
/// Splits non-requirement narrative sections of a spec document into sections
/// appearing before the requirements block and sections after it.
pub fn split_spec_narrative_sections(
  lines : ReadOnlyArray[String],
) -> (ReadOnlyArray[MdSection], ReadOnlyArray[MdSection]) {
  let sections = split_md_sections(lines)
  let before : Array[MdSection] = []
  let after : Array[MdSection] = []
  let mut seen_requirements = false
  for sec in sections {
    if is_requirements_section_heading(sec.title) {
      seen_requirements = true
    } else if seen_requirements {
      after.push(sec)
    } else {
      before.push(sec)
    }
  }
  (ReadOnlyArray::from_array(before), ReadOnlyArray::from_array(after))
}

///|
fn fence_lang_token(info : String) -> String {
  let trimmed = info.trim().to_owned()
  if trimmed.is_empty() {
    return ""
  }
  for part in trimmed.split(" ") {
    let tok = part.trim().to_owned()
    if !tok.is_empty() {
      return tok.to_lower()
    }
  }
  ""
}

///|
fn code_lang_of_fence(lang : String) -> CodeLanguage {
  match fence_lang_token(lang) {
    "yaml" | "yml" => Yaml
    "bpmn" | "bpmn2" => BpmnXml
    "xml" | "html" | "svg" => Xml
    "ttl" | "turtle" => Turtle
    "json" | "jsonld" | "json-ld" => JsonLd
    "toml" => Toml
    "sh" | "bash" | "zsh" | "shell" => Shell
    "mermaid" | "mmd" | "zenuml" => Mermaid
    "mbt" | "moonbit" => MoonBit
    _ => Markdown
  }
}

///|
fn render_link_label(label : String) -> @html.Html {
  if label.length() >= 2 && label.has_prefix("`") && label.has_suffix("`") {
    let inner = label[1:label.length() - 1].to_owned()
    @html.code(class="mc-md-code", inner)
  } else {
    @html.text(label)
  }
}

///|
fn render_inline_nodes(
  inlines : Array[MdInline],
  on_link~ : (String) -> @cmd.Cmd? = _ => None,
) -> @html.Html {
  @html.fragment(
    inlines
    .iter()
    .map(tok => {
      match tok {
        Plain(s) => @html.text(s)
        InlineCode(s) => @html.code(class="mc-md-code", s)
        Strong(s) => @html.strong(s)
        Em(s) => @html.em(s)
        Link(label~, href~) =>
          @html.a(
            href~,
            target=Blank,
            class="mc-md-link",
            attrs=@html.Attrs::build().rel("noopener noreferrer"),
            render_link_label(label),
          )
        InternalLink(label~, href~) =>
          match on_link(href) {
            Some(cmd) =>
              @html.button(
                class="mc-md-link mc-md-link-btn",
                title=href,
                on_click=cmd,
                render_link_label(label),
              )
            None => render_link_label(label)
          }
      }
    })
    .to_array(),
  )
}

///|
/// Renders inline Markdown formatting (`code`, `**bold**`, `*italic*`, links)
/// for prose strings such as requirement descriptions and summaries.
pub fn render_md_inline_text(text : String) -> @html.Html {
  render_inline_nodes(parse_md_inlines(text))
}

///|
fn render_md_block(
  block : MdBlock,
  copy_prefix : String,
  idx : Int32,
  word_wrap : WordWrap,
  on_toggle_wrap : @cmd.Cmd,
  on_copy : (String, String) -> @cmd.Cmd,
  appearance : @theme.Appearance,
  diagram_zoom : (String) -> @diagrams.DiagramZoom,
  on_diagram_zoom : (String, @diagrams.DiagramZoom) -> @cmd.Cmd,
  on_diagram_overlay : (@diagrams.DiagramOverlay) -> @cmd.Cmd,
  diagram_host : @diagrams.DiagramHost,
  on_link~ : (String) -> @cmd.Cmd? = _ => None,
) -> @html.Html {
  match block {
    Heading(level~, text~) =>
      match level {
        1 | 2 =>
          @html.h3(
            class="mc-md-h2",
            render_inline_nodes(parse_md_inlines(text), on_link~),
          )
        3 =>
          @html.h4(
            class="mc-md-h3",
            render_inline_nodes(parse_md_inlines(text), on_link~),
          )
        _ =>
          @html.h5(
            class="mc-md-h4",
            render_inline_nodes(parse_md_inlines(text), on_link~),
          )
      }
    Paragraph(inlines) =>
      @html.p(class="mc-md-p", render_inline_nodes(inlines, on_link~))
    BulletList(items) =>
      @html.ul(
        class="mc-md-list",
        items
        .iter()
        .map(it => @html.li(render_inline_nodes(it, on_link~)))
        .to_array(),
      )
    OrderedList(items) =>
      @html.ol(
        class="mc-md-list",
        items
        .iter()
        .map(it => @html.li(render_inline_nodes(it, on_link~)))
        .to_array(),
      )
    Blockquote(inlines) =>
      @html.blockquote(
        class="mc-md-quote",
        render_inline_nodes(inlines, on_link~),
      )
    CodeBlock(lang~, code~) =>
      match @diagrams.DiagramFenceKind::of_fence(lang) {
        Some(kind) => {
          let diagram_id = "\{copy_prefix}-diag-\{idx}"
          let lang_label = kind.label()
          @diagrams.diagram_block_view(
            kind,
            code,
            copy_id=diagram_id,
            appearance~,
            zoom=diagram_zoom(diagram_id),
            on_zoom=z => on_diagram_zoom(diagram_id, z),
            on_open_overlay=on_diagram_overlay,
            host=diagram_host,
            render_source=src_copy_id => {
              code_viewer(
                code,
                lang=CodeLanguage::of_diagram_fence(kind),
                label="\{lang_label} diagram source",
                copy_id=src_copy_id,
                word_wrap~,
                on_toggle_wrap~,
                on_copy~,
                fill=false,
              )
            },
          )
        }
        None =>
          code_viewer(
            code,
            lang=code_lang_of_fence(lang),
            label=if lang.is_empty() {
              "Code block"
            } else {
              "\{lang} code block"
            },
            copy_id="\{copy_prefix}-code-\{idx}",
            word_wrap~,
            on_toggle_wrap~,
            on_copy~,
            fill=false,
          )
      }
    Table(headers~, rows~) =>
      @html.div(
        class="mc-md-table-wrap",
        @html.table(class="mc-md-table", [
          @html.thead(
            @html.tr(
              headers
              .iter()
              .map(h => @html.th(render_inline_nodes(h, on_link~)))
              .to_array(),
            ),
          ),
          @html.tbody(
            rows
            .iter()
            .map(row => {
              @html.tr(
                row
                .iter()
                .map(cell => @html.td(render_inline_nodes(cell, on_link~)))
                .to_array(),
              )
            })
            .to_array(),
          ),
        ]),
      )
    ThematicBreak => @html.hr(class="mc-md-hr")
  }
}

///|
/// Renders parsed `MdSection` entries as structured semantic section cards,
/// highlighting `Purpose` sections so spec goals stand out cleanly.
pub fn render_md_section_cards(
  sections : ReadOnlyArray[MdSection],
  copy_prefix : String,
  word_wrap~ : WordWrap = WordWrap::default(),
  on_toggle_wrap~ : @cmd.Cmd = @cmd.none,
  on_copy~ : (String, String) -> @cmd.Cmd = (_, _) => @cmd.none,
  appearance~ : @theme.Appearance = System,
  diagram_zoom~ : (String) -> @diagrams.DiagramZoom = _ => Fit,
  on_diagram_zoom~ : (String, @diagrams.DiagramZoom) -> @cmd.Cmd = (_, _) => {
    @cmd.none
  },
  on_diagram_overlay~ : (@diagrams.DiagramOverlay) -> @cmd.Cmd = _ => @cmd.none,
  diagram_host~ : @diagrams.DiagramHost = @diagrams.DiagramHost::noop(),
  on_link~ : (String) -> @cmd.Cmd? = _ => None,
  card_comments? : CardComments,
) -> Array[@html.Html] {
  let cards : Array[@html.Html] = []
  let mut block_seq = 0
  for index, sec in sections {
    let card = "\{copy_prefix}-card-\{index}"
    let comment_button = match card_comments {
      Some(comments) => card_comment_button(comments, card, sec.title)
      None => @html.nothing
    }
    let body_nodes : Array[@html.Html] = []
    for blk in sec.blocks {
      body_nodes.push(
        render_md_block(
          blk,
          copy_prefix,
          block_seq,
          word_wrap,
          on_toggle_wrap,
          on_copy,
          appearance,
          diagram_zoom,
          on_diagram_zoom,
          on_diagram_overlay,
          diagram_host,
          on_link~,
        ),
      )
      block_seq = block_seq + 1
    }
    let is_purpose = sec.title.trim().to_lower() == "purpose"
    let heading : @html.Html = if is_purpose {
      @html.div(class="mc-struct-heading-row", [
        @html.h3(
          class="mc-struct-heading-title",
          render_md_inline_text(sec.title),
        ),
        @html.span(class="mc-struct-heading-tools", [
          @html.span(class="mc-pill-brand", "PURPOSE"),
          comment_button,
        ]),
      ])
    } else if card_comments is Some(_) {
      @html.div(class="mc-struct-heading-row", [
        @html.h3(
          class="mc-struct-heading-title",
          render_md_inline_text(sec.title),
        ),
        comment_button,
      ])
    } else {
      @html.h3(class="mc-struct-heading", render_md_inline_text(sec.title))
    }
    cards.push(
      @html.section(
        class=if is_purpose {
          "mc-struct-section purpose"
        } else {
          "mc-struct-section"
        },
        attrs=@html.Attrs::build().data_set("card", card),
        [
          heading,
          @html.div(class="mc-struct-body", body_nodes),
          match card_comments {
            Some(comments) => card_composer(comments, card)
            None => @html.nothing
          },
        ],
      ),
    )
  }
  cards
}

///|
/// Renders a prose Markdown document as structured semantic section cards.
pub fn render_md_structured(
  lines : ReadOnlyArray[String],
  copy_prefix : String,
  word_wrap~ : WordWrap = WordWrap::default(),
  on_toggle_wrap~ : @cmd.Cmd = @cmd.none,
  on_copy~ : (String, String) -> @cmd.Cmd = (_, _) => @cmd.none,
  appearance~ : @theme.Appearance = System,
  diagram_zoom~ : (String) -> @diagrams.DiagramZoom = _ => Fit,
  on_diagram_zoom~ : (String, @diagrams.DiagramZoom) -> @cmd.Cmd = (_, _) => {
    @cmd.none
  },
  on_diagram_overlay~ : (@diagrams.DiagramOverlay) -> @cmd.Cmd = _ => @cmd.none,
  diagram_host~ : @diagrams.DiagramHost = @diagrams.DiagramHost::noop(),
  on_link~ : (String) -> @cmd.Cmd? = _ => None,
  card_comments? : CardComments,
) -> @html.Html {
  let sections = split_md_sections(lines)
  if sections.is_empty() {
    return @html.p(
      style=["margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)"],
      "This document has no readable content.",
    )
  }
  @html.div(
    style=["display:flex;flex-direction:column;gap:0.875rem"],
    render_md_section_cards(
      sections,
      copy_prefix,
      word_wrap~,
      on_toggle_wrap~,
      on_copy~,
      appearance~,
      diagram_zoom~,
      on_diagram_zoom~,
      on_diagram_overlay~,
      diagram_host~,
      on_link~,
      card_comments?,
    ),
  )
}

///|
/// Renders a Markdown document as continuous formatted editorial prose.
pub fn render_md_preview(
  lines : ReadOnlyArray[String],
  copy_prefix : String,
  word_wrap~ : WordWrap = WordWrap::default(),
  on_toggle_wrap~ : @cmd.Cmd = @cmd.none,
  on_copy~ : (String, String) -> @cmd.Cmd = (_, _) => @cmd.none,
  appearance~ : @theme.Appearance = System,
  diagram_zoom~ : (String) -> @diagrams.DiagramZoom = _ => Fit,
  on_diagram_zoom~ : (String, @diagrams.DiagramZoom) -> @cmd.Cmd = (_, _) => {
    @cmd.none
  },
  on_diagram_overlay~ : (@diagrams.DiagramOverlay) -> @cmd.Cmd = _ => @cmd.none,
  diagram_host~ : @diagrams.DiagramHost = @diagrams.DiagramHost::noop(),
  on_link~ : (String) -> @cmd.Cmd? = _ => None,
) -> @html.Html {
  let blocks = parse_md_blocks(lines)
  let nodes : Array[@html.Html] = []
  let mut skipped_h1 = false
  for idx = 0; idx < blocks.length(); idx = idx + 1 {
    let blk = blocks[idx]
    match blk {
      Heading(level=1, ..) if !skipped_h1 && nodes.is_empty() =>
        skipped_h1 = true
      _ =>
        nodes.push(
          render_md_block(
            blk,
            copy_prefix,
            idx,
            word_wrap,
            on_toggle_wrap,
            on_copy,
            appearance,
            diagram_zoom,
            on_diagram_zoom,
            on_diagram_overlay,
            diagram_host,
            on_link~,
          ),
        )
    }
  }
  @html.article(class="mc-md-preview", nodes)
}
