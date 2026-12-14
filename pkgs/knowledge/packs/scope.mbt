///|
/// Closed classification of document kinds addressable by a `kind:` selector.
#derive(Eq, Debug)
pub(all) enum TargetKind {
  /// Root `index.md` of an OKF bundle.
  RootIndex
  /// Sub-index `index.md` inside an OKF bundle.
  SubIndex
  /// Chronological log document (`log.md`).
  Log
  /// Typed concept document inside an OKF bundle.
  Concept
  /// Untyped or non-concept Markdown document inside an OKF bundle.
  NonConcept
  /// Unbundled Markdown file outside every OKF bundle.
  Stray
}

///|
pub extend TargetKind with Eq::{equal, not_equal}

///|
pub extend TargetKind with @debug.Debug::{to_repr}

///|
/// Parses a canonical `kind:` selector operand into a `TargetKind`.
pub fn TargetKind::parse(value : String) -> TargetKind? {
  match value {
    "root_index" => Some(RootIndex)
    "sub_index" => Some(SubIndex)
    "log" => Some(Log)
    "concept" => Some(Concept)
    "non_concept" => Some(NonConcept)
    "stray" => Some(Stray)
    _ => None
  }
}

///|
/// Formats a `TargetKind` in its canonical `kind:` operand spelling.
pub fn TargetKind::text(self : TargetKind) -> String {
  match self {
    RootIndex => "root_index"
    SubIndex => "sub_index"
    Log => "log"
    Concept => "concept"
    NonConcept => "non_concept"
    Stray => "stray"
  }
}

///|
/// Maps a bundled `@okf.DocKind` into its corresponding `TargetKind`.
pub fn TargetKind::of_doc_kind(kind : @okf.DocKind) -> TargetKind {
  match kind {
    RootIndex => RootIndex
    SubIndex => SubIndex
    Log => Log
    Concept => Concept
    NonConcept => NonConcept
  }
}

///|
/// Typed error returned when parsing a `TargetSelector` fails.
#derive(Eq, Debug)
pub(all) suberror TargetSelectorError {
  /// The selector did not contain a single `tag:operand` separator.
  MissingPrefix(String)
  /// The selector prefix was not one of `bundle`, `kind`, `tree`, or `path`.
  UnknownPrefix(String)
  /// The selector operand contained an invalid path segment, separator, or NUL.
  InvalidPath(String)
  /// A wildcard (`*`) appeared in a non-`path:` selector.
  DisallowedWildcard(String)
  /// The `kind:` operand was not a recognized `TargetKind`.
  UnknownKind(String)
}

///|
pub extend TargetSelectorError with Eq::{equal, not_equal}

///|
pub extend TargetSelectorError with @debug.Debug::{to_repr}

///|
/// Returns a concise explanation of why a selector could not be parsed.
pub fn TargetSelectorError::message(self : TargetSelectorError) -> String {
  match self {
    MissingPrefix(raw) =>
      "selector '\{raw}' must use a bundle:, tree:, kind:, or path: prefix"
    UnknownPrefix(raw) =>
      "selector '\{raw}' uses an unknown prefix; expected bundle:, tree:, kind:, or path:"
    InvalidPath(raw) =>
      "selector '\{raw}' contains an empty, relative, or invalid path segment"
    DisallowedWildcard(raw) =>
      "selector '\{raw}' cannot use '*' outside path: selectors"
    UnknownKind(raw) =>
      "selector '\{raw}' uses an unknown kind; expected root_index, sub_index, log, concept, non_concept, or stray"
  }
}

///|
/// Validated rule-scope target selector matching bundles, kinds, subtrees, or
/// workspace-relative path globs.
#derive(Eq, Debug)
pub enum TargetSelector {
  /// Matches documents owned by the bundle with the exact label.
  Bundle(String)
  /// Matches documents or strays with the exact `TargetKind`.
  Kind(TargetKind)
  /// Matches paths equal to the directory prefix or descending under it.
  Tree(String)
  /// Matches workspace-relative paths against a bounded `*`/`**` glob pattern.
  Path(String)
}

///|
pub extend TargetSelector with Eq::{equal, not_equal}

///|
pub extend TargetSelector with @debug.Debug::{to_repr}

///|
/// Parses and validates a canonical `TargetSelector` string, raising a typed
/// `TargetSelectorError` on malformed input.
pub fn TargetSelector::TargetSelector(
  value : String,
) -> TargetSelector raise TargetSelectorError {
  guard value.split(":").map(v => v.to_owned()).collect() is [tag, operand] else {
    raise MissingPrefix(value)
  }
  guard tag is ("bundle" | "kind" | "tree" | "path") else {
    raise UnknownPrefix(value)
  }
  guard !operand.contains("\\") &&
    !operand.contains("\u0000") &&
    !operand
    .split("/")
    .any(s => {
      s == "" ||
      (s == "." && !(tag == "bundle" && operand == ".")) ||
      s == ".." ||
      (s.contains("**") && s != "**")
    }) else {
    raise InvalidPath(value)
  }
  if tag != "path" && operand.contains("*") {
    raise DisallowedWildcard(value)
  }
  match tag {
    "bundle" => Bundle(operand)
    "kind" =>
      match TargetKind::parse(operand) {
        Some(kind) => Kind(kind)
        None => raise UnknownKind(value)
      }
    "tree" => Tree(operand)
    "path" => Path(operand)
    _ => raise UnknownPrefix(value)
  }
}

///|
/// Parses a canonical `TargetSelector` string, returning `None` when invalid.
pub fn TargetSelector::parse(value : String) -> TargetSelector? {
  Some(TargetSelector(value)) catch {
    _ => None
  }
}

///|
/// Formats this selector in its canonical `tag:operand` spelling.
pub fn TargetSelector::text(self : TargetSelector) -> String {
  match self {
    Bundle(v) => "bundle:" + v
    Kind(v) => "kind:" + v.text()
    Tree(v) => "tree:" + v
    Path(v) => "path:" + v
  }
}

///|
// Each row records which prefixes match. A star either consumes nothing
// or extends its own match by one element.
fn[T : Eq] wildcard(
  pattern : Array[T],
  input : Array[T],
  star : T,
  matches : (T, T) -> Bool,
) -> Bool {
  let row = Array::make(input.length() + 1, false)
  row[0] = true
  for token in pattern {
    if token == star {
      for i in 0..<input.length() {
        row[i + 1] = row[i + 1] || row[i]
      }
    } else {
      for i = input.length(); i > 0; i = i - 1 {
        row[i] = row[i - 1] && matches(token, input[i - 1])
      }
      row[0] = false
    }
  }
  row[input.length()]
}

///|
/// Evaluates whether this selector matches a candidate subject identified by
/// workspace-relative `path`, optional owning `bundle` label, and `TargetKind`.
pub fn TargetSelector::matches(
  self : TargetSelector,
  path : String,
  bundle : String?,
  kind : TargetKind,
) -> Bool {
  match self {
    Bundle(label) => bundle == Some(label)
    Kind(k) => k == kind
    Tree(root) => path == root || path.has_prefix(root + "/")
    Path(pattern) =>
      !path.is_empty() &&
      wildcard(
        pattern.split("/").collect(),
        path.split("/").collect(),
        "**"[:],
        (p, s) => {
          if p.contains("*") {
            wildcard(p.iter().collect(), s.iter().collect(), '*', (a, b) => {
              a == b
            })
          } else {
            p == s
          }
        },
      )
  }
}

///|
/// Identifies which scope list a `ScopeSetting` configures.
#derive(Eq, Debug)
pub(all) enum ScopeField {
  /// Positive target confinement list (`kb.scope.<rule>.targets`).
  Targets(@knowledge.RuleName)
  /// Per-rule exclusion list (`kb.scope.<rule>.exclude`).
  Exclude(@knowledge.RuleName)
  /// Shared workspace exclusion list (`kb.exclude`).
  Shared
}

///|
pub extend ScopeField with Eq::{equal, not_equal}

///|
pub extend ScopeField with @debug.Debug::{to_repr}

///|
/// Outcome recorded for one layer's scope decision during `RulePlan::merge`.
#derive(Eq, Debug)
pub(all) enum ScopeOutcome {
  /// The scope setting was permitted and accepted by the merge.
  Applied
  /// The scope setting was refused by the layer permit rules.
  Refused
}

///|
pub extend ScopeOutcome with Eq::{equal, not_equal}

///|
pub extend ScopeOutcome with @debug.Debug::{to_repr}

///|
/// Parsed selector list for one `ScopeField` together with its optional origin file.
#derive(Eq, Debug)
pub(all) struct ScopeSetting {
  /// Target, per-rule exclusion, or shared exclusion field.
  field : ScopeField
  /// Validated selectors configured for `field`.
  selectors : ReadOnlyArray[TargetSelector]
  /// Optional configuration file path that contributed this setting.
  origin : String?
}

///|
pub extend ScopeSetting with Eq::{equal, not_equal}

///|
pub extend ScopeSetting with @debug.Debug::{to_repr}

///|
/// One layer's recorded scope decision on a `PlannedRule`.
#derive(Eq, Debug)
pub(all) struct ScopeDecision {
  /// The scope setting proposed by `layer`.
  setting : ScopeSetting
  /// The policy layer that proposed `setting`.
  layer : LayerOrigin
  /// Whether the merge applied or refused `setting`.
  outcome : ScopeOutcome
}

///|
pub extend ScopeDecision with Eq::{equal, not_equal}

///|
pub extend ScopeDecision with @debug.Debug::{to_repr}

///|
fn decode_scope(
  key : String,
  value : RawSetting,
  field : ScopeField,
  origin : (String) -> String?,
  problem : (String, String) -> Unit,
  out : Array[ScopeSetting],
) -> Unit {
  guard value is List(items) else {
    problem(key, key + " must be a list of selectors")
    return
  }
  let selectors = []
  for item in items {
    guard item is Text(s) else {
      problem(key, key + " must contain selector strings")
      return
    }
    let selector = TargetSelector(s) catch {
      err => {
        problem(key, key + ": " + err.message())
        return
      }
    }
    selectors.push(selector)
  }
  out.push({
    field,
    selectors: ReadOnlyArray::from_array(selectors),
    origin: origin(key),
  })
}

///|
fn decode_rule_scopes(
  key : String,
  value : RawSetting,
  origin : (String) -> String?,
  problem : (String, String) -> Unit,
  out : Array[ScopeSetting],
) -> Unit {
  guard value is Map(rules) else {
    problem(key, key + " must map rule names to settings")
    return
  }
  for pair in rules {
    let prefix = key + "." + pair.0
    let rule = Some(@knowledge.RuleName(pair.0)) catch { _ => None }
    guard rule is Some(name) && pair.1 is Map(settings) else {
      problem(prefix, prefix + " needs a rule name and a map of settings")
      continue
    }
    let start = out.length()
    for item in settings {
      let k = prefix + "." + item.0
      match item.0 {
        "targets" =>
          decode_scope(k, item.1, Targets(name), origin, problem, out)
        "exclude" =>
          decode_scope(k, item.1, Exclude(name), origin, problem, out)
        _ => problem(k, k + " is not a rule scope setting")
      }
    }
    if out.length() - start != settings.length() {
      while out.length() > start {
        ignore(out.pop())
      }
    }
  }
}
