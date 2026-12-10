// Canonical YAML flow text for parsed pack selectors and checks, and check
// descriptions for non-pack rules (LIB-2).

///|
fn needs_yaml_flow_quotes(text : String) -> Bool {
  if text.is_empty() {
    return true
  }
  let first = text.code_unit_at(0)
  let last = text.code_unit_at(text.length() - 1)
  if first == 32 || first == 9 || last == 32 || last == 9 {
    return true
  }
  if first == 45 || // '-'
    first == 63 || // '?'
    first == 33 || // '!'
    first == 38 || // '&'
    first == 42 || // '*'
    first == 124 || // '|'
    first == 62 || // '>'
    first == 37 || // '%'
    first == 64 || // '@'
    first == 96 { // '`'
    return true
  }
  for c in text {
    if c < ' ' ||
      c == '\u{7f}' ||
      c == ',' ||
      c == '[' ||
      c == ']' ||
      c == '{' ||
      c == '}' ||
      c == ':' ||
      c == '#' ||
      c == '"' ||
      c == '\'' ||
      c == '\\' ||
      c == '\n' ||
      c == '\r' ||
      c == '\t' {
      return true
    }
  }
  false
}

///|
fn hex_nibble(n : Int32) -> Char {
  let d = n & 0xf
  if d < 10 {
    Int32::unsafe_to_char(48 + d)
  } else {
    Int32::unsafe_to_char(87 + d)
  }
}

///|
fn yaml_flow_scalar(text : String) -> String {
  if !needs_yaml_flow_quotes(text) {
    return text
  }
  let buf = StringBuilder()
  buf.write_char('"')
  for c in text {
    match c {
      '\\' => buf.write_string("\\\\")
      '"' => buf.write_string("\\\"")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ if c < ' ' || c == '\u{7f}' => {
        let code = c.to_int()
        buf.write_string("\\x")
        buf.write_char(hex_nibble(code >> 4))
        buf.write_char(hex_nibble(code))
      }
      _ => buf.write_char(c)
    }
  }
  buf.write_char('"')
  buf.to_string()
}

///|
fn compare_ranked_entry(
  a : (Int32, String, String),
  b : (Int32, String, String),
) -> Int32 {
  let c0 = a.0.compare(b.0)
  if c0 != 0 {
    return c0
  }
  let c1 = a.1.lexical_compare(b.1)
  if c1 != 0 {
    return c1
  }
  a.2.lexical_compare(b.2)
}

///|
fn format_fact_mapping(
  facts : ReadOnlyArray[(@view.FactKey, String)],
) -> String {
  if facts.is_empty() {
    return "{}"
  }
  let entries : Array[(Int32, String, String)] = facts
    .iter()
    .map(p => {
      let rank = if p.0.is_type() { 0 } else { 1 }
      (rank, p.0.as_str(), p.1)
    })
    .collect()
  entries.sort_by(compare_ranked_entry)
  let parts = entries.map(e => {
    "\{yaml_flow_scalar(e.1)}: \{yaml_flow_scalar(e.2)}"
  })
  "{ \{parts.join(", ")} }"
}

///|
fn filter_ranked_entry(filter : @okf.Filter) -> (Int32, String, String) {
  match filter {
    TypeIs(t) => (0, "type", t.to_string())
    StatusIs(s) => (1, "status", s.to_string())
    HasTag(t) => (2, "tag", t)
    InBundle(b) => (3, "bundle", b.to_string())
    Current => (4, "current", "true")
    FieldIs(k, v) => (5, k.to_string(), v)
  }
}

///|
/// Formats a parsed pack `Selector` in canonical YAML flow form: document keys
/// first in fixed order (`type`, `status`, `tag`, `bundle`, `current`, then
/// frontmatter field keys in code point order), followed by `part` last.
fn selector_flow_text(sel : Selector) -> String {
  let entries : Array[(Int32, String, String)] = sel.filters
    .iter()
    .map(filter_ranked_entry)
    .collect()
  entries.sort_by(compare_ranked_entry)
  let parts : Array[String] = entries.map(e => {
    "\{yaml_flow_scalar(e.1)}: \{yaml_flow_scalar(e.2)}"
  })
  if sel.part is Some(facts) {
    parts.push("part: \{format_fact_mapping(facts)}")
  }
  if parts.is_empty() {
    "{}"
  } else {
    "{ \{parts.join(", ")} }"
  }
}

///|
/// Formats a parsed pack `Check` in canonical YAML flow form.
fn check_flow_text(chk : Check) -> String {
  match chk {
    Require(fields) => {
      let items = fields
        .iter()
        .map(f => yaml_flow_scalar(f.to_string()))
        .collect()
      "require: { fields: [\{items.join(", ")}] }"
    }
    OneOf(field, values) => {
      let items = values.iter().map(yaml_flow_scalar).collect()
      "field: \{yaml_flow_scalar(field.to_string())}, one-of: [\{items.join(", ")}]"
    }
    Links(to~, min~, max~) =>
      match max {
        Some(m) =>
          "links: { to: \{selector_flow_text(to)}, min: \{min}, max: \{m} }"
        None => "links: { to: \{selector_flow_text(to)}, min: \{min} }"
      }
    Unique(field) => "unique: \{yaml_flow_scalar(field.to_string())}"
    Section(heading) => "section: \{yaml_flow_scalar(heading)}"
    Parts(of~, min~, max~) =>
      match max {
        Some(m) =>
          "parts: { of: \{format_fact_mapping(of)}, min: \{min}, max: \{m} }"
        None => "parts: { of: \{format_fact_mapping(of)}, min: \{min} }"
      }
    Rego(rc) =>
      "rego: { rule: \{yaml_flow_scalar(rc.rule_name())}, budget: \{rc.budget().limit()} }"
    Extension(name) => "extension: \{name}"
  }
}

///|
/// Display check text for a standalone Rego policy rule.
fn rego_policy_check_text(
  policy : RegoPolicy,
  rule : RegoExportedRule,
) -> String {
  let full = rule.rego_path.iter().collect().join(".")
  let prefix = policy.package_name + "."
  let local_name = if full.has_prefix(prefix) {
    full[prefix.length():].to_owned()
  } else {
    full
  }
  "Rego rule \{local_name} of \{policy.origin.to_string()}"
}
