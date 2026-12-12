// Pure OKF YAML frontmatter manipulation for `x-intent-sync`: lossless comment
// and unknown `x-*` extension key preservation, idempotent `x-intent-sync`
// stripping for semantic fingerprinting, product intent document parsing, and
// portable `mc-intent:` URI extraction. Zero-I/O, four-target.

///|
fn split_lf_lines(text : String) -> Array[String] {
  let lf = normalize_lf(text)
  let out : Array[String] = []
  for seg in lf.split("\n") {
    out.push(seg.to_owned())
  }
  out
}

///|
/// Finds the closing frontmatter delimiter line index when `lines` starts with
/// a YAML frontmatter block (`---` on line 0). Returns `None` if no valid
/// frontmatter block exists.
fn find_frontmatter_end(lines : Array[String]) -> Int32? {
  if lines.is_empty() {
    return None
  }
  let first = if lines[0].has_prefix("\u{feff}") {
    lines[0][1:].to_owned()
  } else {
    lines[0]
  }
  if first.trim(chars=" \t").to_owned() != "---" {
    return None
  }
  for i = 1; i < lines.length(); i = i + 1 {
    let trimmed = lines[i].trim(chars=" \t").to_owned()
    if trimmed == "---" || trimmed == "..." {
      return Some(i)
    }
  }
  None
}

///|
fn is_intent_sync_key_line(line : String) -> Bool {
  line == "x-intent-sync:" ||
  line.has_prefix("x-intent-sync: ") ||
  line.has_prefix("x-intent-sync:\t")
}

///|
fn is_indented_line(line : String) -> Bool {
  line.has_prefix(" ") || line.has_prefix("\t")
}

///|
/// Removes any top-level `x-intent-sync` block from YAML frontmatter while
/// preserving all other frontmatter lines, comments, `x-*` keys, and the body
/// verbatim. Idempotent under repeated calls.
pub fn strip_intent_sync_frontmatter(text : String) -> String {
  let lf = normalize_lf(text)
  let lines = split_lf_lines(lf)
  guard find_frontmatter_end(lines) is Some(end_idx) else { return lf }
  let out : Array[String] = []
  out.push(lines[0])
  let mut i = 1
  while i < end_idx {
    if is_intent_sync_key_line(lines[i]) {
      i += 1
      while i < end_idx && is_indented_line(lines[i]) {
        i += 1
      }
    } else {
      out.push(lines[i])
      i += 1
    }
  }
  for j = end_idx; j < lines.length(); j = j + 1 {
    out.push(lines[j])
  }
  out.join("\n")
}

///|
fn yaml_quote_if_needed(val : String) -> String {
  let escaped = val
    .replace_all(old="\\", new="\\\\")
    .replace_all(old="\"", new="\\\"")
  "\"\{escaped}\""
}

///|
fn render_intent_sync_block(link : SyncLink) -> Array[String] {
  [
    "x-intent-sync:",
    "  product_urn: \{yaml_quote_if_needed(link.product_urn().as_str())}",
    "  intent_id: \{link.intent_id().as_str()}",
    "  framework: \{link.framework().as_str()}",
    "  target_workspace: \{yaml_quote_if_needed(link.target_workspace().as_str())}",
    "  origin_path: \{link.origin_path().as_str()}",
    "  product_fingerprint: \{yaml_quote_if_needed(link.product_fingerprint().as_str())}",
    "  framework_fingerprint: \{yaml_quote_if_needed(link.framework_fingerprint().as_str())}",
  ]
}

///|
/// Inserts or replaces the `x-intent-sync` frontmatter mapping on a product
/// intent Markdown document, preserving all YAML comments, key order, and
/// unknown `x-*` extension keys. Outputs LF line endings.
pub fn upsert_intent_sync_frontmatter(text : String, link : SyncLink) -> String {
  let lf = normalize_lf(text)
  let lines = split_lf_lines(lf)
  let block = render_intent_sync_block(link)
  match find_frontmatter_end(lines) {
    Some(end_idx) => {
      let out : Array[String] = []
      out.push(lines[0])
      let mut replaced = false
      let mut i = 1
      while i < end_idx {
        if is_intent_sync_key_line(lines[i]) {
          if !replaced {
            for b in block {
              out.push(b)
            }
            replaced = true
          }
          i += 1
          while i < end_idx && is_indented_line(lines[i]) {
            i += 1
          }
        } else {
          out.push(lines[i])
          i += 1
        }
      }
      if !replaced {
        for b in block {
          out.push(b)
        }
      }
      for j = end_idx; j < lines.length(); j = j + 1 {
        out.push(lines[j])
      }
      out.join("\n")
    }
    None => {
      let out : Array[String] = ["---"]
      for b in block {
        out.push(b)
      }
      out.push("---")
      for line in lines {
        out.push(line)
      }
      out.join("\n")
    }
  }
}

///|
fn unquote_yaml_scalar(raw : String) -> String {
  let trimmed = raw.trim(chars=" \t").to_owned()
  if trimmed.length() >= 2 &&
    trimmed.has_prefix("\"") &&
    trimmed.has_suffix("\"") {
    let inner = trimmed[1:trimmed.length() - 1].to_owned()
    inner.replace_all(old="\\\"", new="\"").replace_all(old="\\\\", new="\\")
  } else if trimmed.length() >= 2 &&
    trimmed.has_prefix("'") &&
    trimmed.has_suffix("'") {
    trimmed[1:trimmed.length() - 1].to_owned().replace_all(old="''", new="'")
  } else {
    trimmed
  }
}

///|
/// Parses the `x-intent-sync` frontmatter block of a product intent document
/// into a validated `SyncLink`, or returns `None` when absent or incomplete.
pub fn parse_intent_sync_frontmatter(
  product_path : DocumentPath,
  text : String,
) -> SyncLink? {
  let lines = split_lf_lines(text)
  guard find_frontmatter_end(lines) is Some(end_idx) else { return None }
  let fields : Map[String, String] = Map([])
  let mut i = 1
  while i < end_idx {
    if is_intent_sync_key_line(lines[i]) {
      i += 1
      while i < end_idx && is_indented_line(lines[i]) {
        let trimmed = lines[i].trim(chars=" \t").to_owned()
        if !trimmed.is_empty() && !trimmed.has_prefix("#") {
          if trimmed.split_once(":") is Some((k_view, v_view)) {
            let k = k_view.trim(chars=" \t").to_owned()
            let v = unquote_yaml_scalar(v_view.to_owned())
            fields[k] = v
          }
        }
        i += 1
      }
      break
    }
    i += 1
  }
  guard fields.get("product_urn") is Some(raw_urn) &&
    fields.get("intent_id") is Some(raw_intent) &&
    fields.get("framework") is Some(raw_fw) &&
    fields.get("target_workspace") is Some(raw_ws) &&
    fields.get("origin_path") is Some(raw_origin) &&
    fields.get("product_fingerprint") is Some(raw_pfp) &&
    fields.get("framework_fingerprint") is Some(raw_ffp) else {
    return None
  }
  try {
    let product_urn = ProductUrn(raw_urn)
    let intent_id = IntentKey(raw_intent)
    let framework = AdapterId(raw_fw)
    let target_workspace = WorkspaceKey(raw_ws)
    let origin_path = DocumentPath(raw_origin)
    let product_fingerprint = SemanticFingerprint(raw_pfp)
    let framework_fingerprint = SemanticFingerprint(raw_ffp)
    Some(
      SyncLink(
        product_urn~,
        intent_id~,
        product_path~,
        framework~,
        target_workspace~,
        origin_path~,
        product_fingerprint~,
        framework_fingerprint~,
      ),
    )
  } catch {
    _ => None
  }
}

///|
/// Extracts scalar top-level YAML frontmatter fields (ignoring comments and
/// nested blocks) for lightweight pure product intent parsing.
fn parse_top_level_frontmatter_scalars(
  lines : Array[String],
  end_idx : Int32,
) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  for i = 1; i < end_idx; i = i + 1 {
    let line = lines[i]
    if line.is_empty() || line.has_prefix("#") || is_indented_line(line) {
      continue
    }
    if line.split_once(":") is Some((k_view, v_view)) {
      let k = k_view.trim(chars=" \t").to_owned()
      let v = unquote_yaml_scalar(v_view.to_owned())
      if !v.is_empty() {
        out[k] = v
      }
    }
  }
  out
}

///|
/// Extracts the prose of a Markdown `## <heading>` section (case-insensitive
/// prefix match) from `body_lines`.
fn extract_markdown_section(
  body_lines : Array[String],
  names : Array[String],
) -> String {
  let collected : Array[String] = []
  let mut in_section = false
  for line in body_lines {
    let trimmed = line.trim(chars=" \t").to_owned()
    if trimmed.has_prefix("## ") {
      let heading = trimmed[3:].trim(chars=" \t").to_owned().to_lower()
      if in_section {
        break
      }
      if names.contains(heading) {
        in_section = true
      }
    } else if trimmed.has_prefix("# ") && in_section {
      break
    } else if in_section {
      collected.push(line)
    }
  }
  collected.join("\n").trim().to_owned()
}

///|
fn extract_first_h1(body_lines : Array[String]) -> String? {
  for line in body_lines {
    let trimmed = line.trim(chars=" \t").to_owned()
    if trimmed.strip_prefix("# ") is Some(rest) {
      let title = rest.trim(chars=" \t").to_owned()
      if !title.is_empty() {
        return Some(title)
      }
    }
  }
  None
}

///|
fn extract_first_paragraph(body_lines : Array[String]) -> String {
  let buf : Array[String] = []
  let mut started = false
  for line in body_lines {
    let trimmed = line.trim(chars=" \t").to_owned()
    if trimmed.is_empty() {
      if started {
        break
      }
      continue
    }
    if trimmed.has_prefix("#") {
      if started {
        break
      }
      continue
    }
    buf.push(trimmed)
    started = true
  }
  buf.join(" ")
}

///|
/// Parses a product intent Markdown document into a validated
/// `ProductIntentDoc`, using `default_product_urn` when the document does not
/// declare `product_urn` or `x-intent-sync.product_urn`.
pub fn parse_product_intent_document(
  path~ : DocumentPath,
  raw_text~ : String,
  default_product_urn~ : ProductUrn,
  exact_digest~ : ExactByteDigest = ExactByteDigest::of_utf8(raw_text),
) -> ProductIntentDoc raise IntentSyncError {
  let lines = split_lf_lines(raw_text)
  let (scalars, body_start) = match find_frontmatter_end(lines) {
    Some(end_idx) =>
      (parse_top_level_frontmatter_scalars(lines, end_idx), end_idx + 1)
    None => (Map([]), 0)
  }
  let body_lines : Array[String] = []
  for i = body_start; i < lines.length(); i = i + 1 {
    body_lines.push(lines[i])
  }
  let existing_link = parse_intent_sync_frontmatter(path, raw_text)
  let product_urn = match scalars.get("product_urn") {
    Some(raw) =>
      ProductUrn(raw) catch {
        _ =>
          raise MalformedDocument(
            path=path.as_str(),
            reason="Invalid product_urn '\{raw}'.",
          )
      }
    None =>
      match existing_link {
        Some(link) => link.product_urn()
        None => default_product_urn
      }
  }
  let fallback_slug = {
    let filename = match path.as_str().rev_find("/") {
      Some(idx) => path.as_str()[idx + 1:].to_owned()
      None => path.as_str()
    }
    match filename.strip_suffix(".md") {
      Some(stem) => stem.to_owned()
      None => filename
    }
  }
  let intent_id = match scalars.get("id") {
    Some(raw) => IntentKey(raw) catch { _ => IntentKey::from_label(raw) }
    None =>
      match existing_link {
        Some(link) => link.intent_id()
        None => IntentKey::from_label(fallback_slug)
      }
  }
  let raw_title = match scalars.get("title") {
    Some(t) => t
    None =>
      match extract_first_h1(body_lines) {
        Some(h1) => h1
        None => fallback_slug
      }
  }
  let title = IntentTitle(raw_title) catch {
    _ =>
      IntentTitle(fallback_slug) catch {
        _ =>
          IntentTitle("Product Intent") catch {
            _ => abort("Product Intent is a valid IntentTitle")
          }
      }
  }
  let status = match scalars.get("status") {
    Some(s) => ProductIntentStatus::parse(s)
    None => Draft
  }
  let purpose_section = extract_markdown_section(body_lines, [
    "purpose", "why", "overview",
  ])
  let purpose = if !purpose_section.is_empty() {
    purpose_section
  } else {
    match scalars.get("description") {
      Some(d) => d
      None => extract_first_paragraph(body_lines)
    }
  }
  let scope = extract_markdown_section(body_lines, [
    "scope", "what changes", "deliverables",
  ])
  ProductIntentDoc(
    path~,
    product_urn~,
    intent_id~,
    title~,
    status~,
    purpose~,
    scope~,
    raw_text~,
    exact_digest~,
    existing_link~,
  )
}

///|
/// Scans Markdown text for portable `mc-intent:` URIs (for example in
/// `[title](mc-intent:...)` back-links) and returns all valid parsed URIs in
/// order of appearance.
pub fn extract_portable_intent_uris(text : String) -> Array[PortableIntentUri] {
  let out : Array[PortableIntentUri] = []
  let prefix = "mc-intent:"
  let n = text.length()
  let mut i = 0
  while i < n {
    if text[i:].has_prefix(prefix) {
      let start = i
      let mut j = i + prefix.length()
      while j < n {
        let cu = text.code_unit_at(j).to_int()
        if cu == ')' ||
          cu == ']' ||
          cu == '>' ||
          cu == '"' ||
          cu == '\'' ||
          cu == ' ' ||
          cu == '\t' ||
          cu == '\r' ||
          cu == '\n' {
          break
        }
        j += 1
      }
      let candidate = text[start:j].to_owned()
      let parsed : PortableIntentUri? = Some(PortableIntentUri(candidate)) catch {
        _ => None
      }
      if parsed is Some(uri) && !out.contains(uri) {
        out.push(uri)
      }
      i = j
    } else {
      i += 1
    }
  }
  out
}
