// A pure copy of `check_snapshot` of mission-control-tools 0.2.0 (moonrockz/openspec-ext 0.13.0,
// before the install engine), kept as the reference oracle of the differential law of design
// TST-1. It gives the messages in report order. Do not change it to follow the new code.

///|
priv enum OracleLock {
  OracleLegacy
  OracleCurrent(String, String, Map[String, String])
}

///|
fn oracle_string_field(fields : Map[String, Json], name : String) -> String? {
  match fields.get(name) {
    Some(String(text)) => Some(text)
    _ => None
  }
}

///|
fn oracle_digest_text(text : String) -> Bool {
  text.length() == 64 &&
  text.iter().all(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))
}

///|
fn oracle_files(fields : Map[String, Json]) -> Map[String, String]? {
  guard fields.get("files") is Some(Object(hashes)) else { return None }
  let digests = Map([])
  for path, value in hashes {
    guard value is String(text) && oracle_digest_text(text) else { return None }
    digests.set(path, text)
  }
  Some(digests)
}

///|
fn oracle_tool_part(part : String) -> Bool {
  !part.is_empty() &&
  part
  .iter()
  .all(c => (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-')
}

///|
/// The 0.2.0 `parse_lock`: `None` for an unsupported lock.
fn oracle_parse_lock(text : String) -> OracleLock? {
  let json = @json.parse(text) catch { _ => return None }
  guard json is Object(fields) else { return None }
  let legacy = match fields.get("format") {
    Some(Number(1.0, ..)) => true
    Some(Number(2.0, ..)) => false
    _ => return None
  }
  guard oracle_string_field(fields, "extension") is Some("html-design") else {
    return None
  }
  guard oracle_string_field(fields, "version") is Some(version) else {
    return None
  }
  if legacy {
    guard oracle_string_field(fields, "module")
      is Some("moonrockz/openspec-ext") else {
      return None
    }
    guard oracle_files(fields) is Some(_) else { return None }
    Some(OracleLegacy)
  } else {
    guard oracle_string_field(fields, "tool") is Some(module_name) else {
      return None
    }
    let _ = @contracts.Version::Version(version) catch { _ => return None }
    let parts = module_name.split("/").map(p => p.to_owned()).collect()
    guard parts.length() == 2 && parts.iter().all(oracle_tool_part) else {
      return None
    }
    guard oracle_files(fields) is Some(files) else { return None }
    Some(OracleCurrent(module_name, version, files))
  }
}

///|
fn oracle_schema_is_html_design(config : String) -> Bool {
  let documents = @yaml.Yaml::load_from_string(config) catch {
    _ => return false
  }
  documents is [Map(values)] &&
  values.get("schema") is Some(String("html-design"))
}

///|
fn oracle_name(module_name : String) -> String {
  match module_name.rev_find("/") {
    Some(i) => module_name[i + 1:].to_owned()
    None => module_name
  }
}

///|
/// The 0.2.0 `check_snapshot`, with each problem as its message. `bundle` is the module and the
/// version of a bundle check, or `None` for a snapshot check.
fn oracle_check(
  lock~ : String?,
  config~ : String?,
  file~ : (@extension.BundleFile) -> String?,
  bundle~ : (String, String)?,
) -> Array[String] {
  let problems = []
  let parsed = match lock {
    None => {
      problems.push("Missing file: openspec/extensions.lock.json")
      None
    }
    Some(text) =>
      match oracle_parse_lock(text) {
        None => {
          problems.push("Unsupported extension lock")
          None
        }
        Some(OracleLegacy) => {
          problems.push(
            "Extension lock format 1 is from the bundled script. Run mission-control-tools openspec install.",
          )
          None
        }
        Some(OracleCurrent(module_name, version, locked)) =>
          Some((module_name, version, locked))
      }
  }
  let (locked, compare) = match parsed {
    None => (None, None)
    Some((module_name, version, locked)) => {
      let compare = match bundle {
        Some((expected_module, expected_version)) if module_name !=
          expected_module ||
          version != expected_version => {
          problems.push(
            "Extension lock records \{oracle_name(module_name)} \{version}; this is \{oracle_name(expected_module)} \{expected_version}. Run \{oracle_name(expected_module)} openspec install.",
          )
          None
        }
        Some(expected) => Some(expected)
        None => None
      }
      if locked.length() != @extension.files().length() {
        problems.push("Unexpected extension file set")
      }
      (Some(locked), compare)
    }
  }
  for managed in @extension.files() {
    let recorded = locked.bind(l => l.get(managed.path()))
    if locked is Some(_) && recorded is None {
      problems.push("Missing digest: \{managed.path()}")
    }
    match (file(managed), recorded) {
      (None, _) => problems.push("Missing file: \{managed.path()}")
      (Some(_), None) => ()
      (Some(text), Some(expected)) =>
        if @extension.digest(text).text() != expected {
          problems.push("Extension drift: \{managed.path()}")
        } else if compare is Some((expected_module, expected_version)) &&
          text != managed.content() {
          problems.push(
            "Bundle drift: \{managed.path()} differs from \{oracle_name(expected_module)} \{expected_version}",
          )
        }
    }
  }
  match config {
    None => problems.push("Missing file: openspec/config.yaml")
    Some(text) =>
      if !oracle_schema_is_html_design(text) {
        problems.push("Default schema must be html-design")
      }
  }
  problems
}
