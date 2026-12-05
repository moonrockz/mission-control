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
/// Returns the human-readable badge label for a diagram language.
pub fn DiagramFenceKind::label(self : DiagramFenceKind) -> String {
  match self {
    Mermaid => "Mermaid"
    PlantUml => "PlantUML"
    Bpmn => "BPMN 2.0"
  }
}

///|
/// Maps a diagram language to the syntax-highlighting mode for its source view.
pub fn DiagramFenceKind::code_language(self : DiagramFenceKind) -> CodeLanguage {
  match self {
    Mermaid => CodeLanguage::Mermaid
    PlantUml => CodeLanguage::Markdown
    Bpmn => CodeLanguage::BpmnXml
  }
}

///|
/// Returns the lowercase `data-diagram-kind` attribute value.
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
  RenderFailed(ReadOnlyArray[String])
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
) -> ReadOnlyArray[String] {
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
  ReadOnlyArray::from_array(out)
}

///|
fn outcome_of_rendered(
  rendered : @diagrams_render.Rendered,
  appearance : Appearance,
) -> DiagramRenderOutcome {
  match rendered.output {
    Some(svg) if !svg.trim().is_empty() =>
      RenderedSvg(diversify_diagram_node_colors(svg, appearance))
    _ => RenderFailed(collect_diagram_diagnostics(rendered.diagnostics))
  }
}

///|
/// Palette family cycle for generic diagram boxes (`flowchart-node`,
/// `state-node`, `swimlane-node`) that otherwise all default to `Backend`.
/// Matches `diagrams-svg`'s own WCAG >= 4.5:1 archify family palette.
let diagram_node_families : ReadOnlyArray[@diagrams_theme.Family] = [
  Frontend,
  Backend,
  Database,
  Cloud,
  MessageBus,
  Security,
]

///|
fn is_diversifiable_node_open(fragment : String) -> Bool {
  fragment.has_prefix("<g class=\"flowchart-node\" ") ||
  fragment.has_prefix("<g class=\"state-node\" ") ||
  fragment.has_prefix("<g class=\"swimlane-node\" ")
}

///|
fn find_next_node_group(svg : String, from : Int32) -> Int32? {
  let rest = svg[from:].to_owned()
  let mut best : Int32? = None
  for
    needle in [
      "<g class=\"flowchart-node\" ", "<g class=\"state-node\" ", "<g class=\"swimlane-node\" ",
    ] {
    if rest.find(needle) is Some(rel) {
      let abs = from + rel
      match best {
        None => best = Some(abs)
        Some(prev) => if abs < prev { best = Some(abs) }
      }
    }
  }
  best
}

///|
fn find_next_g_open(svg : String, from : Int32) -> Int32? {
  let len = svg.length()
  let mut pos = from
  while pos < len {
    let rest = svg[pos:].to_owned()
    match rest.find("<g") {
      None => return None
      Some(rel) => {
        let abs = pos + rel
        let after = abs + 2
        if after < len {
          let ch = svg.code_unit_at(after)
          if ch == ' ' || ch == '>' || ch == '\n' || ch == '\t' || ch == '/' {
            return Some(abs)
          }
        }
        pos = after
      }
    }
  }
  None
}

///|
/// Finds the end offset (exclusive, just past `</g>`) of the `<g ...>` group
/// starting at `start`, tracking nested `<g` / `</g>` depth so inner groups do
/// not truncate the outer node.
fn find_balanced_group_end(svg : String, start : Int32) -> Int32? {
  let mut depth = 0
  let mut cursor = start
  let len = svg.length()
  while cursor < len {
    let next_open = find_next_g_open(svg, cursor)
    let next_close : Int32? = svg[cursor:]
      .to_owned()
      .find("</g>")
      .map(rel => cursor + rel)
    match (next_open, next_close) {
      (Some(o), Some(c)) if o < c => {
        depth = depth + 1
        cursor = o + 2
      }
      (_, Some(c)) => {
        depth = depth - 1
        cursor = c + 4
        if depth <= 0 {
          return Some(cursor)
        }
      }
      (Some(o), None) => {
        depth = depth + 1
        cursor = o + 2
      }
      (None, None) => return None
    }
  }
  None
}

///|
fn replace_all_text(
  haystack : String,
  needle : String,
  replacement : String,
) -> String {
  if needle.is_empty() || needle == replacement {
    return haystack
  }
  let buf = StringBuilder()
  let mut cursor = 0
  let n_len = needle.length()
  while cursor <= haystack.length() {
    let rest = haystack[cursor:].to_owned()
    match rest.find(needle) {
      Some(rel) => {
        buf.write_string(rest[:rel].to_owned())
        buf.write_string(replacement)
        cursor = cursor + rel + n_len
      }
      None => {
        buf.write_string(rest)
        break
      }
    }
  }
  buf.to_string()
}

///|
fn family_tokens_for(
  appearance : Appearance,
  family : @diagrams_theme.Family,
) -> (String, String, String) {
  match appearance {
    System => {
      let name = family.name()
      ("var(--\{name}-fill)", "var(--\{name}-stroke)", "var(--\{name}-ink)")
    }
    Light => {
      let c = @diagrams_theme.Theme::classic().light.family(family)
      (c.fill.to_css(), c.stroke.to_css(), c.ink.to_css())
    }
    Dark => {
      let c = @diagrams_theme.Theme::classic().dark.family(family)
      (c.fill.to_css(), c.stroke.to_css(), c.ink.to_css())
    }
  }
}

///|
/// Distributes generic rectangular flowchart, state, and swimlane nodes across
/// `diagrams-svg`'s archify theme families (`frontend` cyan, `backend` emerald,
/// `database` violet, `cloud` amber, `messagebus` orange, `security` rose).
/// Only SVG presentation attributes (`fill="..."`, `stroke="..."`) are updated
/// so visible `<text>` labels are never mutated.
pub fn diversify_diagram_node_colors(
  svg : String,
  appearance : Appearance,
) -> String {
  let (base_fill, base_stroke, base_ink) = family_tokens_for(
    appearance,
    Backend,
  )
  let base_fill_attr = "fill=\"\{base_fill}\""
  let base_stroke_attr = "stroke=\"\{base_stroke}\""
  let base_ink_attr = "fill=\"\{base_ink}\""
  let buf = StringBuilder()
  let mut cursor = 0
  let mut color_idx = 0
  while cursor < svg.length() {
    match find_next_node_group(svg, cursor) {
      None => {
        buf.write_string(svg[cursor:].to_owned())
        break
      }
      Some(start) => {
        buf.write_string(svg[cursor:start].to_owned())
        match find_balanced_group_end(svg, start) {
          None => {
            buf.write_string(svg[start:].to_owned())
            break
          }
          Some(group_end) => {
            let group = svg[start:group_end].to_owned()
            if is_diversifiable_node_open(group) &&
              group.contains(base_fill_attr) &&
              group.contains(base_stroke_attr) {
              let fam = diagram_node_families[color_idx %
                diagram_node_families.length()]
              color_idx = color_idx + 1
              if fam == Backend {
                buf.write_string(group)
              } else {
                let (next_fill, next_stroke, next_ink) = family_tokens_for(
                  appearance, fam,
                )
                let recolored = replace_all_text(
                  replace_all_text(
                    replace_all_text(
                      group,
                      base_fill_attr,
                      "fill=\"\{next_fill}\"",
                    ),
                    base_stroke_attr,
                    "stroke=\"\{next_stroke}\"",
                  ),
                  base_ink_attr,
                  "fill=\"\{next_ink}\"",
                )
                buf.write_string(recolored)
              }
            } else {
              buf.write_string(group)
            }
            cursor = group_end
          }
        }
      }
    }
  }
  buf.to_string()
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
  outcome_of_rendered(rendered, appearance)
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
const DiagramZoomMin : Int32 = 10

///|
const DiagramZoomMax : Int32 = 300

///|
const DiagramZoomStep : Int32 = 25

///|
const DiagramZoomSliderStep : Int32 = 5

///|
const DiagramOverlayPanelId : String = "mc-diagram-overlay-panel"

///|
const DiagramOverlayCanvasId : String = "mc-diagram-overlay-canvas"

///|
const DiagramOverlayImgId : String = "mc-diagram-overlay-img"

///|
const DiagramPanStepPx : Int32 = 64

///|
const DiagramPanFastStepPx : Int32 = 192

///|
/// Smart-constructed diagram zoom percentage clamped to `[10, 300]`.
#derive(Eq, Debug)
pub struct ZoomPercent {
  priv value : Int32
}

///|
pub extend ZoomPercent with Eq::{equal, not_equal}

///|
pub extend ZoomPercent with @debug.Debug::{to_repr}

///|
/// Clamps a raw integer zoom percentage into the valid `[10, 300]` range.
pub fn ZoomPercent::clamped(raw : Int32) -> ZoomPercent {
  let value = if raw < DiagramZoomMin {
    DiagramZoomMin
  } else if raw > DiagramZoomMax {
    DiagramZoomMax
  } else {
    raw
  }
  { value, }
}

///|
/// Returns the clamped integer zoom percentage (`10..=300`).
pub fn ZoomPercent::value(self : ZoomPercent) -> Int32 {
  self.value
}

///|
/// Pure spatial navigation action derived from a keyboard press on a focused
/// diagram viewport.
#derive(Eq, Debug)
pub(all) enum DiagramPanAction {
  PanBy(Int32, Int32)
  PanToStart
  PanToEnd
  TriggerZoomIn
  TriggerZoomOut
  TriggerFit
}

///|
pub extend DiagramPanAction with Eq::{equal, not_equal}

///|
pub extend DiagramPanAction with @debug.Debug::{to_repr}

///|
/// Maps a keyboard event on a focused diagram canvas into a typed spatial
/// navigation or zoom action. Ignores modified browser shortcuts (`Ctrl`,
/// `Meta`, `Alt`).
pub fn DiagramPanAction::of_key(
  key~ : String,
  shift~ : Bool,
  ctrl~ : Bool,
  meta~ : Bool,
  alt~ : Bool,
  view_w~ : Int32 = 400,
  view_h~ : Int32 = 300,
) -> DiagramPanAction? {
  guard !ctrl && !meta && !alt else { return None }
  let step = if shift { DiagramPanFastStepPx } else { DiagramPanStepPx }
  let page_y = {
    let v = view_h * 4 / 5
    if v < 80 {
      80
    } else {
      v
    }
  }
  let page_x = {
    let v = view_w * 4 / 5
    if v < 80 {
      80
    } else {
      v
    }
  }
  match key {
    "ArrowLeft" => Some(PanBy(-step, 0))
    "ArrowRight" => Some(PanBy(step, 0))
    "ArrowUp" => Some(PanBy(0, -step))
    "ArrowDown" => Some(PanBy(0, step))
    "PageUp" => Some(if shift { PanBy(-page_x, 0) } else { PanBy(0, -page_y) })
    "PageDown" => Some(if shift { PanBy(page_x, 0) } else { PanBy(0, page_y) })
    "Home" => Some(PanToStart)
    "End" => Some(PanToEnd)
    "+" | "=" => Some(TriggerZoomIn)
    "-" | "_" => Some(TriggerZoomOut)
    "0" => Some(TriggerFit)
    _ => None
  }
}

///|
/// Large modal overlay state for inspecting a single rendered diagram.
/// Stores source inputs rather than cached SVG so appearance changes update live.
#derive(Eq, Debug)
pub struct DiagramOverlay {
  id : String
  kind : DiagramFenceKind
  source : String
  zoom : DiagramZoom
}

///|
pub extend DiagramOverlay with Eq::{equal, not_equal}

///|
pub extend DiagramOverlay with @debug.Debug::{to_repr}

///|
/// Per-diagram zoom mode: `Fit` bounds the diagram cleanly inside the reading
/// card, while `Percent` scales the vector SVG to an exact clamped percentage.
#derive(Eq, Debug)
pub(all) enum DiagramZoom {
  Fit
  Percent(ZoomPercent)
}

///|
pub extend DiagramZoom with Eq::{equal, not_equal}

///|
pub extend DiagramZoom with @debug.Debug::{to_repr}

///|
/// Returns the default diagram zoom mode (`Fit`).
pub fn DiagramZoom::default() -> DiagramZoom {
  Fit
}

///|
/// Constructs a clamped explicit percentage zoom mode (`10..=300`).
pub fn DiagramZoom::percent(value : Int32) -> DiagramZoom {
  Percent(ZoomPercent::clamped(value))
}

///|
/// Parses a range slider string into a clamped `DiagramZoom`, falling back to
/// `Fit` when unparseable.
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
        return DiagramZoom::percent(DiagramZoomMax)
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
/// Returns the numeric position of the range slider (`100` while in `Fit`).
pub fn DiagramZoom::slider_value(self : DiagramZoom) -> Int32 {
  match self {
    Fit => 100
    Percent(p) => p.value()
  }
}

///|
/// Returns the human-readable zoom badge text (`"Fit"` or `"<N>%"`).
pub fn DiagramZoom::label(self : DiagramZoom) -> String {
  match self {
    Fit => "Fit"
    Percent(p) => "\{p.value()}%"
  }
}

///|
/// Steps zoom up cleanly relative to an actual measured rendered percentage
/// (e.g. when stepping out of `Fit` mode where the image may be scaled to 45%).
pub fn DiagramZoom::step_in_from(current_pct : Int32) -> DiagramZoom {
  let raw = current_pct + DiagramZoomStep
  let snapped = (raw + 2) / DiagramZoomSliderStep * DiagramZoomSliderStep
  let ensured = if snapped <= current_pct {
    current_pct + DiagramZoomSliderStep
  } else {
    snapped
  }
  DiagramZoom::percent(ensured)
}

///|
/// Steps zoom down cleanly relative to an actual measured rendered percentage
/// (e.g. when stepping out of `Fit` mode so `-` always shrinks the diagram).
pub fn DiagramZoom::step_out_from(current_pct : Int32) -> DiagramZoom {
  let raw = current_pct - DiagramZoomStep
  let snapped = (raw + 2) / DiagramZoomSliderStep * DiagramZoomSliderStep
  let ensured = if snapped >= current_pct {
    current_pct - DiagramZoomSliderStep
  } else {
    snapped
  }
  DiagramZoom::percent(ensured)
}

///|
/// Decreases zoom by one step (`25%`), clamping at the minimum.
pub fn DiagramZoom::zoom_out(self : DiagramZoom) -> DiagramZoom {
  match self {
    Fit => DiagramZoom::step_out_from(100)
    Percent(p) => DiagramZoom::percent(p.value() - DiagramZoomStep)
  }
}

///|
/// Increases zoom by one step (`25%`), clamping at the maximum.
pub fn DiagramZoom::zoom_in(self : DiagramZoom) -> DiagramZoom {
  match self {
    Fit => DiagramZoom::step_in_from(100)
    Percent(p) => DiagramZoom::percent(p.value() + DiagramZoomStep)
  }
}

///|
/// Returns `true` when the zoom level can decrease further.
pub fn DiagramZoom::can_zoom_out(self : DiagramZoom) -> Bool {
  match self {
    Fit => true
    Percent(p) => p.value() > DiagramZoomMin
  }
}

///|
/// Returns `true` when the zoom level can increase further.
pub fn DiagramZoom::can_zoom_in(self : DiagramZoom) -> Bool {
  match self {
    Fit => true
    Percent(p) => p.value() < DiagramZoomMax
  }
}

///|
fn parse_signed_number(raw : String) -> Double? {
  let trimmed = raw.trim().to_owned()
  let clean = match trimmed.strip_suffix("px") {
    Some(r) => r.trim().to_owned()
    None => trimmed
  }
  if clean.is_empty() {
    return None
  }
  let (sign, digits_str) = match clean.strip_prefix("-") {
    Some(r) => (-1.0, r.to_owned())
    None =>
      match clean.strip_prefix("+") {
        Some(r) => (1.0, r.to_owned())
        None => (1.0, clean)
      }
  }
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_div = 1.0
  let mut in_frac = false
  let mut digits = 0
  for ch in digits_str {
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
  if digits > 0 {
    Some(sign * (int_part + frac_part))
  } else {
    None
  }
}

///|
fn parse_positive_number(raw : String) -> Double? {
  match parse_signed_number(raw) {
    Some(v) if v > 0.0 => Some(v)
    _ => None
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
/// skipping any XML prolog and checking `width`/`height` before falling back
/// to space- or comma-separated `viewBox`.
pub fn parse_svg_dimensions(svg : String) -> (Double, Double) {
  let from_svg = match svg.find("<svg") {
    Some(start) => svg[start:].to_owned()
    None => svg
  }
  let open_tag = match from_svg.find(">") {
    Some(end) => from_svg[:end + 1].to_owned()
    None => from_svg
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
    let normalized = replace_all_text(vb, ",", " ")
    let nums : Array[Double] = []
    for tok in normalized.split(" ") {
      let t = tok.trim().to_owned()
      if !t.is_empty() {
        if parse_signed_number(t) is Some(v) {
          nums.push(v)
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
/// Measures the actual rendered zoom percentage of a diagram `<img>` relative to
/// its intrinsic SVG width so `+` / `−` from `Fit` step from the real visual
/// scale rather than jumping relative to 100%.
extern "js" fn measured_diagram_zoom_percent(
  img_id : String,
  nat_w : Double,
) -> Int32 =
  #| (imgId, natW) => {
  #|   if (typeof document === "undefined" || !(natW > 0)) return 100;
  #|   const el = document.getElementById(imgId);
  #|   if (!el) return 100;
  #|   const rect = el.getBoundingClientRect();
  #|   if (!(rect.width > 0)) return 100;
  #|   return Math.max(1, Math.round((rect.width / natW) * 100));
  #| }

///|
/// Toggles browser Fullscreen API synchronously on the target element ID.
extern "js" fn toggle_fullscreen_element(el_id : String) -> Unit =
  #| (elId) => {
  #|   if (typeof document === "undefined") return;
  #|   const el = document.getElementById(elId);
  #|   if (!el) return;
  #|   const fsEl = document.fullscreenElement || document.webkitFullscreenElement;
  #|   if (fsEl === el) {
  #|     const exit = document.exitFullscreen || document.webkitExitFullscreen;
  #|     if (exit) { try { exit.call(document); } catch {} }
  #|     return;
  #|   }
  #|   const req = el.requestFullscreen || el.webkitRequestFullscreen;
  #|   if (req) { try { req.call(el); } catch {} }
  #| }

///|
/// Builds a minimal, strict-CSP standalone HTML page wrapping an SVG `data:`
/// image so opening a diagram in its own browser tab never runs scripts in
/// Mission Control's origin.
pub fn standalone_diagram_tab_html(data_uri : String, title : String) -> String {
  let safe_title = replace_all_text(
    replace_all_text(
      replace_all_text(replace_all_text(title, "&", "&amp;"), "<", "&lt;"),
      ">",
      "&gt;",
    ),
    "\"",
    "&quot;",
  )
  "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\">" +
  "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; img-src data:; style-src 'unsafe-inline'\">" +
  "<title>\{safe_title}</title>" +
  "<style>html,body{margin:0;padding:1.5rem;min-height:100%;box-sizing:border-box;display:flex;align-items:center;justify-content:center;background:#f4f5f7;color-scheme:light dark}@media(prefers-color-scheme:dark){html,body{background:#020617}}img{display:block;max-width:none;height:auto}</style>" +
  "</head><body><img src=\"\{data_uri}\" alt=\"\{safe_title}\"></body></html>"
}

///|
/// Opens a CSP-isolated HTML wrapper containing the SVG `data:` image in a new
/// browser tab and schedules `URL.revokeObjectURL` cleanup.
extern "js" fn open_diagram_tab_html_js(html : String) -> Unit =
  #| (html) => {
  #|   if (typeof Blob === "undefined" || typeof URL === "undefined" || typeof document === "undefined") return;
  #|   try {
  #|     const blob = new Blob([html], { type: "text/html;charset=utf-8" });
  #|     const url = URL.createObjectURL(blob);
  #|     const a = document.createElement("a");
  #|     a.href = url;
  #|     a.target = "_blank";
  #|     a.rel = "noopener noreferrer";
  #|     a.style.display = "none";
  #|     document.body.appendChild(a);
  #|     a.click();
  #|     a.remove();
  #|     setTimeout(() => { try { URL.revokeObjectURL(url); } catch {} }, 60000);
  #|   } catch {}
  #| }

///|
/// Binds mouse drag-to-pan and keyboard spatial navigation to every rendered
/// diagram viewport (`[data-diagram-pan="true"]`) after each render.
extern "js" fn bind_diagram_pan_canvases(
  handle_key : (
    String,
    Bool,
    Bool,
    Bool,
    Bool,
    Int32,
    Int32,
    (Int32, Int32, Int32) -> Unit,
  ) -> Unit,
) -> Unit =
  #| (handleKey) => {
  #|   if (typeof document === "undefined") return;
  #|   const updatePannable = (el) => {
  #|     const canPan =
  #|       el.scrollWidth > el.clientWidth + 1 ||
  #|       el.scrollHeight > el.clientHeight + 1;
  #|     el.dataset.pannable = canPan ? "true" : "false";
  #|     return canPan;
  #|   };
  #|   const canvases = document.querySelectorAll('[data-diagram-pan="true"]');
  #|   for (const el of canvases) {
  #|     updatePannable(el);
  #|     if (typeof requestAnimationFrame === "function") {
  #|       requestAnimationFrame(() => updatePannable(el));
  #|     }
  #|     if (el._mcPanBound) continue;
  #|     el._mcPanBound = true;
  #|     let dragging = false;
  #|     let moved = false;
  #|     let pointerId = null;
  #|     let startX = 0;
  #|     let startY = 0;
  #|     let startLeft = 0;
  #|     let startTop = 0;
  #|     const endDrag = () => {
  #|       if (!dragging) return;
  #|       dragging = false;
  #|       if (moved) {
  #|         el._mcSuppressClick = true;
  #|         setTimeout(() => { el._mcSuppressClick = false; }, 0);
  #|       }
  #|       moved = false;
  #|       delete el.dataset.panning;
  #|       if (pointerId !== null) {
  #|         try { el.releasePointerCapture(pointerId); } catch {}
  #|         pointerId = null;
  #|       }
  #|     };
  #|     el.addEventListener("pointerenter", () => updatePannable(el));
  #|     el.addEventListener("load", () => updatePannable(el), true);
  #|     el.addEventListener("click", (e) => {
  #|       if (el._mcSuppressClick) {
  #|         el._mcSuppressClick = false;
  #|         e.preventDefault();
  #|         e.stopPropagation();
  #|       }
  #|     }, true);
  #|     el.addEventListener("pointerdown", (e) => {
  #|       if (e.button !== 0) return;
  #|       if (!updatePannable(el)) return;
  #|       dragging = true;
  #|       moved = false;
  #|       pointerId = e.pointerId;
  #|       startX = e.clientX;
  #|       startY = e.clientY;
  #|       startLeft = el.scrollLeft;
  #|       startTop = el.scrollTop;
  #|     });
  #|     el.addEventListener("pointermove", (e) => {
  #|       if (!dragging || e.pointerId !== pointerId) return;
  #|       const dx = e.clientX - startX;
  #|       const dy = e.clientY - startY;
  #|       if (!moved && Math.hypot(dx, dy) > 4) {
  #|         moved = true;
  #|         el.dataset.panning = "true";
  #|         try { el.setPointerCapture(pointerId); } catch {}
  #|         try { el.focus({ preventScroll: true }); } catch {}
  #|       }
  #|       if (moved) {
  #|         el.scrollLeft = startLeft - dx;
  #|         el.scrollTop = startTop - dy;
  #|       }
  #|     });
  #|     el.addEventListener("pointerup", endDrag);
  #|     el.addEventListener("pointercancel", endDrag);
  #|     el.addEventListener("keydown", (e) => {
  #|       const target = e.target;
  #|       if (target && target.tagName && /^(INPUT|TEXTAREA|SELECT)$/.test(target.tagName)) {
  #|         return;
  #|       }
  #|       handleKey(
  #|         e.key,
  #|         !!e.shiftKey,
  #|         !!e.ctrlKey,
  #|         !!e.metaKey,
  #|         !!e.altKey,
  #|         Math.max(1, Math.round(el.clientWidth || 400)),
  #|         Math.max(1, Math.round(el.clientHeight || 300)),
  #|         (kind, dx, dy) => {
  #|           if (kind === 0) return;
  #|           e.preventDefault();
  #|           if (kind === 1) {
  #|             el.scrollLeft += dx;
  #|             el.scrollTop += dy;
  #|           } else if (kind === 2) {
  #|             el.scrollLeft = 0;
  #|             el.scrollTop = 0;
  #|           } else if (kind === 3) {
  #|             el.scrollLeft = Math.max(0, el.scrollWidth - el.clientWidth);
  #|             el.scrollTop = Math.max(0, el.scrollHeight - el.clientHeight);
  #|           } else {
  #|             const host = el.closest(".mc-diagram-card, .mc-diagram-overlay-panel");
  #|             if (!host) return;
  #|             const label =
  #|               kind === 4
  #|                 ? "Zoom in diagram"
  #|                 : kind === 5
  #|                   ? "Zoom out diagram"
  #|                   : "Fit diagram to panel";
  #|             host.querySelector(`[aria-label="${label}"]`)?.click();
  #|           }
  #|         },
  #|       );
  #|     });
  #|   }
  #| }

///|
fn dispatch_pan_action_for_js(
  key : String,
  shift : Bool,
  ctrl : Bool,
  meta : Bool,
  alt : Bool,
  view_w : Int32,
  view_h : Int32,
  apply : (Int32, Int32, Int32) -> Unit,
) -> Unit {
  match
    DiagramPanAction::of_key(key~, shift~, ctrl~, meta~, alt~, view_w~, view_h~) {
    None => apply(0, 0, 0)
    Some(PanBy(dx, dy)) => apply(1, dx, dy)
    Some(PanToStart) => apply(2, 0, 0)
    Some(PanToEnd) => apply(3, 0, 0)
    Some(TriggerZoomIn) => apply(4, 0, 0)
    Some(TriggerZoomOut) => apply(5, 0, 0)
    Some(TriggerFit) => apply(6, 0, 0)
  }
}

///|
/// Post-render command that binds mouse drag-pan and keyboard spatial
/// navigation on all mounted diagram viewports.
fn sync_diagram_pan_cmd() -> @cmd.Cmd {
  @cmd.custom_cmd(
    _ => bind_diagram_pan_canvases(dispatch_pan_action_for_js),
    kind=@cmd.after_render,
  )
}

///|
/// Shared zoom control cluster (`−`, range slider, `+`, readout, `Fit`, `100%`)
/// used by both inline diagram cards and the large diagram overlay.
fn diagram_zoom_controls(
  img_id : String,
  nat_w : Double,
  zoom : DiagramZoom,
  on_zoom : (DiagramZoom) -> @cmd.Cmd,
) -> @html.Html {
  let is_fit = zoom is Fit
  let is_100 = zoom == DiagramZoom::percent(100)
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
  let on_zoom_out = match zoom {
    Fit =>
      @cmd.custom_cmd(scheduler => {
        let pct = measured_diagram_zoom_percent(img_id, nat_w)
        scheduler.add(on_zoom(DiagramZoom::step_out_from(pct)))
      })
    Percent(_) => on_zoom(zoom.zoom_out())
  }
  let on_zoom_in = match zoom {
    Fit =>
      @cmd.custom_cmd(scheduler => {
        let pct = measured_diagram_zoom_percent(img_id, nat_w)
        scheduler.add(on_zoom(DiagramZoom::step_in_from(pct)))
      })
    Percent(_) => on_zoom(zoom.zoom_in())
  }
  @html.div(
    class="mc-diagram-zoom-group",
    attrs=@html.Attrs::build().role("group").aria_label("Diagram zoom controls"),
    [
      @html.button(
        class="mc-code-tool-btn mc-diagram-zoom-btn",
        type_="button",
        attrs=zoom_out_attrs,
        on_click=on_zoom_out,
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
        on_input=@cmd.Emit(val => on_zoom(DiagramZoom::of_slider(val))),
      ),
      @html.button(
        class="mc-code-tool-btn mc-diagram-zoom-btn",
        type_="button",
        attrs=zoom_in_attrs,
        on_click=on_zoom_in,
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
        on_click=on_zoom(DiagramZoom::percent(100)),
        "100%",
      ),
    ],
  )
}

///|
/// Renders a fenced diagram block as an inline SVG card (with zoom controls,
/// click-to-enlarge overlay, fullscreen, open in new tab, Copy, and expandable
/// source viewer), or falls back cleanly to a diagnostic banner + code viewer
/// when the diagram cannot be rendered.
fn diagram_block_view(
  kind : DiagramFenceKind,
  source : String,
  copy_id~ : String,
  word_wrap~ : WordWrap,
  on_toggle_wrap~ : @cmd.Cmd,
  appearance~ : Appearance,
  zoom~ : DiagramZoom,
  on_zoom~ : (DiagramZoom) -> @cmd.Cmd,
  on_open_overlay~ : (DiagramOverlay) -> @cmd.Cmd,
) -> @html.Html {
  let lang_label = kind.label()
  match render_fenced_diagram(kind, source, appearance~, id_prefix=copy_id) {
    RenderedSvg(svg) => {
      let (nat_w, _) = parse_svg_dimensions(svg)
      let is_fit = zoom is Fit
      let card_id = "\{copy_id}-card"
      let img_id = "\{copy_id}-img"
      let data_uri = svg_data_uri(svg)
      let tab_html = standalone_diagram_tab_html(
        data_uri,
        "\{lang_label} diagram",
      )
      let open_overlay_cmd = on_open_overlay({
        id: copy_id,
        kind,
        source,
        zoom: Fit,
      })
      let img_node = match zoom {
        Fit =>
          @html.img(
            id=img_id,
            class="mc-diagram-img fit",
            src=data_uri,
            alt="Rendered \{lang_label} diagram",
            attrs=@html.Attrs::build().attribute("draggable", "false"),
          )
        Percent(pct) => {
          let raw_w = (nat_w * pct.value().to_double() / 100.0).to_int()
          let scaled_w = if raw_w < 80 { 80 } else { raw_w }
          @html.img(
            id=img_id,
            class="mc-diagram-img zoomed",
            style=["width:\{scaled_w}px"],
            src=data_uri,
            alt="Rendered \{lang_label} diagram",
            attrs=@html.Attrs::build().attribute("draggable", "false"),
          )
        }
      }
      @html.figure(
        id=card_id,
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
              diagram_zoom_controls(img_id, nat_w, zoom, on_zoom),
              @html.div(class="mc-diagram-action-group", [
                @html.button(
                  class="mc-code-tool-btn",
                  type_="button",
                  attrs=@html.Attrs::build()
                    .aria_label("Open diagram in overlay")
                    .title("Open large diagram overlay"),
                  on_click=open_overlay_cmd,
                  "Expand",
                ),
                @html.button(
                  class="mc-code-tool-btn",
                  type_="button",
                  attrs=@html.Attrs::build()
                    .aria_label("Toggle fullscreen diagram")
                    .title("Toggle fullscreen"),
                  on_click=@cmd.custom_cmd(_ => {
                    toggle_fullscreen_element(card_id)
                  }),
                  "Fullscreen",
                ),
                @html.button(
                  class="mc-code-tool-btn",
                  type_="button",
                  attrs=@html.Attrs::build()
                    .aria_label("Open diagram in new tab")
                    .title("Open standalone diagram in new tab"),
                  on_click=@cmd.custom_cmd(_ => {
                    open_diagram_tab_html_js(tab_html)
                  }),
                  "New tab",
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
          ]),
          @html.div(
            class=if is_fit {
              "mc-diagram-canvas fit"
            } else {
              "mc-diagram-canvas zoomed"
            },
            attrs=@html.Attrs::build()
              .data_set("diagram-pan", "true")
              .role("region")
              .aria_label(
                "\{lang_label} diagram viewport — drag or use arrow keys to pan",
              )
              .tabindex(0),
            [
              @html.button(
                class="mc-diagram-img-trigger",
                type_="button",
                title="Click to inspect full diagram, or drag to pan when zoomed",
                attrs=@html.Attrs::build().aria_label(
                  "Inspect \{lang_label} diagram in overlay",
                ),
                on_click=open_overlay_cmd,
                [img_node],
              ),
            ],
          ),
          if !is_fit {
            @html.div(
              class="mc-diagram-nav-hint",
              "Drag or use Arrow keys to pan · Shift+Arrows faster · + / − zoom · 0 fit",
            )
          } else {
            @html.nothing
          },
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

///|
/// Large modal lightbox overlay showing a rendered diagram at full viewport
/// scale with its own zoom controls, Fullscreen toggle, Open in new tab, Copy,
/// and Close / Escape dismissal.
fn diagram_overlay_view(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  guard model.diagram_overlay is Some(overlay) else { return @html.nothing }
  let lang_label = overlay.kind.label()
  guard render_fenced_diagram(
      overlay.kind,
      overlay.source,
      appearance=model.appearance,
      id_prefix="\{overlay.id}-overlay",
    )
    is RenderedSvg(svg) else {
    return @html.nothing
  }
  let (nat_w, _) = parse_svg_dimensions(svg)
  let is_fit = overlay.zoom is Fit
  let data_uri = svg_data_uri(svg)
  let tab_html = standalone_diagram_tab_html(data_uri, "\{lang_label} diagram")
  let img_node = match overlay.zoom {
    Fit =>
      @html.img(
        id=DiagramOverlayImgId,
        class="mc-diagram-img overlay-fit",
        src=data_uri,
        alt="Rendered \{lang_label} diagram",
        attrs=@html.Attrs::build().attribute("draggable", "false"),
      )
    Percent(pct) => {
      let raw_w = (nat_w * pct.value().to_double() / 100.0).to_int()
      let scaled_w = if raw_w < 80 { 80 } else { raw_w }
      @html.img(
        id=DiagramOverlayImgId,
        class="mc-diagram-img zoomed",
        style=["width:\{scaled_w}px"],
        src=data_uri,
        alt="Rendered \{lang_label} diagram",
        attrs=@html.Attrs::build().attribute("draggable", "false"),
      )
    }
  }
  let copy_id = "mc-diagram-overlay-copy"
  @html.div(class="mc-diagram-overlay-root", [
    @html.div(
      class="mc-diagram-overlay-backdrop",
      attrs=@html.Attrs::build().aria_hidden("true"),
      on_click=emit(DiagramOverlayClosed),
      @html.nothing,
    ),
    @html.div(
      id=DiagramOverlayPanelId,
      class="mc-diagram-overlay-panel",
      attrs=@html.Attrs::build()
        .role("dialog")
        .aria_modal("true")
        .aria_label("Diagram viewer")
        .data_set("diagram-kind", overlay.kind.data_value())
        .data_set("diagram-zoom", overlay.zoom.label()),
      [
        @html.div(class="mc-diagram-card-bar", [
          @html.div(
            style=["display:flex;align-items:center;gap:0.5rem;min-width:0"],
            [
              @html.span(class="mc-code-lang-pill", lang_label),
              @html.span(class="mc-code-meta", "Diagram viewer"),
            ],
          ),
          @html.div(class="mc-diagram-controls", [
            diagram_zoom_controls(DiagramOverlayImgId, nat_w, overlay.zoom, z => {
              emit(DiagramOverlayZoomChanged(z))
            }),
            @html.div(class="mc-diagram-action-group", [
              @html.button(
                class="mc-code-tool-btn",
                type_="button",
                attrs=@html.Attrs::build()
                  .aria_label("Toggle fullscreen diagram")
                  .title("Toggle fullscreen"),
                on_click=@cmd.custom_cmd(_ => {
                  toggle_fullscreen_element(DiagramOverlayPanelId)
                }),
                "Fullscreen",
              ),
              @html.button(
                class="mc-code-tool-btn",
                type_="button",
                attrs=@html.Attrs::build()
                  .aria_label("Open diagram in new tab")
                  .title("Open standalone diagram in new tab"),
                on_click=@cmd.custom_cmd(_ => open_diagram_tab_html_js(tab_html)),
                "New tab",
              ),
              @html.button(
                id=copy_id,
                class="mc-code-copy-btn mc-code-tool-btn",
                type_="button",
                attrs=@html.Attrs::build().aria_label(
                  "Copy \{lang_label} diagram source",
                ),
                on_click=@cmd.custom_cmd(_ => {
                  copy_code_text(overlay.source, copy_id)
                }),
                "Copy",
              ),
              @html.button(
                class="mc-code-tool-btn",
                type_="button",
                attrs=@html.Attrs::build()
                  .aria_label("Close diagram overlay")
                  .title("Close (Esc)"),
                on_click=emit(DiagramOverlayClosed),
                "Close",
              ),
            ]),
          ]),
        ]),
        @html.div(
          id=DiagramOverlayCanvasId,
          class=if is_fit {
            "mc-diagram-overlay-canvas fit"
          } else {
            "mc-diagram-overlay-canvas zoomed"
          },
          attrs=@html.Attrs::build()
            .data_set("diagram-pan", "true")
            .role("region")
            .aria_label(
              "\{lang_label} diagram viewer canvas — drag or use arrow keys to pan",
            )
            .tabindex(0),
          [img_node],
        ),
        @html.div(
          class="mc-diagram-nav-hint",
          "Drag or use Arrow keys to pan · Shift+Arrows faster · + / − zoom · 0 fit · Esc close",
        ),
      ],
    ),
  ])
}
