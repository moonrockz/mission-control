// Read-only syntax-highlighted code viewer powered by `moonbitlang/editor`
// (`viewer/html` + `syntax.LineTokenizer`) bridged to `bobzhang/codemirror-lang`
// native MoonBit tokenizers. Zero browser FFI; copy actions are injected via
// `@cmd.Cmd` callbacks from the shell.

///|
/// Languages supported by the Mission Control code viewer and editor.
#derive(Eq, Debug)
pub(all) enum CodeLanguage {
  Mermaid
  BpmnXml
  Xml
  Html
  Yaml
  Turtle
  JsonLd
  Markdown
  Toml
  Shell
  MoonBit
  Rego
}

///|
pub extend CodeLanguage with Eq::{equal, not_equal}

///|
pub extend CodeLanguage with @debug.Debug::{to_repr}

///|
/// Returns the human-readable badge label for a code language.
pub fn CodeLanguage::label(self : CodeLanguage) -> String {
  match self {
    Mermaid => "Mermaid"
    BpmnXml => "BPMN XML"
    Xml => "XML"
    Html => "HTML"
    Yaml => "YAML"
    Turtle => "Turtle"
    JsonLd => "JSON-LD"
    Markdown => "Markdown"
    Toml => "TOML"
    Shell => "Shell"
    MoonBit => "MoonBit"
    Rego => "Rego"
  }
}

///|
/// Returns the CodeMirror mode name corresponding to this language.
pub fn CodeLanguage::cm_mode(self : CodeLanguage) -> String {
  match self {
    Mermaid => "mermaid"
    BpmnXml | Xml | Html => "xml"
    Yaml => "yaml"
    Turtle => "turtle"
    JsonLd => "application/ld+json"
    Markdown => "markdown"
    Toml => "toml"
    Shell => "shell"
    MoonBit => "text/x-moonbit"
    Rego => "rego"
  }
}

///|
/// Maps a diagram fence language to the syntax-highlighting mode for its source view.
pub fn CodeLanguage::of_diagram_fence(
  kind : @diagrams.DiagramFenceKind,
) -> CodeLanguage {
  match kind {
    Mermaid => Mermaid
    PlantUml => Markdown
    Bpmn => BpmnXml
  }
}

///|
/// Maps a CodeMirror token style string to a `moonbitlang/editor` `HighlightTag`.
pub fn highlight_tag_of_cm_style(style : String?) -> @ed_syntax.HighlightTag {
  guard style is Some(raw) else { return Plain }
  for part in raw.split(" ") {
    match part {
      "keyword" | "strong" => return Keyword
      "comment" | "meta" | "hr" => return Comment
      "string" | "string-2" | "link" => return String
      "number" => return Number
      "atom" => return Constant
      "tag" | "header" => return Tag
      "attribute" | "property" => return Attribute
      "def" | "builtin" => return Function
      "type" | "variable-3" | "qualifier" => return Type
      "variable" | "variable-2" => return Variable
      "operator" => return Operator
      "bracket" | "punctuation" => return Punctuation
      "error" => return Invalid
      _ => continue
    }
  }
  Plain
}

///|
fn line_tokens_from_cm_spans(
  line : String,
  spans : Array[@cm_tok.Span],
) -> Array[@ed_syntax.LineToken] {
  let out : Array[@ed_syntax.LineToken] = []
  let len = line.length()
  let mut cursor = 0
  for span in spans {
    let start = if span.start < cursor {
      cursor
    } else if span.start > len {
      len
    } else {
      span.start
    }
    let end = if span.end < start {
      start
    } else if span.end > len {
      len
    } else {
      span.end
    }
    if start > cursor {
      @ed_syntax.push_token(out, cursor, start, Plain)
    }
    if end > start {
      @ed_syntax.push_token(
        out,
        start,
        end,
        highlight_tag_of_cm_style(span.style),
      )
      cursor = end
    }
  }
  if cursor < len {
    @ed_syntax.push_token(out, cursor, len, Plain)
  }
  out
}

///|
/// Pure line tokenizer for Mermaid workflow diagrams, shared between read-only
/// code views and the CodeMirror Mermaid mode.
pub fn tokenize_mermaid_line(line : String) -> Array[@cm_tok.Span] {
  let spans : Array[@cm_tok.Span] = []
  let len = line.length()
  let mut i = 0
  while i < len {
    let ch = line.code_unit_at(i)
    if ch == ' ' || ch == '\t' || ch == '\r' {
      let start = i
      while i < len &&
            (
              line.code_unit_at(i) == ' ' ||
              line.code_unit_at(i) == '\t' ||
              line.code_unit_at(i) == '\r'
            ) {
        i += 1
      }
      spans.push({ start, end: i, style: None, })
      continue
    }
    if ch == '%' && i + 1 < len && line.code_unit_at(i + 1) == '%' {
      spans.push({ start: i, end: len, style: Some("comment"), })
      break
    }
    if ch == '"' {
      let start = i
      i += 1
      while i < len {
        let c = line.code_unit_at(i)
        if c == '\\' && i + 1 < len {
          i += 2
        } else if c == '"' {
          i += 1
          break
        } else {
          i += 1
        }
      }
      spans.push({ start, end: i, style: Some("string"), })
      continue
    }
    if ch == '[' &&
      i + 2 < len &&
      line.code_unit_at(i + 1) == '*' &&
      line.code_unit_at(i + 2) == ']' {
      spans.push({ start: i, end: i + 3, style: Some("atom"), })
      i += 3
      continue
    }
    if ch == '-' || ch == '=' {
      let start = i
      while i < len {
        let c = line.code_unit_at(i)
        if c == '-' || c == '=' || c == '.' || c == '>' || c == '<' {
          i += 1
        } else {
          break
        }
      }
      let seg = line[start:i]
      if seg.contains(">") || seg.contains("<") || i - start >= 2 {
        spans.push({ start, end: i, style: Some("operator"), })
      } else {
        spans.push({ start, end: i, style: Some("punctuation"), })
      }
      continue
    }
    if ch == ':' ||
      ch == ';' ||
      ch == ',' ||
      ch == '{' ||
      ch == '}' ||
      ch == '[' ||
      ch == ']' ||
      ch == '(' ||
      ch == ')' {
      spans.push({ start: i, end: i + 1, style: Some("punctuation"), })
      i += 1
      continue
    }
    if is_mermaid_ident_start(ch) {
      let start = i
      i += 1
      while i < len && is_mermaid_ident_part(line.code_unit_at(i)) {
        i += 1
      }
      let word = line[start:i]
      let style = match word {
        "stateDiagram"
        | "stateDiagram-v2"
        | "flowchart"
        | "graph"
        | "sequenceDiagram"
        | "classDiagram"
        | "erDiagram"
        | "subgraph"
        | "end"
        | "state"
        | "note"
        | "as"
        | "direction"
        | "classDef"
        | "class"
        | "style"
        | "click"
        | "LR"
        | "RL"
        | "TD"
        | "TB"
        | "BT" => Some("keyword")
        _ => Some("variable")
      }
      spans.push({ start, end: i, style, })
      continue
    }
    if ch >= '0' && ch <= '9' {
      let start = i
      while i < len &&
            (
              (line.code_unit_at(i) >= '0' && line.code_unit_at(i) <= '9') ||
              line.code_unit_at(i) == '.'
            ) {
        i += 1
      }
      spans.push({ start, end: i, style: Some("number"), })
      continue
    }
    spans.push({ start: i, end: i + 1, style: None, })
    i += 1
  }
  spans
}

///|
fn is_mermaid_ident_start(ch : UInt16) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

///|
fn is_mermaid_ident_part(ch : UInt16) -> Bool {
  is_mermaid_ident_start(ch) || (ch >= '0' && ch <= '9') || ch == '-'
}

///|

///|
/// Pure line tokenizer for Rego v1 policies used by read-only code views.
pub fn tokenize_rego_line(line : String) -> Array[@cm_tok.Span] {
  let spans : Array[@cm_tok.Span] = []
  let len = line.length()
  let mut i = 0
  while i < len {
    let ch = line.code_unit_at(i)
    if ch == ' ' || ch == '\t' || ch == '\r' {
      let start = i
      while i < len &&
            (
              line.code_unit_at(i) == ' ' ||
              line.code_unit_at(i) == '\t' ||
              line.code_unit_at(i) == '\r'
            ) {
        i += 1
      }
      spans.push({ start, end: i, style: None, })
      continue
    }
    if ch == '#' {
      spans.push({ start: i, end: len, style: Some("comment"), })
      break
    }
    if ch == '"' {
      let start = i
      i += 1
      while i < len {
        let c = line.code_unit_at(i)
        if c == '\\' && i + 1 < len {
          i += 2
        } else if c == '"' {
          i += 1
          break
        } else {
          i += 1
        }
      }
      spans.push({ start, end: i, style: Some("string"), })
      continue
    }
    if ch == '`' {
      let start = i
      i += 1
      while i < len && line.code_unit_at(i) != '`' {
        i += 1
      }
      if i < len {
        i += 1
      }
      spans.push({ start, end: i, style: Some("string"), })
      continue
    }
    if (ch == ':' || ch == '=' || ch == '!' || ch == '<' || ch == '>') &&
      i + 1 < len &&
      line.code_unit_at(i + 1) == '=' {
      spans.push({ start: i, end: i + 2, style: Some("operator"), })
      i += 2
      continue
    }
    if ch == '=' ||
      ch == '<' ||
      ch == '>' ||
      ch == '+' ||
      ch == '-' ||
      ch == '*' ||
      ch == '/' ||
      ch == '%' ||
      ch == '&' ||
      ch == '|' {
      spans.push({ start: i, end: i + 1, style: Some("operator"), })
      i += 1
      continue
    }
    if ch == '{' ||
      ch == '}' ||
      ch == '[' ||
      ch == ']' ||
      ch == '(' ||
      ch == ')' ||
      ch == ',' ||
      ch == ';' ||
      ch == ':' ||
      ch == '.' {
      spans.push({ start: i, end: i + 1, style: Some("punctuation"), })
      i += 1
      continue
    }
    if is_mermaid_ident_start(ch) {
      let start = i
      i += 1
      while i < len &&
            (
              is_mermaid_ident_start(line.code_unit_at(i)) ||
              (line.code_unit_at(i) >= '0' && line.code_unit_at(i) <= '9')
            ) {
        i += 1
      }
      let word = line[start:i]
      let style = match word {
        "package"
        | "import"
        | "as"
        | "default"
        | "if"
        | "in"
        | "contains"
        | "every"
        | "some"
        | "not"
        | "else"
        | "with" => Some("keyword")
        "true" | "false" | "null" => Some("atom")
        "input" | "data" => Some("def")
        _ => Some("variable")
      }
      spans.push({ start, end: i, style, })
      continue
    }
    if ch >= '0' && ch <= '9' {
      let start = i
      while i < len &&
            (
              (line.code_unit_at(i) >= '0' && line.code_unit_at(i) <= '9') ||
              line.code_unit_at(i) == '.'
            ) {
        i += 1
      }
      spans.push({ start, end: i, style: Some("number"), })
      continue
    }
    spans.push({ start: i, end: i + 1, style: None, })
    i += 1
  }
  spans
}

///|
/// Tokenizes one line of TOML using `bobzhang/codemirror-lang`'s TOML lexer
/// for CodeMirror editor syntax highlighting.
pub fn tokenize_toml_line(line : String) -> Array[@cm_tok.Span] {
  @lang_toml.State::new().tokenize_line(line)
}

///|
priv enum CmLangDriver {
  MermaidDriver
  RegoDriver
  YamlDriver(@cm_yaml.State)
  XmlDriver(@cm_xml.State)
  TurtleDriver(@lang_turtle.State)
  JsonLdDriver(@lang_js.State)
  MarkdownDriver(@lang_md.State)
  TomlDriver(@lang_toml.State)
  ShellDriver(@lang_shell.State)
}

///|
priv struct CmLineTokenizer {
  driver : CmLangDriver
}

///|
fn CmLineTokenizer::for_language(lang : CodeLanguage) -> CmLineTokenizer {
  let driver = match lang {
    Mermaid => MermaidDriver
    Rego => RegoDriver
    Yaml => YamlDriver(@cm_yaml.State::new())
    BpmnXml | Xml | Html => XmlDriver(@cm_xml.State::new())
    Turtle => TurtleDriver(@lang_turtle.State::new())
    JsonLd => JsonLdDriver(@lang_js.State::new(dialect=JsonLd))
    Markdown => MarkdownDriver(@lang_md.State::new())
    Toml => TomlDriver(@lang_toml.State::new())
    Shell => ShellDriver(@lang_shell.State::new())
    MoonBit => MermaidDriver
  }
  { driver, }
}

///|
impl @ed_syntax.LineTokenizer for CmLineTokenizer with fn initial_state(_self) {
  @ed_syntax.TokenizerState()
}

///|
impl @ed_syntax.LineTokenizer for CmLineTokenizer with fn tokenize_line(
  self,
  line_view,
  state,
) {
  let line = line_view.to_owned()
  let spans = match self.driver {
    MermaidDriver => tokenize_mermaid_line(line)
    RegoDriver => tokenize_rego_line(line)
    YamlDriver(st) => st.tokenize_line(line)
    XmlDriver(st) => st.tokenize_line(line)
    TurtleDriver(st) => st.tokenize_line(line)
    JsonLdDriver(st) => st.tokenize_line(line)
    MarkdownDriver(st) => st.tokenize_line(line)
    TomlDriver(st) => st.tokenize_line(line)
    ShellDriver(st) => st.tokenize_line(line)
  }
  (line_tokens_from_cm_spans(line, spans), state)
}

///|
/// Renders `source` as line-numbered, syntax-highlighted `moonbitlang/editor`
/// HTML using the production `mtk<n>` token classes.
pub fn highlighted_numbered_source(
  source : String,
  lang : CodeLanguage,
) -> @html.Html {
  match lang {
    MoonBit => @ed_html.moonbit_numbered_source(source)
    _ => {
      let tok : &@ed_syntax.LineTokenizer = CmLineTokenizer::for_language(lang)
      @ed_html.numbered_source(source, tokenizer=tok)
    }
  }
}

///|
/// Persisted word-wrap preference shared by all read-only code viewers and
/// interactive code editors.
#derive(Eq, Debug)
pub(all) enum WordWrap {
  NoWrap
  Wrap
}

///|
pub extend WordWrap with Eq::{equal, not_equal}

///|
pub extend WordWrap with @debug.Debug::{to_repr}

///|
/// Browser storage key for the word-wrap preference.
pub let word_wrap_key : String = "mission-control-word-wrap"

///|
/// Returns the default word-wrap preference (`NoWrap`).
pub fn WordWrap::default() -> WordWrap {
  NoWrap
}

///|
/// Parses a persisted word-wrap preference string from browser storage.
pub fn WordWrap::of_stored(text : String) -> WordWrap {
  match text {
    "on" => Wrap
    _ => NoWrap
  }
}

///|
/// Encodes the word-wrap preference for browser storage and DOM data attributes.
pub fn WordWrap::stored(self : WordWrap) -> String {
  match self {
    Wrap => "on"
    NoWrap => "off"
  }
}

///|
/// Returns the opposite word-wrap preference.
pub fn WordWrap::other(self : WordWrap) -> WordWrap {
  match self {
    Wrap => NoWrap
    NoWrap => Wrap
  }
}

///|
/// Returns `true` when word wrap is enabled.
pub fn WordWrap::is_wrapped(self : WordWrap) -> Bool {
  self is Wrap
}

///|
/// Returns the short UI label for the word-wrap setting.
pub fn WordWrap::label(self : WordWrap) -> String {
  match self {
    NoWrap => "Off"
    Wrap => "Wrap"
  }
}

///|
/// Inline word-wrap toggle button shared by code viewer and code editor bars.
pub fn word_wrap_toggle_btn(
  word_wrap : WordWrap,
  on_toggle : @cmd.Cmd,
) -> @html.Html {
  let wrapped = word_wrap.is_wrapped()
  let tooltip = if wrapped { "Disable word wrap" } else { "Enable word wrap" }
  @html.button(
    class=if wrapped { "mc-code-tool-btn active" } else { "mc-code-tool-btn" },
    type_="button",
    attrs=@html.Attrs::build()
      .aria_pressed(wrapped.to_string())
      .aria_label(tooltip)
      .title(tooltip),
    on_click=on_toggle,
    [@assets.decorative_icon(WrapText, size=Xs), @html.span("Wrap")],
  )
}

///|
/// Read-only syntax-highlighted code viewer with header bar (language badge,
/// line count, Wrap toggle, Copy action) and `moonbitlang/editor` highlighting.
pub fn code_viewer(
  source : String,
  lang~ : CodeLanguage,
  label~ : String,
  copy_id~ : String,
  word_wrap~ : WordWrap,
  on_toggle_wrap~ : @cmd.Cmd,
  on_copy~ : (String, String) -> @cmd.Cmd = (_, _) => @cmd.none,
  compact~ : Bool = false,
  fill~ : Bool = false,
) -> @html.Html {
  code_viewer_frame(
    source,
    source.split("\n").count(),
    highlighted_numbered_source(source, lang),
    lang~,
    label~,
    copy_id~,
    word_wrap~,
    on_toggle_wrap~,
    on_copy~,
    compact~,
    fill~,
    body_attrs=@html.Attrs::build(),
  )
}

///|
/// The header bar and scrolling body shared by `code_viewer` and
/// `source_view`. `body_attrs` adds attributes and handlers to the body.
fn code_viewer_frame(
  source : String,
  line_count : Int32,
  content : @html.Html,
  lang~ : CodeLanguage,
  label~ : String,
  copy_id~ : String,
  word_wrap~ : WordWrap,
  on_toggle_wrap~ : @cmd.Cmd,
  on_copy~ : (String, String) -> @cmd.Cmd,
  compact~ : Bool,
  fill~ : Bool,
  body_attrs~ : @html.Attrs,
) -> @html.Html {
  let line_word = if line_count == 1 { "1 line" } else { "\{line_count} lines" }
  let body = @html.div(
    class=if compact {
      "mc-code-viewer-body compact"
    } else {
      "mc-code-viewer-body"
    },
    attrs=body_attrs.aria_label(label).tabindex(0),
    [content],
  )
  let root_class = if fill {
    "mc-code-viewer fill"
  } else if compact {
    "mc-code-viewer compact"
  } else {
    "mc-code-viewer"
  }
  @html.div(
    class=root_class,
    attrs=@html.Attrs::build().data_set("word-wrap", word_wrap.stored()),
    [
      @html.div(class="mc-code-viewer-bar", [
        @html.div(
          style=["display:flex;align-items:center;gap:0.5rem;min-width:0"],
          [
            @html.span(class="mc-code-lang-pill", lang.label()),
            @html.span(class="mc-code-meta", line_word),
          ],
        ),
        @html.div(
          style=["display:flex;align-items:center;gap:0.35rem;flex:none"],
          [
            word_wrap_toggle_btn(word_wrap, on_toggle_wrap),
            @html.button(
              id=copy_id,
              class="mc-code-copy-btn mc-code-tool-btn",
              type_="button",
              attrs=@html.Attrs::build().aria_label(
                "Copy \{lang.label()} snippet",
              ),
              on_click=on_copy(source, copy_id),
              "Copy",
            ),
          ],
        ),
      ]),
      body,
    ],
  )
}
