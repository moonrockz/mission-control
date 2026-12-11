///|
/// Strict YAML parser for `openspec/port.yaml` (`format: 1`).
/// Requires `Yaml::String` for every string field so unquoted scalars such as
/// `tag: 1.0`, `tag: true`, or `note: null` are rejected with a quoting hint.

///|
/// Verify every key in `fields` belongs to `allowed`.
fn reject_unknown_keys(
  fields : Map[String, @yaml.Yaml],
  section : String,
  allowed : Array[String],
) -> Unit raise ManifestError {
  let keys = fields.keys().collect()
  keys.sort_by((a, b) => a.lexical_compare(b))
  for key in keys {
    if !allowed.contains(key) {
      raise UnknownKey(section~, key~)
    }
  }
}

///|
/// Extract a required string scalar from `fields`.
fn require_string(
  fields : Map[String, @yaml.Yaml],
  section : String,
  key : String,
  field_path : String,
) -> String raise ManifestError {
  guard fields.get(key) is Some(value) else {
    raise MissingField(section~, field=key)
  }
  match value {
    @yaml.Yaml::String(text) => text
    _ => raise ExpectedString(field=field_path)
  }
}

///|
/// Extract an optional string scalar from `fields`. Presence with a non-string
/// scalar (including `null`, numbers, or booleans) raises `ExpectedString`.
fn optional_string(
  fields : Map[String, @yaml.Yaml],
  key : String,
  field_path : String,
) -> String? raise ManifestError {
  match fields.get(key) {
    None => None
    Some(@yaml.Yaml::String(text)) => Some(text)
    Some(_) => raise ExpectedString(field=field_path)
  }
}

///|
/// Normalize an optional free-text note for `not-started`, `in-progress`, or `ported`.
fn normalize_optional_note(raw : String?) -> String? raise ManifestError {
  match raw {
    None => None
    Some(text) => {
      guard !text.contains("\u{0}") else { raise InvalidNote(text) }
      let trimmed = text.trim(chars=" \t\r\n").to_owned()
      if trimmed.is_empty() {
        None
      } else {
        Some(trimmed)
      }
    }
  }
}

///|
/// Parse the `source:` section of `openspec/port.yaml`.
fn parse_source(value : @yaml.Yaml) -> SourcePin raise ManifestError {
  guard value is @yaml.Yaml::Map(fields) else {
    raise ExpectedMapping(field="source")
  }
  reject_unknown_keys(fields, "source", ["repository", "tag", "commit"])
  let raw_repo = require_string(
    fields, "source", "repository", "source.repository",
  )
  let repository = SourceRepository(raw_repo)
  let tag = match optional_string(fields, "tag", "source.tag") {
    None => None
    Some(raw_tag) => Some(SourceTag(raw_tag))
  }
  let raw_commit = require_string(fields, "source", "commit", "source.commit")
  let commit = CommitSha(raw_commit)
  SourcePin(repository~, tag~, commit~)
}

///|
/// Parse an optional `modules:` list on a capability entry.
fn parse_modules(
  fields : Map[String, @yaml.Yaml],
  source : CapabilityId,
  index : Int32,
) -> ReadOnlyArray[ModuleName] raise ManifestError {
  guard fields.get("modules") is Some(value) else {
    return ReadOnlyArray::from_array([])
  }
  let field_prefix = "capabilities[\{index}].modules"
  guard value is @yaml.Yaml::Array(items) else {
    raise ExpectedList(field=field_prefix)
  }
  guard !items.is_empty() else { raise EmptyModulesList(source~) }
  let out : Array[ModuleName] = []
  for j, item in items {
    match item {
      @yaml.Yaml::String(raw) => out.push(ModuleName(raw))
      _ => raise ExpectedString(field="\{field_prefix}[\{j}]")
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Parse one entry inside `capabilities:`.
fn parse_capability_entry(
  value : @yaml.Yaml,
  index : Int32,
) -> ParityEntry raise ManifestError {
  let section = "capabilities[\{index}]"
  guard value is @yaml.Yaml::Map(fields) else {
    raise ExpectedMapping(field=section)
  }
  reject_unknown_keys(fields, section, [
    "source", "target", "status", "note", "wave", "modules",
  ])
  let raw_source = require_string(
    fields,
    section,
    "source",
    "\{section}.source",
  )
  let source = CapabilityId(raw_source)
  let target = match optional_string(fields, "target", "\{section}.target") {
    None => None
    Some(raw_target) => Some(CapabilityId(raw_target))
  }
  let raw_status = require_string(
    fields,
    section,
    "status",
    "\{section}.status",
  )
  let raw_note = optional_string(fields, "note", "\{section}.note")
  let status : ParityStatus = match raw_status {
    "not-started" => NotStarted(target~, note=normalize_optional_note(raw_note))
    "in-progress" => InProgress(target~, note=normalize_optional_note(raw_note))
    "ported" => {
      guard target is Some(t) else {
        raise MissingTarget(source~, status="ported")
      }
      Ported(target=t, note=normalize_optional_note(raw_note))
    }
    "partial" => {
      guard target is Some(t) else {
        raise MissingTarget(source~, status="partial")
      }
      let note = match raw_note {
        None => raise MissingNote(source~, status="partial")
        Some(text) =>
          NonEmptyNote(text) catch {
            InvalidNote(_) => raise MissingNote(source~, status="partial")
            err => raise err
          }
      }
      Partial(target=t, note~)
    }
    "out-of-scope" => {
      let note = match raw_note {
        None => raise MissingNote(source~, status="out-of-scope")
        Some(text) =>
          NonEmptyNote(text) catch {
            InvalidNote(_) => raise MissingNote(source~, status="out-of-scope")
            err => raise err
          }
      }
      OutOfScope(target~, note~)
    }
    other => raise InvalidStatus(other)
  }
  let wave = match optional_string(fields, "wave", "\{section}.wave") {
    None => None
    Some(raw_wave) => Some(WaveLabel(raw_wave))
  }
  let modules = parse_modules(fields, source, index)
  ParityEntry(source~, status~, wave~, modules~)
}

///|
/// Parse a YAML port manifest document (`openspec/port.yaml`) into a validated `PortManifest`.
pub fn parse_manifest(yaml_text : String) -> PortManifest raise ManifestError {
  let docs = @yaml.Yaml::load_from_string(yaml_text[:]) catch {
    @yaml.YamlError(info~, ..) => raise InvalidYaml(info)
  }
  let root = match docs {
    [] => raise InvalidYaml("empty document")
    [one] => one
    _ => raise InvalidYaml("expected a single YAML document")
  }
  guard root is @yaml.Yaml::Map(fields) else {
    raise ExpectedMapping(field="root")
  }
  reject_unknown_keys(fields, "root", ["format", "source", "capabilities"])
  let format = match fields.get("format") {
    None => raise MissingField(section="root", field="format")
    Some(@yaml.Yaml::Integer(n)) => PortFormat(n)
    Some(_) => raise ExpectedInteger(field="format")
  }
  let source = match fields.get("source") {
    None => raise MissingField(section="root", field="source")
    Some(value) => parse_source(value)
  }
  let entries : Array[ParityEntry] = match fields.get("capabilities") {
    None => raise MissingField(section="root", field="capabilities")
    Some(@yaml.Yaml::Array(items)) => {
      let parsed : Array[ParityEntry] = []
      for i, item in items {
        parsed.push(parse_capability_entry(item, i))
      }
      parsed
    }
    Some(_) => raise ExpectedList(field="capabilities")
  }
  PortManifest(
    format~,
    source~,
    capabilities=ReadOnlyArray::from_array(entries),
  )
}
