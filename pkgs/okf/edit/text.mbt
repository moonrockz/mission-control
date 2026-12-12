///|
/// The result of a text edit: the new text, and whether it differs from the input.
#derive(Eq, Debug)
pub(all) struct EditResult {
  text : String
  changed : Bool
}

///|
fn result_of(before : String, after : String) -> EditResult {
  { text: after, changed: before != after, }
}

///|
/// Raised when an edit cannot apply to a text.
#derive(Eq, Debug)
pub(all) suberror EditError {
  /// The text has an unterminated frontmatter block.
  BrokenFrontmatter
  /// No index entry links to the destination.
  NoEntry(String)
  /// The marker comment is not in the text.
  NoRegion(String)
  /// A raw YAML value whose later lines are not indented, so it would add keys
  /// or close the frontmatter block.
  InvalidValue(String)
  /// A text that must be one line, such as a log message or an index entry
  /// title, has a line break.
  LineBreak(field~ : String, text~ : String)
  /// A text that must not be blank, such as a section name, is blank.
  BlankText(field~ : String, text~ : String)
  /// A Markdown ATX heading level outside `1..=6`.
  InvalidHeadingLevel(Int32)
}

///|
/// Checks that a text has no line break, so that it cannot add lines to a
/// log or an index.
fn check_one_line(field : String, text : String) -> Unit raise EditError {
  if text.contains("\n") || text.contains("\r") {
    raise LineBreak(field~, text~)
  }
}

///|
/// Quotes a value for a YAML frontmatter line when it would change its meaning
/// unquoted: it contains special characters or line breaks, starts like a
/// sequence or mapping entry, has leading or trailing spaces, is empty, or
/// reads as null. Line breaks and tabs are escaped, so the value is kept exactly.
pub fn yaml_scalar(value : String) -> String {
  let special = ":#{}[]&*!|>'\"%@`,"
  let null_like = ["null", "Null", "NULL", "~"]
  let needs = value.length() == 0 ||
    value.has_prefix(" ") ||
    value.has_suffix(" ") ||
    value == "-" ||
    value == "?" ||
    value.has_prefix("- ") ||
    value.has_prefix("? ") ||
    null_like.contains(value) ||
    value
    .iter()
    .any(c => special.contains_char(c) || c == '\n' || c == '\r' || c == '\t')
  if needs {
    "\"" +
    value
    .replace_all(old="\\", new="\\\\")
    .replace_all(old="\"", new="\\\"")
    .replace_all(old="\n", new="\\n")
    .replace_all(old="\r", new="\\r")
    .replace_all(old="\t", new="\\t") +
    "\""
  } else {
    value
  }
}

///|
/// The parts of a text around its frontmatter block.
priv struct Located {
  lines : Array[TextLine]
  /// The index of the opening `---` line, or -1 without a block.
  open : Int32
  /// The index of the closing line.
  close : Int32
  ending : @okf.LineEnding
}

///|
/// A line that an edit keeps or writes.
priv struct TextLine {
  text : String
  /// A last line can have no line ending.
  ending : @okf.LineEnding?
}

///|
fn text_lines(text : String) -> Array[TextLine] {
  @okf.split_lines(text).map(l => { text: l.text, ending: l.ending, })
}

///|
fn locate(text : String) -> Located raise EditError {
  let lines = text_lines(text)
  let ending = @okf.detect_line_ending(text)
  let header = @okf.split_header(text)
  match header.shape {
    NoBlock => { lines, open: -1, close: -1, ending, }
    Unterminated => raise BrokenFrontmatter
    Block(..) => {
      // The closing line is the line before the first body line.
      let close = header.body_line - 2
      { lines, open: 0, close, ending, }
    }
  }
}

///|
fn join_lines(lines : Array[TextLine]) -> String {
  let out = StringBuilder()
  for l in lines {
    out.write_string(l.text)
    match l.ending {
      Some(e) => out.write_string(e.text())
      None => ()
    }
  }
  out.to_string()
}

///|
fn line(text : String, ending : @okf.LineEnding?) -> TextLine {
  { text, ending, }
}

///|
/// The raw block text between the delimiter lines.
fn raw_block(loc : Located) -> String {
  join_lines(loc.lines[loc.open + 1:loc.close].to_owned())
}

///|
/// Normalizes any embedded line breaks inside a raw YAML value to `ending`, and
/// formats `key: value` without a trailing space after `:` when `raw` begins
/// with a line break (block value).
fn format_key_value(
  key : String,
  raw : String,
  ending : @okf.LineEnding,
) -> String {
  let lf = raw.replace_all(old="\r\n", new="\n").replace_all(old="\r", new="\n")
  let normalized = lf.replace_all(old="\n", new=ending.text())
  if lf.has_prefix("\n") {
    "\{key}:\{normalized}"
  } else {
    "\{key}: \{normalized}"
  }
}

///|
/// Sets top-level frontmatter keys to raw YAML values (`Some`) or removes them
/// (`None`). A new key goes after the last non-blank frontmatter line. Every
/// other byte stays the same. Without a block, a new block is added. The key
/// and value types already hold their rules, so only a broken frontmatter
/// block raises.
pub fn set_raw_keys(
  text : String,
  updates : ArrayView[(@okf.FieldKey, RawYaml?)],
) -> EditResult raise EditError {
  let mut current = text
  for update in updates {
    let key = update.0.to_string()
    let value = update.1.map(v => v.to_string())
    let loc = locate(current)
    let lines = loc.lines.copy()
    if loc.open < 0 {
      match value {
        None => ()
        Some(v) => {
          let bom = current.length() > 0 && current[0] == 0xFEFF
          let rest = if bom { current[1:].to_owned() } else { current }
          let prefix = if bom { "\u{FEFF}" } else { "" }
          let e = loc.ending.text()
          let kv = format_key_value(key, v, loc.ending)
          current = "\{prefix}---\{e}\{kv}\{e}---\{e}\{rest}"
        }
      }
      continue
    }
    let entries = @okf.scan_entries(raw_block(loc))
    match (entries.search_by(en => en.key == key), value) {
      (Some(i), Some(v)) => {
        let first = loc.open + 1 + entries[i].first_line
        let last = loc.open + 1 + entries[i].last_line
        let new_line = line(
          format_key_value(key, v, loc.ending),
          lines[last].ending,
        )
        let out = lines[:first].to_owned()
        out.push(new_line)
        for l in lines[last + 1:] {
          out.push(l)
        }
        current = join_lines(out)
      }
      (Some(i), None) => {
        let first = loc.open + 1 + entries[i].first_line
        let last = loc.open + 1 + entries[i].last_line
        let out = lines[:first].to_owned()
        for l in lines[last + 1:] {
          out.push(l)
        }
        current = join_lines(out)
      }
      (None, Some(v)) => {
        let mut at = loc.close
        while at - 1 > loc.open &&
              lines[at - 1].text.trim(chars=" \t").length() == 0 {
          at -= 1
        }
        // The line before the insertion point may lack an ending when the
        // block was empty; a delimiter line always has one.
        let out = lines[:at].to_owned()
        out.push(line(format_key_value(key, v, loc.ending), Some(loc.ending)))
        for l in lines[at:] {
          out.push(l)
        }
        current = join_lines(out)
      }
      (None, None) => ()
    }
  }
  result_of(text, current)
}

///|
/// Sets a top-level frontmatter key to a scalar, quoted when YAML needs it.
pub fn set_key(
  text : String,
  key : @okf.FieldKey,
  value : String,
) -> EditResult raise EditError {
  set_raw_keys(text, [(key, Some(RawYaml::scalar(value)))])
}

///|
/// Sets a top-level frontmatter key to a list of scalars, in flow form.
pub fn set_list_key(
  text : String,
  key : @okf.FieldKey,
  values : ArrayView[String],
) -> EditResult raise EditError {
  set_raw_keys(text, [(key, Some(RawYaml::list(values)))])
}

///|
/// Removes a top-level frontmatter key and its value lines.
pub fn remove_key(
  text : String,
  key : @okf.FieldKey,
) -> EditResult raise EditError {
  set_raw_keys(text, [(key, None)])
}

///|
/// Adds an entry line to the index section with this heading, after its last
/// entry. Without the section, a `# heading` section is added at the end.
pub fn add_index_entry(
  text : String,
  section : SectionName,
  entry : IndexEntryLine,
) -> EditResult raise EditError {
  let entry = entry.to_string()
  let section = section.to_string()
  let loc = locate(text)
  let lines = loc.lines.copy()
  let e = loc.ending.text()
  let body_start = if loc.open < 0 { 0 } else { loc.close + 1 }
  // Find the section heading and the end of the section.
  let mut heading_at = -1
  let mut level = 0
  let mut end = lines.length()
  let mut fence = false
  for i in body_start..<lines.length() {
    let t = lines[i].text.trim_start(chars=" ").to_owned()
    if t.has_prefix("```") || t.has_prefix("~~~") {
      fence = !fence
      continue
    }
    guard !fence else { continue }
    match heading_of(t) {
      Some((lv, h)) =>
        if heading_at < 0 && h == section {
          heading_at = i
          level = lv
        } else if heading_at >= 0 && lv <= level {
          end = i
          break
        }
      None => ()
    }
  }
  if heading_at < 0 {
    let mut base = join_lines(lines)
    if base.length() > 0 && !base.has_suffix("\n") && !base.has_suffix("\r") {
      base = base + e
    }
    let sep = if base.length() == 0 || base.has_suffix(e + e) { "" } else { e }
    return result_of(text, "\{base}\{sep}# \{section}\{e}\{e}\{entry}\{e}")
  }
  let mut last_entry = -1
  for i in (heading_at + 1)..<end {
    if @okf.parse_index_entry(lines[i].text) is Some(_) {
      last_entry = i
    }
  }
  let at = if last_entry >= 0 {
    last_entry + 1
    // After the heading and one blank line, when there is one.
  } else if heading_at + 1 < lines.length() &&
    lines[heading_at + 1].text.trim(chars=" \t").length() == 0 {
    heading_at + 2
  } else {
    heading_at + 1
  }
  let out = lines[:at].to_owned()
  if at > 0 && out[at - 1].ending is None {
    out[at - 1] = { ..out[at - 1], ending: Some(loc.ending), }
  }
  out.push(line(entry, Some(loc.ending)))
  for l in lines[at:] {
    out.push(l)
  }
  result_of(text, join_lines(out))
}

///|
fn heading_of(t : String) -> (Int32, String)? {
  let mut level = 0
  while level < t.length() && t[level] == '#' {
    level += 1
  }
  if level == 0 || level > 6 || (level < t.length() && t[level] != ' ') {
    None
  } else {
    Some(
      (
        level,
        t[level:]
        .trim(chars=" \t")
        .trim_end(chars="#")
        .trim(chars=" \t")
        .to_owned(),
      ),
    )
  }
}

///|
/// Changes the description of the entry that links to `destination`, and
/// keeps its link text. Raises `NoEntry` when no entry links there.
pub fn refresh_index_entry(
  text : String,
  destination : String,
  description : String,
) -> EditResult raise EditError {
  let lines = text_lines(text)
  let out = lines.copy()
  let mut found = false
  for i, l in lines {
    match @okf.parse_index_entry(l.text) {
      Some(entry) if entry.destination == destination => {
        found = true
        let trimmed = l.text.trim_start(chars=" \t").to_owned()
        let indent = l.text[:l.text.length() - trimmed.length()].to_owned()
        let marker = trimmed[0:1].to_owned()
        let tail = IndexEntryLine(entry.text, entry.destination, description~).to_string()[1:].to_owned()
        out[i] = { ..l, text: indent + marker + tail, }
      }
      _ => ()
    }
  }
  if !found {
    raise NoEntry(destination)
  }
  result_of(text, join_lines(out))
}

///|
/// Adds a log entry under the `## date` section. Without the section, it is
/// added in newest-first order. `label` gives the bold first word.
pub fn add_log_entry(
  text : String,
  date : @okf.LogDate,
  message : String,
  label? : String,
) -> EditResult raise EditError {
  check_one_line("message", message)
  match label {
    Some(l) => check_one_line("label", l)
    None => ()
  }
  let loc = locate(text)
  let lines = loc.lines.copy()
  let e = loc.ending.text()
  let entry = match label {
    Some(l) => "* **\{l}**: \{message}"
    None => "* \{message}"
  }
  let body_start = if loc.open < 0 { 0 } else { loc.close + 1 }
  let mut section_at = -1
  let mut insert_section_at = -1
  for i in body_start..<lines.length() {
    let t = lines[i].text
    if t.has_prefix("## ") {
      let d = t[3:].trim(chars=" \t").to_owned()
      if d == date.to_string() {
        section_at = i
        break
      }
      // A dated heading orders by its date; any other heading by its text.
      let older = try @okf.LogDate(d) catch {
        _ => @okf.lexical_compare(d, date.to_string()) < 0
      } noraise {
        other => other < date
      }
      if insert_section_at < 0 && older {
        insert_section_at = i
      }
    }
  }
  if section_at >= 0 {
    // After the last entry of the section, or after the heading.
    let mut at = section_at + 1
    let mut i = section_at + 1
    while i < lines.length() &&
          !lines[i].text.has_prefix("## ") &&
          !lines[i].text.has_prefix("# ") {
      let t = lines[i].text.trim_start(chars=" ")
      if t.has_prefix("* ") || t.has_prefix("- ") {
        at = i + 1
      } else if at == section_at + 1 && t.length() == 0 {
        at = i + 1
      }
      i += 1
    }
    let out = lines[:at].to_owned()
    if at > 0 && out[at - 1].ending is None {
      out[at - 1] = { ..out[at - 1], ending: Some(loc.ending), }
    }
    out.push(line(entry, Some(loc.ending)))
    for l in lines[at:] {
      out.push(l)
    }
    return result_of(text, join_lines(out))
  }
  let block = [
    line("## \{date}", Some(loc.ending)),
    line("", Some(loc.ending)),
    line(entry, Some(loc.ending)),
    line("", Some(loc.ending)),
  ]
  if insert_section_at >= 0 {
    let out = lines[:insert_section_at].to_owned()
    for l in block {
      out.push(l)
    }
    for l in lines[insert_section_at:] {
      out.push(l)
    }
    return result_of(text, join_lines(out))
  }
  // No older section: add at the end.
  let mut base = join_lines(lines)
  if base.length() > 0 && !base.has_suffix("\n") && !base.has_suffix("\r") {
    base = base + e
  }
  let sep = if base.length() == 0 || base.has_suffix(e + e) { "" } else { e }
  result_of(text, "\{base}\{sep}## \{date}\{e}\{e}\{entry}\{e}")
}

///|
/// Updates CommonMark fenced code block state for one line, tracking opening
/// fence character (`` ` `` or `~`) and run length (`>= 3`). Returns the next
/// fence state and whether this line is inside (or delimiting) a fence.
fn update_commonmark_fence(
  fence : (Char, Int32)?,
  raw_line : String,
) -> ((Char, Int32)?, Bool) {
  let chars = raw_line.to_array()
  let n = chars.length()
  let mut indent = 0
  while indent < n && indent < 4 && chars[indent] == ' ' {
    indent += 1
  }
  if indent >= 4 || indent >= n {
    return (fence, fence is Some(_))
  }
  let ch = chars[indent]
  match fence {
    None =>
      if ch == '`' || ch == '~' {
        let mut run = 0
        while indent + run < n && chars[indent + run] == ch {
          run += 1
        }
        if run >= 3 {
          // CommonMark: backtick fence info strings cannot contain backticks.
          if ch == '`' {
            for i in (indent + run)..<n {
              if chars[i] == '`' {
                return (None, false)
              }
            }
          }
          (Some((ch, run)), true)
        } else {
          (None, false)
        }
      } else {
        (None, false)
      }
    Some((open_ch, open_len)) => {
      if ch == open_ch {
        let mut run = 0
        while indent + run < n && chars[indent + run] == open_ch {
          run += 1
        }
        if run >= open_len {
          let mut only_ws = true
          for i in (indent + run)..<n {
            if chars[i] != ' ' && chars[i] != '\t' {
              only_ws = false
              break
            }
          }
          if only_ws {
            return (None, true)
          }
        }
      }
      (fence, true)
    }
  }
}

///|
fn normalize_section_heading_key(title : String) -> String {
  let mut s = title.trim().to_owned().to_lower()
  while s.has_suffix("?") || s.has_suffix(":") {
    s = s[:s.length() - 1].to_owned().trim().to_owned()
  }
  s
}

///|
fn parse_atx_heading_line(raw_line : String) -> (Int32, String)? {
  let chars = raw_line.to_array()
  let n = chars.length()
  let mut indent = 0
  while indent < n && indent < 4 && chars[indent] == ' ' {
    indent += 1
  }
  if indent >= 4 || indent >= n || chars[indent] != '#' {
    return None
  }
  let trimmed = raw_line[indent:].to_owned()
  let mut level = 0
  while level < trimmed.length() && level < 7 && trimmed[level] == '#' {
    level += 1
  }
  if level == 0 ||
    level > 6 ||
    (
      level < trimmed.length() &&
      trimmed[level] != ' ' &&
      trimmed[level] != '\t'
    ) {
    return None
  }
  let mut rest = trimmed[level:].to_owned().trim(chars=" \t").to_owned()
  while rest.has_suffix("#") {
    let without = rest[:rest.length() - 1].to_owned()
    if without.length() == 0 ||
      without[without.length() - 1] == ' ' ||
      without[without.length() - 1] == '\t' ||
      without[without.length() - 1] == '#' {
      rest = without.trim(chars=" \t").to_owned()
    } else {
      break
    }
  }
  Some((level, rest))
}

///|
fn parse_setext_underline(raw_line : String) -> Int32? {
  let chars = raw_line.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n && i < 4 && chars[i] == ' ' {
    i += 1
  }
  if i >= 4 || i >= n {
    return None
  }
  let marker = chars[i]
  if marker != '=' && marker != '-' {
    return None
  }
  let mut count = 0
  while i < n && chars[i] == marker {
    count += 1
    i += 1
  }
  if count == 0 {
    return None
  }
  while i < n {
    if chars[i] != ' ' && chars[i] != '\t' {
      return None
    }
    i += 1
  }
  if marker == '=' {
    Some(1)
  } else {
    Some(2)
  }
}

///|
fn is_setext_paragraph_line(raw_line : String) -> Bool {
  let chars = raw_line.to_array()
  let n = chars.length()
  let mut indent = 0
  while indent < n && indent < 4 && chars[indent] == ' ' {
    indent += 1
  }
  if indent >= 4 || indent >= n {
    return false
  }
  let trimmed = raw_line[indent:].to_owned()
  if trimmed.trim(chars=" \t").is_empty() {
    return false
  }
  if parse_atx_heading_line(raw_line) is Some(_) {
    return false
  }
  let first = chars[indent]
  if first == '>' || first == '`' || first == '~' {
    return false
  }
  if (first == '-' || first == '*' || first == '+') &&
    (indent + 1 == n || chars[indent + 1] == ' ' || chars[indent + 1] == '\t') {
    return false
  }
  if parse_setext_underline(raw_line) is Some(_) {
    return false
  }
  true
}

///|
fn parse_setext_heading_at(
  lines : Array[TextLine],
  idx : Int32,
) -> (Int32, String)? {
  if idx + 1 >= lines.length() {
    return None
  }
  if !is_setext_paragraph_line(lines[idx].text) {
    return None
  }
  match parse_setext_underline(lines[idx + 1].text) {
    Some(lv) => Some((lv, lines[idx].text.trim().to_owned()))
    None => None
  }
}

///|
/// Locates the `[heading_at, section_end)` line span of the first ATX or Setext
/// heading matching `heading` at `level` outside CommonMark fenced code blocks,
/// terminating before the next ATX or Setext heading with `level <= target`.
fn find_section_range(
  lines : Array[TextLine],
  body_start : Int32,
  heading : SectionName,
  level : HeadingLevel,
) -> (Int32, Int32) {
  let target_level = level.value()
  let target_key = normalize_section_heading_key(heading.to_string())
  let mut fence : (Char, Int32)? = None
  let mut heading_at = -1
  let mut section_end = lines.length()
  let mut i = body_start
  while i < lines.length() {
    let (next_fence, in_fence) = update_commonmark_fence(fence, lines[i].text)
    fence = next_fence
    if in_fence {
      i += 1
      continue
    }
    match parse_atx_heading_line(lines[i].text) {
      Some((lv, title)) =>
        if heading_at < 0 {
          if lv == target_level &&
            normalize_section_heading_key(title) == target_key {
            heading_at = i
          }
        } else if lv <= target_level {
          section_end = i
          break
        }
      None =>
        match parse_setext_heading_at(lines, i) {
          Some((lv, title)) => {
            let mut start = i
            while start > body_start &&
                  (heading_at < 0 || start > heading_at + 1) &&
                  is_setext_paragraph_line(lines[start - 1].text) {
              start -= 1
            }
            if heading_at < 0 {
              if lv == target_level &&
                normalize_section_heading_key(title) == target_key {
                heading_at = start
              }
            } else if lv <= target_level {
              section_end = start
              break
            }
            // Advance past the Setext underline so it is not re-inspected.
            i += 2
            continue
          }
          None => ()
        }
    }
    i += 1
  }
  (heading_at, section_end)
}

///|
/// Replaces the body of the first ATX or Setext Markdown heading section
/// matching `heading` at `level` outside CommonMark fenced code blocks, or
/// appends the section at the end of the body when absent. Keeps frontmatter,
/// detected line endings (LF or CRLF), and every byte outside that section
/// unchanged.
pub fn upsert_section(
  text : String,
  heading : SectionName,
  level : HeadingLevel,
  body : String,
) -> EditResult raise EditError {
  let loc = locate(text)
  let lines = loc.lines.copy()
  let body_start = if loc.open < 0 { 0 } else { loc.close + 1 }
  let (heading_at, section_end) = find_section_range(
    lines, body_start, heading, level,
  )
  let normalized_body = body
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
  let trimmed_body = normalized_body.trim(chars="\n").to_owned()
  let body_content_lines : Array[String] = if trimmed_body.trim().is_empty() {
    []
  } else {
    trimmed_body.split("\n").map(v => v.to_owned()).collect()
  }
  let heading_line_text = "\{level.hashes()} \{heading.to_string()}"
  if heading_at >= 0 {
    let out = lines[:heading_at].to_owned()
    let has_following = section_end < lines.length()
    out.push(line(heading_line_text, Some(loc.ending)))
    if !body_content_lines.is_empty() {
      out.push(line("", Some(loc.ending)))
      for bl in body_content_lines {
        out.push(line(bl, Some(loc.ending)))
      }
    }
    if has_following {
      out.push(line("", Some(loc.ending)))
      for l in lines[section_end:] {
        out.push(l)
      }
    }
    return result_of(text, join_lines(out))
  }
  let out = lines.copy()
  if !out.is_empty() {
    let last_idx = out.length() - 1
    if out[last_idx].ending is None {
      out[last_idx] = { ..out[last_idx], ending: Some(loc.ending), }
    }
    if !out[last_idx].text.trim(chars=" \t").is_empty() {
      out.push(line("", Some(loc.ending)))
    }
  }
  out.push(line(heading_line_text, Some(loc.ending)))
  if !body_content_lines.is_empty() {
    out.push(line("", Some(loc.ending)))
    for bl in body_content_lines {
      out.push(line(bl, Some(loc.ending)))
    }
  }
  result_of(text, join_lines(out))
}

///|
/// Removes the first ATX or Setext Markdown heading section matching `heading`
/// at `level` outside CommonMark fenced code blocks, preserving frontmatter,
/// detected line endings (LF or CRLF), and all neighboring ATX and Setext
/// sections. Returns `changed: false` when no matching section exists.
pub fn remove_section(
  text : String,
  heading : SectionName,
  level : HeadingLevel,
) -> EditResult raise EditError {
  let loc = locate(text)
  let lines = loc.lines.copy()
  let body_start = if loc.open < 0 { 0 } else { loc.close + 1 }
  let (heading_at, section_end) = find_section_range(
    lines, body_start, heading, level,
  )
  if heading_at < 0 {
    return result_of(text, text)
  }
  let out = lines[:heading_at].to_owned()
  let has_following = section_end < lines.length()
  if has_following {
    for l in lines[section_end:] {
      out.push(l)
    }
  } else {
    // Trim blank separator lines that only preceded the removed trailing section,
    // without touching frontmatter lines.
    while out.length() > body_start &&
          out[out.length() - 1].text.trim(chars=" \t").is_empty() {
      ignore(out.pop())
    }
  }
  result_of(text, join_lines(out))
}

///|
/// Replaces the content after the marker `<!-- name -->` and keeps the text
/// before it. Raises `NoRegion` when the marker is missing.
pub fn replace_region(
  text : String,
  name : String,
  content : String,
) -> EditResult raise EditError {
  match @okf.find_region(text, name) {
    Some(region) => result_of(text, region.preamble + content)
    None => raise NoRegion(name)
  }
}

///|
pub extend EditResult with Eq::{not_equal, equal}

///|
pub extend EditResult with @debug.Debug::{to_repr}

///|
pub extend EditError with Eq::{not_equal, equal}

///|
pub extend EditError with @debug.Debug::{to_repr}
