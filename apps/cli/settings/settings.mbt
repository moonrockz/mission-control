// Delegates `kb` settings decoding and types to the shared implementation in
// `moonrockz/okf/packs` (SRV-1), while keeping `moon-lander-config` integration
// and `Raw` helpers for `app_settings.mbt`.

///|
pub using @packs {
  type SettingOrigin,
  type SettingsScope,
  type SettingProblem,
  type KbSettings,
  bundle_key,
  bundle_pack_path,
}

///|
/// A settings value before it is decoded: used by `app_settings.mbt`.
priv enum Raw {
  Text(String)
  List(Array[Raw])
  Map(Array[(String, Raw)])
  Other
}

///|
fn Raw::of_json(json : Json) -> Raw {
  match json {
    String(s) => Text(s)
    Number(_, repr~) => Text(repr.unwrap_or(json.stringify()))
    True => Text("true")
    False => Text("false")
    Array(items) => List(items.map(Raw::of_json))
    Object(fields) =>
      Map(fields.iter().map(p => (p.0, Raw::of_json(p.1))).collect())
    Null => Other
  }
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
/// The file or the variable of a key, or of the first key below it: a mapping
/// has origins only on its leaves.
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
/// Each setting with its key, its value, and the file or the variable that set
/// it. Excludes `workspace.mounts.*`, which are loaded per trust tier by
/// `WorkspaceMountsConfig`.
pub fn shown_settings(
  config : @config.Config,
) -> ReadOnlyArray[(String, Json, String)] {
  ReadOnlyArray::from_iter(
    config
    .provenance()
    .iter()
    .filter(entry => !@core.is_workspace_mount_key(entry.0.to_string()))
    .map(entry => {
      let raw_key = entry.0.to_string()
      let origin = entry.1
        .last()
        .map(last => last.location.unwrap_or(last.source))
        .unwrap_or("")
      if raw_key == "download.proxy_login.env" {
        let env_val = section_json(config, raw_key).unwrap_or(Json::null())
        ("download.proxy_login", Json::object({ "env": env_val }), origin)
      } else {
        (raw_key, section_json(config, raw_key).unwrap_or(Json::null()), origin)
      }
    }),
  )
}

///|
/// True when the names of a key start with the names of `prefix`.
fn has_names(names : ArrayView[String], prefix : ArrayView[String]) -> Bool {
  names.length() >= prefix.length() &&
  names[:prefix.length()].iter().zip(prefix.iter()).all(p => p.0 == p.1)
}

///|
/// True when a declaration of an extension has the key `structure`. A caller
/// then needs the files of the machine for `kb_settings_of_config`.
pub fn has_structure_key(config : @config.Config) -> Bool {
  for entry in config.provenance() {
    let names = entry.0.names()
    if names.length() >= 4 &&
      has_names(names[:], ["kb", "extensions"]) &&
      names[3] == "structure" {
      return true
    }
  }
  false
}

///|
/// The place of the key `structure` of a declaration. It is a project file
/// when a project file set the last value of each key below it. The server
/// reads only the project files, so a value from another place has no effect
/// there. The configuration keeps the last place that set a key.
fn structure_place(
  config : @config.Config,
  key : String,
  machine_files : ArrayView[String],
) -> @packs.StructurePlace {
  let prefix : Array[String] = key.split(".").map(n => n.to_owned()).collect()
  for entry in config.provenance() {
    let (path, origins) = entry
    guard has_names(path.names()[:], prefix[:]) && origins.last() is Some(last) else {
      continue
    }
    if !(KeyPlace::of_origin(last, machine_files~) is ProjectFile) {
      return NotInProjectFile(Some(last.location.unwrap_or(last.source)))
    }
  }
  InProjectFile
}

///|
/// The `kb` settings of the merged configuration, with the file of each
/// valid setting and each problem. `machine_files` has the system file and the
/// user file that the search of the machine loaded, as for
/// `declared_extensions`: the key `structure` of a declaration has an effect
/// only from a project file. The problems have the problem of each structure
/// declaration that the structure plan refuses.
pub fn kb_settings_of_config(
  config : @config.Config,
  machine_files~ : ArrayView[String] = [],
) -> (KbSettings, Array[SettingProblem]) {
  guard section_json(config, "kb") is Some(json) else {
    return (KbSettings::empty(), [])
  }
  let origin = (key : String) => origin_of(config, key)
  let (settings, problems) = KbSettings::of_json(
    json,
    scope=ConfigScope,
    prefix="kb",
    origin~,
    structure_place=key => structure_place(config, key, machine_files),
  )
  (settings, [..problems, ..settings.structure_problems(prefix="kb", origin~)])
}
