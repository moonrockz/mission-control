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
const DiagramZoomMin : Int32 = 25

///|
const DiagramZoomMax : Int32 = 300

///|
const DiagramZoomStep : Int32 = 25

///|
const DiagramZoomSliderStep : Int32 = 5

///|
/// Per-diagram zoom mode: `Fit` bounds the diagram cleanly inside the reading
/// card, while `Percent` scales the vector SVG to an exact clamped percentage.
#derive(Eq, Debug)
pub(all) enum DiagramZoom {
  Fit
  Percent(Int32)
}

///|
pub extend DiagramZoom with Eq::{equal, not_equal}

///|
pub extend DiagramZoom with @debug.Debug::{to_repr}

///|
pub fn DiagramZoom::default() -> DiagramZoom {
  Fit
}

///|
pub fn DiagramZoom::percent(value : Int32) -> DiagramZoom {
  let clamped = if value < DiagramZoomMin {
    DiagramZoomMin
  } else if value > DiagramZoomMax {
    DiagramZoomMax
  } else {
    value
  }
  Percent(clamped)
}

///|
pub fn DiagramZoom::of_slider(text : String) -> DiagramZoom {
  let trimmed = text.trim().to_owned()
  if trimmed.is_empty() {
    return Fit
  }
  let mut acc = 0
  let mut has_digit = false
  for ch in trimmed {
    if ch is ('0'..<='9') {
      has_digit = true
      acc = acc * 10 + (ch.to_int() - '0'.to_int())
      if acc > DiagramZoomMax {
        return Percent(DiagramZoomMax)
      }
    } else {
      return Fit
    }
  }
  if has_digit {
    DiagramZoom::percent(acc)
  } else {
    Fit
  }
}

///|
pub fn DiagramZoom::slider_value(self : DiagramZoom) -> Int32 {
  match self {
    Fit => 100
    Percent(p) => p
  }
}

///|
pub fn DiagramZoom::label(self : DiagramZoom) -> String {
  match self {
    Fit => "Fit"
    Percent(p) => "\{p}%"
  }
}

///|
pub fn DiagramZoom::zoom_out(self : DiagramZoom) -> DiagramZoom {
  match self {
    Fit => Percent(75)
    Percent(p) => DiagramZoom::percent(p - DiagramZoomStep)
  }
}

///|
pub fn DiagramZoom::zoom_in(self : DiagramZoom) -> DiagramZoom {
  match self {
    Fit => Percent(125)
    Percent(p) => DiagramZoom::percent(p + DiagramZoomStep)
  }
}

///|
pub fn DiagramZoom::can_zoom_out(self : DiagramZoom) -> Bool {
  match self {
    Fit => true
    Percent(p) => p > DiagramZoomMin
  }
}

///|
pub fn DiagramZoom::can_zoom_in(self : DiagramZoom) -> Bool {
  match self {
    Fit => true
    Percent(p) => p < DiagramZoomMax
  }
}

///|
fn parse_positive_number(raw : String) -> Double? {
  let trimmed = raw.trim().to_owned()
  let clean = match trimmed.strip_suffix("px") {
    Some(r) => r.trim().to_owned()
    None => trimmed
  }
  if clean.is_empty() {
    return None
  }
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_div = 1.0
  let mut in_frac = false
  let mut digits = 0
  for ch in clean {
    if ch is ('0'..<='9') {
      digits = digits + 1
      let d = (ch.to_int() - '0'.to_int()).to_double()
      if in_frac {
        frac_div = frac_div * 10.0
        frac_part = frac_part + d / frac_div
      } else {
        int_part = int_part * 10.0 + d
      }
    } else if ch == '.' && !in_frac {
      in_frac = true
    } else {
      return None
    }
  }
  let val = int_part + frac_part
  if digits > 0 && val > 0.0 {
    Some(val)
  } else {
    None
  }
}

///|
fn extract_svg_attr(open_tag : String, attr_name : String) -> String? {
  let needle = " \{attr_name}=\""
  match open_tag.find(needle) {
    Some(idx) => {
      let start = idx + needle.length()
      let rest = open_tag[start:].to_owned()
      match rest.find("\"") {
        Some(end) => Some(rest[:end].to_owned())
        None => None
      }
    }
    None => None
  }
}

///|
/// Extracts intrinsic `(width, height)` from a standalone `<svg ...>` header,
/// checking explicit `width`/`height` attributes and falling back to `viewBox`.
pub fn parse_svg_dimensions(svg : String) -> (Double, Double) {
  let open_tag = match svg.find(">") {
    Some(end) => svg[:end + 1].to_owned()
    None => svg
  }
  match
    (
      extract_svg_attr(open_tag, "width").bind(parse_positive_number),
      extract_svg_attr(open_tag, "height").bind(parse_positive_number),
    ) {
    (Some(w), Some(h)) => return (w, h)
    _ => ()
  }
  if extract_svg_attr(open_tag, "viewBox") is Some(vb) {
    let nums : Array[Double] = []
    for tok in vb.split(" ") {
      let t = tok.trim().to_owned()
      if !t.is_empty() {
        if parse_positive_number(t) is Some(v) {
          nums.push(v)
        } else if t == "0" {
          nums.push(0.0)
        }
      }
    }
    if nums.length() >= 4 && nums[2] > 0.0 && nums[3] > 0.0 {
      return (nums[2], nums[3])
    }
  }
  (640.0, 360.0)
}

///|
/// Renders a fenced diagram block as an inline SVG card (with zoom controls,
/// Copy, and expandable source viewer), or falls back cleanly to a diagnostic
/// banner + code viewer when the diagram cannot be rendered.
fn diagram_block_view(
  kind : DiagramFenceKind,
  source : String,
  copy_id~ : String,
  word_wrap~ : WordWrap,
  on_toggle_wrap~ : @cmd.Cmd,
  appearance~ : Appearance,
  zoom~ : DiagramZoom,
  on_zoom~ : (DiagramZoom) -> @cmd.Cmd,
) -> @html.Html {
  let lang_label = kind.label()
  match render_fenced_diagram(kind, source, appearance~, id_prefix=copy_id) {
    RenderedSvg(svg) => {
      let (nat_w, _) = parse_svg_dimensions(svg)
      let is_fit = zoom is Fit
      let is_100 = zoom == Percent(100)
      let zoom_out_attrs = if zoom.can_zoom_out() {
        @html.Attrs::build().aria_label("Zoom out diagram").title("Zoom out")
      } else {
        @html.Attrs::build()
        .aria_label("Zoom out diagram")
        .title("Minimum zoom reached")
        .disabled(true)
      }
      let zoom_in_attrs = if zoom.can_zoom_in() {
        @html.Attrs::build().aria_label("Zoom in diagram").title("Zoom in")
      } else {
        @html.Attrs::build()
        .aria_label("Zoom in diagram")
        .title("Maximum zoom reached")
        .disabled(true)
      }
      let img_node = match zoom {
        Fit =>
          @html.img(
            class="mc-diagram-img fit",
            src=svg_data_uri(svg),
            alt="Rendered \{lang_label} diagram",
          )
        Percent(pct) => {
          let raw_w = (nat_w * pct.to_double() / 100.0).to_int()
          let scaled_w = if raw_w < 80 { 80 } else { raw_w }
          @html.img(
            class="mc-diagram-img zoomed",
            style=["width:\{scaled_w}px"],
            src=svg_data_uri(svg),
            alt="Rendered \{lang_label} diagram",
          )
        }
      }
      @html.figure(
        class="mc-diagram-card",
        attrs=@html.Attrs::build()
          .data_set("diagram-kind", kind.data_value())
          .data_set("diagram-zoom", zoom.label()),
        [
          @html.div(class="mc-diagram-card-bar", [
            @html.div(
              style=["display:flex;align-items:center;gap:0.5rem;min-width:0"],
              [
                @html.span(class="mc-code-lang-pill", lang_label),
                @html.span(class="mc-code-meta", "Diagram"),
              ],
            ),
            @html.div(class="mc-diagram-controls", [
              @html.div(
                class="mc-diagram-zoom-group",
                attrs=@html.Attrs::build()
                  .role("group")
                  .aria_label("Diagram zoom controls"),
                [
                  @html.button(
                    class="mc-code-tool-btn mc-diagram-zoom-btn",
                    type_="button",
                    attrs=zoom_out_attrs,
                    on_click=on_zoom(zoom.zoom_out()),
                    "−",
                  ),
                  @html.input(
                    input_type=Range,
                    class="mc-diagram-zoom-slider",
                    min=DiagramZoomMin,
                    max=DiagramZoomMax,
                    step=DiagramZoomSliderStep,
                    value=zoom.slider_value().to_string(),
                    title="Zoom (\{zoom.label()})",
                    attrs=@html.Attrs::build().aria_label("Diagram zoom level"),
                    on_input=@cmd.Emit(val => {
                      on_zoom(DiagramZoom::of_slider(val))
                    }),
                  ),
                  @html.button(
                    class="mc-code-tool-btn mc-diagram-zoom-btn",
                    type_="button",
                    attrs=zoom_in_attrs,
                    on_click=on_zoom(zoom.zoom_in()),
                    "+",
                  ),
                  @html.span(class="mc-diagram-zoom-readout", zoom.label()),
                  @html.button(
                    class=if is_fit {
                      "mc-code-tool-btn active"
                    } else {
                      "mc-code-tool-btn"
                    },
                    type_="button",
                    attrs=@html.Attrs::build()
                      .aria_pressed(is_fit.to_string())
                      .aria_label("Fit diagram to panel")
                      .title("Fit diagram to panel"),
                    on_click=on_zoom(Fit),
                    "Fit",
                  ),
                  @html.button(
                    class=if is_100 {
                      "mc-code-tool-btn active"
                    } else {
                      "mc-code-tool-btn"
                    },
                    type_="button",
                    attrs=@html.Attrs::build()
                      .aria_pressed(is_100.to_string())
                      .aria_label("Reset diagram zoom to 100%")
                      .title("Actual size (100%)"),
                    on_click=on_zoom(Percent(100)),
                    "100%",
                  ),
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
          ]),
          @html.div(
            class=if is_fit {
              "mc-diagram-canvas fit"
            } else {
              "mc-diagram-canvas zoomed"
            },
            [img_node],
          ),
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
    }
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
