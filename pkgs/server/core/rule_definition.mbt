// Pure rule and gate definition extraction for `read_rule_definition`.

///|
/// Raised when parsing a raw policy key string fails.
#derive(Eq, Debug)
pub(all) suberror PolicyKeyParseError {
  BlankPolicyKey(String)
  EmptyPolicyPath(String)
  AbsolutePolicyPath(String)
  EmptyPolicyLabel(String)
  InvalidBundleSourceId(key~ : String, source~ : String)
  UnrecognizedPolicyKey(String)
}

///|
pub extend PolicyKeyParseError with Eq::{not_equal, equal}

///|
pub extend PolicyKeyParseError with @debug.Debug::{to_repr}

///|
/// Validated non-empty policy path or label carried inside `ParsedRulePolicyKey`.
#derive(Eq, Debug)
pub struct NonEmptyPolicySegment {
  priv text : String
}

///|
/// Constructs a `NonEmptyPolicySegment`, rejecting blank text.
pub fn NonEmptyPolicySegment::NonEmptyPolicySegment(
  text : String,
) -> NonEmptyPolicySegment raise PolicyKeyParseError {
  guard !text.trim().is_empty() else { raise EmptyPolicyPath(text) }
  { text, }
}

///|
/// Returns the raw segment text.
pub fn NonEmptyPolicySegment::as_str(self : NonEmptyPolicySegment) -> String {
  self.text
}

///|
pub extend NonEmptyPolicySegment with Eq::{not_equal, equal}

///|
pub extend NonEmptyPolicySegment with @debug.Debug::{to_repr}

///|
/// Parsed structure of a workspace policy key produced by `read_rule_plan`.
#derive(Eq, Debug)
pub(all) enum ParsedRulePolicyKey {
  /// Workspace-root YAML rule pack (`root:pack:<rel_path>`).
  RootYamlPack(path~ : NonEmptyPolicySegment)
  /// Workspace-root standalone Rego policy (`root:rego:<rel_path>`).
  RootRegoPolicy(path~ : NonEmptyPolicySegment)
  /// Bundle-layer YAML rule pack (`bundle:<source_id>:pack:<rel_path>`).
  BundleYamlPack(source~ : @app.SourceId, path~ : NonEmptyPolicySegment)
  /// Bundle-layer standalone Rego policy (`bundle:<source_id>:rego:<rel_path>`).
  BundleRegoPolicy(source~ : @app.SourceId, path~ : NonEmptyPolicySegment)
  /// Built-in `mc.gates` Rego policy (`root:gates`).
  GatePolicyKey
  /// Built-in engine policy (profile, built-in rule set, or merge rules).
  BuiltInEnginePolicy(label~ : NonEmptyPolicySegment)
}

///|
pub extend ParsedRulePolicyKey with Eq::{not_equal, equal}

///|
pub extend ParsedRulePolicyKey with @debug.Debug::{to_repr}

///|
/// Strips a trailing `#<digits>` disambiguation suffix added by
/// `unique_policy_key`, when present.
fn strip_policy_key_disambiguator(raw : String) -> String {
  match raw.rev_find("#") {
    Some(pos) if pos > 0 && pos + 1 < raw.length() => {
      let mut all_digits = true
      for i in (pos + 1)..<raw.length() {
        let cu = raw.code_unit_at(i)
        if cu < '0' || cu > '9' {
          all_digits = false
          break
        }
      }
      if all_digits {
        raw[:pos].to_owned()
      } else {
        raw
      }
    }
    _ => raw
  }
}

///|
fn non_empty_segment(text : String) -> NonEmptyPolicySegment {
  { text, }
}

///|
fn is_absolute_policy_path(path : String) -> Bool {
  if path.is_empty() {
    return false
  }
  let c0 = path.code_unit_at(0)
  if c0 == '/' || c0 == '\\' {
    return true
  }
  if path.length() >= 2 &&
    ((c0 >= 'a' && c0 <= 'z') || (c0 >= 'A' && c0 <= 'Z')) &&
    path.code_unit_at(1) == ':' {
    return true
  }
  false
}

///|
/// Parses a canonical workspace policy key into its typed policy kind and path.
pub fn ParsedRulePolicyKey::ParsedRulePolicyKey(
  raw_key : String,
) -> ParsedRulePolicyKey raise PolicyKeyParseError {
  let key = strip_policy_key_disambiguator(raw_key.trim().to_owned())
  if key.is_empty() {
    raise BlankPolicyKey(raw_key)
  }
  if key == "root:gates" {
    return GatePolicyKey
  }
  if key == "root:merge" {
    return BuiltInEnginePolicy(label=non_empty_segment("merge rules"))
  }
  if key.has_prefix("root:pack:") {
    let path = key[10:].to_owned()
    if path.trim().is_empty() {
      raise EmptyPolicyPath(raw_key)
    }
    if is_absolute_policy_path(path) {
      raise AbsolutePolicyPath(raw_key)
    }
    return RootYamlPack(path=non_empty_segment(path))
  }
  if key.has_prefix("root:rego:") {
    let path = key[10:].to_owned()
    if path.trim().is_empty() {
      raise EmptyPolicyPath(raw_key)
    }
    if is_absolute_policy_path(path) {
      raise AbsolutePolicyPath(raw_key)
    }
    return RootRegoPolicy(path=non_empty_segment(path))
  }
  if key.has_prefix("root:profile:") {
    let name = key[13:].to_owned()
    if name.trim().is_empty() {
      raise EmptyPolicyLabel(raw_key)
    }
    return BuiltInEnginePolicy(label=non_empty_segment("profile \{name}"))
  }
  if key.has_prefix("root:set:") {
    let name = key[9:].to_owned()
    if name.trim().is_empty() {
      raise EmptyPolicyLabel(raw_key)
    }
    return BuiltInEnginePolicy(
      label=non_empty_segment("built-in rule set \{name}"),
    )
  }
  if key.has_prefix("bundle:") {
    let rest = key[7:].to_owned()
    let mut best : (Int32, String, Int32)? = None
    for marker in [(":pack:", 0), (":rego:", 1), (":profile:", 2), (":set:", 3)] {
      let (sep, tag) = marker
      if rest.find(sep) is Some(pos) && pos > 0 {
        match best {
          Some((best_pos, _, _)) if pos >= best_pos => ()
          _ => best = Some((pos, sep, tag))
        }
      }
    }
    if best is Some((pos, sep, tag)) {
      let sid_text = rest[:pos].to_owned()
      let tail = rest[pos + sep.length():].to_owned()
      if tail.trim().is_empty() {
        if tag == 0 || tag == 1 {
          raise EmptyPolicyPath(raw_key)
        } else {
          raise EmptyPolicyLabel(raw_key)
        }
      }
      if (tag == 0 || tag == 1) && is_absolute_policy_path(tail) {
        raise AbsolutePolicyPath(raw_key)
      }
      let source = @app.SourceId::SourceId(sid_text) catch {
        _ => raise InvalidBundleSourceId(key=raw_key, source=sid_text)
      }
      match tag {
        0 => return BundleYamlPack(source~, path=non_empty_segment(tail))
        1 => return BundleRegoPolicy(source~, path=non_empty_segment(tail))
        2 =>
          return BuiltInEnginePolicy(label=non_empty_segment("profile \{tail}"))
        _ =>
          return BuiltInEnginePolicy(
            label=non_empty_segment("built-in rule set \{tail}"),
          )
      }
    }
  }
  raise UnrecognizedPolicyKey(raw_key)
}

///|
/// Derives the lightweight `WireRuleDefinitionKind` metadata for a rule's
/// policy key in `read_rule_plan`.
pub fn definition_kind_for_policy_key(
  policy_key : String,
) -> @app.WireRuleDefinitionKind? {
  let parsed : ParsedRulePolicyKey? = Some(ParsedRulePolicyKey(policy_key)) catch {
    _ => None
  }
  match parsed {
    Some(RootYamlPack(..) | BundleYamlPack(..)) => Some(YamlRulePack)
    Some(RootRegoPolicy(..) | BundleRegoPolicy(..)) => Some(RegoPolicy)
    Some(GatePolicyKey) => Some(BuiltInRego)
    Some(BuiltInEnginePolicy(..)) | None => None
  }
}

///|
fn make_line_span(start_line : Int32, end_line : Int32) -> @app.WireLineSpan? {
  Some(@app.WireLineSpan(start_line~, end_line~)) catch {
    _ => None
  }
}

///|
/// Splits text into LF-normalized lines, dropping a single trailing empty line
/// caused by a terminating newline.
fn split_source_lines(raw : String) -> Array[String] {
  let normalized = raw
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
  let lines : Array[String] = normalized
    .split("\n")
    .map(v => v.to_owned())
    .collect()
  if lines.length() > 1 && lines[lines.length() - 1].is_empty() {
    let _ = lines.pop()
  }
  lines
}

///|
fn slice_lines_inclusive(
  lines : Array[String],
  start_line : Int32,
  end_line : Int32,
) -> String {
  let out : Array[String] = []
  let lo = if start_line < 1 { 1 } else { start_line }
  let hi = if end_line > lines.length() { lines.length() } else { end_line }
  for idx in lo..<=hi {
    out.push(lines[idx - 1])
  }
  out.join("\n")
}

///|
fn leading_spaces(line : String) -> Int32 {
  let mut n = 0
  let len = line.length()
  while n < len && line.code_unit_at(n) == ' ' {
    n += 1
  }
  n
}

///|
fn leading_whitespace_len(line : String) -> Int32 {
  let mut n = 0
  let len = line.length()
  while n < len && (line.code_unit_at(n) == ' ' || line.code_unit_at(n) == '\t') {
    n += 1
  }
  n
}

///|
fn is_blank_or_comment_line(line : String) -> Bool {
  let trimmed = line.trim(chars=" \t")
  trimmed.is_empty() || trimmed.has_prefix("#")
}

///|
/// Strips trailing comments and whitespace from a YAML scalar value, then
/// unquotes single or double quotes when present.
fn parse_yaml_scalar_value(raw : StringView) -> String {
  let trimmed = raw.trim(chars=" \t")
  if trimmed.is_empty() {
    return ""
  }
  let s = trimmed.to_owned()
  let len = s.length()
  if len >= 2 && s.code_unit_at(0) == '"' {
    let mut i = 1
    while i < len {
      let c = s.code_unit_at(i)
      if c == '\\' && i + 1 < len {
        i += 2
      } else if c == '"' {
        return s[1:i].to_owned()
      } else {
        i += 1
      }
    }
  }
  if len >= 2 && s.code_unit_at(0) == '\'' {
    let mut i = 1
    while i < len {
      let c = s.code_unit_at(i)
      if c == '\'' {
        if i + 1 < len && s.code_unit_at(i + 1) == '\'' {
          i += 2
        } else {
          return s[1:i].to_owned().replace_all(old="''", new="'")
        }
      } else {
        i += 1
      }
    }
  }
  for i in 0..<len {
    if s.code_unit_at(i) == '#' &&
      i > 0 &&
      (s.code_unit_at(i - 1) == ' ' || s.code_unit_at(i - 1) == '\t') {
      return s[:i].trim(chars=" \t").to_owned()
    }
  }
  s
}

///|
/// Parses a YAML mapping key and its value substring from `entry` (supporting
/// unquoted `name: ...`, `name : ...`, `"name": ...`, and `'name': ...`).
fn parse_yaml_key_value(entry : StringView) -> (String, StringView)? {
  let s = entry.trim_start(chars=" \t").to_owned()
  let len = s.length()
  if len == 0 {
    return None
  }
  let mut i = 0
  let mut in_double = false
  let mut in_single = false
  let mut colon_pos : Int32? = None
  while i < len {
    let ch = s.code_unit_at(i)
    if in_double {
      if ch == '\\' && i + 1 < len {
        i += 2
        continue
      }
      if ch == '"' {
        in_double = false
      }
      i += 1
      continue
    }
    if in_single {
      if ch == '\'' {
        if i + 1 < len && s.code_unit_at(i + 1) == '\'' {
          i += 2
          continue
        }
        in_single = false
      }
      i += 1
      continue
    }
    if ch == '"' {
      in_double = true
    } else if ch == '\'' {
      in_single = true
    } else if ch == ':' {
      let next_ok = i + 1 == len ||
        s.code_unit_at(i + 1) == ' ' ||
        s.code_unit_at(i + 1) == '\t' ||
        s.code_unit_at(i + 1) == '#'
      if next_ok {
        colon_pos = Some(i)
        break
      }
    }
    i += 1
  }
  guard colon_pos is Some(pos) else { return None }
  let raw_key = s[:pos].trim(chars=" \t")
  let key = parse_yaml_scalar_value(raw_key)
  if key.is_empty() {
    return None
  }
  Some((key, s[pos + 1:]))
}

///|
/// Extracts the top-level `name` value from a single-line or multi-line YAML
/// flow mapping (`{ ... }`), respecting quoted strings and nested `{}` / `[]`.
fn extract_flow_rule_name(flow : StringView) -> String? {
  let text = flow.trim(chars=" \t").to_owned()
  let len = text.length()
  guard len >= 2 && text.code_unit_at(0) == '{' else { return None }
  let entries : Array[String] = []
  let mut brace_depth = 0
  let mut bracket_depth = 0
  let mut in_double = false
  let mut in_single = false
  let mut entry_start = 1
  let mut i = 0
  while i < len {
    let ch = text.code_unit_at(i)
    if in_double {
      if ch == '\\' && i + 1 < len {
        i += 2
        continue
      }
      if ch == '"' {
        in_double = false
      }
      i += 1
      continue
    }
    if in_single {
      if ch == '\'' {
        if i + 1 < len && text.code_unit_at(i + 1) == '\'' {
          i += 2
          continue
        }
        in_single = false
      }
      i += 1
      continue
    }
    if ch == '"' {
      in_double = true
    } else if ch == '\'' {
      in_single = true
    } else if ch == '{' {
      brace_depth += 1
    } else if ch == '}' {
      if brace_depth == 1 && bracket_depth == 0 {
        entries.push(text[entry_start:i].to_owned())
        break
      }
      if brace_depth > 0 {
        brace_depth -= 1
      }
    } else if ch == '[' {
      bracket_depth += 1
    } else if ch == ']' {
      if bracket_depth > 0 {
        bracket_depth -= 1
      }
    } else if ch == ',' && brace_depth == 1 && bracket_depth == 0 {
      entries.push(text[entry_start:i].to_owned())
      entry_start = i + 1
    }
    i += 1
  }
  for entry in entries {
    match parse_yaml_key_value(entry[:]) {
      Some(("name", raw_val)) => {
        let val = parse_yaml_scalar_value(raw_val)
        if !val.is_empty() {
          return Some(val)
        }
      }
      _ => ()
    }
  }
  None
}

///|
/// Strips a line comment outside quoted strings so multi-line YAML flow
/// mappings can be joined safely.
fn strip_yaml_line_comment(line : String) -> String {
  let len = line.length()
  let mut i = 0
  let mut in_double = false
  let mut in_single = false
  while i < len {
    let ch = line.code_unit_at(i)
    if in_double {
      if ch == '\\' && i + 1 < len {
        i += 2
        continue
      }
      if ch == '"' {
        in_double = false
      }
      i += 1
      continue
    }
    if in_single {
      if ch == '\'' {
        if i + 1 < len && line.code_unit_at(i + 1) == '\'' {
          i += 2
          continue
        }
        in_single = false
      }
      i += 1
      continue
    }
    if ch == '"' {
      in_double = true
    } else if ch == '\'' {
      in_single = true
    } else if ch == '#' &&
      (
        i == 0 ||
        line.code_unit_at(i - 1) == ' ' ||
        line.code_unit_at(i - 1) == '\t'
      ) {
      return line[:i].trim_end(chars=" \t").to_owned()
    }
    i += 1
  }
  line
}

///|
/// Joins a YAML sequence item that starts with a flow mapping `{` across lines
/// `[start_idx, end_idx]` for quote/brace-aware flow parsing.
fn join_yaml_flow_item(
  lines : Array[String],
  start_idx : Int32,
  end_idx : Int32,
  first_tail : StringView,
) -> String {
  let parts : Array[String] = [strip_yaml_line_comment(first_tail.to_owned())]
  for idx in (start_idx + 1)..<=end_idx {
    parts.push(strip_yaml_line_comment(lines[idx]).trim(chars=" \t").to_owned())
  }
  parts.join(" ")
}

///|
/// Reports whether a YAML rule-pack sequence item slice `[start_idx, end_idx]`
/// (0-based inclusive) declares `name: <rule_name>` at the item's mapping level.
fn yaml_item_matches_rule_name(
  lines : Array[String],
  start_idx : Int32,
  end_idx : Int32,
  item_indent : Int32,
  rule_name : String,
) -> Bool {
  let first = lines[start_idx]
  let after_dash = first[item_indent + 1:].trim_start(chars=" \t")
  if after_dash.has_prefix("{") {
    let joined = join_yaml_flow_item(lines, start_idx, end_idx, after_dash)
    return extract_flow_rule_name(joined[:]) == Some(rule_name)
  }
  match parse_yaml_key_value(after_dash) {
    Some(("name", raw_val)) =>
      if parse_yaml_scalar_value(raw_val) == rule_name {
        return true
      }
    _ => ()
  }
  let mut mapping_indent : Int32? = None
  if !after_dash.is_empty() && !after_dash.has_prefix("#") {
    let rest_offset = first.length() - after_dash.length()
    mapping_indent = Some(rest_offset)
  }
  let mut i = start_idx + 1
  while i <= end_idx {
    let line = lines[i]
    if is_blank_or_comment_line(line) {
      i += 1
      continue
    }
    let ind = leading_spaces(line)
    let key_indent = match mapping_indent {
      Some(m) => m
      None => {
        let first_content = line[ind:].trim_start(chars=" \t")
        if first_content.has_prefix("{") {
          let joined = join_yaml_flow_item(lines, i, end_idx, first_content)
          return extract_flow_rule_name(joined[:]) == Some(rule_name)
        }
        mapping_indent = Some(ind)
        ind
      }
    }
    if ind == key_indent {
      let content = line[ind:].trim_start(chars=" \t")
      match parse_yaml_key_value(content) {
        Some(("name", raw_val)) =>
          return parse_yaml_scalar_value(raw_val) == rule_name
        _ => ()
      }
    }
    i += 1
  }
  false
}

///|
/// Trims trailing blank lines and trailing sibling-level comment lines
/// (indented at or before `dash_indent`) from a YAML item end index while
/// preserving comments indented inside block scalars such as `rego: |`.
fn trim_yaml_item_end(
  lines : Array[String],
  start_idx : Int32,
  raw_end : Int32,
  dash_indent : Int32,
) -> Int32 {
  let mut end = raw_end
  while end > start_idx {
    let line = lines[end]
    let trimmed = line.trim(chars=" \t")
    if trimmed.is_empty() {
      end -= 1
    } else if trimmed.has_prefix("#") && leading_spaces(line) <= dash_indent {
      end -= 1
    } else {
      break
    }
  }
  end
}

///|
/// Locates the 1-based inclusive line span of `rule_name` under the top-level
/// `rules:` sequence of a YAML rule pack.
fn locate_yaml_rule_span(
  lines : Array[String],
  rule_name : String,
) -> @app.WireLineSpan? {
  let mut rules_line : Int32? = None
  for i in 0..<lines.length() {
    let line = lines[i]
    if leading_spaces(line) == 0 {
      let trimmed = line.trim(chars=" \t")
      if trimmed == "rules:" ||
        trimmed.has_prefix("rules: ") ||
        trimmed.has_prefix("rules:\t") ||
        trimmed.has_prefix("rules:#") {
        rules_line = Some(i)
        break
      }
    }
  }
  guard rules_line is Some(rules_idx) else { return None }

  let mut section_end = lines.length() - 1
  let mut i = rules_idx + 1
  while i < lines.length() {
    let line = lines[i]
    if !is_blank_or_comment_line(line) &&
      leading_spaces(line) == 0 &&
      !line.has_prefix("-") {
      section_end = i - 1
      break
    }
    i += 1
  }

  let mut item_indent : Int32? = None
  let mut j = rules_idx + 1
  while j <= section_end {
    let line = lines[j]
    if !is_blank_or_comment_line(line) {
      let ind = leading_spaces(line)
      let rest = line[ind:]
      if rest == "-" || rest.has_prefix("- ") || rest.has_prefix("-\t") {
        item_indent = Some(ind)
        break
      } else {
        return None
      }
    }
    j += 1
  }
  guard item_indent is Some(dash_indent) else { return None }

  let starts : Array[Int32] = []
  let mut k = j
  while k <= section_end {
    let line = lines[k]
    if !is_blank_or_comment_line(line) {
      let ind = leading_spaces(line)
      if ind == dash_indent {
        let rest = line[ind:]
        if rest == "-" || rest.has_prefix("- ") || rest.has_prefix("-\t") {
          starts.push(k)
        }
      }
    }
    k += 1
  }

  for s_idx in 0..<starts.length() {
    let start_i = starts[s_idx]
    let raw_end = if s_idx + 1 < starts.length() {
      starts[s_idx + 1] - 1
    } else {
      section_end
    }
    let end_i = trim_yaml_item_end(lines, start_i, raw_end, dash_indent)
    if yaml_item_matches_rule_name(
        lines, start_i, end_i, dash_indent, rule_name,
      ) {
      return make_line_span(start_i + 1, end_i + 1)
    }
  }
  None
}

///|
/// Extracts the declarative YAML definition for `rule_name` from a workspace
/// rule pack file.
pub fn extract_yaml_rule_definition(
  path~ : String,
  raw_text~ : String,
  rule_name~ : String,
) -> @app.WireRuleDefinitionReply {
  let origin = make_pack_origin(path)
  match @packs.PackLoad::read(origin, raw_text) {
    Invalid(_, PackError(line~, problem~)) =>
      Unavailable(
        path=Some(path),
        reason="\{path} (line \{line}): \{problem.message()}",
      )
    Loaded(pack) => {
      let found = pack
        .rules()
        .iter()
        .any(r => r.name().to_string() == rule_name)
      guard found else {
        return NotFound(
          reason="Rule `\{rule_name}` is not defined in rule pack `\{path}`.",
        )
      }
      let lines = split_source_lines(raw_text)
      let digest = Some(text_digest_of(raw_text))
      match locate_yaml_rule_span(lines, rule_name) {
        Some(span) =>
          Source(
            kind=YamlRulePack,
            language=Yaml,
            source=slice_lines_inclusive(
              lines,
              span.start_line(),
              span.end_line(),
            ),
            path=Some(path),
            span=Some(span),
            digest~,
            note=None,
          )
        None =>
          Source(
            kind=YamlRulePack,
            language=Yaml,
            source=lines.join("\n"),
            path=Some(path),
            span=make_line_span(1, lines.length()),
            digest~,
            note=Some("Showing full rule pack file."),
          )
      }
    }
  }
}

///|
fn is_rego_ident_start(ch : UInt16) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

///|
fn is_rego_ident_part(ch : UInt16) -> Bool {
  is_rego_ident_start(ch) || (ch >= '0' && ch <= '9')
}

///|
/// Reads the leading Rego rule head name (including dotted ref heads such as
/// `rules.check_a`) on a line whose leading whitespace is at most `max_indent`,
/// stripping an optional `default ` prefix. Returns `None` for deeper indented
/// lines, comments, `package`, `import`, `else`, and `if`.
fn top_level_rego_head_name(line : String, max_indent : Int32) -> String? {
  guard leading_whitespace_len(line) <= max_indent else { return None }
  let trimmed = line.trim(chars=" \t")
  if trimmed.is_empty() || trimmed.has_prefix("#") {
    return None
  }
  let body = if trimmed.has_prefix("default ") ||
    trimmed.has_prefix("default\t") {
    trimmed[7:].trim_start(chars=" \t").to_owned()
  } else {
    trimmed.to_owned()
  }
  if body.is_empty() || !is_rego_ident_start(body.code_unit_at(0)) {
    return None
  }
  let mut i = 1
  while i < body.length() {
    let cu = body.code_unit_at(i)
    if is_rego_ident_part(cu) {
      i += 1
    } else if cu == '.' &&
      i + 1 < body.length() &&
      is_rego_ident_start(body.code_unit_at(i + 1)) {
      i += 2
    } else {
      break
    }
  }
  let word = body[:i].to_owned()
  if word == "package" || word == "import" || word == "else" || word == "if" {
    return None
  }
  Some(word)
}

///|
/// Reports whether a Rego line at `<= max_indent` is a clause continuation
/// (`else` or `if`) belonging to the preceding rule head rather than a new rule.
fn is_top_level_rego_continuation(line : String, max_indent : Int32) -> Bool {
  guard leading_whitespace_len(line) <= max_indent else { return false }
  let trimmed = line.trim(chars=" \t")
  trimmed == "else" ||
  trimmed.has_prefix("else ") ||
  trimmed.has_prefix("else\t") ||
  trimmed.has_prefix("else{") ||
  trimmed.has_prefix("else:") ||
  trimmed.has_prefix("else=") ||
  trimmed == "if" ||
  trimmed.has_prefix("if ") ||
  trimmed.has_prefix("if\t") ||
  trimmed.has_prefix("if{")
}

///|
/// Updates running delimiter depth (`{}`, `[]`, `()`) and multi-line
/// raw-string (`` `...` ``) state across one Rego line while ignoring
/// double-quoted strings and `#` comments outside raw strings.
fn update_rego_brace_depth(
  line : String,
  initial_depth : Int32,
  initial_in_raw : Bool,
) -> (Int32, Bool) {
  let mut depth = initial_depth
  let mut in_raw = initial_in_raw
  let len = line.length()
  let mut i = 0
  let mut in_double = false
  while i < len {
    let ch = line.code_unit_at(i)
    if in_raw {
      if ch == '`' {
        in_raw = false
      }
      i += 1
      continue
    }
    if in_double {
      if ch == '\\' && i + 1 < len {
        i += 2
        continue
      } else if ch == '"' {
        in_double = false
      }
      i += 1
      continue
    }
    if ch == '#' {
      break
    }
    if ch == '"' {
      in_double = true
    } else if ch == '`' {
      in_raw = true
    } else if ch == '{' || ch == '[' || ch == '(' {
      depth += 1
    } else if ch == '}' || ch == ']' || ch == ')' {
      if depth > 0 {
        depth -= 1
      }
    }
    i += 1
  }
  (depth, in_raw)
}

///|
/// Reports whether `line` begins a `# METADATA` block.
fn is_rego_metadata_header(line : String) -> Bool {
  let trimmed = line.trim(chars=" \t")
  trimmed == "# METADATA" ||
  trimmed.has_prefix("# METADATA ") ||
  trimmed.has_prefix("# METADATA\t")
}

///|
/// Locates the 1-based inclusive line span of a standalone Rego rule starting
/// at its `# METADATA` block (`metadata_line`, 1-based).
fn locate_rego_rule_span(
  lines : Array[String],
  metadata_line : Int32,
) -> @app.WireLineSpan? {
  guard metadata_line >= 1 && metadata_line <= lines.length() else {
    return None
  }
  let start_idx = metadata_line - 1
  let mut i = start_idx
  while i < lines.length() {
    let trimmed = lines[i].trim(chars=" \t")
    if trimmed.is_empty() || trimmed.has_prefix("#") {
      i += 1
    } else {
      break
    }
  }
  guard i < lines.length() else { return None }
  let base_indent = leading_whitespace_len(lines[i])
  let target_head = top_level_rego_head_name(lines[i], base_indent)
  let mut depth = 0
  let mut in_raw = false
  let mut end_idx = i
  while i < lines.length() {
    let line = lines[i]
    let trimmed = line.trim(chars=" \t")
    if depth == 0 && !in_raw && i > start_idx {
      if is_rego_metadata_header(line) {
        break
      }
      if !trimmed.is_empty() &&
        !trimmed.has_prefix("#") &&
        leading_whitespace_len(line) <= base_indent &&
        !is_top_level_rego_continuation(line, base_indent) {
        match (target_head, top_level_rego_head_name(line, base_indent)) {
          (Some(expected), Some(actual)) if actual == expected => ()
          _ => if i > end_idx { break }
        }
      }
    }
    let (next_depth, next_in_raw) = update_rego_brace_depth(line, depth, in_raw)
    if in_raw || next_in_raw || next_depth > 0 || depth > 0 {
      end_idx = i
    } else if !trimmed.is_empty() && !trimmed.has_prefix("#") {
      end_idx = i
    }
    depth = next_depth
    in_raw = next_in_raw
    i += 1
  }
  make_line_span(start_idx + 1, end_idx + 1)
}

///|
/// Extracts the declarative Rego definition for `rule_name` from a standalone
/// `.rego` policy file.
pub fn extract_rego_rule_definition(
  path~ : String,
  raw_text~ : String,
  rule_name~ : String,
) -> @app.WireRuleDefinitionReply {
  let origin = make_pack_origin(path)
  match @packs.RegoPolicyLoad::read(origin, raw_text) {
    Invalid(_, PackError(line~, problem~)) =>
      Unavailable(
        path=Some(path),
        reason="\{path} (line \{line}): \{problem.message()}",
      )
    Loaded(policy) => {
      guard policy
        .rules()
        .iter()
        .find_first(r => r.name().to_string() == rule_name)
        is Some(exported) else {
        return NotFound(
          reason="Rule `\{rule_name}` is not exported by Rego policy `\{path}`.",
        )
      }
      let lines = split_source_lines(raw_text)
      let digest = Some(text_digest_of(raw_text))
      match locate_rego_rule_span(lines, exported.line()) {
        Some(span) =>
          Source(
            kind=RegoPolicy,
            language=Rego,
            source=slice_lines_inclusive(
              lines,
              span.start_line(),
              span.end_line(),
            ),
            path=Some(path),
            span=Some(span),
            digest~,
            note=None,
          )
        None =>
          Source(
            kind=RegoPolicy,
            language=Rego,
            source=lines.join("\n"),
            path=Some(path),
            span=make_line_span(1, lines.length()),
            digest~,
            note=Some("Showing full Rego policy file."),
          )
      }
    }
  }
}

///|
/// Extracts the declarative Rego rule block for a built-in `mc.gates` gate
/// (matched by display name such as `"Scorecard Floor"`, Rego rule name such as
/// `"score_floor_ok"`, or `"allow"`).
pub fn extract_gate_definition(name : String) -> @app.WireRuleDefinitionReply {
  let trimmed = name.trim().to_owned()
  let target_rego_rule : String? = if trimmed == "allow" {
    Some("allow")
  } else {
    default_gate_specs
    .iter()
    .find_first(spec => spec.name == trimmed || spec.rego_rule == trimmed)
    .map(spec => spec.rego_rule)
  }
  guard target_rego_rule is Some(rego_rule) else {
    return NotFound(reason="No built-in gate named `\{name}` in `mc.gates`.")
  }
  let lines = split_source_lines(default_gate_policy_text())
  let mut start_idx : Int32? = None
  let mut end_idx : Int32 = 0
  let mut depth = 0
  let mut in_raw = false
  let mut in_target = false
  for i in 0..<lines.length() {
    let line = lines[i]
    let stripped = line.trim(chars=" \t")
    if depth == 0 &&
      !in_raw &&
      !stripped.is_empty() &&
      !stripped.has_prefix("#") &&
      leading_whitespace_len(line) == 0 &&
      !is_top_level_rego_continuation(line, 0) {
      match top_level_rego_head_name(line, 0) {
        Some(head) if head == rego_rule => {
          if start_idx is None {
            start_idx = Some(i)
          }
          in_target = true
          end_idx = i
        }
        _ => if in_target { break }
      }
    }
    let (next_depth, next_in_raw) = update_rego_brace_depth(line, depth, in_raw)
    if in_target {
      if in_raw ||
        next_in_raw ||
        depth > 0 ||
        next_depth > 0 ||
        (!stripped.is_empty() && !stripped.has_prefix("#")) {
        end_idx = i
      }
    }
    depth = next_depth
    in_raw = next_in_raw
  }
  guard start_idx is Some(s_idx) &&
    make_line_span(s_idx + 1, end_idx + 1) is Some(span) else {
    return NotFound(
      reason="Gate rule `\{rego_rule}` could not be located in `mc.gates`.",
    )
  }
  Source(
    kind=BuiltInRego,
    language=Rego,
    source=slice_lines_inclusive(lines, span.start_line(), span.end_line()),
    path=None,
    span=Some(span),
    digest=Some(default_gate_policy_digest()),
    note=Some("Built-in mc.gates Rego policy"),
  )
}
