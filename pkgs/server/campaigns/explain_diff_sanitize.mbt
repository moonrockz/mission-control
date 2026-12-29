// Strict HTML escaping, fail-closed character-by-character allowlist HTML
// sanitizer for agent-produced explainers, and locked canonical HTML shell.
//
// Zero regex stripping: agent HTML is tokenized tag-by-tag and re-serialized
// with only safe structural tags and attributes before wrapping inside a
// locked CSP `<meta>` preamble.

///|
/// Locked CSP embedded inside every rendered visual diff HTML document.
pub let explain_diff_inner_csp : String = "default-src 'none'; base-uri 'none'; form-action 'none'; img-src data:; style-src 'unsafe-inline'"

///|
/// Escapes HTML text and attribute values strictly.
pub fn escape_html(text : String) -> String {
  let sb = StringBuilder()
  for ch in text {
    match ch {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      '\'' => sb.write_string("&#39;")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn is_allowed_html_tag(tag : String) -> Bool {
  match tag {
    "main"
    | "article"
    | "section"
    | "aside"
    | "header"
    | "footer"
    | "nav"
    | "div"
    | "span"
    | "h1"
    | "h2"
    | "h3"
    | "h4"
    | "h5"
    | "h6"
    | "p"
    | "strong"
    | "b"
    | "i"
    | "em"
    | "del"
    | "ins"
    | "s"
    | "u"
    | "small"
    | "mark"
    | "abbr"
    | "time"
    | "sub"
    | "sup"
    | "br"
    | "hr"
    | "code"
    | "pre"
    | "kbd"
    | "samp"
    | "blockquote"
    | "ul"
    | "ol"
    | "li"
    | "dl"
    | "dt"
    | "dd"
    | "table"
    | "caption"
    | "colgroup"
    | "col"
    | "thead"
    | "tbody"
    | "tfoot"
    | "tr"
    | "th"
    | "td"
    | "figure"
    | "figcaption"
    | "details"
    | "summary"
    | "a" => true
    _ => false
  }
}

///|
fn is_void_html_tag(tag : String) -> Bool {
  match tag {
    "br" | "hr" | "col" => true
    _ => false
  }
}

///|
fn is_dropped_subtree_tag(tag : String) -> Bool {
  match tag {
    "script"
    | "style"
    | "iframe"
    | "frame"
    | "frameset"
    | "object"
    | "embed"
    | "applet"
    | "form"
    | "input"
    | "button"
    | "select"
    | "textarea"
    | "link"
    | "base"
    | "meta"
    | "noscript"
    | "template"
    | "title"
    | "head"
    | "svg"
    | "math"
    | "foreignobject"
    | "audio"
    | "video"
    | "source" => true
    _ => false
  }
}

///|
fn is_safe_class_value(val : String) -> Bool {
  for ch in val {
    let ok = (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_' ||
      ch == ' '
    if !ok {
      return false
    }
  }
  true
}

///|
fn is_safe_id_or_fragment(val : String) -> Bool {
  if val.is_empty() || val.length() > 128 {
    return false
  }
  for ch in val {
    let ok = (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_' ||
      ch == ':'
    if !ok {
      return false
    }
  }
  true
}

///|
fn is_ascii_ws(ch : Char) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
}

///|
fn is_tag_name_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '-'
}

///|
fn is_attr_name_char(ch : Char) -> Bool {
  is_tag_name_char(ch) || ch == '_' || ch == ':'
}

///|
/// Parses safe attributes from the interior of an HTML open tag and returns
/// normalized ` name="escaped"` attribute text.
fn sanitize_tag_attrs(tag : String, raw_attrs : String) -> String {
  let chars = raw_attrs.to_array()
  let n = chars.length()
  let out = StringBuilder()
  let mut i = 0
  while i < n {
    while i < n && (is_ascii_ws(chars[i]) || chars[i] == '/') {
      i = i + 1
    }
    if i >= n {
      break
    }
    let name_buf = StringBuilder()
    while i < n && is_attr_name_char(chars[i]) {
      name_buf.write_char(chars[i])
      i = i + 1
    }
    let name = name_buf.to_string().to_lower()
    if name.is_empty() {
      i = i + 1
      continue
    }
    while i < n && is_ascii_ws(chars[i]) {
      i = i + 1
    }
    let mut has_val = false
    let val_buf = StringBuilder()
    if i < n && chars[i] == '=' {
      has_val = true
      i = i + 1
      while i < n && is_ascii_ws(chars[i]) {
        i = i + 1
      }
      if i < n && (chars[i] == '"' || chars[i] == '\'') {
        let quote = chars[i]
        i = i + 1
        while i < n && chars[i] != quote {
          val_buf.write_char(chars[i])
          i = i + 1
        }
        if i < n && chars[i] == quote {
          i = i + 1
        }
      } else {
        while i < n && !is_ascii_ws(chars[i]) && chars[i] != '>' {
          val_buf.write_char(chars[i])
          i = i + 1
        }
      }
    }
    let val = val_buf.to_string().trim().to_owned()
    // Explicitly block all event handlers, inline styles, and active attrs.
    if name.has_prefix("on") ||
      name == "style" ||
      name == "src" ||
      name == "srcdoc" ||
      name == "srcset" ||
      name == "action" ||
      name == "formaction" ||
      name == "xlink:href" {
      continue
    }
    match name {
      "class" =>
        if !val.is_empty() && is_safe_class_value(val) {
          out.write_string(" class=\"")
          out.write_string(escape_html(val))
          out.write_char('"')
        }
      "id" =>
        if is_safe_id_or_fragment(val) {
          out.write_string(" id=\"")
          out.write_string(escape_html(val))
          out.write_char('"')
        }
      "open" => if tag == "details" { out.write_string(" open") }
      "title"
      | "role"
      | "lang"
      | "dir"
      | "scope"
      | "colspan"
      | "rowspan"
      | "start" =>
        if has_val && !val.is_empty() {
          out.write_char(' ')
          out.write_string(name)
          out.write_string("=\"")
          out.write_string(escape_html(val))
          out.write_char('"')
        }
      "href" =>
        if tag == "a" && val.has_prefix("#") {
          let frag = val[1:].to_owned()
          if is_safe_id_or_fragment(frag) {
            out.write_string(" href=\"about:srcdoc#")
            out.write_string(escape_html(frag))
            out.write_char('"')
          }
        }
      _ if name.has_prefix("aria-") =>
        if has_val && !val.is_empty() {
          out.write_char(' ')
          out.write_string(name)
          out.write_string("=\"")
          out.write_string(escape_html(val))
          out.write_char('"')
        }
      _ => ()
    }
  }
  out.to_string()
}

///|
/// Fail-closed allowlist HTML sanitizer for external/agent-generated HTML.
/// Rejects unterminated tags or empty visible output, strips all scripts,
/// styles, forms, iframes, SVG/foreignObject, inline `on*` / `style=` attrs,
/// external links, and HTML comments.
pub fn sanitize_agent_html(raw : String) -> Result[String, String] {
  let chars = raw.to_array()
  let n = chars.length()
  let out = StringBuilder()
  let mut i = 0
  let mut skip_tag = ""
  let mut skip_depth = 0
  let mut visible_chars = 0
  while i < n {
    let ch = chars[i]
    if ch != '<' {
      if skip_depth == 0 {
        if !is_ascii_ws(ch) {
          visible_chars = visible_chars + 1
        }
        match ch {
          '>' => out.write_string("&gt;")
          _ => out.write_char(ch)
        }
      }
      i = i + 1
      continue
    }
    // Check for HTML comment `<!-- ... -->`
    if i + 3 < n &&
      chars[i + 1] == '!' &&
      chars[i + 2] == '-' &&
      chars[i + 3] == '-' {
      let mut j = i + 4
      let mut closed = false
      while j + 2 < n {
        if chars[j] == '-' && chars[j + 1] == '-' && chars[j + 2] == '>' {
          i = j + 3
          closed = true
          break
        }
        j = j + 1
      }
      if !closed {
        return Err("agent_output_rejected: unterminated HTML comment")
      }
      continue
    }
    // Check for doctype / processing instruction `<!...>` or `<?...>`
    if i + 1 < n && (chars[i + 1] == '!' || chars[i + 1] == '?') {
      let mut j = i + 2
      while j < n && chars[j] != '>' {
        j = j + 1
      }
      if j >= n {
        return Err("agent_output_rejected: unterminated declaration")
      }
      i = j + 1
      continue
    }
    // Find closing `>` respecting quoted attribute values.
    let mut j = i + 1
    let mut quote : Char? = None
    while j < n {
      let c = chars[j]
      match quote {
        Some(q) => if c == q { quote = None }
        None =>
          if c == '"' || c == '\'' {
            quote = Some(c)
          } else if c == '>' {
            break
          }
      }
      j = j + 1
    }
    if j >= n {
      return Err("agent_output_rejected: unterminated HTML tag")
    }
    // Parse tag name inside `< ... >`
    let mut k = i + 1
    while k < j && is_ascii_ws(chars[k]) {
      k = k + 1
    }
    let mut is_close = false
    if k < j && chars[k] == '/' {
      is_close = true
      k = k + 1
      while k < j && is_ascii_ws(chars[k]) {
        k = k + 1
      }
    }
    let tag_buf = StringBuilder()
    while k < j && is_tag_name_char(chars[k]) {
      tag_buf.write_char(chars[k])
      k = k + 1
    }
    let tag = tag_buf.to_string().to_lower()
    if tag.is_empty() {
      i = j + 1
      continue
    }
    let attr_buf = StringBuilder()
    while k < j {
      attr_buf.write_char(chars[k])
      k = k + 1
    }
    let raw_attrs = attr_buf.to_string()
    let is_self_close = raw_attrs.trim().has_suffix("/")
    i = j + 1
    if skip_depth > 0 {
      if tag == skip_tag {
        if is_close {
          skip_depth = skip_depth - 1
          if skip_depth == 0 {
            skip_tag = ""
          }
        } else if !is_self_close {
          skip_depth = skip_depth + 1
        }
      }
      continue
    }
    if is_dropped_subtree_tag(tag) {
      if !is_close &&
        !is_self_close &&
        tag != "meta" &&
        tag != "link" &&
        tag != "base" &&
        tag != "input" &&
        tag != "source" {
        skip_tag = tag
        skip_depth = 1
      }
      continue
    }
    if !is_allowed_html_tag(tag) {
      continue
    }
    if is_close {
      if !is_void_html_tag(tag) {
        out.write_string("</")
        out.write_string(tag)
        out.write_char('>')
      }
    } else {
      out.write_char('<')
      out.write_string(tag)
      out.write_string(sanitize_tag_attrs(tag, raw_attrs))
      out.write_char('>')
    }
  }
  if visible_chars == 0 {
    return Err(
      "agent_output_rejected: empty visible content after sanitization",
    )
  }
  Ok(out.to_string())
}

///|
/// Locked canonical stylesheet for self-contained visual diff reports.
/// Matches Mission Control's light/dark palette (`#f8faff` / `#081124`) with
/// >= 4.5:1 WCAG AA contrast, tabular numerals, and zero external assets.
fn locked_explain_css() -> String {
  let css =
    #|:root {
    #|  color-scheme: light dark;
    #|  --bg: #f8faff;
    #|  --surface: #ffffff;
    #|  --muted: #f1f5f9;
    #|  --border: #dbe3f0;
    #|  --fg: #0f172a;
    #|  --fg-muted: #475569;
    #|  --accent: #3730a3;
    #|  --accent-bg: #eef2ff;
    #|  --add-bg: #ecfdf5;
    #|  --add-fg: #065f46;
    #|  --add-chg: #a7f3d0;
    #|  --del-bg: #fef2f2;
    #|  --del-fg: #991b1b;
    #|  --del-chg: #fecaca;
    #|  --warn-bg: #fffbeb;
    #|  --warn-border: #d97706;
    #|  --warn-fg: #92400e;
    #|  --crit-bg: #fef2f2;
    #|  --crit-border: #dc2626;
    #|  --crit-fg: #991b1b;
    #|  --hunk-bg: #eff6ff;
    #|  --hunk-fg: #1e40af;
    #|}
    #|@media (prefers-color-scheme: dark) {
    #|  :root {
    #|    --bg: #081124;
    #|    --surface: #0f172a;
    #|    --muted: #1e293b;
    #|    --border: #334155;
    #|    --fg: #f1f5f9;
    #|    --fg-muted: #94a3b8;
    #|    --accent: #a5b4fc;
    #|    --accent-bg: rgba(99, 102, 241, 0.18);
    #|    --add-bg: rgba(16, 185, 129, 0.14);
    #|    --add-fg: #6ee7b7;
    #|    --add-chg: rgba(16, 185, 129, 0.34);
    #|    --del-bg: rgba(239, 68, 68, 0.15);
    #|    --del-fg: #fca5a5;
    #|    --del-chg: rgba(239, 68, 68, 0.36);
    #|    --warn-bg: rgba(245, 158, 11, 0.14);
    #|    --warn-border: #f59e0b;
    #|    --warn-fg: #fcd34d;
    #|    --crit-bg: rgba(239, 68, 68, 0.16);
    #|    --crit-border: #f87171;
    #|    --crit-fg: #fca5a5;
    #|    --hunk-bg: rgba(59, 130, 246, 0.16);
    #|    --hunk-fg: #93c5fd;
    #|  }
    #|}
    #|* { box-sizing: border-box; }
    #|body {
    #|  margin: 0;
    #|  padding: 1.25rem clamp(0.875rem, 2.5vw, 2rem) 2.5rem;
    #|  background: var(--bg);
    #|  color: var(--fg);
    #|  font-family: ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
    #|  font-size: 0.9rem;
    #|  line-height: 1.55;
    #|  overflow-wrap: anywhere;
    #|}
    #|.mc-ex-wrap { max-width: 70rem; margin: 0 auto; display: flex; flex-direction: column; gap: 1rem; }
    #|.mc-ex-head {
    #|  padding: 1.1rem 1.25rem;
    #|  border: 1px solid var(--border);
    #|  border-top: 3px solid var(--accent);
    #|  border-radius: 0.625rem;
    #|  background: var(--surface);
    #|}
    #|.mc-ex-meta { display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem; margin-bottom: 0.5rem; }
    #|.mc-ex-chip {
    #|  display: inline-block;
    #|  font-size: 0.72rem;
    #|  font-weight: 650;
    #|  padding: 0.12rem 0.5rem;
    #|  border-radius: 999px;
    #|  border: 1px solid var(--border);
    #|  background: var(--muted);
    #|  color: var(--fg);
    #|  white-space: nowrap;
    #|  font-variant-numeric: tabular-nums;
    #|}
    #|.mc-ex-chip-accent { background: var(--accent-bg); color: var(--accent); border-color: var(--accent); }
    #|.mc-ex-chip-warn { background: var(--warn-bg); color: var(--warn-fg); border-color: var(--warn-border); }
    #|.mc-ex-chip-crit { background: var(--crit-bg); color: var(--crit-fg); border-color: var(--crit-border); }
    #|.mc-ex-title { margin: 0 0 0.35rem; font-size: 1.3rem; font-weight: 750; letter-spacing: -0.02em; line-height: 1.25; }
    #|.mc-ex-sub { margin: 0; font-size: 0.82rem; color: var(--fg-muted); }
    #|.mc-ex-kpis { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 0.65rem; }
    #|.mc-ex-kpi {
    #|  padding: 0.65rem 0.85rem;
    #|  border: 1px solid var(--border);
    #|  border-radius: 0.5rem;
    #|  background: var(--surface);
    #|}
    #|.mc-ex-kpi-val { font-size: 1.1rem; font-weight: 750; font-variant-numeric: tabular-nums; white-space: nowrap; }
    #|.mc-ex-kpi-lbl { font-size: 0.72rem; font-weight: 600; color: var(--fg-muted); text-transform: uppercase; letter-spacing: 0.04em; margin-top: 0.1rem; }
    #|.mc-ex-add-txt { color: var(--add-fg); }
    #|.mc-ex-del-txt { color: var(--del-fg); }
    #|.mc-ex-sec {
    #|  padding: 0.95rem 1.15rem;
    #|  border: 1px solid var(--border);
    #|  border-radius: 0.625rem;
    #|  background: var(--surface);
    #|}
    #|.mc-ex-sec h2 { margin: 0 0 0.55rem; font-size: 1rem; font-weight: 700; letter-spacing: -0.01em; }
    #|.mc-ex-sec h3 { margin: 0.7rem 0 0.3rem; font-size: 0.86rem; font-weight: 650; color: var(--fg-muted); }
    #|.mc-ex-sec p { margin: 0 0 0.5rem; max-width: 75ch; }
    #|.mc-ex-callout {
    #|  padding: 0.85rem 1rem;
    #|  border: 1px solid var(--warn-border);
    #|  border-radius: 0.5rem;
    #|  background: var(--warn-bg);
    #|}
    #|.mc-ex-callout.crit { border-color: var(--crit-border); background: var(--crit-bg); }
    #|.mc-ex-callout-note { font-size: 0.76rem; color: var(--fg-muted); margin: 0 0 0.45rem; }
    #|.mc-ex-list { margin: 0.25rem 0 0; padding-left: 1.25rem; display: flex; flex-direction: column; gap: 0.3rem; }
    #|.mc-ex-checklist { list-style: none; padding-left: 0; margin: 0; display: flex; flex-direction: column; gap: 0.35rem; }
    #|.mc-ex-file {
    #|  border: 1px solid var(--border);
    #|  border-radius: 0.5rem;
    #|  background: var(--surface);
    #|  overflow: hidden;
    #|  margin-bottom: 0.65rem;
    #|}
    #|.mc-ex-file:last-child { margin-bottom: 0; }
    #|.mc-ex-file > summary {
    #|  display: flex;
    #|  align-items: center;
    #|  justify-content: space-between;
    #|  flex-wrap: wrap;
    #|  gap: 0.5rem;
    #|  padding: 0.55rem 0.85rem;
    #|  background: var(--muted);
    #|  cursor: pointer;
    #|  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
    #|  font-size: 0.8rem;
    #|  font-weight: 600;
    #|  border-bottom: 1px solid var(--border);
    #|}
    #|.mc-ex-file:not([open]) > summary { border-bottom: 0; }
    #|.mc-ex-file-stats { display: inline-flex; align-items: center; gap: 0.45rem; font-variant-numeric: tabular-nums; white-space: nowrap; }
    #|.mc-ex-diff-scroll { overflow-x: auto; }
    #|.mc-ex-diff-tbl {
    #|  width: 100%;
    #|  border-collapse: collapse;
    #|  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
    #|  font-size: 0.78rem;
    #|  line-height: 1.45;
    #|}
    #|.mc-ex-diff-tbl td { padding: 0.08rem 0.5rem; vertical-align: top; border: 0; }
    #|.mc-ex-ln {
    #|  width: 3.1rem;
    #|  min-width: 3.1rem;
    #|  text-align: right;
    #|  color: var(--fg-muted);
    #|  user-select: none;
    #|  font-variant-numeric: tabular-nums;
    #|  border-right: 1px solid var(--border);
    #|}
    #|.mc-ex-mk { width: 1.5rem; min-width: 1.5rem; text-align: center; font-weight: 700; user-select: none; }
    #|.mc-ex-code { white-space: pre; width: 100%; }
    #|tr.mc-hunk td { background: var(--hunk-bg); color: var(--hunk-fg); font-weight: 600; padding-block: 0.22rem; }
    #|tr.mc-add td { background: var(--add-bg); color: var(--add-fg); }
    #|tr.mc-del td { background: var(--del-bg); color: var(--del-fg); }
    #|tr.mc-meta td { background: var(--muted); color: var(--fg-muted); font-style: italic; }
    #|tr.mc-add .mc-chg { background: var(--add-chg); border-radius: 2px; padding: 0 1px; }
    #|tr.mc-del .mc-chg { background: var(--del-chg); border-radius: 2px; padding: 0 1px; }
    #|code { font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace; font-size: 0.82em; background: var(--muted); padding: 0.08rem 0.3rem; border-radius: 4px; }
    #|pre { margin: 0.35rem 0 0; padding: 0.65rem 0.8rem; border-radius: 0.45rem; background: var(--muted); overflow-x: auto; font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace; font-size: 0.78rem; }
    #|@media (max-width: 720px) {
    #|  .mc-ex-kpis { grid-template-columns: repeat(2, minmax(0, 1fr)); }
    #|  .mc-ex-ln { width: 2.3rem; min-width: 2.3rem; padding-inline: 0.25rem; }
    #|}
  css
}

///|
/// Wraps sanitized or deterministically escaped body HTML inside the locked
/// canonical document shell with inner CSP `<meta>` and Mission Control styles.
pub fn wrap_canonical_html_shell(title : String, body_html : String) -> String {
  let safe_title = escape_html(title)
  let css = locked_explain_css()
  "<!doctype html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n<meta http-equiv=\"Content-Security-Policy\" content=\"" +
  explain_diff_inner_csp +
  "\">\n<meta name=\"color-scheme\" content=\"light dark\">\n<title>" +
  safe_title +
  "</title>\n<style>\n" +
  css +
  "\n</style>\n</head>\n<body>\n" +
  body_html +
  "\n</body>\n</html>\n"
}
