///|
/// A failure at the boundary of the collection protocol.
pub(all) suberror Problem {
  Invalid(String)
}

///|
pub impl Show for Problem with fn output(self, logger) {
  match self {
    Invalid(reason) => logger.write_string(reason)
  }
}

///|
/// The endpoint supplies only the authorized collection. Paths are labels.
pub const MAX_INPUT : Int32 = 2097152

///|
/// The role of a source in the comparison.
#derive(Eq, Compare)
pub(all) enum Side {
  Base
  Candidate
  Reference
}

///|
/// The wire name of the role.
pub fn Side::name(self : Side) -> String {
  match self {
    Base => "base"
    Candidate => "candidate"
    Reference => "reference"
  }
}

///|
#derive(FromJson)
priv struct FileWire {
  side : String
  repo : String
  revision : String
  id : String
  path : String
  language : String
  package_name : String
  targets : Array[String]
  text : String
  exclude : String?
  dependencies : Map[String, String]?
  tags : Map[String, String]?
}

///|
#derive(FromJson)
priv struct CollectionWire {
  format : Int32
  files : Array[FileWire]
  withheld : Int32?
  rubric : RubricWire?
  provider : String?
}

///|
/// An import decision applies to this revision and all targets of the caller.
priv enum Direction {
  Allowed(String)
  Forbidden(String)
}

///|
/// A binding at a specific revision. The source range is always in normalized
/// Unicode code points. The caller grants no file access by giving a path.
pub struct Source {
  side : Side
  priv repo : String
  priv revision : String
  id : @resource.ResourceId
  path : @resource.WorkspacePath
  priv language : String
  priv package_name : String
  priv targets : ReadOnlyArray[String]
  document : @text.DocumentText
  fingerprint : @text.Fingerprint
  priv dependencies : (String) -> Direction?
  priv tag : (String) -> String?
}

///|
priv struct Exclusion {
  side : Side
  id : @resource.ResourceId
  reason : String
}

///|
/// A checked collection of resources for one assessment.
pub struct Collection {
  sources : ReadOnlyArray[Source]
  priv withheld : Int32
  priv provider : String?
  priv excluded : ReadOnlyArray[Exclusion]
  priv rubric : Rubric
}

///|
/// The declared number of resources that the caller did not supply.
pub fn Collection::withheld_count(self : Collection) -> Int32 {
  self.withheld
}

///|
/// True when an operator can supply a provider for this collection.
pub fn Collection::needs_provider(self : Collection) -> Bool {
  self.provider is Some(_)
}

///|
fn label(value : String) -> String raise Problem {
  guard value.length() > 0 &&
    value.length() <= 256 &&
    !value.trim().is_empty() &&
    @extension.without_control_characters(value) == value else {
    raise Invalid("empty, long or invalid source label")
  }
  value
}

///|
fn[T : FromJson] decode(bytes : Bytes, limit : Int32) -> T raise Problem {
  guard bytes.length() <= limit else { raise Invalid("collection byte limit") }
  @json.from_json(@json.parse(@utf8.decode(bytes), reject_duplicate_keys=true)) catch {
    _ => raise Invalid("invalid UTF-8, JSON or collection fields")
  }
}

///|
fn direction_map(
  entries : Map[String, String]?,
) -> ((String) -> Direction?) raise Problem {
  let result : Map[String, Direction] = Map([])
  for name, value in entries.unwrap_or(Map([])) {
    ignore(label(name))
    guard value.find(":") is Some(split) else {
      raise Invalid("missing dependency citation")
    }
    let cite = label(value[split + 1:].to_owned())
    result[name] = match value[:split] {
      "allow" => Allowed(cite)
      "deny" => Forbidden(cite)
      _ => raise Invalid("expected allow: or deny: and a citation")
    }
  }
  name => result.get(name)
}

///|
fn target_set(values : Array[String]) -> ReadOnlyArray[String] raise Problem {
  guard values.length() > 0 && values.length() <= 32 else {
    raise Invalid("expected 1 to 32 targets")
  }
  let unique : Map[String, Bool] = Map([])
  for value in values {
    unique[label(value)] = true
  }
  let ordered = unique.keys().to_array()
  ordered.sort()
  ReadOnlyArray::from_array(ordered)
}

///|
/// Parse a caller-selected snapshot. Check identities before exclusions so
/// that an excluded binding cannot be reintroduced under another name.
pub fn Collection::parse(input : Bytes) -> Collection raise Problem {
  let wire : CollectionWire = decode(input, MAX_INPUT)
  let withheld = wire.withheld.unwrap_or(0)
  guard wire.format == 1 &&
    wire.files.length() > 0 &&
    wire.files.length() <= 256 &&
    withheld >= 0 else {
    raise Invalid("expected format 1 and 1 to 256 files")
  }
  if wire.provider is Some(provider) {
    guard label(provider).split("@").to_array() is [name, version] &&
      !name.trim().is_empty() &&
      !version.trim().is_empty() else {
      raise Invalid("expected provider name@version")
    }
  }
  let sources : Array[Source] = []
  let excluded = []
  let owners : Map[String, String] = Map([])
  let revisions : Map[(String, String), String] = Map([])
  let paths : Map[(String, String, String), Bool] = Map([])
  let seen : Map[(String, String), Bool] = Map([])
  for file in wire.files {
    let side : Side = match file.side {
      "base" => Base
      "candidate" => Candidate
      "reference" => Reference
      _ => raise Invalid("unknown snapshot side")
    }
    let repo = label(file.repo)
    let revision = label(file.revision)
    let id = @resource.ResourceId(file.id) catch {
      _ => raise Invalid("invalid source resource ID")
    }
    let path = @resource.WorkspacePath(label(file.path)) catch {
      _ => raise Invalid("invalid source path")
    }
    let location = (file.side, repo, path.to_text())
    let binding = (file.side, file.id)
    let snapshot = (file.side, repo)
    guard !seen.contains(binding) &&
      !paths.contains(location) &&
      owners.get(file.id).unwrap_or(repo) == repo &&
      revisions.get(snapshot).unwrap_or(revision) == revision else {
      raise Invalid("duplicate or inconsistent source binding")
    }
    seen[binding] = true
    paths[location] = true
    owners[file.id] = repo
    revisions[snapshot] = revision
    if file.exclude is Some(reason) {
      excluded.push(Exclusion::{ side, id, reason: label(reason), })
      continue
    }
    let document = @text.document_text(file.text)
    let tags = file.tags.unwrap_or(Map([]))
    for name, value in tags {
      ignore(label(name))
      ignore(label(value))
      guard value == "component" ||
        value == "abstraction" ||
        (value.has_prefix("decision:") && value.length() > 9) ||
        (value.has_prefix("parity:") && value.length() > 7) else {
        raise Invalid("unknown symbol tag")
      }
    }
    sources.push({
      side,
      repo,
      revision,
      id,
      path,
      language: label(file.language),
      package_name: label(file.package_name),
      targets: target_set(file.targets),
      document,
      fingerprint: @text.fingerprint(document),
      dependencies: direction_map(file.dependencies),
      tag: name => tags.get(name),
    })
  }
  sources.sort_by((a, b) => (a.side, a.id).compare((b.side, b.id)))
  excluded.sort_by((a, b) => (a.side, a.id).compare((b.side, b.id)))
  {
    sources: ReadOnlyArray::from_array(sources),
    withheld,
    provider: wire.provider,
    excluded: ReadOnlyArray::from_array(excluded),
    rubric: rubric(wire.rubric),
  }
}

///|
/// Validate the two offsets before accepting a provider reference.
pub fn Source::range(
  self : Source,
  start : Int32,
  end : Int32,
) -> @text.TextRange raise Problem {
  guard end <= self.document.length() && start < end else {
    raise Invalid("range outside source")
  }
  @text.TextRange(start~, end~) catch {
    _ => raise Invalid("invalid source range")
  }
}
