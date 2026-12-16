// Shared `kb` settings decoder, built-in rule source references, and setting
// provenance (SRV-1). Used by both the CLI and the server so rule plans merge
// identically everywhere.

///|
/// A built-in profile that `kb.use` or `--use` can name.
#derive(Eq, Debug)
pub(all) enum BuiltinProfile {
  OpenSpec
  Product
  Planning
}

///|
/// Every built-in profile.
pub let builtin_profiles : ReadOnlyArray[BuiltinProfile] = [
  OpenSpec,
  Product,
  Planning,
]

///|
pub fn BuiltinProfile::name(self : BuiltinProfile) -> String {
  match self {
    OpenSpec => "openspec"
    Product => "product"
    Planning => "planning"
  }
}

///|
/// A built-in rule set that `kb.use` or `--use` can name without activating
/// a full profile.
#derive(Eq, Debug)
pub(all) enum BuiltinRuleSet {
  OpenSpecQuality
}

///|
/// Every built-in rule set.
pub let builtin_rule_sets : ReadOnlyArray[BuiltinRuleSet] = [OpenSpecQuality]

///|
pub fn BuiltinRuleSet::name(self : BuiltinRuleSet) -> String {
  match self {
    OpenSpecQuality => "openspec-quality"
  }
}

///|
/// Raised when a rule source reference string is empty.
#derive(Eq, Debug)
pub(all) suberror RuleSourceRefError {
  EmptyRuleSourceRef
}

///|
/// What `kb.use` or `--use` names: a built-in profile, a built-in rule set, or
/// the path of a rule pack / Rego policy file.
#derive(Eq, Debug)
pub(all) enum RuleSourceRef {
  Builtin(BuiltinProfile)
  BuiltinRuleSet(BuiltinRuleSet)
  PackPath(String)
}

///|
/// Parses a `kb.use` or `--use` value: built-in profile and rule set names win;
/// any other non-empty text is a pack or policy path.
pub fn RuleSourceRef::parse(
  text : String,
) -> RuleSourceRef raise RuleSourceRefError {
  guard text.length() > 0 else { raise EmptyRuleSourceRef }
  match builtin_profiles.iter().find_first(p => p.name() == text) {
    Some(p) => Builtin(p)
    None =>
      match builtin_rule_sets.iter().find_first(r => r.name() == text) {
        Some(r) => BuiltinRuleSet(r)
        None => PackPath(text)
      }
  }
}

///|
/// The report for the name `planning` when a file is at the path `planning`.
/// Earlier versions read the file, and now the name selects the profile.
pub fn planning_name_message() -> String {
  "`planning` is the built-in profile, so the file at the path `planning` has no effect. Write `./planning` to use the file"
}

///|
/// Provenance of one valid setting value: a key in a configuration file or
/// bundle root index, or a CLI option. Preserved so `add-rule-views` can
/// display the exact origin of every rule setting.
#derive(Eq, Debug)
pub(all) enum SettingOrigin {
  Setting(file~ : String, key~ : String)
  CommandLineOption(option~ : String)
}

///|
/// Which layer the settings belong to. Only the configuration marks rules as
/// overridable or grants `trust_lower_facts`.
#derive(Eq, Debug)
pub(all) enum SettingsScope {
  ConfigScope
  BundleScope
}

///|
/// A settings value that the decoder skipped, with where it is.
#derive(Eq, Debug)
pub(all) struct SettingProblem {
  /// The key path, such as `kb.sevrity`.
  key : String
  /// The file or variable that holds it, when known. Display text.
  origin : String?
  /// Free text for people.
  message : String
}

///|
/// The `kb` settings of one layer, parsed once, with per-key provenance.
#derive(Eq, Debug)
pub(all) struct KbSettings {
  uses : ReadOnlyArray[RuleSourceRef]
  severities : ReadOnlyArray[(@knowledge.RuleName, @knowledge.Severity)]
  scopes : ReadOnlyArray[ScopeSetting]
  weights : ReadOnlyArray[(@knowledge.RuleName, @knowledge.Points)]
  disabled : ReadOnlyArray[@knowledge.RuleName]
  /// Always empty in the bundle scope.
  overridable : ReadOnlyArray[@knowledge.RuleName]
  /// Rules permitted to count facts from lower layers. Always empty in the
  /// bundle scope.
  trust_lower_facts : ReadOnlyArray[@knowledge.RuleName]
  /// The declarations of the extensions, in the order of their names. Always
  /// empty in the bundle scope.
  extensions : ReadOnlyArray[ExtensionDeclaration]
  /// Provenance records `(setting_key, SettingOrigin)` for valid settings.
  origins : ReadOnlyArray[(String, SettingOrigin)]
}

///|
pub fn KbSettings::empty() -> KbSettings {
  {
    uses: [],
    severities: [],
    scopes: [],
    weights: [],
    disabled: [],
    overridable: [],
    trust_lower_facts: [],
    extensions: [],
    origins: [],
  }
}

///|
/// True when no setting value is configured (ignoring provenance metadata).
pub fn KbSettings::is_empty(self : KbSettings) -> Bool {
  self.uses.is_empty() &&
  self.severities.is_empty() &&
  self.scopes.is_empty() &&
  self.weights.is_empty() &&
  self.disabled.is_empty() &&
  self.overridable.is_empty() &&
  self.trust_lower_facts.is_empty() &&
  self.extensions.is_empty()
}

///|
/// Returns the recorded `SettingOrigin` for `key`, if any.
pub fn KbSettings::origin_of(self : KbSettings, key : String) -> SettingOrigin? {
  self.origins.iter().find_first(p => p.0 == key).map(p => p.1)
}

///|
/// Builds a `KbSettings` carrying command-line option provenance for each
/// supplied CLI rule option (for `add-rule-views`).
pub fn KbSettings::from_command_line(
  uses~ : ArrayView[RuleSourceRef] = [],
  severities~ : ArrayView[(@knowledge.RuleName, @knowledge.Severity)] = [],
  weights~ : ArrayView[(@knowledge.RuleName, @knowledge.Points)] = [],
  disabled~ : ArrayView[@knowledge.RuleName] = [],
) -> KbSettings {
  let origins : Array[(String, SettingOrigin)] = []
  if !uses.is_empty() {
    origins.push(("kb.use", CommandLineOption(option="--use")))
  }
  for pair in severities {
    origins.push(
      ("kb.severity.\{pair.0}", CommandLineOption(option="--severity")),
    )
  }
  for pair in weights {
    origins.push(("kb.weight.\{pair.0}", CommandLineOption(option="--weight")))
  }
  for name in disabled {
    origins.push(("kb.disable.\{name}", CommandLineOption(option="--skip")))
  }
  {
    uses: ReadOnlyArray::from_array(uses.to_owned()),
    severities: ReadOnlyArray::from_array(severities.to_owned()),
    scopes: [],
    weights: ReadOnlyArray::from_array(weights.to_owned()),
    disabled: ReadOnlyArray::from_array(disabled.to_owned()),
    overridable: [],
    trust_lower_facts: [],
    extensions: [],
    origins: ReadOnlyArray::from_array(origins),
  }
}

///|
priv enum RawSetting {
  Text(String)
  Num(Double)
  List(Array[RawSetting])
  Map(Array[(String, RawSetting)])
  Other
}

///|
fn RawSetting::of_json(json : Json) -> RawSetting {
  match json {
    String(s) => Text(s)
    Number(d, ..) => Num(d)
    True => Text("true")
    False => Text("false")
    Array(items) => List(items.map(RawSetting::of_json))
    Object(fields) =>
      Map(fields.iter().map(p => (p.0, RawSetting::of_json(p.1))).collect())
    Null => Other
  }
}

///|
fn RawSetting::of_value(value : @okf.Value) -> RawSetting {
  match value {
    Scalar(s) => Text(s)
    Seq(items) => List(items.iter().map(RawSetting::of_value).collect())
    Mapping(fields) =>
      Map(
        fields
        .entries()
        .iter()
        .map(p => (p.0, RawSetting::of_value(p.1)))
        .collect(),
      )
    Null => Other
  }
}

///|
fn allowed_kb_keys(scope : SettingsScope) -> Array[String] {
  match scope {
    ConfigScope =>
      [
        "use", "severity", "weight", "disable", "overridable", "trust_lower_facts",
        "extensions", "scope", "exclude",
      ]
    BundleScope => ["use", "severity", "weight", "disable", "scope"]
  }
}

///|
fn decode_raw_kb(
  raw : RawSetting,
  scope : SettingsScope,
  prefix : String,
  origin : (String) -> String?,
  structure_place : (String) -> StructurePlace,
) -> (KbSettings, Array[SettingProblem]) {
  let problems : Array[SettingProblem] = []
  let origins : Array[(String, SettingOrigin)] = []
  let record_origin = (key : String) => {
    if origin(key) is Some(file) {
      origins.push((key, Setting(file~, key~)))
    }
  }
  let record_rule_origin = (section_key : String, rule : @knowledge.RuleName) => {
    let item_key = "\{section_key}.\{rule}"
    let file_opt = match origin(item_key) {
      Some(file) => Some(file)
      None => origin(section_key)
    }
    if file_opt is Some(file) {
      origins.push((item_key, Setting(file~, key=section_key)))
    }
  }
  let problem = (key : String, message : String) => {
    problems.push({ key, origin: origin(key), message, })
  }
  let entries = match raw {
    Map(entries) => entries
    Other => []
    _ => {
      problem(prefix, "`\{prefix}` must be a mapping")
      []
    }
  }
  let texts = (key : String, value : RawSetting) => {
    match value {
      Text(t) => [t]
      List(items) => {
        let out = []
        for item in items {
          match item {
            Text(t) => out.push(t)
            _ => problem(key, "`\{key}` must list texts")
          }
        }
        out
      }
      _ => {
        problem(key, "`\{key}` must be a text or a list of texts")
        []
      }
    }
  }
  let rule_names = (key : String, value : RawSetting) => {
    texts(key, value)
    .iter()
    .filter_map(t => {
      Some(@knowledge.RuleName::RuleName(t)) catch {
        _ => {
          problem(key, "`\{t}` is not a rule name in kebab case")
          None
        }
      }
    })
    .collect()
  }
  let uses = []
  let severities = []
  let scopes = []
  let weights = []
  let disabled = []
  let overridable = []
  let trust_lower_facts = []
  let extensions = []
  for entry in entries {
    let (name, value) = entry
    let key = "\{prefix}.\{name}"
    match name {
      _ if !allowed_kb_keys(scope).contains(name) =>
        problem(key, "`\{key}` is not a setting")
      "use" => {
        let mut any_valid = false
        for t in texts(key, value) {
          try RuleSourceRef::parse(t) catch {
            _ => problem(key, "`\{key}` has an empty value")
          } noraise {
            r => {
              uses.push(r)
              any_valid = true
            }
          }
        }
        if any_valid {
          record_origin(key)
        }
      }
      "scope" => decode_rule_scopes(key, value, origin, problem, scopes)
      "exclude" => decode_scope(key, value, Shared, origin, problem, scopes)
      "severity" =>
        match value {
          Map(items) =>
            for item in items {
              let (rule, level) = item
              let item_key = "\{key}.\{rule}"
              let level = match level {
                Text("error") => Some(@knowledge.Severity::Error)
                Text("warn") => Some(Warning)
                Text("info") => Some(Info)
                _ => {
                  problem(item_key, "`\{item_key}` must be error, warn or info")
                  None
                }
              }
              let name = Some(@knowledge.RuleName::RuleName(rule)) catch {
                _ => {
                  problem(
                    item_key,
                    "`\{rule}` is not a rule name in kebab case",
                  )
                  None
                }
              }
              if (name, level) is (Some(n), Some(l)) {
                severities.push((n, l))
                record_rule_origin(key, n)
              }
            }
          _ => problem(key, "`\{key}` must map rule names to severities")
        }
      "weight" =>
        match value {
          Map(items) =>
            for item in items {
              let (rule, raw_pts) = item
              let item_key = "\{key}.\{rule}"
              let parsed_pts : @knowledge.Points? = match raw_pts {
                Text(s) =>
                  Some(@knowledge.Points::Points(s)) catch {
                    err => {
                      problem(item_key, "`\{item_key}`: \{err}")
                      None
                    }
                  }
                Num(d) =>
                  Some(@knowledge.Points::from_double(d)) catch {
                    err => {
                      problem(item_key, "`\{item_key}`: \{err}")
                      None
                    }
                  }
                _ => {
                  problem(
                    item_key,
                    "`\{item_key}` must be a points value (text or number)",
                  )
                  None
                }
              }
              let name = Some(@knowledge.RuleName::RuleName(rule)) catch {
                _ => {
                  problem(
                    item_key,
                    "`\{rule}` is not a rule name in kebab case",
                  )
                  None
                }
              }
              if (name, parsed_pts) is (Some(n), Some(p)) {
                weights.push((n, p))
                record_rule_origin(key, n)
              }
            }
          _ => problem(key, "`\{key}` must map rule names to points values")
        }
      "disable" => {
        let names = rule_names(key, value)
        if !names.is_empty() {
          record_origin(key)
          for n in names {
            record_rule_origin(key, n)
          }
        }
        disabled.append(names)
      }
      "overridable" => {
        let names = rule_names(key, value)
        if !names.is_empty() {
          record_origin(key)
          for n in names {
            record_rule_origin(key, n)
          }
        }
        overridable.append(names)
      }
      "extensions" =>
        for
          pair in decode_extensions(value, key, problem, structure_place, (
            at,
            file,
            message,
          ) => {
            // The problem names the file that has the key, which can be a
            // different file from the first file of the table.
            let file = match file {
              Some(_) => file
              None => origin(at)
            }
            problems.push({ key: at, origin: file, message, })
          }) {
          let (declaration, keys) = pair
          extensions.push(declaration)
          for item_key in keys {
            record_origin(item_key)
          }
        }
      _ => {
        let names = rule_names(key, value)
        if !names.is_empty() {
          record_origin(key)
          for n in names {
            record_rule_origin(key, n)
          }
        }
        trust_lower_facts.append(names)
      }
    }
  }
  (
    {
      uses: ReadOnlyArray::from_array(uses),
      severities: ReadOnlyArray::from_array(severities),
      scopes: ReadOnlyArray::from_array(scopes),
      weights: ReadOnlyArray::from_array(weights),
      disabled: ReadOnlyArray::from_array(disabled),
      overridable: ReadOnlyArray::from_array(overridable),
      trust_lower_facts: ReadOnlyArray::from_array(trust_lower_facts),
      extensions: ReadOnlyArray::from_array(extensions),
      origins: ReadOnlyArray::from_array(origins),
    },
    problems,
  )
}

///|
/// Decodes the `kb` section from a JSON value (for example from a parsed TOML
/// or YAML configuration file) with provenance lookup `origin`.
///
/// `structure_place` gives the place of the key `structure` of a declaration
/// of an extension, from its setting key. A caller that reads only project
/// files keeps the default.
pub fn KbSettings::of_json(
  json : Json,
  scope~ : SettingsScope = ConfigScope,
  prefix~ : String = "kb",
  origin~ : (String) -> String? = _ => None,
  structure_place~ : (String) -> StructurePlace = _ => InProjectFile,
) -> (KbSettings, Array[SettingProblem]) {
  decode_raw_kb(
    RawSetting::of_json(json),
    scope,
    prefix,
    origin,
    structure_place,
  )
}

///|
/// The key of a bundle's own settings in the frontmatter of its root
/// `index.md`.
pub let bundle_key : String = "x-mission-control"

///|
/// The bundle layer of a bundle: the `x-mission-control` key of its root
/// `index.md`, or empty settings when it has none. Pack paths stay as the
/// bundle gives them; the shell resolves them from the bundle root.
pub fn KbSettings::of_bundle(
  bundle : @okf.Bundle,
) -> (KbSettings, Array[SettingProblem]) {
  guard bundle.root_index() is Some(index) &&
    index.metadata().get(bundle_key) is Some(value) else {
    return (KbSettings::empty(), [])
  }
  let where_ = "\{bundle.label()}:\{index.path()}"
  // The bundle scope has no table of extensions, so it asks for no place.
  decode_raw_kb(
    RawSetting::of_value(value),
    BundleScope,
    bundle_key,
    _ => Some(where_),
    _ => InProjectFile,
  )
}

///|
/// The store path of a rule pack that a bundle layer names: the path is
/// relative to the bundle root and must stay inside the bundle.
pub fn bundle_pack_path(
  bundle : @okf.Bundle,
  text : String,
) -> @okf.StorePath raise @okf.PathError {
  let relative = if text.has_prefix("/") { text } else { "/" + text }
  bundle.store_path_of(@okf.BundlePath::BundlePath(relative))
}

///|
pub extend BuiltinProfile with Eq::{not_equal, equal}

///|
pub extend BuiltinProfile with @debug.Debug::{to_repr}

///|
pub extend BuiltinRuleSet with Eq::{not_equal, equal}

///|
pub extend BuiltinRuleSet with @debug.Debug::{to_repr}

///|
pub extend RuleSourceRefError with Eq::{not_equal, equal}

///|
pub extend RuleSourceRefError with @debug.Debug::{to_repr}

///|
pub extend RuleSourceRef with Eq::{not_equal, equal}

///|
pub extend RuleSourceRef with @debug.Debug::{to_repr}

///|
pub extend SettingOrigin with Eq::{not_equal, equal}

///|
pub extend SettingOrigin with @debug.Debug::{to_repr}

///|
pub extend SettingsScope with Eq::{not_equal, equal}

///|
pub extend SettingsScope with @debug.Debug::{to_repr}

///|
pub extend SettingProblem with Eq::{not_equal, equal}

///|
pub extend SettingProblem with @debug.Debug::{to_repr}

///|
pub extend KbSettings with Eq::{not_equal, equal}

///|
pub extend KbSettings with @debug.Debug::{to_repr}
