// Pure Markdown block, inline, and section parser + HTML renderer for Review
// and Knowledge views (`Structured` section cards and `Preview` prose view).

///|
#derive(Eq, Debug)
priv enum MdInline {
  Plain(String)
  InlineCode(String)
  HtmlTag(raw~ : String, break_space~ : Bool)
  Strong(String)
  Em(String)
  Link(label~ : String, href~ : String)
  InternalLink(label~ : String, href~ : String)
  LocalImage(label~ : String, href~ : String)
}

///|

///|
/// Parsed checklist task metadata extracted from a source `- [x]` / `- [ ]`
/// line, matching server-side OpenSpec task extraction.
#derive(Eq, Debug)
pub struct ParsedChecklistTask {
  priv completed : Bool
  priv code : String
  priv label : String
}

///|
pub extend ParsedChecklistTask with Eq::{equal, not_equal}

///|
pub extend ParsedChecklistTask with @debug.Debug::{to_repr}

///|
pub fn ParsedChecklistTask::completed(self : ParsedChecklistTask) -> Bool {
  self.completed
}

///|
pub fn ParsedChecklistTask::code(self : ParsedChecklistTask) -> String {
  self.code
}

///|
pub fn ParsedChecklistTask::label(self : ParsedChecklistTask) -> String {
  self.label
}

///|
#derive(Eq, Debug)
priv enum MdBlock {
  Heading(level~ : Int32, text~ : String)
  Paragraph(Array[MdInline])
  BulletList(
    Array[Array[MdInline]],
    checklist_tasks~ : Array[ParsedChecklistTask],
  )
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
/// The lines of a Markdown block: the indices of its first and its last line
/// in the lines that the parser read.
#derive(Eq, Debug)
pub(all) struct MdLineSpan {
  first : Int32
  last : Int32
}

///|
pub extend MdLineSpan with Eq::{equal, not_equal}

///|
pub extend MdLineSpan with @debug.Debug::{to_repr}

///|
/// Whether the line with the index `line` is in this span.
pub fn MdLineSpan::holds(self : MdLineSpan, line : Int32) -> Bool {
  self.first <= line && line <= self.last
}

///|
/// A block of the Markdown parser with its lines.
#derive(Eq, Debug)
priv struct SpannedBlock {
  block : MdBlock
  span : MdLineSpan
}

///|
/// A parsed semantic Markdown section card, either split from lines or derived
/// from a resource view outline part / overview run.
#derive(Eq, Debug)
pub struct MdSection {
  priv index : SectionIndex
  priv card_id : String?
  priv title : String
  /// The 0-based line of the heading, or `None` for an `Overview` card.
  priv title_line : Int32?
  priv tags : ReadOnlyArray[String]
  priv blocks : Array[SpannedBlock]
}

///|
pub extend MdSection with Eq::{equal, not_equal}

///|
pub extend MdSection with @debug.Debug::{to_repr}

///|
/// Returns the zero-based index of this section in the document.
pub fn MdSection::index(self : MdSection) -> SectionIndex {
  self.index
}

///|
/// Returns a copy of this section with its `SectionIndex` set to `index` so
/// view-derived cards align with `DocumentReading` estimates and narration.
pub fn MdSection::with_index(
  self : MdSection,
  index : SectionIndex,
) -> MdSection {
  { ..self, index, }
}

///|
/// Returns the card identifier (`part-<key>` or `overview-<n>`) when this
/// section was built from a resource view.
pub fn MdSection::card_id(self : MdSection) -> String? {
  self.card_id
}

///|
/// Returns the deduplicated type tags rendered on this section card.
pub fn MdSection::tags(self : MdSection) -> ReadOnlyArray[String] {
  self.tags
}

///|
/// Returns the source line span of each rendered block inside this section.
pub fn MdSection::block_spans(self : MdSection) -> ReadOnlyArray[MdLineSpan] {
  ReadOnlyArray::from_array(self.blocks.map(b => b.span))
}

///|
/// Returns the heading text of this Markdown section.
pub fn MdSection::title(self : MdSection) -> String {
  self.title
}

///|
/// Returns the zero-based line index of the `##` heading line, or `None` for
/// the implicit leading overview section.
pub fn MdSection::title_line(self : MdSection) -> Int32? {
  self.title_line
}

///|
/// Returns the number of top-level blocks inside this section.
pub fn MdSection::block_count(self : MdSection) -> Int32 {
  self.blocks.length()
}

///|
/// Returns the inclusive zero-based source line span covered by this section
/// (including its `##` heading line when present), or `None` when empty.
pub fn MdSection::line_span(self : MdSection) -> MdLineSpan? {
  let mut first : Int32? = self.title_line
  let mut last : Int32? = self.title_line
  for spanned in self.blocks {
    first = match first {
      Some(f) =>
        if spanned.span.first < f {
          Some(spanned.span.first)
        } else {
          Some(f)
        }
      None => Some(spanned.span.first)
    }
    last = match last {
      Some(l) =>
        if spanned.span.last > l {
          Some(spanned.span.last)
        } else {
          Some(l)
        }
      None => Some(spanned.span.last)
    }
  }
  match (first, last) {
    (Some(f), Some(l)) => Some({ first: f, last: l, })
    _ => None
  }
}

///|
/// Normalizes a requirement or task title identically to server-side OpenSpec
/// extraction (`sanitize_title_text`).
fn sanitize_extracted_title(raw : String, fallback : String) -> String {
  let buf = StringBuilder()
  let mut count = 0
  for c in raw.trim() {
    let code = c.to_int()
    if code >= 0x20 && code != 0x7f && count < 180 {
      buf.write_char(c)
      count = count + 1
    }
  }
  let candidate = buf.to_string().trim().to_owned()
  if candidate.is_empty() {
    fallback
  } else {
    candidate
  }
}

///|
fn is_checklist_task_code(token : String) -> Bool {
  if token.is_empty() {
    return false
  }
  let mut has_digit = false
  for c in token {
    if c is ('0'..<='9') {
      has_digit = true
    } else if c != '.' {
      return false
    }
  }
  has_digit
}

///|
fn parse_raw_checklist_task(trimmed : String) -> ParsedChecklistTask? {
  let (completed, rest) : (Bool, String) = if trimmed.strip_prefix("- [x] ")
    is Some(r) {
    (true, r.trim().to_owned())
  } else if trimmed.strip_prefix("- [X] ") is Some(r) {
    (true, r.trim().to_owned())
  } else if trimmed.strip_prefix("- [ ] ") is Some(r) {
    (false, r.trim().to_owned())
  } else {
    return None
  }
  guard !rest.is_empty() else { return None }
  let (code, label_text) = match rest.split_once(" ") {
    Some((first, tail)) => {
      let tok = first.to_owned()
      if is_checklist_task_code(tok) {
        (tok, tail.trim().to_owned())
      } else {
        ("", rest)
      }
    }
    None => ("", rest)
  }
  Some({ completed, code, label: sanitize_extracted_title(label_text, "Task"), })
}

///|
/// Returns the sanitized titles of visible `### Requirement:` headings inside
/// this parsed section in exact source order.
pub fn MdSection::requirement_titles(self : MdSection) -> ReadOnlyArray[String] {
  let titles : Array[String] = []
  for spanned in self.blocks {
    match spanned.block {
      Heading(level=3, text~) =>
        if text.trim().to_owned().strip_prefix("Requirement:") is Some(rest) {
          titles.push(sanitize_extracted_title(rest.to_owned(), "Requirement"))
        }
      _ => ()
    }
  }
  ReadOnlyArray::from_array(titles)
}

///|
/// Counts visible `### Requirement:` headings inside this parsed section so
/// repeated delta headings (`## ADDED Requirements`) receive only their own
/// requirements in exact source order.
pub fn MdSection::requirement_count(self : MdSection) -> Int32 {
  self.requirement_titles().length()
}

///|
/// Returns parsed checklist tasks (`- [x] ...`, `- [X] ...`, `- [ ] ...`) in
/// this section in exact source order, matching server task extraction.
pub fn MdSection::checklist_tasks(
  self : MdSection,
) -> ReadOnlyArray[ParsedChecklistTask] {
  let out : Array[ParsedChecklistTask] = []
  for spanned in self.blocks {
    match spanned.block {
      BulletList(_, checklist_tasks~) =>
        for task in checklist_tasks {
          out.push(task)
        }
      _ => ()
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Counts parsed checklist items (`- [x] ...`, `- [X] ...`, `- [ ] ...`) in
/// this section using source-level dash-checkbox lines after frontmatter,
/// fenced code, and HTML comment filtering, matching server task extraction.
pub fn MdSection::checklist_item_count(self : MdSection) -> Int32 {
  self.checklist_tasks().length()
}

///|
/// Precomputes in O(N) the start index of the next exact-length backtick run
/// for every maximal backtick run in `chars`.
fn precompute_next_backtick_run(chars : Array[Char]) -> Map[Int32, Int32] {
  let next_run : Map[Int32, Int32] = Map([])
  let prev_by_len : Map[Int32, Int32] = Map([])
  let n = chars.length()
  let mut k = 0
  while k < n {
    if chars[k] == '`' {
      let run_start = k
      while k < n && chars[k] == '`' {
        k = k + 1
      }
      let run_len = k - run_start
      if prev_by_len.get(run_len) is Some(prev_start) {
        next_run[prev_start] = run_start
      }
      prev_by_len[run_len] = run_start
    } else {
      k = k + 1
    }
  }
  next_run
}

///|
/// Precomputes in O(N), ignoring any index marked in `protected_char`:
/// - `bracket_close[k]`: matching unprotected `']'` index for `'['` at `k`
///   (with balanced nesting so labels like `![diagram [v2]](img.png)` match),
///   or `-1`.
/// - `paren_close[k]`: matching unprotected `')'` index for `'('` at `k`
///   (with balanced nesting), or `-1`.
fn precompute_link_tables(
  chars : Array[Char],
  protected_char : Array[Bool],
) -> (Array[Int32], Array[Int32]) {
  let n = chars.length()
  let bracket_close : Array[Int32] = Array::make(n, -1)
  let bstack : Array[Int32] = []
  let paren_close : Array[Int32] = Array::make(n, -1)
  let pstack : Array[Int32] = []
  for k = 0; k < n; k = k + 1 {
    if !protected_char[k] {
      let ch = chars[k]
      if ch == '[' {
        bstack.push(k)
      } else if ch == ']' {
        if bstack.pop() is Some(open_idx) {
          bracket_close[open_idx] = k
        }
      } else if ch == '(' {
        pstack.push(k)
      } else if ch == ')' {
        if pstack.pop() is Some(open_idx) {
          paren_close[open_idx] = k
        }
      }
    }
  }
  (bracket_close, paren_close)
}

///|
/// Precomputes in O(N) the next `'>'`, `'"'`, and `'\''` positions at or after
/// every index, or `-1` when absent.
fn precompute_html_tables(
  chars : Array[Char],
) -> (Array[Int32], Array[Int32], Array[Int32]) {
  let n = chars.length()
  let next_gt : Array[Int32] = Array::make(n, -1)
  let next_dq : Array[Int32] = Array::make(n, -1)
  let next_sq : Array[Int32] = Array::make(n, -1)
  let mut last_gt = -1
  let mut last_dq = -1
  let mut last_sq = -1
  for k = n - 1; k >= 0; k = k - 1 {
    let ch = chars[k]
    if ch == '>' {
      last_gt = k
    } else if ch == '"' {
      last_dq = k
    } else if ch == '\'' {
      last_sq = k
    }
    next_gt[k] = last_gt
    next_dq[k] = last_dq
    next_sq[k] = last_sq
  }
  (next_gt, next_dq, next_sq)
}

///|
/// Scans a valid HTML open/close/void tag starting at `start` (`chars[start] == '<'`)
/// bounded by exclusive `limit` using precomputed quote/gt jump tables. Returns:
/// - `Ok((gt_index, is_break_tag))` when matched,
/// - `Err(fail_until)` where `start <= fail_until < limit` indicates no `<`
///   up to `fail_until` (inclusive) can match because of a missing closing quote or `>`.
fn scan_html_tag(
  chars : Array[Char],
  start : Int32,
  limit : Int32,
  next_gt : Array[Int32],
  next_dq : Array[Int32],
  next_sq : Array[Int32],
) -> Result[(Int32, Bool), Int32] {
  let n = if limit < chars.length() { limit } else { chars.length() }
  guard start + 1 < n && chars[start] == '<' else { return Err(start) }
  let next_ch = chars[start + 1]
  let name_start = if next_ch == '/' { start + 2 } else { start + 1 }
  guard name_start < n && is_ascii_alpha(chars[name_start]) else {
    return Err(start)
  }
  let mut name_end = name_start
  while name_end < n &&
        (is_ascii_alnum(chars[name_end]) || chars[name_end] == '-') {
    name_end = name_end + 1
  }
  guard name_end < n &&
    (
      chars[name_end] == '>' ||
      chars[name_end] == '/' ||
      chars[name_end] == ' ' ||
      chars[name_end] == '\t' ||
      chars[name_end] == '\n'
    ) else {
    return Err(start)
  }
  if next_gt[name_end] < 0 || next_gt[name_end] >= n {
    return Err(n - 1)
  }
  let mut j = name_end
  while j < n {
    let ch = chars[j]
    if ch == '>' {
      let tag_buf = StringBuilder()
      for k = name_start; k < name_end; k = k + 1 {
        tag_buf.write_char(chars[k])
      }
      let tag_name = tag_buf.to_string().to_lower()
      let is_break = tag_name == "br" ||
        tag_name == "hr" ||
        tag_name == "p" ||
        tag_name == "div"
      return Ok((j, is_break))
    } else if ch == '"' {
      if j + 1 >= n || next_dq[j + 1] < 0 || next_dq[j + 1] >= n {
        return Err(j)
      }
      j = next_dq[j + 1] + 1
    } else if ch == '\'' {
      if j + 1 >= n || next_sq[j + 1] < 0 || next_sq[j + 1] >= n {
        return Err(j)
      }
      j = next_sq[j + 1] + 1
    } else {
      j = j + 1
    }
  }
  Err(n - 1)
}

///|
/// Classifies a link destination slice `chars[start..end)` in O(1) after
/// trimming leading/trailing ASCII whitespace without allocating intermediate
/// strings.
priv enum HrefSafety {
  SafeHttpHref
  SafeInternalHref
  UnsafeHref
}

///|
fn is_ascii_ws(ch : Char) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
}

///|
fn slice_has_prefix(
  chars : Array[Char],
  lo : Int32,
  hi : Int32,
  prefix : String,
) -> Bool {
  let pchars = prefix.to_array()
  if hi - lo < pchars.length() {
    return false
  }
  for k = 0; k < pchars.length(); k = k + 1 {
    if chars[lo + k] != pchars[k] {
      return false
    }
  }
  true
}

///|
fn classify_href_slice(
  chars : Array[Char],
  start : Int32,
  end : Int32,
  next_colon : Array[Int32],
) -> (HrefSafety, Int32, Int32) {
  let mut lo = start
  let mut hi = end
  while lo < hi && is_ascii_ws(chars[lo]) {
    lo = lo + 1
  }
  while hi > lo && is_ascii_ws(chars[hi - 1]) {
    hi = hi - 1
  }
  if lo >= hi {
    return (UnsafeHref, lo, hi)
  }
  if slice_has_prefix(chars, lo, hi, "https://") ||
    slice_has_prefix(chars, lo, hi, "http://") {
    return (SafeHttpHref, lo, hi)
  }
  let c = next_colon[lo]
  if c < 0 || c >= hi {
    (SafeInternalHref, lo, hi)
  } else {
    (UnsafeHref, lo, hi)
  }
}

///|
fn parse_md_inlines(text : String) -> Array[MdInline] {
  let out : Array[MdInline] = []
  let chars = text.to_array()
  let n = chars.length()
  if n == 0 {
    return out
  }
  let plain = StringBuilder()
  fn flush_plain() {
    let s = plain.to_string()
    if !s.is_empty() {
      out.push(Plain(s))
      plain.reset()
    }
  }
  let next_tick_run = precompute_next_backtick_run(chars)
  let (next_gt, next_dq, next_sq) = precompute_html_tables(chars)
  // Pass 1: Mark matched inline code spans and matched HTML tags in one O(N)
  // pass so neither link brackets (e.g. ``[the `array[i](x)` example](url)``)
  // nor emphasis delimiters inside code/HTML attributes are ever split.
  let protected_char : Array[Bool] = Array::make(n, false)
  let mut pre_tag_fail_until = -1
  let mut p = 0
  while p < n {
    if chars[p] == '`' {
      let mut ticks = 0
      while p + ticks < n && chars[p + ticks] == '`' {
        ticks = ticks + 1
      }
      match next_tick_run.get(p) {
        Some(close) if close > p + ticks => {
          for k = p; k < close + ticks; k = k + 1 {
            protected_char[k] = true
          }
          p = close + ticks
          continue
        }
        _ => {
          p = p + ticks
          continue
        }
      }
    }
    if chars[p] == '<' && p > pre_tag_fail_until {
      match scan_html_tag(chars, p, n, next_gt, next_dq, next_sq) {
        Ok((gt, _)) => {
          for k = p; k <= gt; k = k + 1 {
            protected_char[k] = true
          }
          p = gt + 1
          continue
        }
        Err(until) =>
          if until > pre_tag_fail_until {
            pre_tag_fail_until = until
          }
      }
    }
    p = p + 1
  }
  // Pass 2: Precompute unprotected balanced link tables and next `:` in O(N).
  let (bracket_close, paren_close) = precompute_link_tables(
    chars, protected_char,
  )
  let next_colon : Array[Int32] = Array::make(n, -1)
  let mut last_col = -1
  for k = n - 1; k >= 0; k = k - 1 {
    if chars[k] == ':' {
      last_col = k
    }
    next_colon[k] = last_col
  }
  // Pass 3: Protect matched links and link destinations from emphasis pairing
  // using an O(1)-per-range difference array and a single O(N) sweep so even
  // deeply nested rejected destinations scale strictly linearly.
  let emph_diff : Array[Int32] = Array::make(n + 1, 0)
  let mut lp = 0
  while lp < n {
    if !protected_char[lp] && chars[lp] == '[' && lp + 1 < n {
      let close_b = bracket_close[lp]
      if close_b > lp + 1 &&
        close_b + 1 < n &&
        !protected_char[close_b + 1] &&
        chars[close_b + 1] == '(' {
        let close_p = paren_close[close_b + 1]
        if close_p > close_b + 2 {
          let (safety, _, _) = classify_href_slice(
            chars,
            close_b + 2,
            close_p,
            next_colon,
          )
          match safety {
            SafeHttpHref | SafeInternalHref => {
              emph_diff[lp] = emph_diff[lp] + 1
              emph_diff[close_p + 1] = emph_diff[close_p + 1] - 1
              lp = close_p + 1
              continue
            }
            UnsafeHref => {
              emph_diff[close_b] = emph_diff[close_b] + 1
              emph_diff[close_p + 1] = emph_diff[close_p + 1] - 1
            }
          }
        }
      }
    }
    lp = lp + 1
  }
  let emph_protected : Array[Bool] = Array::make(n, false)
  let mut active_emph_depth = 0
  for k = 0; k < n; k = k + 1 {
    active_emph_depth = active_emph_depth + emph_diff[k]
    emph_protected[k] = protected_char[k] || active_emph_depth > 0
  }
  // Pass 4: Precompute next unprotected `**` and `*` in O(N).
  let next_dstar : Array[Int32] = Array::make(n, -1)
  let next_star : Array[Int32] = Array::make(n, -1)
  let mut last_ds = -1
  let mut last_s = -1
  for k = n - 1; k >= 0; k = k - 1 {
    if k + 1 < n &&
      !emph_protected[k] &&
      !emph_protected[k + 1] &&
      chars[k] == '*' &&
      chars[k + 1] == '*' {
      last_ds = k
    }
    if !emph_protected[k] && chars[k] == '*' {
      last_s = k
    }
    next_dstar[k] = last_ds
    next_star[k] = last_s
  }
  let mut tag_fail_until = -1
  let mut i = 0
  while i < n {
    let ch = chars[i]
    // 1. Inline code spans (matched multi-backtick runs, O(1) lookup).
    if ch == '`' {
      let mut ticks = 0
      while i + ticks < n && chars[i + ticks] == '`' {
        ticks = ticks + 1
      }
      match next_tick_run.get(i) {
        Some(close) if close > i + ticks => {
          flush_plain()
          let code_buf = StringBuilder()
          for k = i + ticks; k < close; k = k + 1 {
            code_buf.write_char(chars[k])
          }
          let raw_code = code_buf.to_string()
          // CommonMark: strip one matching leading+trailing space if non-blank.
          let code = if raw_code.length() >= 2 &&
            raw_code.has_prefix(" ") &&
            raw_code.has_suffix(" ") &&
            !raw_code.trim().is_empty() {
            raw_code[1:raw_code.length() - 1].to_owned()
          } else {
            raw_code
          }
          out.push(InlineCode(code))
          i = close + ticks
          continue
        }
        _ => {
          for _k = 0; _k < ticks; _k = _k + 1 {
            plain.write_char('`')
          }
          i = i + ticks
          continue
        }
      }
    }
    // 2. HTML tags before Markdown emphasis so quoted attributes like
    // `<span title="**note**">` are never split by emphasis scanners.
    if ch == '<' && i > tag_fail_until {
      match scan_html_tag(chars, i, n, next_gt, next_dq, next_sq) {
        Ok((gt, break_space)) => {
          flush_plain()
          let raw_buf = StringBuilder()
          for k = i; k <= gt; k = k + 1 {
            raw_buf.write_char(chars[k])
          }
          out.push(HtmlTag(raw=raw_buf.to_string(), break_space~))
          i = gt + 1
          continue
        }
        Err(until) => if until > tag_fail_until { tag_fail_until = until }
      }
    }
    // 3. Strong emphasis `**...**` (O(1) lookup, ignoring protected spans on both openers and closers).
    if ch == '*' &&
      i + 2 < n &&
      chars[i + 1] == '*' &&
      !emph_protected[i] &&
      !emph_protected[i + 1] {
      let j = next_dstar[i + 2]
      if j > i + 2 {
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
    // 4. Emphasis `*...*` (O(1) lookup, ignoring protected spans on both openers and closers).
    if ch == '*' &&
      i + 1 < n &&
      chars[i + 1] != ' ' &&
      chars[i + 1] != '*' &&
      !emph_protected[i] {
      let j = next_star[i + 1]
      if j > i + 1 && chars[j - 1] != ' ' {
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
    // 5. Links `[label](href)` with balanced brackets and parentheses. Classify
    // href before copying; each `[` has a unique balanced `bracket_close[i]`.
    let image = ch == '!' && i + 1 < n && chars[i + 1] == '['
    if (ch == '[' || image) && i + 1 < n {
      let start = i
      if image {
        i += 1
      }
      let close_b = bracket_close[i]
      if (close_b > i + 1 || (image && close_b == i + 1)) &&
        close_b + 1 < n &&
        !protected_char[close_b + 1] &&
        chars[close_b + 1] == '(' {
        let close_p = paren_close[close_b + 1]
        if close_p > close_b + 2 {
          let (safety, lo, hi) = classify_href_slice(
            chars,
            close_b + 2,
            close_p,
            next_colon,
          )
          match safety {
            SafeHttpHref => {
              let label_buf = StringBuilder()
              for k = i + 1; k < close_b; k = k + 1 {
                label_buf.write_char(chars[k])
              }
              let href_buf = StringBuilder()
              for k = lo; k < hi; k = k + 1 {
                href_buf.write_char(chars[k])
              }
              flush_plain()
              out.push(
                Link(label=label_buf.to_string(), href=href_buf.to_string()),
              )
              i = close_p + 1
              continue
            }
            SafeInternalHref => {
              let label_buf = StringBuilder()
              for k = i + 1; k < close_b; k = k + 1 {
                label_buf.write_char(chars[k])
              }
              let href_buf = StringBuilder()
              for k = lo; k < hi; k = k + 1 {
                href_buf.write_char(chars[k])
              }
              flush_plain()
              out.push(
                if image {
                  LocalImage(
                    label=label_buf.to_string(),
                    href=href_buf.to_string(),
                  )
                } else {
                  InternalLink(
                    label=label_buf.to_string(),
                    href=href_buf.to_string(),
                  )
                },
              )
              i = close_p + 1
              continue
            }
            UnsafeHref => ()
          }
        }
      }
      i = start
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
  guard rest.has_prefix(" ") || rest.has_prefix("\t") else { return None }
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
/// Splits a Markdown table row into cells on unescaped `|` separators outside
/// matched inline code spans, unescaping `\|` into a literal `|` inside cells.
fn parse_table_cells(trimmed : String) -> Array[Array[MdInline]] {
  let chars = trimmed.to_array()
  let n = chars.length()
  if n == 0 {
    return []
  }
  let mut lo = 0
  let mut hi = n
  if lo < hi && chars[lo] == '|' {
    lo = lo + 1
  }
  if hi > lo && chars[hi - 1] == '|' {
    // Strip a trailing `|` only when it is not escaped by an odd run of `\`.
    let mut backslashes = 0
    let mut b = hi - 2
    while b >= lo && chars[b] == '\\' {
      backslashes = backslashes + 1
      b = b - 1
    }
    if backslashes % 2 == 0 {
      hi = hi - 1
    }
  }
  let next_tick_run = precompute_next_backtick_run(chars)
  let cells : Array[Array[MdInline]] = []
  let cell = StringBuilder()
  let mut k = lo
  while k < hi {
    let ch = chars[k]
    if ch == '`' {
      let mut ticks = 0
      while k + ticks < hi && chars[k + ticks] == '`' {
        ticks = ticks + 1
      }
      match next_tick_run.get(k) {
        Some(close) if close + ticks <= hi && close > k + ticks => {
          for p = k; p < close + ticks; p = p + 1 {
            cell.write_char(chars[p])
          }
          k = close + ticks
          continue
        }
        _ => {
          for _p = 0; _p < ticks; _p = _p + 1 {
            cell.write_char('`')
          }
          k = k + ticks
          continue
        }
      }
    }
    if ch == '\\' {
      let mut bs = 0
      while k + bs < hi && chars[k + bs] == '\\' {
        bs = bs + 1
      }
      if k + bs < hi && chars[k + bs] == '|' {
        for _p = 0; _p < bs / 2; _p = _p + 1 {
          cell.write_char('\\')
        }
        if bs % 2 == 1 {
          cell.write_char('|')
          k = k + bs + 1
        } else {
          k = k + bs
        }
        continue
      }
      for _p = 0; _p < bs; _p = _p + 1 {
        cell.write_char('\\')
      }
      k = k + bs
      continue
    }
    if ch == '|' {
      cells.push(parse_md_inlines(cell.to_string().trim().to_owned()))
      cell.reset()
      k = k + 1
      continue
    }
    cell.write_char(ch)
    k = k + 1
  }
  cells.push(parse_md_inlines(cell.to_string().trim().to_owned()))
  cells
}

///|
fn is_thematic_break(trimmed : String) -> Bool {
  trimmed == "---" || trimmed == "***" || trimmed == "___"
}

///|
/// Returns the closing line index of a leading YAML frontmatter mapping
/// (`--- ... ---` or `--- ... ...`) validated with `@mdc.Frontmatter`, or `None`
/// when the document does not start with valid YAML frontmatter.
fn frontmatter_end_index(lines : ReadOnlyArray[String]) -> Int32? {
  guard lines.length() >= 2 else { return None }
  let first_raw = match lines[0].strip_prefix("\u{FEFF}") {
    Some(rest) => rest.to_owned()
    None => lines[0]
  }
  guard first_raw.trim_end(chars=" \t") == "---" else { return None }
  for i = 1; i < lines.length(); i = i + 1 {
    let delimiter = lines[i].trim_end(chars=" \t")
    if delimiter == "---" || delimiter == "..." {
      let payload_lines : Array[String] = []
      for k = 1; k < i; k = k + 1 {
        payload_lines.push(lines[k])
      }
      let payload = payload_lines.join("\n")
      let is_valid = try {
        let _ = @mdc.Frontmatter::Frontmatter(payload)
        true
      } catch {
        _ => false
      }
      return if is_valid { Some(i) } else { None }
    }
  }
  None
}

///|
/// Returns the 1-based file line of the first Markdown body line after any
/// leading YAML frontmatter mapping (matching `@mdc.Document::body_line()`).
pub fn frontmatter_body_line(lines : ReadOnlyArray[String]) -> Int32 {
  match frontmatter_end_index(lines) {
    Some(end_idx) => end_idx + 2
    None => 1
  }
}

///|
/// Returns the 1-based file line of the first body line after any closed
/// leading `--- ... ---` / `--- ... ...` header block regardless of YAML
/// validity (matching OKF `split_header().body_line`).
pub fn closed_header_body_line(lines : ReadOnlyArray[String]) -> Int32 {
  guard lines.length() >= 2 else { return 1 }
  let first_raw = match lines[0].strip_prefix("\u{FEFF}") {
    Some(rest) => rest.to_owned()
    None => lines[0]
  }
  guard first_raw.trim_end(chars=" \t") == "---" else { return 1 }
  for i = 1; i < lines.length(); i = i + 1 {
    let delimiter = lines[i].trim_end(chars=" \t")
    if delimiter == "---" || delimiter == "..." {
      return i + 2
    }
  }
  1
}

///|
/// Parses a fenced code block opening delimiter (3+ backticks or 3+ tildes),
/// returning `(fence_char, fence_len, info_string)`.
fn parse_fence_open(trimmed : String) -> (Char, Int32, String)? {
  let chars = trimmed.to_array()
  guard chars.length() >= 3 else { return None }
  let ch = chars[0]
  guard ch == '`' || ch == '~' else { return None }
  let mut count = 0
  while count < chars.length() && chars[count] == ch {
    count = count + 1
  }
  guard count >= 3 else { return None }
  let info = trimmed[count:].trim().to_owned()
  if ch == '`' && info.contains("`") {
    return None
  }
  Some((ch, count, info))
}

///|
/// Returns `true` when `trimmed` closes a fence opened with `(fence_char, fence_len)`.
fn is_fence_close(
  trimmed : String,
  fence_char : Char,
  fence_len : Int32,
) -> Bool {
  let chars = trimmed.to_array()
  guard chars.length() >= fence_len else { return false }
  let mut count = 0
  while count < chars.length() && chars[count] == fence_char {
    count = count + 1
  }
  guard count >= fence_len else { return false }
  for k = count; k < chars.length(); k = k + 1 {
    if chars[k] != ' ' && chars[k] != '\t' {
      return false
    }
  }
  true
}

///|
/// Strips at most `max_depth` leading blockquote `>` markers (or all leading
/// `>` markers when `max_depth < 0`) plus one optional space after each `>`,
/// requiring fewer than 4 leading columns before each `>` per CommonMark §5.1
/// so 4-space indented code lines like `    > <!--` are never mistaken for
/// block quotes.
fn strip_at_most_quote_markers(
  s : String,
  max_depth : Int32,
) -> (Int32, String) {
  let cs = s.to_array()
  let len = cs.length()
  let mut k = 0
  let mut depth = 0
  while k < len && (max_depth < 0 || depth < max_depth) {
    let mut probe = k
    let mut col = 0
    while probe < len && col < 4 {
      if cs[probe] == ' ' {
        col = col + 1
        probe = probe + 1
      } else if cs[probe] == '\t' {
        col = col + (4 - col % 4)
        probe = probe + 1
      } else {
        break
      }
    }
    if col < 4 && probe < len && cs[probe] == '>' {
      depth = depth + 1
      k = probe + 1
      if k < len && cs[k] == ' ' {
        k = k + 1
      }
    } else {
      break
    }
  }
  let out = StringBuilder()
  for p = k; p < len; p = p + 1 {
    out.write_char(cs[p])
  }
  (depth, out.to_string())
}

///|
fn strip_leading_quote_markers(s : String) -> (Int32, String) {
  strip_at_most_quote_markers(s, -1)
}

///|
/// Strips complete single-line `<!-- ... -->` HTML comments outside matched
/// inline backtick code spans in strictly O(L) time.
fn strip_single_line_comments_outside_code(raw : String) -> String {
  let cs = raw.to_array()
  let len = cs.length()
  let next_tick = precompute_next_backtick_run(cs)
  let out = StringBuilder()
  let mut k = 0
  let mut no_more_close = false
  while k < len {
    if cs[k] == '`' {
      let mut ticks = 0
      while k + ticks < len && cs[k + ticks] == '`' {
        ticks = ticks + 1
      }
      match next_tick.get(k) {
        Some(close) => {
          for p = k; p < close + ticks; p = p + 1 {
            out.write_char(cs[p])
          }
          k = close + ticks
          continue
        }
        None => {
          for p = k; p < k + ticks; p = p + 1 {
            out.write_char(cs[p])
          }
          k = k + ticks
          continue
        }
      }
    }
    if !no_more_close &&
      k + 3 < len &&
      cs[k] == '<' &&
      cs[k + 1] == '!' &&
      cs[k + 2] == '-' &&
      cs[k + 3] == '-' {
      let mut close = -1
      let mut j = k + 4
      while j + 2 < len {
        if cs[j] == '-' && cs[j + 1] == '-' && cs[j + 2] == '>' {
          close = j
          break
        }
        j = j + 1
      }
      if close >= 0 {
        k = close + 3
        continue
      } else {
        no_more_close = true
      }
    }
    out.write_char(cs[k])
    k = k + 1
  }
  out.to_string()
}

///|
/// Counts leading indentation columns (4-column tab stops) and returns
/// `(columns, first_non_ws_index)`.
fn leading_indent_columns(cs : Array[Char]) -> (Int32, Int32) {
  let len = cs.length()
  let mut col = 0
  let mut idx = 0
  while idx < len {
    if cs[idx] == ' ' {
      col = col + 1
      idx = idx + 1
    } else if cs[idx] == '\t' {
      col = col + (4 - col % 4)
      idx = idx + 1
    } else {
      break
    }
  }
  (col, idx)
}

///|
/// Strips at most `max_cols` leading columns of indentation (tab stops every 4
/// columns), preserving any remainder of a split tab as spaces.
fn strip_up_to_columns(raw : String, max_cols : Int32) -> String {
  if max_cols <= 0 {
    return raw
  }
  let cs = raw.to_array()
  let len = cs.length()
  let mut col = 0
  let mut idx = 0
  while idx < len && col < max_cols {
    if cs[idx] == ' ' {
      col = col + 1
      idx = idx + 1
    } else if cs[idx] == '\t' {
      col = col + (4 - col % 4)
      idx = idx + 1
    } else {
      break
    }
  }
  let out = StringBuilder()
  for _s = max_cols; _s < col; _s = _s + 1 {
    out.write_char(' ')
  }
  for k = idx; k < len; k = k + 1 {
    out.write_char(cs[k])
  }
  out.to_string()
}

///|
/// Returns `Some(rest)` when `raw` is a non-blank indented code line reaching
/// at least `min_cols` leading columns, stripping `min_cols` columns.
fn strip_indented_code_columns(raw : String, min_cols : Int32) -> String? {
  let cs = raw.to_array()
  let len = cs.length()
  let mut col = 0
  let mut idx = 0
  while idx < len && col < min_cols {
    if cs[idx] == ' ' {
      col = col + 1
      idx = idx + 1
    } else if cs[idx] == '\t' {
      col = col + (4 - col % 4)
      idx = idx + 1
    } else {
      return None
    }
  }
  guard col >= min_cols else { return None }
  let rest = StringBuilder()
  for _s = min_cols; _s < col; _s = _s + 1 {
    rest.write_char(' ')
  }
  for k = idx; k < len; k = k + 1 {
    rest.write_char(cs[k])
  }
  let out = rest.to_string()
  if out.trim().is_empty() {
    None
  } else {
    Some(out)
  }
}

///|
/// Strips one leading CommonMark §5.1 blockquote `>` marker preceded by fewer
/// than 4 leading columns plus one optional space, returning
/// `Some((consumed_prefix, remainder))`.
fn strip_one_quote_marker(s : String) -> (String, String)? {
  let cs = s.to_array()
  let len = cs.length()
  let mut probe = 0
  let mut col = 0
  while probe < len && col < 4 {
    if cs[probe] == ' ' {
      col = col + 1
      probe = probe + 1
    } else if cs[probe] == '\t' {
      col = col + (4 - col % 4)
      probe = probe + 1
    } else {
      break
    }
  }
  guard col < 4 && probe < len && cs[probe] == '>' else { return None }
  let mut k = probe + 1
  if k < len && cs[k] == ' ' {
    k = k + 1
  }
  let p_buf = StringBuilder()
  for p = 0; p < k; p = p + 1 {
    p_buf.write_char(cs[p])
  }
  let r_buf = StringBuilder()
  for p = k; p < len; p = p + 1 {
    r_buf.write_char(cs[p])
  }
  Some((p_buf.to_string(), r_buf.to_string()))
}

///|
/// Matches an open CommonMark §5.2 list item continuation requiring
/// `content_col` leading columns (or a blank line), returning
/// `Some((consumed_prefix, remainder))`.
fn strip_one_list_continuation(
  s : String,
  content_col : Int32,
) -> (String, String)? {
  if s.trim().is_empty() {
    return Some((s, ""))
  }
  let cs = s.to_array()
  let len = cs.length()
  let mut col = 0
  let mut idx = 0
  while idx < len && col < content_col {
    if cs[idx] == ' ' {
      col = col + 1
      idx = idx + 1
    } else if cs[idx] == '\t' {
      col = col + (4 - col % 4)
      idx = idx + 1
    } else {
      return None
    }
  }
  guard col >= content_col else { return None }
  let p_buf = StringBuilder()
  for p = 0; p < idx; p = p + 1 {
    p_buf.write_char(cs[p])
  }
  let r_buf = StringBuilder()
  for _s = content_col; _s < col; _s = _s + 1 {
    r_buf.write_char(' ')
  }
  for p = idx; p < len; p = p + 1 {
    r_buf.write_char(cs[p])
  }
  Some((p_buf.to_string(), r_buf.to_string()))
}

///|
/// Strips one leading CommonMark §5.2 list marker preceded by fewer than 4
/// columns (excluding thematic breaks), returning
/// `Some((content_col, consumed_prefix, remainder))`.
fn strip_one_list_marker(s : String) -> (Int32, String, String)? {
  let trimmed = s.trim().to_owned()
  if trimmed.is_empty() || is_thematic_break(trimmed) {
    return None
  }
  let cs = s.to_array()
  let len = cs.length()
  let (indent, idx) = leading_indent_columns(cs)
  guard indent < 4 && idx < len else { return None }
  let mut after_marker = -1
  let ch = cs[idx]
  if ch == '-' || ch == '*' || ch == '+' {
    after_marker = idx + 1
  } else if ch >= '0' && ch <= '9' {
    let mut k = idx
    while k < len && cs[k] >= '0' && cs[k] <= '9' && k - idx < 9 {
      k = k + 1
    }
    if k > idx && k < len && (cs[k] == '.' || cs[k] == ')') {
      after_marker = k + 1
    }
  }
  guard after_marker > idx else { return None }
  let marker_width = after_marker - idx
  if after_marker >= len {
    return Some((indent + marker_width + 1, s, ""))
  }
  guard cs[after_marker] == ' ' || cs[after_marker] == '\t' else { return None }
  let mut col = indent + marker_width
  let mut k = after_marker
  while k < len {
    if cs[k] == ' ' {
      col = col + 1
      k = k + 1
    } else if cs[k] == '\t' {
      col = col + (4 - col % 4)
      k = k + 1
    } else {
      break
    }
  }
  let spaces = col - (indent + marker_width)
  let content_col = if k >= len || spaces >= 5 {
    indent + marker_width + 1
  } else {
    col
  }
  // Split at `content_col` (after marker) so `prefix` holds marker + consumed
  // spaces and `remainder` preserves any extra indentation (e.g. `-     code`).
  let mut split_col = indent + marker_width
  let mut split_idx = after_marker
  while split_idx < len && split_col < content_col {
    if cs[split_idx] == ' ' {
      split_col = split_col + 1
      split_idx = split_idx + 1
    } else if cs[split_idx] == '\t' {
      split_col = split_col + (4 - split_col % 4)
      split_idx = split_idx + 1
    } else {
      break
    }
  }
  let p_buf = StringBuilder()
  for p = 0; p < split_idx; p = p + 1 {
    p_buf.write_char(cs[p])
  }
  let r_buf = StringBuilder()
  for _s = content_col; _s < split_col; _s = _s + 1 {
    r_buf.write_char(' ')
  }
  for p = split_idx; p < len; p = p + 1 {
    r_buf.write_char(cs[p])
  }
  Some((content_col, p_buf.to_string(), r_buf.to_string()))
}

///|
/// Matches a CommonMark §4.5 fenced code opener (fewer than 4 leading columns),
/// also recognizing openers normalized by stripping single-line inline HTML
/// comments outside code spans (such as `<!-- note -->```markdown` or
/// ```` ```markdown <!-- ` --> ````).
fn match_fence_opener_line(rest : String) -> (Char, Int32, String, Int32)? {
  let (indent, _) = leading_indent_columns(rest.to_array())
  if indent < 4 {
    if parse_fence_open(rest.trim().to_owned()) is Some((ch, len, lang)) {
      return Some((ch, len, lang, indent))
    }
  }
  let cleaned = strip_single_line_comments_outside_code(rest)
  let (c_indent, _) = leading_indent_columns(cleaned.to_array())
  if c_indent < 4 {
    if parse_fence_open(cleaned.trim().to_owned()) is Some((ch, len, lang)) {
      return Some((ch, len, lang, c_indent))
    }
  }
  None
}

///|
/// Matches a CommonMark §4.5 closing fence (fewer than 4 leading columns).
fn is_valid_fence_close_line(rest : String, ch : Char, len : Int32) -> Bool {
  let (indent, _) = leading_indent_columns(rest.to_array())
  indent < 4 && is_fence_close(rest.trim().to_owned(), ch, len)
}

///|
/// Finds the first occurrence of `-->` in `s`, returning its character index.
fn find_comment_close_in(s : String) -> Int32 {
  let cs = s.to_array()
  let len = cs.length()
  for k = 0; k + 2 < len; k = k + 1 {
    if cs[k] == '-' && cs[k + 1] == '-' && cs[k + 2] == '>' {
      return k
    }
  }
  -1
}

///|
/// Slices `s` from character index `from` to the end.
fn slice_from_char_index(s : String, from : Int32) -> String {
  let cs = s.to_array()
  let len = cs.length()
  let out = StringBuilder()
  for k = from; k < len; k = k + 1 {
    out.write_char(cs[k])
  }
  out.to_string()
}

///|
/// Strips HTML comments (`<!-- ... -->`) within a single paragraph buffer of
/// `(rel, prefix, rest)` lines in strictly linear O(P) time, preserving
/// matched inline code spans (including multiline spans inside the paragraph)
/// and valid quoted HTML tag attributes. Returns `(lines, unclosed_comment)`.
fn strip_comments_in_paragraph(
  para : Array[(Int32, String, String)],
) -> (Array[(Int32, String, Bool)], Bool) {
  let m = para.length()
  if m == 0 {
    return ([], false)
  }
  let chars : Array[Char] = []
  let char_idx : Array[Int32] = []
  for j = 0; j < m; j = j + 1 {
    for ch in para[j].2 {
      chars.push(ch)
      char_idx.push(j)
    }
    if j + 1 < m {
      chars.push('\n')
      char_idx.push(j)
    }
  }
  let n = chars.length()
  if n == 0 {
    return ([], false)
  }
  let next_tick = precompute_next_backtick_run(chars)
  let (next_gt, next_dq, next_sq) = precompute_html_tables(chars)
  let next_ce : Array[Int32] = Array::make(n, -1)
  let mut last_ce = -1
  for k = n - 1; k >= 0; k = k - 1 {
    if k + 2 < n &&
      chars[k] == '-' &&
      chars[k + 1] == '-' &&
      chars[k + 2] == '>' {
      last_ce = k
    }
    next_ce[k] = last_ce
  }
  let bufs : Array[StringBuilder] = []
  let had_comment : Array[Bool] = Array::make(m, false)
  for _j = 0; _j < m; _j = _j + 1 {
    bufs.push(StringBuilder())
  }
  let mut unclosed = false
  let mut tag_fail_until = -1
  let mut pos = 0
  while pos < n {
    let j = char_idx[pos]
    if chars[pos] == '`' {
      let mut ticks = 0
      while pos + ticks < n && chars[pos + ticks] == '`' {
        ticks = ticks + 1
      }
      let end_pos = match next_tick.get(pos) {
        Some(close) => close + ticks
        None => pos + ticks
      }
      for k = pos; k < end_pos; k = k + 1 {
        if chars[k] != '\n' {
          bufs[char_idx[k]].write_char(chars[k])
        }
      }
      pos = end_pos
      continue
    }
    if pos + 3 < n &&
      chars[pos] == '<' &&
      chars[pos + 1] == '!' &&
      chars[pos + 2] == '-' &&
      chars[pos + 3] == '-' {
      had_comment[j] = true
      let ce = if pos + 4 < n { next_ce[pos + 4] } else { -1 }
      if ce >= 0 {
        pos = ce + 3
        continue
      } else {
        unclosed = true
        break
      }
    }
    if chars[pos] == '<' && pos > tag_fail_until {
      match scan_html_tag(chars, pos, n, next_gt, next_dq, next_sq) {
        Ok((gt, _)) => {
          for k = pos; k < gt + 1; k = k + 1 {
            if chars[k] != '\n' {
              bufs[char_idx[k]].write_char(chars[k])
            }
          }
          pos = gt + 1
          continue
        }
        Err(until) => if until > tag_fail_until { tag_fail_until = until }
      }
    }
    if chars[pos] != '\n' {
      bufs[j].write_char(chars[pos])
    }
    pos = pos + 1
  }
  let out : Array[(Int32, String, Bool)] = []
  for j = 0; j < m; j = j + 1 {
    let cleaned_rest = bufs[j].to_string()
    if !cleaned_rest.trim().is_empty() {
      out.push((para[j].0, para[j].1 + cleaned_rest, had_comment[j]))
    } else if had_comment[j] && para[j].1.trim().is_empty() {
      out.push((para[j].0, "", true))
    }
  }
  (out, unclosed)
}

///|
priv enum MdContainer {
  BlockQuote
  ListItem(Int32)
}

///|
priv enum CleanedItem {
  Line(Int32, String)
  Code(first~ : Int32, last~ : Int32, lang~ : String, code~ : String)
}

///|
/// Unified O(N) CommonMark container-stack pre-pass (§4.4 indented code, §4.5
/// fenced code, §4.6 container-bounded HTML comments, §5.1 block quotes, §5.2
/// list items, §6.1 inline code spans) emitting cleaned prose lines and exact
/// code blocks with source line spans.
fn scan_markdown_items(
  lines : ReadOnlyArray[String],
  start_idx : Int32,
) -> Array[CleanedItem] {
  let line_count = lines.length() - start_idx
  if line_count <= 0 {
    return []
  }
  let items : Array[CleanedItem] = []
  let containers : Array[MdContainer] = []
  let para_lines : Array[(Int32, String, String)] = []
  let mut para_depth = 0
  let mut fence_active = false
  let mut fence_depth = 0
  let mut fence_ch = '`'
  let mut fence_len = 3
  let mut fence_lang = ""
  let mut fence_indent = 0
  let mut fence_first = 0
  let mut fence_last = 0
  let fence_lines : Array[String] = []
  let mut indented_active = false
  let mut indented_depth = 0
  let mut indented_first = 0
  let mut indented_last = 0
  let indented_lines : Array[String] = []
  let indented_blanks : Array[(Int32, String)] = []
  let mut comment_active = false
  let mut comment_depth = 0
  fn flush_para() -> Unit {
    if !para_lines.is_empty() {
      let (cleaned, unclosed) = strip_comments_in_paragraph(para_lines)
      for entry in cleaned {
        items.push(Line(start_idx + entry.0, entry.1))
      }
      if unclosed {
        comment_active = true
        comment_depth = para_depth
      }
      para_lines.clear()
    }
  }
  fn close_fence() -> Unit {
    if fence_active {
      items.push(
        Code(
          first=fence_first,
          last=fence_last,
          lang=fence_lang,
          code=fence_lines.join("\n"),
        ),
      )
      fence_lines.clear()
      fence_active = false
    }
  }
  fn close_indented(emit_trailing_blanks : Bool) -> Unit {
    if indented_active {
      items.push(
        Code(
          first=indented_first,
          last=indented_last,
          lang="",
          code=indented_lines.join("\n"),
        ),
      )
      if emit_trailing_blanks {
        for b in indented_blanks {
          items.push(Line(start_idx + b.0, ""))
        }
      }
      indented_lines.clear()
      indented_blanks.clear()
      indented_active = false
    }
  }
  for rel = 0; rel < line_count; rel = rel + 1 {
    let raw = lines[start_idx + rel]
    let mut matched = 0
    let prefix_buf = StringBuilder()
    let mut rest = raw
    while matched < containers.length() {
      match containers[matched] {
        BlockQuote =>
          match strip_one_quote_marker(rest) {
            Some((p, r)) => {
              prefix_buf.write_string(p)
              rest = r
              matched = matched + 1
            }
            None => break
          }
        ListItem(col) =>
          match strip_one_list_continuation(rest, col) {
            Some((p, r)) => {
              prefix_buf.write_string(p)
              rest = r
              matched = matched + 1
            }
            None => break
          }
      }
    }
    if !para_lines.is_empty() &&
      (matched < containers.length() || rest.trim().is_empty()) {
      flush_para()
    }
    if fence_active {
      if matched < fence_depth {
        close_fence()
      } else if is_valid_fence_close_line(rest, fence_ch, fence_len) {
        fence_last = start_idx + rel
        close_fence()
        continue
      } else {
        fence_lines.push(strip_up_to_columns(rest, fence_indent))
        fence_last = start_idx + rel
        continue
      }
    }
    if indented_active {
      if matched < indented_depth {
        close_indented(true)
      } else if rest.trim().is_empty() {
        indented_blanks.push((rel, strip_up_to_columns(rest, 4)))
        continue
      } else if strip_indented_code_columns(rest, 4) is Some(code_line) {
        for b in indented_blanks {
          indented_lines.push(b.1)
        }
        indented_blanks.clear()
        indented_lines.push(code_line)
        indented_last = start_idx + rel
        continue
      } else {
        close_indented(true)
      }
    }
    if comment_active {
      if matched < comment_depth {
        comment_active = false
      } else {
        let ce = find_comment_close_in(rest)
        if ce >= 0 {
          comment_active = false
          rest = slice_from_char_index(rest, ce + 3)
        } else {
          continue
        }
      }
    }
    while containers.length() > matched {
      ignore(containers.pop())
    }
    let mut consumed_by_comment = false
    while !rest.trim().is_empty() {
      match strip_one_quote_marker(rest) {
        Some((p, r)) => {
          if !para_lines.is_empty() {
            flush_para()
            if comment_active {
              let ce = find_comment_close_in(rest)
              if ce >= 0 {
                comment_active = false
                rest = slice_from_char_index(rest, ce + 3)
                continue
              } else {
                consumed_by_comment = true
                break
              }
            }
          }
          containers.push(BlockQuote)
          prefix_buf.write_string(p)
          rest = r
          continue
        }
        None => ()
      }
      match strip_one_list_marker(rest) {
        Some((col, p, r)) => {
          if !para_lines.is_empty() {
            flush_para()
            if comment_active {
              let ce = find_comment_close_in(rest)
              if ce >= 0 {
                comment_active = false
                rest = slice_from_char_index(rest, ce + 3)
                continue
              } else {
                consumed_by_comment = true
                break
              }
            }
          }
          containers.push(ListItem(col))
          prefix_buf.write_string(p)
          rest = r
          continue
        }
        None => break
      }
    }
    if consumed_by_comment {
      continue
    }
    let rest_trim = rest.trim().to_owned()
    if rest_trim.is_empty() {
      items.push(Line(start_idx + rel, ""))
      continue
    }
    if para_lines.is_empty() &&
      strip_indented_code_columns(rest, 4) is Some(code_line) {
      indented_active = true
      indented_depth = containers.length()
      indented_first = start_idx + rel
      indented_last = start_idx + rel
      indented_lines.clear()
      indented_lines.push(code_line)
      indented_blanks.clear()
      continue
    }
    if match_fence_opener_line(rest) is Some(_) {
      if !para_lines.is_empty() {
        flush_para()
        if comment_active {
          let ce = find_comment_close_in(rest)
          if ce >= 0 {
            comment_active = false
            rest = slice_from_char_index(rest, ce + 3)
          } else {
            continue
          }
        }
      }
      if !comment_active &&
        match_fence_opener_line(rest) is Some((fch, flen, flang, findent)) {
        fence_active = true
        fence_depth = containers.length()
        fence_ch = fch
        fence_len = flen
        fence_lang = flang
        fence_indent = findent
        fence_first = start_idx + rel
        fence_last = start_idx + rel
        fence_lines.clear()
        continue
      }
    }
    let (rest_indent, _) = leading_indent_columns(rest.to_array())
    let norm_rest_trim = strip_single_line_comments_outside_code(rest)
      .trim()
      .to_owned()
    let is_heading_or_hr = rest_indent < 4 &&
      (
        parse_heading_line(rest_trim) is Some(_) ||
        parse_heading_line(norm_rest_trim) is Some(_) ||
        is_thematic_break(rest_trim)
      )
    if is_heading_or_hr {
      if !para_lines.is_empty() {
        flush_para()
        if comment_active {
          let ce = find_comment_close_in(rest)
          if ce >= 0 {
            comment_active = false
            rest = slice_from_char_index(rest, ce + 3)
            if rest.trim().is_empty() {
              continue
            }
          } else {
            continue
          }
        }
      }
      let (cleaned, unclosed) = strip_comments_in_paragraph([
        (rel, prefix_buf.to_string(), rest),
      ])
      for entry in cleaned {
        items.push(Line(start_idx + entry.0, entry.1))
      }
      if unclosed {
        comment_active = true
        comment_depth = containers.length()
      }
      continue
    }
    if para_lines.is_empty() {
      para_depth = containers.length()
    }
    para_lines.push((rel, prefix_buf.to_string(), rest))
  }
  flush_para()
  close_fence()
  close_indented(false)
  items
}

///|
fn parse_md_blocks(
  lines : ReadOnlyArray[String],
  has_frontmatter~ : Bool = true,
) -> Array[SpannedBlock] {
  let blocks : Array[SpannedBlock] = []
  let start_idx = if has_frontmatter {
    match frontmatter_end_index(lines) {
      Some(end_idx) => end_idx + 1
      None => 0
    }
  } else {
    0
  }
  let cleaned = scan_markdown_items(lines, start_idx)
  let n = cleaned.length()
  let mut i = 0
  while i < n {
    let (line_idx, raw) = match cleaned[i] {
      Code(first~, last~, lang~, code~) => {
        blocks.push({ block: CodeBlock(lang~, code~), span: { first, last, }, })
        i = i + 1
        continue
      }
      Line(idx, text) => (idx, text)
    }
    let trimmed = raw.trim().to_owned()
    if trimmed.is_empty() {
      i = i + 1
      continue
    }
    let start = line_idx
    let mut last_line = line_idx
    i = i + 1
    fn spanned(block : MdBlock) -> SpannedBlock {
      { block, span: { first: start, last: last_line, }, }
    }
    if is_thematic_break(trimmed) {
      blocks.push(spanned(ThematicBreak))
      continue
    }
    if parse_heading_line(trimmed) is Some((level, text)) {
      blocks.push(spanned(Heading(level~, text~)))
      continue
    }
    if strip_leading_quote_markers(raw).0 > 0 {
      let prose_lines : Array[String] = []
      let (_, first_inner) = strip_leading_quote_markers(raw)
      if !first_inner.trim().is_empty() {
        prose_lines.push(first_inner.trim().to_owned())
      }
      while i < n {
        match cleaned[i] {
          Line(next_idx, next_raw) if strip_leading_quote_markers(next_raw).0 >
            0 => {
            let (_, next_inner) = strip_leading_quote_markers(next_raw)
            if !next_inner.trim().is_empty() {
              prose_lines.push(next_inner.trim().to_owned())
            }
            last_line = next_idx
            i = i + 1
          }
          _ => break
        }
      }
      if !prose_lines.is_empty() {
        blocks.push(
          spanned(Blockquote(parse_md_inlines(prose_lines.join(" ")))),
        )
      }
      continue
    }
    if trimmed.contains("|") &&
      strip_bullet_prefix(trimmed) is None &&
      strip_ordered_prefix(trimmed) is None &&
      i < n &&
      (match cleaned[i] {
        Line(_, sep_raw) => is_table_separator_line(sep_raw.trim().to_owned())
        Code(..) => false
      }) {
      let headers = parse_table_cells(trimmed)
      if cleaned[i] is Line(sep_idx, _) {
        last_line = sep_idx
      }
      i = i + 1
      let rows : Array[Array[Array[MdInline]]] = []
      while i < n {
        match cleaned[i] {
          Line(row_idx, row_raw) => {
            let row_trimmed = row_raw.trim().to_owned()
            if row_trimmed.is_empty() ||
              !row_trimmed.contains("|") ||
              parse_heading_line(row_trimmed) is Some(_) ||
              is_thematic_break(row_trimmed) ||
              strip_leading_quote_markers(row_raw).0 > 0 ||
              strip_bullet_prefix(row_trimmed) is Some(_) ||
              strip_ordered_prefix(row_trimmed) is Some(_) {
              break
            }
            rows.push(parse_table_cells(row_trimmed))
            last_line = row_idx
            i = i + 1
          }
          Code(..) => break
        }
      }
      blocks.push(spanned(Table(headers~, rows~)))
      continue
    }
    if strip_bullet_prefix(trimmed) is Some(first_item) {
      let items : Array[Array[MdInline]] = []
      let checklist_tasks : Array[ParsedChecklistTask] = []
      if parse_raw_checklist_task(trimmed) is Some(task) {
        checklist_tasks.push(task)
      }
      let first_parts : Array[String] = [first_item]
      while i < n {
        match cleaned[i] {
          Line(cont_idx, cont_raw) => {
            let cont_t = cont_raw.trim().to_owned()
            if cont_t.is_empty() ||
              strip_bullet_prefix(cont_t) is Some(_) ||
              strip_ordered_prefix(cont_t) is Some(_) ||
              parse_heading_line(cont_t) is Some(_) ||
              strip_leading_quote_markers(cont_raw).0 > 0 {
              break
            }
            if cont_raw.has_prefix("  ") || cont_raw.has_prefix("\t") {
              first_parts.push(cont_t)
              last_line = cont_idx
              i = i + 1
            } else {
              break
            }
          }
          Code(..) => break
        }
      }
      items.push(parse_md_inlines(first_parts.join(" ")))
      while i < n {
        match cleaned[i] {
          Line(item_idx, next_raw) => {
            let t = next_raw.trim().to_owned()
            match strip_bullet_prefix(t) {
              Some(item_text) => {
                if parse_raw_checklist_task(t) is Some(task) {
                  checklist_tasks.push(task)
                }
                let parts : Array[String] = [item_text]
                last_line = item_idx
                i = i + 1
                while i < n {
                  match cleaned[i] {
                    Line(cont_idx, cont_raw) => {
                      let cont_t = cont_raw.trim().to_owned()
                      if cont_t.is_empty() ||
                        strip_bullet_prefix(cont_t) is Some(_) ||
                        strip_ordered_prefix(cont_t) is Some(_) ||
                        parse_heading_line(cont_t) is Some(_) ||
                        strip_leading_quote_markers(cont_raw).0 > 0 {
                        break
                      }
                      if cont_raw.has_prefix("  ") || cont_raw.has_prefix("\t") {
                        parts.push(cont_t)
                        last_line = cont_idx
                        i = i + 1
                      } else {
                        break
                      }
                    }
                    Code(..) => break
                  }
                }
                items.push(parse_md_inlines(parts.join(" ")))
              }
              None => break
            }
          }
          Code(..) => break
        }
      }
      blocks.push(spanned(BulletList(items, checklist_tasks~)))
      continue
    }
    if strip_ordered_prefix(trimmed) is Some(first_item) {
      let items : Array[Array[MdInline]] = [parse_md_inlines(first_item)]
      while i < n {
        match cleaned[i] {
          Line(item_idx, next_raw) => {
            let t = next_raw.trim().to_owned()
            match strip_ordered_prefix(t) {
              Some(item_text) => {
                items.push(parse_md_inlines(item_text))
                last_line = item_idx
                i = i + 1
              }
              None => break
            }
          }
          Code(..) => break
        }
      }
      blocks.push(spanned(OrderedList(items)))
      continue
    }
    let p_lines : Array[String] = [trimmed]
    while i < n {
      match cleaned[i] {
        Line(next_idx, next_raw) => {
          let t = next_raw.trim().to_owned()
          let indented = strip_indented_code_columns(next_raw, 4) is Some(_)
          if t.is_empty() ||
            (
              !indented &&
              (
                is_thematic_break(t) ||
                parse_heading_line(t) is Some(_) ||
                strip_leading_quote_markers(next_raw).0 > 0 ||
                strip_bullet_prefix(t) is Some(_) ||
                strip_ordered_prefix(t) is Some(_)
              )
            ) {
            break
          }
          p_lines.push(t)
          last_line = next_idx
          i = i + 1
        }
        Code(..) => break
      }
    }
    if !p_lines.is_empty() {
      blocks.push(spanned(Paragraph(parse_md_inlines(p_lines.join(" ")))))
    }
  }
  blocks
}

///|
/// The line spans of the Markdown blocks of `lines`, in the order of the
/// blocks.
pub fn md_block_spans(
  lines : ReadOnlyArray[String],
  has_frontmatter~ : Bool = true,
) -> ReadOnlyArray[MdLineSpan] {
  ReadOnlyArray::from_array(
    parse_md_blocks(lines, has_frontmatter~).map(spanned => spanned.span),
  )
}

///|
/// Groups already-parsed Markdown blocks into named semantic sections split on
/// `##` headings, omitting a leading `#` title and retaining heading-only `##`
/// sections so every `##` heading has a stable section index.
fn split_blocks_into_sections(
  blocks : Array[SpannedBlock],
) -> ReadOnlyArray[MdSection] {
  let sections : Array[MdSection] = []
  let mut cur_title = "Overview"
  let mut cur_title_line : Int32? = None
  let mut cur_blocks : Array[SpannedBlock] = []
  let mut skipped_h1 = false
  for spanned in blocks {
    match spanned.block {
      Heading(level=1, ..) if !skipped_h1 &&
        sections.is_empty() &&
        cur_blocks.is_empty() &&
        cur_title_line is None => skipped_h1 = true
      Heading(level=2, text~) => {
        if !cur_blocks.is_empty() || cur_title_line is Some(_) {
          sections.push({
            index: SectionIndex::of_non_negative(sections.length()),
            card_id: None,
            title: cur_title,
            title_line: cur_title_line,
            tags: [],
            blocks: cur_blocks,
          })
        }
        cur_title = text
        cur_title_line = Some(spanned.span.first)
        cur_blocks = []
      }
      _ => cur_blocks.push(spanned)
    }
  }
  if !cur_blocks.is_empty() || cur_title_line is Some(_) {
    sections.push({
      index: SectionIndex::of_non_negative(sections.length()),
      card_id: None,
      title: cur_title,
      title_line: cur_title_line,
      tags: [],
      blocks: cur_blocks,
    })
  }
  ReadOnlyArray::from_array(sections)
}

///|
/// Groups parsed Markdown blocks into named semantic sections split on `##`
/// headings, omitting a leading `#` title and optional YAML frontmatter.
pub fn split_md_sections(
  lines : ReadOnlyArray[String],
  has_frontmatter~ : Bool = true,
) -> ReadOnlyArray[MdSection] {
  split_blocks_into_sections(parse_md_blocks(lines, has_frontmatter~))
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
    "rego" => Rego
    _ => Markdown
  }
}

///|
/// The label of a link: code when the label is in backticks.
fn link_label(label : String, pieces : Array[@html.Html]) -> @html.Html {
  if label.length() >= 2 && label.has_prefix("`") && label.has_suffix("`") {
    @html.code(class="mc-md-code", pieces)
  } else {
    @html.fragment(pieces)
  }
}

///|
/// Renders inline nodes. `highlights` are the highlights of the text unit of
/// the nodes, and `render` draws their marks.
fn render_inline_nodes(
  inlines : Array[MdInline],
  on_link~ : (String) -> @cmd.Cmd? = _ => None,
  image_source~ : (String) -> String? = _ => None,
  highlights~ : Array[ProseHighlight] = [],
  render~ : MarkRender? = None,
) -> @html.Html {
  let nodes : Array[@html.Html] = []
  let mut at = 0
  for tok in inlines {
    let text = inline_text(tok)
    let pieces = highlighted_pieces(text, at, highlights, render)
    at = at + text.length()
    nodes.push(
      match tok {
        Plain(_) | HtmlTag(..) => @html.fragment(pieces)
        InlineCode(_) => @html.code(class="mc-md-code", pieces)
        Strong(_) => @html.strong(pieces)
        Em(_) => @html.em(pieces)
        Link(label~, href~) =>
          @html.a(
            href~,
            target=Blank,
            escape=true,
            class="mc-md-link",
            attrs=@html.Attrs::build().rel("noopener noreferrer"),
            link_label(label, pieces),
          )
        LocalImage(label~, href~) =>
          match image_source(href) {
            Some(src) =>
              @html.img(src~, alt=label, style=["max-width:100%;height:auto"])
            None => @html.fragment(pieces)
          }
        InternalLink(label~, href~) =>
          match on_link(href) {
            Some(cmd) =>
              @html.button(
                class="mc-md-link mc-md-link-btn",
                title=href,
                on_click=cmd,
                link_label(label, pieces),
              )
            None => link_label(label, pieces)
          }
      },
    )
  }
  @html.fragment(nodes)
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
  image_source~ : (String) -> String? = _ => None,
  marks~ : BlockMarks? = None,
  render~ : MarkRender? = None,
  diagram_id? : String,
) -> @html.Html {
  fn unit_html(inlines : Array[MdInline], unit : Int32) -> @html.Html {
    render_inline_nodes(
      inlines,
      on_link~,
      image_source~,
      highlights=unit_highlights(marks, unit),
      render~,
    )
  }
  match block {
    Heading(level~, text~) =>
      match level {
        1 | 2 =>
          @html.h3(class="mc-md-h2", unit_html(parse_md_inlines(text), 0))
        3 => @html.h4(class="mc-md-h3", unit_html(parse_md_inlines(text), 0))
        _ => @html.h5(class="mc-md-h4", unit_html(parse_md_inlines(text), 0))
      }
    Paragraph(inlines) => @html.p(class="mc-md-p", unit_html(inlines, 0))
    BulletList(items, ..) =>
      @html.ul(
        class="mc-md-list",
        items.mapi((unit, it) => @html.li(unit_html(it, unit))),
      )
    OrderedList(items) =>
      @html.ol(
        class="mc-md-list",
        items.mapi((unit, it) => @html.li(unit_html(it, unit))),
      )
    Blockquote(inlines) =>
      @html.blockquote(class="mc-md-quote", unit_html(inlines, 0))
    CodeBlock(lang~, code~) =>
      match @diagrams.DiagramFenceKind::of_fence(lang) {
        Some(kind) => {
          let diagram_id = diagram_id.unwrap_or("\{copy_prefix}-diag-\{idx}")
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
    Table(headers~, rows~) => {
      // The units of a table are its cells: the headers, then each row.
      let mut unit = headers.length()
      let body : Array[@html.Html] = []
      for row in rows {
        let first = unit
        body.push(
          @html.tr(row.mapi((k, cell) => @html.td(unit_html(cell, first + k)))),
        )
        unit = unit + row.length()
      }
      @html.div(
        class="mc-md-table-wrap",
        @html.table(class="mc-md-table", [
          @html.thead(
            @html.tr(headers.mapi((k, h) => @html.th(unit_html(h, k)))),
          ),
          @html.tbody(body),
        ]),
      )
    }
    ThematicBreak => @html.hr(class="mc-md-hr")
  }
}

///|
/// Renders the per-section Read/Reading aloud button when section narration is
/// ready and `is_speakable` is true (precomputed via O(1) lookup), cleaning
/// markup from its accessible label.
fn section_speak_button(
  title : String,
  section_index : SectionIndex,
  is_speakable : Bool,
  is_speaking : Bool,
  narration : SectionNarration,
) -> @html.Html {
  guard is_speakable else { return @html.nothing }
  match narration {
    Ready(on_read_section~, ..) => {
      let clean_title = clean_spoken_markdown_text(title)
      let label_title = if clean_title.is_empty() {
        "section"
      } else {
        clean_title
      }
      let (title_text, aria_text) = if is_speaking {
        ("Reading \"\{label_title}\" aloud", "Reading \{label_title} aloud")
      } else {
        ("Read \"\{label_title}\" aloud", "Read \{label_title} aloud")
      }
      @html.button(
        type_="button",
        class=if is_speaking {
          "mc-section-speak-btn active"
        } else {
          "mc-section-speak-btn"
        },
        title=title_text,
        attrs=@html.Attrs::build().aria_label(aria_text),
        on_click=on_read_section(section_index),
        @assets.decorative_icon(
          if is_speaking {
            Volume2
          } else {
            Play
          },
          size=Xs,
        ),
      )
    }
    Hidden => @html.nothing
  }
}

///|
/// Renders parsed `MdSection` entries as structured section cards, showing one
/// tag badge for each entry of `sec.tags`.
///
/// The zoom of a diagram is stored under its ID, which has `diagram_prefix` and the
/// source line. Use the same prefix for each way to split one document into cards.
/// A diagram then keeps its zoom when the page changes from one way to the other.
pub fn render_md_section_cards(
  sections : ReadOnlyArray[MdSection],
  copy_prefix : String,
  diagram_prefix~ : String = copy_prefix,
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
  image_source~ : (String) -> String? = _ => None,
  card_comments? : CardComments,
  marks? : ProseMarks,
  show_section_times~ : SectionReadingTime = Hidden,
  narration~ : SectionNarration = Hidden,
  section_estimates? : ReadOnlyArray[SectionEstimate],
  section_estimate_map? : Map[Int32, SectionEstimate],
  speakable_section_set? : Map[Int32, Unit],
) -> Array[@html.Html] {
  let cards : Array[@html.Html] = []
  let render = prose_mark_render(marks)
  let all_marks = match marks {
    Some(marks) => marks.marks
    None => []
  }
  let precomputed_est : Map[Int32, SectionEstimate] = match
    section_estimate_map {
    Some(existing) => existing
    None => {
      let built : Map[Int32, SectionEstimate] = Map([])
      if show_section_times.is_shown() {
        match section_estimates {
          Some(ests) =>
            for est in ests {
              built[est.index().as_int()] = est
            }
          None => ()
        }
      }
      built
    }
  }
  let speakable_set = match speakable_section_set {
    Some(existing) => existing
    None => narration.speakable_set()
  }
  let mut block_seq = 0
  for index, sec in sections {
    let card = sec.card_id.unwrap_or("\{copy_prefix}-card-\{index}")
    let comment_button = match card_comments {
      Some(comments) => card_comment_button(comments, card, sec.title)
      None => @html.nothing
    }
    let body_nodes : Array[@html.Html] = []
    for spanned in sec.blocks {
      let block_marks = marks.map(marks => {
        place_block_marks(spanned.block, spanned.span, marks.marks)
      })
      body_nodes.push(
        with_prose_pin(
          render_md_block(
            spanned.block,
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
            image_source~,
            marks=block_marks,
            render~,
            diagram_id="\{diagram_prefix}-diag-line-\{spanned.span.first}",
          ),
          block_marks,
          marks,
        ),
      )
      block_seq = block_seq + 1
    }
    let sec_est = if show_section_times.is_shown() {
      match precomputed_est.get(sec.index.as_int()) {
        Some(est) => Some(est)
        None => Some(estimate_md_section(sec))
      }
    } else {
      None
    }
    let sec_time_label = match sec_est {
      Some(est) => est.duration().section_label()
      None => ""
    }
    let sec_time_badge : @html.Html = if !sec_time_label.is_empty() {
      @html.span(
        class="mc-section-time-badge",
        title=match sec_est {
          Some(est) => "\{est.words()} words"
          None => ""
        },
        [@assets.decorative_icon(Clock, size=Xs), @html.span(sec_time_label)],
      )
    } else {
      @html.nothing
    }
    let has_narration_btn = speakable_set.contains(sec.index.as_int())
    let is_speaking = match narration {
      Ready(active_section~, ..) => active_section == Some(sec.index)
      Hidden => false
    }
    let sec_listen_btn = section_speak_button(
      sec.title,
      sec.index,
      has_narration_btn,
      is_speaking,
      narration,
    )
    let title_pin = match marks {
      Some(marks) =>
        prose_pin(title_marks(sec.title_line, all_marks), marks.on_click)
      None => @html.nothing
    }
    let has_title_pin = title_marks(sec.title_line, all_marks).length() > 0
    let tag_nodes : Array[@html.Html] = sec.tags
      .iter()
      .map(tag => @html.span(class="mc-pill-brand", tag))
      .collect()
    let has_tags = !tag_nodes.is_empty()
    let heading : @html.Html = if has_tags ||
      card_comments is Some(_) ||
      has_title_pin ||
      !sec_time_label.is_empty() ||
      has_narration_btn {
      let tools : Array[@html.Html] = [
        ..tag_nodes, sec_time_badge, sec_listen_btn, title_pin, comment_button,
      ]
      @html.div(class="mc-struct-heading-row", [
        @html.h3(
          class="mc-struct-heading-title",
          render_md_inline_text(sec.title),
        ),
        @html.span(class="mc-struct-heading-tools", tools),
      ])
    } else {
      @html.h3(class="mc-struct-heading", render_md_inline_text(sec.title))
    }
    let section_cls = if is_speaking {
      "mc-struct-section speaking"
    } else {
      "mc-struct-section"
    }
    let base_attrs = @html.Attrs::build()
      .data_set("card", card)
      .data_set("speech-section", "\{sec.index.as_int()}")
    let section_attrs = if is_speaking {
      base_attrs.aria_current("true")
    } else {
      base_attrs
    }
    cards.push(
      @html.section(class=section_cls, attrs=section_attrs, [
        heading,
        @html.div(class="mc-struct-body", body_nodes),
        match card_comments {
          Some(comments) => card_composer(comments, card)
          None => @html.nothing
        },
      ]),
    )
  }
  cards
}

///|
/// Renders already-parsed Markdown sections as structured semantic cards.
pub fn render_md_structured_sections(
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
  image_source~ : (String) -> String? = _ => None,
  card_comments? : CardComments,
  marks? : ProseMarks,
  show_section_times~ : SectionReadingTime = Hidden,
  narration~ : SectionNarration = Hidden,
  section_estimates? : ReadOnlyArray[SectionEstimate],
) -> @html.Html {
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
      image_source~,
      card_comments?,
      marks?,
      show_section_times~,
      narration~,
      section_estimates?,
    ),
  )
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
  image_source~ : (String) -> String? = _ => None,
  card_comments? : CardComments,
  marks? : ProseMarks,
  show_section_times~ : SectionReadingTime = Hidden,
  narration~ : SectionNarration = Hidden,
  has_frontmatter~ : Bool = true,
) -> @html.Html {
  render_md_structured_sections(
    split_md_sections(lines, has_frontmatter~),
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
    image_source~,
    card_comments?,
    marks?,
    show_section_times~,
    narration~,
  )
}

///|
/// Shared preview renderer operating on already-parsed blocks and section metadata.
fn render_md_preview_blocks(
  blocks : ReadOnlyArray[SpannedBlock],
  sections : ReadOnlyArray[MdSection],
  precomputed_estimates : ReadOnlyArray[SectionEstimate]?,
  copy_prefix : String,
  word_wrap~ : WordWrap,
  on_toggle_wrap~ : @cmd.Cmd,
  on_copy~ : (String, String) -> @cmd.Cmd,
  appearance~ : @theme.Appearance,
  diagram_zoom~ : (String) -> @diagrams.DiagramZoom,
  on_diagram_zoom~ : (String, @diagrams.DiagramZoom) -> @cmd.Cmd,
  on_diagram_overlay~ : (@diagrams.DiagramOverlay) -> @cmd.Cmd,
  diagram_host~ : @diagrams.DiagramHost,
  on_link~ : (String) -> @cmd.Cmd?,
  image_source~ : (String) -> String?,
  marks? : ProseMarks,
  show_section_times~ : SectionReadingTime,
  narration~ : SectionNarration,
) -> @html.Html {
  let needs_section_meta = show_section_times.is_shown() ||
    !(narration is Hidden)
  let section_estimates : Map[Int32, SectionEstimate] = Map([])
  let section_by_line : Map[Int32, SectionIndex] = Map([])
  let speakable_set = narration.speakable_set()
  if needs_section_meta {
    match precomputed_estimates {
      Some(ests) =>
        if show_section_times.is_shown() {
          for est in ests {
            section_estimates[est.index().as_int()] = est
          }
        }
      None =>
        if show_section_times.is_shown() {
          for sec in sections {
            section_estimates[sec.index.as_int()] = estimate_md_section(sec)
          }
        }
    }
    for sec in sections {
      if sec.title_line is Some(line) {
        section_by_line[line] = sec.index
      }
    }
  }
  let render = prose_mark_render(marks)
  let implicit_overview : MdSection? = match sections.get(0) {
    Some(sec0) if sec0.title_line is None => Some(sec0)
    _ => None
  }
  let overview_nodes : Array[@html.Html] = []
  let nodes : Array[@html.Html] = []
  let mut in_overview = implicit_overview is Some(_) && needs_section_meta
  let mut skipped_h1 = false
  fn flush_overview() -> Unit {
    if in_overview {
      in_overview = false
      if !overview_nodes.is_empty() {
        match implicit_overview {
          Some(sec0) => {
            let sidx = sec0.index
            let sec_time_label = match section_estimates.get(sidx.as_int()) {
              Some(est) => est.duration().section_label()
              None => ""
            }
            let is_speaking = match narration {
              Ready(active_section=Some(active), ..) => active == sidx
              _ => false
            }
            let has_listen = speakable_set.contains(sidx.as_int())
            let listen_btn : @html.Html = section_speak_button(
              sec0.title,
              sidx,
              has_listen,
              is_speaking,
              narration,
            )
            let has_tools = !sec_time_label.is_empty() || has_listen
            let base_attrs = @html.Attrs::build().data_set(
              "speech-section",
              "\{sidx.as_int()}",
            )
            let ov_attrs = if is_speaking {
              base_attrs.aria_current("true")
            } else {
              base_attrs
            }
            let header_bar : @html.Html = if has_tools {
              @html.div(class="mc-preview-overview-bar", [
                @html.span(class="mc-kicker", sec0.title),
                @html.span(class="mc-struct-heading-tools", [
                  if !sec_time_label.is_empty() {
                    @html.span(class="mc-section-time-badge", [
                      @assets.decorative_icon(Clock, size=Xs),
                      @html.span(sec_time_label),
                    ])
                  } else {
                    @html.nothing
                  },
                  listen_btn,
                ]),
              ])
            } else {
              @html.nothing
            }
            nodes.push(
              @html.div(
                class=if is_speaking {
                  "mc-preview-overview speaking"
                } else {
                  "mc-preview-overview"
                },
                attrs=ov_attrs,
                [header_bar, ..overview_nodes],
              ),
            )
          }
          None =>
            for node in overview_nodes {
              nodes.push(node)
            }
        }
      }
    }
  }
  for idx = 0; idx < blocks.length(); idx = idx + 1 {
    let blk = blocks[idx].block
    match blk {
      Heading(level=1, ..) if !skipped_h1 &&
        nodes.is_empty() &&
        overview_nodes.is_empty() => skipped_h1 = true
      Heading(level=2, text~) => {
        flush_overview()
        let block_marks = marks.map(marks => {
          place_block_marks(blk, blocks[idx].span, marks.marks)
        })
        let sec_idx_opt = section_by_line.get(blocks[idx].span.first)
        let sec_time_label = match sec_idx_opt {
          Some(sidx) =>
            match section_estimates.get(sidx.as_int()) {
              Some(est) => est.duration().section_label()
              None => ""
            }
          None => ""
        }
        let is_speaking = match (narration, sec_idx_opt) {
          (Ready(active_section~, ..), Some(sidx)) =>
            active_section == Some(sidx)
          _ => false
        }
        let has_listen = match sec_idx_opt {
          Some(sidx) => speakable_set.contains(sidx.as_int())
          None => false
        }
        let listen_btn : @html.Html = match sec_idx_opt {
          Some(sidx) =>
            section_speak_button(text, sidx, has_listen, is_speaking, narration)
          None => @html.nothing
        }
        let has_tools = !sec_time_label.is_empty() || has_listen
        let heading_node = if has_tools {
          let base_attrs = match sec_idx_opt {
            Some(sidx) =>
              @html.Attrs::build().data_set(
                "speech-section",
                "\{sidx.as_int()}",
              )
            None => @html.Attrs::build()
          }
          let h_attrs = if is_speaking {
            base_attrs.aria_current("true")
          } else {
            base_attrs
          }
          @html.div(
            class=if is_speaking {
              "mc-md-h2-row speaking"
            } else {
              "mc-md-h2-row"
            },
            attrs=h_attrs,
            [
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
                image_source~,
                marks=block_marks,
                render~,
              ),
              @html.span(class="mc-struct-heading-tools", [
                if !sec_time_label.is_empty() {
                  @html.span(class="mc-section-time-badge", [
                    @assets.decorative_icon(Clock, size=Xs),
                    @html.span(sec_time_label),
                  ])
                } else {
                  @html.nothing
                },
                listen_btn,
              ]),
            ],
          )
        } else {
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
            image_source~,
            marks=block_marks,
            render~,
          )
        }
        nodes.push(with_prose_pin(heading_node, block_marks, marks))
      }
      _ => {
        let block_marks = marks.map(marks => {
          place_block_marks(blk, blocks[idx].span, marks.marks)
        })
        let block_node = with_prose_pin(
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
            image_source~,
            marks=block_marks,
            render~,
          ),
          block_marks,
          marks,
        )
        if in_overview {
          overview_nodes.push(block_node)
        } else {
          nodes.push(block_node)
        }
      }
    }
  }
  flush_overview()
  @html.article(class="mc-md-preview", nodes)
}

///|
/// Renders an already-analyzed `DocumentReading` as continuous formatted
/// editorial prose without re-parsing Markdown or recomputing estimates.
pub fn render_md_preview_reading(
  reading : DocumentReading,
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
  image_source~ : (String) -> String? = _ => None,
  marks? : ProseMarks,
  show_section_times~ : SectionReadingTime = Hidden,
  narration~ : SectionNarration = Hidden,
) -> @html.Html {
  render_md_preview_blocks(
    reading.blocks,
    reading.sections,
    Some(reading.estimate.sections()),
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
    image_source~,
    marks?,
    show_section_times~,
    narration~,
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
  image_source~ : (String) -> String? = _ => None,
  marks? : ProseMarks,
  show_section_times~ : SectionReadingTime = Hidden,
  narration~ : SectionNarration = Hidden,
  has_frontmatter~ : Bool = true,
) -> @html.Html {
  let blocks = parse_md_blocks(lines, has_frontmatter~)
  let sections = if show_section_times.is_shown() || !(narration is Hidden) {
    split_blocks_into_sections(blocks)
  } else {
    []
  }
  render_md_preview_blocks(
    ReadOnlyArray::from_array(blocks),
    sections,
    None,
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
    image_source~,
    marks?,
    show_section_times~,
    narration~,
  )
}
