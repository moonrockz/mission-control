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
/// Whether a `.gitattributes` pattern `candidate` covers the entire `target`.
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
/// Simple `*` wildcard matcher against a single path or basename segment.
fn wildcard_match(pattern : String, text : String) -> Bool {
  let p = pattern.to_array()
  let t = text.to_array()
  let mut pi = 0
  let mut ti = 0
  let mut star_pi = -1
  let mut star_ti = 0
  while ti < t.length() {
    if pi < p.length() && (p[pi] == '?' || p[pi] == t[ti]) {
      pi += 1
      ti += 1
    } else if pi < p.length() && p[pi] == '*' {
      star_pi = pi
      star_ti = ti
      pi += 1
    } else if star_pi >= 0 {
      pi = star_pi + 1
      star_ti += 1
      ti = star_ti
    } else {
      return false
    }
  }
  while pi < p.length() && p[pi] == '*' {
    pi += 1
  }
  pi == p.length()
}

///|
/// Representative managed file names that can live under a managed subtree.
let managed_sample_names : ReadOnlyArray[String] = [
  "SKILL.md", "profile.md", "schema.yaml", "config.yaml", "LICENSE", "proposal.md",
  "design.md", "spec.md", "tasks.md", "factory.lock.json", "extensions.lock.json",
]

///|
/// Return the basename (after the last `/`) of `path`.
fn basename_of(path : String) -> String {
  match path.rev_find("/") {
    Some(idx) => path[idx + 1:].to_owned()
    None => path
  }
}

///|
/// Whether a `.gitattributes` pattern `candidate` can match any managed file
/// inside `target` (either a narrower subtree/file pattern inside `target`, or
/// an unanchored/basename/recursive glob matching managed text files).
fn pattern_affects_target(target : String, candidate : String) -> Bool {
  if pattern_covers(target, candidate) {
    return true
  }
  if target.has_suffix("/**") {
    let prefix = target[:target.length() - 2].to_owned()
    if candidate.has_prefix(prefix) {
      return true
    }
    if !candidate.contains("/") {
      return managed_sample_names
        .iter()
        .any(name => wildcard_match(candidate, name))
    }
    if candidate.has_prefix("**/") {
      let rest = candidate[3:].to_owned()
      return !rest.contains("/") &&
        managed_sample_names.iter().any(name => wildcard_match(rest, name))
    }
    false
  } else {
    if !candidate.contains("/") {
      return wildcard_match(candidate, basename_of(target))
    }
    if candidate.has_prefix("**/") {
      let rest = candidate[3:].to_owned()
      if !rest.contains("/") {
        return wildcard_match(rest, basename_of(target))
      }
    }
    wildcard_match(candidate, target)
  }
}

///|
/// Effective attribute state tracked independently for one required LF rule.
priv struct RuleAttrState {
  mut text_disabled : Bool
  mut eol_lf : Bool
  mut narrower_override : Bool
}

///|
fn RuleAttrState::satisfied(self : RuleAttrState) -> Bool {
  !self.text_disabled && self.eol_lf && !self.narrower_override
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
/// `.gitattributes` text. Evaluates lines in order, tracks `text` and `eol`
/// attributes independently, and detects narrower overrides inside managed
/// subtrees (such as `.agents/skills/code-review/** eol=crlf` or `*.md -text`).
pub fn missing_lf_rules(
  existing : String?,
  required : ArrayView[LfRule],
) -> Array[LfRule] {
  if required.is_empty() {
    return []
  }
  let states : Array[RuleAttrState] = Array::makei(required.length(), _ => {
    text_disabled: false,
    eol_lf: false,
    narrower_override: false,
  })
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
      let mut text_effect : Int32 = 0 // 1 = enabled/unspecified, -1 = disabled
      let mut eol_effect : Int32 = 0 // 1 = lf, -1 = crlf/unset
      for attr in attrs {
        match attr {
          "text" | "text=auto" | "!text" => text_effect = 1
          "-text" | "binary" => text_effect = -1
          "eol=lf" => eol_effect = 1
          "eol=crlf" | "-eol" | "!eol" => eol_effect = -1
          _ => ()
        }
      }
      if text_effect == 0 && eol_effect == 0 {
        continue
      }
      for i, rule in required {
        if pattern_covers(rule.pattern, pattern) {
          if text_effect < 0 {
            states[i].text_disabled = true
          } else if text_effect > 0 {
            states[i].text_disabled = false
          }
          if eol_effect < 0 {
            states[i].eol_lf = false
          } else if eol_effect > 0 {
            states[i].eol_lf = true
          }
          if !states[i].text_disabled && states[i].eol_lf {
            states[i].narrower_override = false
          }
        } else if pattern_affects_target(rule.pattern, pattern) {
          if text_effect < 0 || eol_effect < 0 {
            states[i].narrower_override = true
          }
        }
      }
    }
  }
  let missing : Array[LfRule] = []
  for i, rule in required {
    if !states[i].satisfied() {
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
