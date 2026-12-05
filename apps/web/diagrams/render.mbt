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
fn svg_mode_of_appearance(appearance : @theme.Appearance) -> @diagrams_svg.Mode {
  match appearance {
    System => Adaptive
    Light => Fixed(Light)
    Dark => Fixed(Dark)
  }
}

///|
/// Sanitizes a raw path or identifier into an ASCII-safe SVG ID prefix.
pub fn sanitize_svg_id_prefix(raw : String) -> String {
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
  diagnostics : ReadOnlyArray[@diagrams_core.Diagnostic],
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
  appearance : @theme.Appearance,
) -> DiagramRenderOutcome {
  match rendered.output {
    Some(svg) if !svg.trim().is_empty() =>
      RenderedSvg(diversify_diagram_node_colors(svg, appearance))
    _ => RenderFailed(collect_diagram_diagnostics(rendered.diagnostics))
  }
}

///|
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
  appearance : @theme.Appearance,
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
/// `diagrams-svg`'s archify theme families while leaving `<text>` labels intact.
pub fn diversify_diagram_node_colors(
  svg : String,
  appearance : @theme.Appearance,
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
  appearance~ : @theme.Appearance = System,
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
