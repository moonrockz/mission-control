// Pure fenced-diagram rendering for Markdown Structured and Preview views,
// powered by `moonrockz/diagrams.mbt` (`diagrams-mermaid`, `diagrams-plantuml`,
// `diagrams-bpmn`, and `diagrams-svg`).

///|
/// Closed set of Markdown code fence languages rendered as inline SVG diagrams.
#derive(Eq, Debug)
pub(all) enum DiagramFenceKind {
  Mermaid
  PlantUml
  Bpmn
}

///|
pub extend DiagramFenceKind with Eq::{equal, not_equal}

///|
pub extend DiagramFenceKind with @debug.Debug::{to_repr}

///|
/// Extracts the primary language token from a Markdown fence info string
/// (e.g. `"mermaid title=Flow"` -> `"mermaid"`).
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
/// Classifies a Markdown fence info string as a supported diagram language.
pub fn DiagramFenceKind::of_fence(lang : String) -> DiagramFenceKind? {
  match fence_lang_token(lang) {
    "mermaid" | "mmd" | "zenuml" => Some(Mermaid)
    "plantuml" | "puml" | "uml" => Some(PlantUml)
    "bpmn" | "bpmn2" => Some(Bpmn)
    _ => None
  }
}

///|
pub fn DiagramFenceKind::label(self : DiagramFenceKind) -> String {
  match self {
    Mermaid => "Mermaid"
    PlantUml => "PlantUML"
    Bpmn => "BPMN 2.0"
  }
}

///|
pub fn DiagramFenceKind::code_language(self : DiagramFenceKind) -> CodeLanguage {
  match self {
    Mermaid => CodeLanguage::Mermaid
    PlantUml => CodeLanguage::Markdown
    Bpmn => CodeLanguage::Xml
  }
}

///|
pub fn DiagramFenceKind::data_value(self : DiagramFenceKind) -> String {
  match self {
    Mermaid => "mermaid"
    PlantUml => "plantuml"
    Bpmn => "bpmn"
  }
}

///|
/// Pure outcome of rendering a fenced diagram via `moonrockz/diagrams.mbt`.
#derive(Eq, Debug)
pub(all) enum DiagramRenderOutcome {
  RenderedSvg(String)
  RenderFailed(Array[String])
}

///|
pub extend DiagramRenderOutcome with Eq::{equal, not_equal}

///|
pub extend DiagramRenderOutcome with @debug.Debug::{to_repr}

///|
fn svg_mode_of_appearance(appearance : Appearance) -> @diagrams_svg.Mode {
  match appearance {
    System => Adaptive
    Light => Fixed(Light)
    Dark => Fixed(Dark)
  }
}

///|
fn sanitize_svg_id_prefix(raw : String) -> String {
  let buf = StringBuilder()
  for ch in raw {
    if ch is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_') {
      buf.write_char(ch)
    } else {
      buf.write_char('-')
    }
  }
  let out = buf.to_string()
  if out.is_empty() {
    "mc-diag"
  } else {
    out
  }
}

///|
fn collect_diagram_diagnostics(
  diagnostics : ReadOnlyArray[@diagrams.Diagnostic],
) -> Array[String] {
  let out : Array[String] = []
  for d in diagnostics {
    let msg = d.message.trim().to_owned()
    if !msg.is_empty() && !out.contains(msg) {
      out.push(msg)
      if out.length() >= 3 {
        break
      }
    }
  }
  out
}

///|
fn outcome_of_rendered(
  rendered : @diagrams_render.Rendered,
) -> DiagramRenderOutcome {
  match rendered.output {
    Some(svg) if !svg.trim().is_empty() => RenderedSvg(svg)
    _ => RenderFailed(collect_diagram_diagnostics(rendered.diagnostics))
  }
}

///|
/// Renders a fenced Mermaid, PlantUML, or BPMN diagram to standalone, script-free
/// SVG using `moonrockz/diagrams.mbt`.
pub fn render_fenced_diagram(
  kind : DiagramFenceKind,
  source : String,
  appearance~ : Appearance = System,
  id_prefix~ : String = "mc-diag",
) -> DiagramRenderOutcome {
  let trimmed = source.trim().to_owned()
  if trimmed.is_empty() {
    return RenderFailed(["Diagram block is empty."])
  }
  let renderer = @diagrams_svg.SvgRenderer::new(
    mode=svg_mode_of_appearance(appearance),
    id_prefix=sanitize_svg_id_prefix(id_prefix),
  )
  let rendered = match kind {
    Mermaid => @diagrams_mermaid.render_svg(source, renderer~)
    PlantUml => {
      let direct = @diagrams_plantuml.render_svg(source, renderer~)
      match direct.output {
        Some(_) => direct
        None =>
          if !trimmed.to_lower().has_prefix("@start") {
            let wrapped = "@startuml\n\{source}\n@enduml"
            let retry = @diagrams_plantuml.render_svg(wrapped, renderer~)
            match retry.output {
              Some(_) => retry
              None => direct
            }
          } else {
            direct
          }
      }
    }
    Bpmn => @diagrams_bpmn.render_svg(source)
  }
  outcome_of_rendered(rendered)
}

///|
fn hex_digit(n : Int32) -> Char {
  match n & 0x0f {
    0 => '0'
    1 => '1'
    2 => '2'
    3 => '3'
    4 => '4'
    5 => '5'
    6 => '6'
    7 => '7'
    8 => '8'
    9 => '9'
    10 => 'A'
    11 => 'B'
    12 => 'C'
    13 => 'D'
    14 => 'E'
    _ => 'F'
  }
}

///|
fn push_pct_byte(buf : StringBuilder, byte : Int32) -> Unit {
  buf.write_char('%')
  buf.write_char(hex_digit((byte >> 4) & 0x0f))
  buf.write_char(hex_digit(byte & 0x0f))
}

///|
/// Encodes a standalone SVG document into a `data:image/svg+xml;charset=utf-8,...`
/// URI safe for `<img src>` under `img-src data:` CSP across all browsers.
pub fn svg_data_uri(svg : String) -> String {
  let buf = StringBuilder()
  buf.write_string("data:image/svg+xml;charset=utf-8,")
  for ch in svg {
    let cp = ch.to_int()
    if (cp >= 0x41 && cp <= 0x5a) ||
      (cp >= 0x61 && cp <= 0x7a) ||
      (cp >= 0x30 && cp <= 0x39) ||
      cp == 0x2d ||
      cp == 0x5f ||
      cp == 0x2e ||
      cp == 0x7e {
      buf.write_char(ch)
    } else if cp < 0x80 {
      push_pct_byte(buf, cp)
    } else if cp < 0x800 {
      push_pct_byte(buf, 0xc0 | (cp >> 6))
      push_pct_byte(buf, 0x80 | (cp & 0x3f))
    } else if cp < 0x10000 {
      push_pct_byte(buf, 0xe0 | (cp >> 12))
      push_pct_byte(buf, 0x80 | ((cp >> 6) & 0x3f))
      push_pct_byte(buf, 0x80 | (cp & 0x3f))
    } else {
      push_pct_byte(buf, 0xf0 | (cp >> 18))
      push_pct_byte(buf, 0x80 | ((cp >> 12) & 0x3f))
      push_pct_byte(buf, 0x80 | ((cp >> 6) & 0x3f))
      push_pct_byte(buf, 0x80 | (cp & 0x3f))
    }
  }
  buf.to_string()
}

///|
/// Renders a fenced diagram block as an inline SVG card (with Copy + expandable
/// source viewer), or falls back cleanly to a diagnostic banner + code viewer
/// when the diagram cannot be rendered.
fn diagram_block_view(
  kind : DiagramFenceKind,
  source : String,
  copy_id~ : String,
  word_wrap~ : WordWrap,
  on_toggle_wrap~ : @cmd.Cmd,
  appearance~ : Appearance,
) -> @html.Html {
  let lang_label = kind.label()
  match render_fenced_diagram(kind, source, appearance~, id_prefix=copy_id) {
    RenderedSvg(svg) =>
      @html.figure(
        class="mc-diagram-card",
        attrs=@html.Attrs::build().data_set("diagram-kind", kind.data_value()),
        [
          @html.div(class="mc-diagram-card-bar", [
            @html.div(
              style=["display:flex;align-items:center;gap:0.5rem;min-width:0"],
              [
                @html.span(class="mc-code-lang-pill", lang_label),
                @html.span(class="mc-code-meta", "Diagram"),
              ],
            ),
            @html.button(
              id=copy_id,
              class="mc-code-copy-btn mc-code-tool-btn",
              type_="button",
              attrs=@html.Attrs::build().aria_label(
                "Copy \{lang_label} diagram source",
              ),
              on_click=@cmd.custom_cmd(_ => copy_code_text(source, copy_id)),
              "Copy",
            ),
          ]),
          @html.div(class="mc-diagram-canvas", [
            @html.img(
              class="mc-diagram-img",
              src=svg_data_uri(svg),
              alt="Rendered \{lang_label} diagram",
            ),
          ]),
          @html.details(class="mc-diagram-source", [
            @html.summary(
              class="mc-diagram-source-summary",
              "View diagram source",
            ),
            @html.div(class="mc-diagram-source-body", [
              code_viewer(
                source,
                lang=kind.code_language(),
                label="\{lang_label} diagram source",
                copy_id="\{copy_id}-src",
                word_wrap~,
                on_toggle_wrap~,
                fill=false,
              ),
            ]),
          ]),
        ],
      )
    RenderFailed(diagnostics) => {
      let reason = if diagnostics.is_empty() {
        "Unable to render diagram preview; showing source instead."
      } else {
        diagnostics[0]
      }
      @html.div(
        class="mc-diagram-fallback",
        attrs=@html.Attrs::build().data_set("diagram-kind", kind.data_value()),
        [
          @html.div(class="mc-diagram-fallback-note", [
            @html.strong("\{lang_label} diagram preview unavailable"),
            @html.span(" — \{reason}"),
          ]),
          code_viewer(
            source,
            lang=kind.code_language(),
            label="\{lang_label} diagram source",
            copy_id~,
            word_wrap~,
            on_toggle_wrap~,
            fill=false,
          ),
        ],
      )
    }
  }
}
