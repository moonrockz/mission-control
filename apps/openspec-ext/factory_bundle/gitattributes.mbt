///|
/// One required `.gitattributes` LF rule for managed Mission Control files.
#derive(Eq, Debug)
pub struct LfRule {
  priv pattern : String
}

///|
/// The glob or path pattern of the LF rule.
pub fn LfRule::pattern(self : LfRule) -> String {
  self.pattern
}

///|
/// The canonical `.gitattributes` line for this rule (`<pattern> text eol=lf`).
pub fn LfRule::line(self : LfRule) -> String {
  "\{self.pattern} text eol=lf"
}

///|
/// Canonical `.gitattributes` LF rules required for the installed managed
/// bundles in a repository.
pub fn required_lf_rules(
  agents : ArrayView[Agent],
  openspec_schema~ : @extension.SchemaName? = None,
  include_factory~ : Bool = true,
) -> Array[LfRule] {
  let rules : Array[LfRule] = []
  if include_factory {
    rules.push({ pattern: ".agents/skills/**", })
    rules.push({ pattern: ".agents/factory/**", })
    rules.push({ pattern: ".config/factory.lock.json", })
    for agent in Agent::all() {
      if agents.contains(agent) {
        if agent.wrapper_folder() is Some(folder) {
          rules.push({ pattern: "\{folder}/skills/**", })
        }
      }
    }
  }
  if openspec_schema is Some(schema) {
    rules.push({ pattern: "openspec/schemas/\{schema.text()}/**", })
    rules.push({ pattern: "openspec/extensions.lock.json", })
  }
  rules
}

///|
/// Whether a `.gitattributes` pattern `candidate` covers `target`.
fn pattern_covers(target : String, candidate : String) -> Bool {
  if candidate == target || candidate == "*" || candidate == "**" {
    return true
  }
  if candidate.has_suffix("/**") {
    let prefix = candidate[:candidate.length() - 2].to_owned()
    return target.has_prefix(prefix)
  }
  false
}

///|
fn split_attr_tokens(line : String) -> Array[String] {
  let tokens : Array[String] = []
  let buf = StringBuilder()
  for c in line {
    if c == ' ' || c == '\t' {
      let token = buf.to_string()
      if !token.is_empty() {
        tokens.push(token)
        buf.reset()
      }
    } else {
      buf.write_char(c)
    }
  }
  let tail = buf.to_string()
  if !tail.is_empty() {
    tokens.push(tail)
  }
  tokens
}

///|
/// Return the required LF rules not currently satisfied by `existing`
/// `.gitattributes` text. Evaluates lines in order so later overrides (`-text`,
/// `binary`, `eol=crlf`) cancel earlier LF rules.
pub fn missing_lf_rules(
  existing : String?,
  required : ArrayView[LfRule],
) -> Array[LfRule] {
  if required.is_empty() {
    return []
  }
  let covered : Array[Bool] = Array::make(required.length(), false)
  if existing is Some(text) {
    for raw in text.split("\n") {
      let line = raw.trim(chars=" \t\r").to_owned()
      if line.is_empty() || line.has_prefix("#") {
        continue
      }
      let tokens = split_attr_tokens(line)
      if tokens.length() < 2 {
        continue
      }
      let pattern = tokens[0]
      let attrs = tokens[1:]
      let sets_lf = attrs.contains("eol=lf")
      let disables_lf = attrs.contains("-text") ||
        attrs.contains("binary") ||
        attrs.contains("eol=crlf")
      if !sets_lf && !disables_lf {
        continue
      }
      for i, rule in required {
        if pattern_covers(rule.pattern, pattern) {
          if disables_lf {
            covered[i] = false
          } else if sets_lf {
            covered[i] = true
          }
        }
      }
    }
  }
  let missing : Array[LfRule] = []
  for i, rule in required {
    if !covered[i] {
      missing.push(rule)
    }
  }
  missing
}

///|
/// Return updated `.gitattributes` text with all missing LF rules appended, or
/// `None` when `existing` already satisfies every required rule. Preserves all
/// existing lines and comments untouched.
pub fn merge_lf_rules(
  existing : String?,
  required : ArrayView[LfRule],
) -> String? {
  let missing = missing_lf_rules(existing, required)
  if missing.is_empty() {
    return None
  }
  let appended = missing.map(r => r.line()).join("\n") + "\n"
  match existing {
    None => Some(appended)
    Some(text) if text.is_empty() => Some(appended)
    Some(text) => {
      let sep = if text.has_suffix("\n") { "" } else { "\n" }
      Some(text + sep + appended)
    }
  }
}
