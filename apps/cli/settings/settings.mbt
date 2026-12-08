///|
/// A settings value before it is decoded: the shape that both the
/// configuration files and the `x-mission-control` frontmatter key give.
priv enum Raw {
  Text(String)
  Num(Double, String)
  List(Array[Raw])
  Map(Array[(String, Raw)])
  Other
}

///|
fn Raw::of_json(json : Json) -> Raw {
  match json {
    String(s) => Text(s)
    Number(d, repr~) => Num(d, repr.unwrap_or(json.stringify()))
    True => Text("true")
    False => Text("false")
    Array(items) => List(items.map(Raw::of_json))
    Object(fields) =>
      Map(fields.iter().map(p => (p.0, Raw::of_json(p.1))).collect())
    Null => Other
  }
}

///|
fn Raw::of_value(value : @okf.Value) -> Raw {
  match value {
    Scalar(s) => Text(s)
    Seq(items) => List(items.iter().map(Raw::of_value).collect())
    Mapping(fields) =>
      Map(fields.entries().iter().map(p => (p.0, Raw::of_value(p.1))).collect())
    Null => Other
  }
}

///|
/// Which layer the settings belong to. Only the configuration marks rules as
/// overridable.
#derive(Eq, Debug)
pub(all) enum SettingsScope {
  ConfigScope
  BundleScope
}

///|
/// A settings value that the command does not use, with where it is. The
/// command reports each one as a finding and goes on.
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
/// The `kb` settings of one layer, parsed once.
#derive(Eq, Debug)
pub(all) struct KbSettings {
  uses : ReadOnlyArray[@request.RuleSourceRef]
  severities : ReadOnlyArray[(@okf.RuleName, @okf.Severity)]
  weights : ReadOnlyArray[(@okf.RuleName, @okf.Points)]
  disabled : ReadOnlyArray[@okf.RuleName]
  /// Always empty in the bundle scope.
  overridable : ReadOnlyArray[@okf.RuleName]
  /// Rules permitted to count facts from lower layers. Always empty in the
  /// bundle scope.
  trust_lower_facts : ReadOnlyArray[@okf.RuleName]
}

///|
pub fn KbSettings::empty() -> KbSettings {
  {
    uses: [],
    severities: [],
    weights: [],
    disabled: [],
    overridable: [],
    trust_lower_facts: [],
  }
}

///|
/// The keys of the `kb` section.
fn allowed_keys(scope : SettingsScope) -> Array[String] {
  match scope {
    ConfigScope =>
      [
        "use", "severity", "weight", "disable", "overridable", "trust_lower_facts",
      ]
    BundleScope => ["use", "severity", "weight", "disable"]
  }
}

///|
/// Decodes the `kb` settings. `prefix` is the key path of the section and
/// `origin` gives the source of a key path. Values that break a rule become
/// problems and are left out.
fn decode(
  raw : Raw,
  scope : SettingsScope,
  prefix : String,
  origin : (String) -> String?,
) -> (KbSettings, Array[SettingProblem]) {
  let problems : Array[SettingProblem] = []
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
  let texts = (key : String, value : Raw) => {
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
  let rule_names = (key : String, value : Raw) => {
    texts(key, value)
    .iter()
    .filter_map(t => {
      Some(@okf.RuleName::RuleName(t)) catch {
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
  let weights = []
  let disabled = []
  let overridable = []
  let trust_lower_facts = []
  for entry in entries {
    let (name, value) = entry
    let key = "\{prefix}.\{name}"
    match name {
      _ if !allowed_keys(scope).contains(name) =>
        problem(key, "`\{key}` is not a setting")
      "use" =>
        for t in texts(key, value) {
          try @request.RuleSourceRef::parse(t) catch {
            _ => problem(key, "`\{key}` has an empty value")
          } noraise {
            r => uses.push(r)
          }
        }
      "severity" =>
        match value {
          Map(items) =>
            for item in items {
              let (rule, level) = item
              let item_key = "\{key}.\{rule}"
              let level = match level {
                Text("error") => Some(@okf.Severity::Error)
                Text("warn") => Some(Warning)
                Text("info") => Some(Info)
                _ => {
                  problem(item_key, "`\{item_key}` must be error, warn or info")
                  None
                }
              }
              let name = Some(@okf.RuleName::RuleName(rule)) catch {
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
              let parsed_pts : @okf.Points? = match raw_pts {
                Text(s) =>
                  Some(@okf.Points::Points(s)) catch {
                    err => {
                      problem(item_key, "`\{item_key}`: \{err}")
                      None
                    }
                  }
                Num(d, _) =>
                  Some(@okf.Points::from_double(d)) catch {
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
              let name = Some(@okf.RuleName::RuleName(rule)) catch {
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
              }
            }
          _ => problem(key, "`\{key}` must map rule names to points values")
        }
      "disable" => disabled.append(rule_names(key, value))
      "overridable" => overridable.append(rule_names(key, value))
      _ => trust_lower_facts.append(rule_names(key, value))
    }
  }
  (
    {
      uses: ReadOnlyArray::from_array(uses),
      severities: ReadOnlyArray::from_array(severities),
      weights: ReadOnlyArray::from_array(weights),
      disabled: ReadOnlyArray::from_array(disabled),
      overridable: ReadOnlyArray::from_array(overridable),
      trust_lower_facts: ReadOnlyArray::from_array(trust_lower_facts),
    },
    problems,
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
  decode(Raw::of_value(value), BundleScope, bundle_key, _ => Some(where_))
}

///|
/// The value of a key in the configuration.
fn section_json(config : @config.Config, key : String) -> Json? {
  // `get_json` gives `{"key": ..., "value": ...}`.
  let wrapped = Some(@config.get_json(config, key)) catch { _ => None }
  match wrapped {
    Some(Object(fields)) => fields.get("value")
    other => other
  }
}

///|
/// The file or the variable of a key, or of the first key below it: a mapping has origins
/// only on its leaves.
fn origin_of(config : @config.Config, key : String) -> String? {
  let prefix = key.split(".").map(n => n.to_owned()).collect()
  for entry in config.provenance() {
    let (path, origins) = entry
    let names = path.names()
    guard names.length() >= prefix.length() &&
      names[:prefix.length()].iter().zip(prefix.iter()).all(p => p.0 == p.1) &&
      origins.length() > 0 else {
      continue
    }
    let last = origins[origins.length() - 1]
    return Some(last.location.unwrap_or(last.source))
  }
  None
}

///|
/// Each setting with its key, its value, and the file or the variable that set it.
/// Excludes `workspace.mounts.*`, which are loaded per trust tier by `WorkspaceMountsConfig`.
pub fn shown_settings(
  config : @config.Config,
) -> ReadOnlyArray[(String, Json, String)] {
  ReadOnlyArray::from_iter(
    config
    .provenance()
    .iter()
    .filter(entry => !@core.is_workspace_mount_key(entry.0.to_string()))
    .map(entry => {
      let key = entry.0.to_string()
      let origin = entry.1
        .last()
        .map(last => last.location.unwrap_or(last.source))
        .unwrap_or("")
      (key, section_json(config, key).unwrap_or(Json::null()), origin)
    }),
  )
}

///|
/// The `kb` settings of the merged configuration, with the file of each
/// problem.
pub fn KbSettings::of_config(
  config : @config.Config,
) -> (KbSettings, Array[SettingProblem]) {
  guard section_json(config, "kb") is Some(json) else {
    return (KbSettings::empty(), [])
  }
  decode(Raw::of_json(json), ConfigScope, "kb", key => origin_of(config, key))
}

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
