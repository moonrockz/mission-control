///|
/// Why lock text is not a supported lock. Each case names the rule that the text breaks.
pub suberror LockError {
  /// The text is not JSON.
  Syntax
  /// The JSON is not an object, or a required field is missing or has another type.
  MissingField(String)
  /// The `format` is not a format of the layout.
  UnknownFormat(String)
  /// The name field does not name a bundle of the layout.
  WrongName(String)
  /// A format 1 OpenSpec lock names another module than `moonrockz/openspec-ext`.
  WrongModule(String)
  /// The tool is not `owner/name`.
  InvalidToolName(String)
  /// The `version` is not `X.Y.Z`.
  InvalidVersion(String)
  /// The digest of this key is not a lower-case SHA-256.
  InvalidDigest(String)
  /// A key of `files` is not a managed path.
  InvalidPath(String)
  /// The `selection` is not an object of lists of unique non-empty strings, or omits a required
  /// non-empty key such as `agents`.
  InvalidSelection
  /// A top-level key of the lock is not a field of the layout.
  UnknownTopLevelField(String)
}

///|
/// A message that names the rule.
pub fn LockError::message(self : LockError) -> String {
  match self {
    Syntax => "the lock is not JSON"
    MissingField(name) => "the lock has no valid field `\{name}`"
    UnknownFormat(text) => "the lock format \{text} is not supported"
    WrongName(text) =>
      "the lock names \{text}, which is not a bundle of the lock"
    WrongModule(text) =>
      "the format 1 lock module \{text} is not moonrockz/openspec-ext"
    InvalidToolName(text) => "the lock tool \{text} is not owner/name"
    InvalidVersion(text) => "the lock version \{text} is not X.Y.Z"
    InvalidDigest(path) =>
      "the lock digest of \{path.escape()} is not a SHA-256"
    InvalidPath(path) => "the lock key \{path.escape()} is not a managed path"
    InvalidSelection =>
      "the lock selection is missing a required key or has an invalid list of strings"
    UnknownTopLevelField(name) =>
      "the lock has an unsupported top-level field \{name.escape()}"
  }
}

///|
pub impl Show for LockError with fn output(self, logger) {
  logger.write_string(self.message())
}

///|
/// A selection key or value of a lock that this tool version does not know.
#derive(Eq)
pub(all) enum UnknownChoice {
  /// A selection key.
  Key(String)
  /// A value of a known key, such as an agent id.
  Value(key~ : String, value~ : String)
}

///|
/// Who wrote a lock.
#derive(Eq)
pub enum LockWriter {
  /// The bundled script of `moonrockz/openspec-ext`: OpenSpec format 1.
  Script
  /// A tool that the lock names.
  WrittenBy(Tool)
}

///|
/// A parsed lock: the bundle name, the writer, the selection, the choices that this tool version
/// does not know, and the digests by managed path in the order of the lock.
pub struct BundleLock {
  priv name : BundleName
  priv writer : LockWriter
  priv selection : Selection
  priv unknown : Array[UnknownChoice]
  priv files : Array[(ManagedPath, Digest)]
}

///|
/// The bundle that the lock names.
pub fn BundleLock::name(self : BundleLock) -> BundleName {
  self.name
}

///|
/// Who wrote the lock.
pub fn BundleLock::writer(self : BundleLock) -> LockWriter {
  self.writer
}

///|
/// The selection that the lock records, with each key and value as the lock has it.
pub fn BundleLock::selection(self : BundleLock) -> Selection {
  self.selection
}

///|
/// A copy of the selection keys and values that this tool version does not know.
pub fn BundleLock::unknown(self : BundleLock) -> Array[UnknownChoice] {
  self.unknown.copy()
}

///|
/// A copy of the digests, in the order of the lock.
pub fn BundleLock::files(self : BundleLock) -> Array[(ManagedPath, Digest)] {
  self.files.copy()
}

///|
/// The digest that the lock records for `path`, if any.
pub fn BundleLock::digest(self : BundleLock, path : ManagedPath) -> Digest? {
  for entry in self.files {
    if entry.0 == path {
      return Some(entry.1)
    }
  }
  None
}

///|
fn string_field(
  fields : Map[String, Json],
  name : String,
) -> String raise LockError {
  match fields.get(name) {
    Some(String(text)) => text
    _ => raise MissingField(name)
  }
}

///|
fn locked_files(
  fields : Map[String, Json],
) -> Array[(ManagedPath, Digest)] raise LockError {
  guard fields.get("files") is Some(Object(hashes)) else {
    raise MissingField("files")
  }
  let out = []
  for key, value in hashes {
    let path = ManagedPath(key) catch { _ => raise InvalidPath(key) }
    guard value is String(text) else { raise InvalidDigest(key) }
    let parsed = Digest(text) catch { _ => raise InvalidDigest(key) }
    out.push((path, parsed))
  }
  out
}

///|
fn lock_selection(
  fields : Map[String, Json],
  rules : Array[SelectionRule],
  required_keys : Array[String],
) -> (Selection, Array[UnknownChoice]) raise LockError {
  guard fields.get("selection") is Some(Object(object)) else {
    raise MissingField("selection")
  }
  let entries = []
  let unknown = []
  for key, value in object {
    guard value is Array(items) else { raise InvalidSelection }
    let values = []
    let seen : Set[String] = Set([])
    for item in items {
      guard item is String(text) && !text.is_empty() && !seen.contains(text) else {
        raise InvalidSelection
      }
      seen.insert(text)
      values.push(text)
    }
    match rules.iter().find_first(rule => rule.key == key) {
      None => unknown.push(UnknownChoice::Key(key))
      Some(rule) =>
        for text in values {
          if !rule.values.contains(text) {
            unknown.push(Value(key~, value=text))
          }
        }
    }
    entries.push((key, values))
  }
  let selection = Selection(entries) catch { _ => raise InvalidSelection }
  for required in required_keys {
    match selection.get(required) {
      Some(values) if !values.is_empty() => ()
      _ => raise InvalidSelection
    }
  }
  (selection, unknown)
}

///|
/// Parse lock text of `layout` at the boundary. Each key of `files` becomes a `ManagedPath`, so a
/// key that is not one makes the whole lock unsupported. A selection key or value that this tool
/// version does not know is kept, and `BundleLock::unknown` names it.
pub fn parse_lock(
  layout : LockLayout,
  text : String,
) -> BundleLock raise LockError {
  let json = @json.parse(text) catch { _ => raise Syntax }
  guard json is Object(fields) else { raise MissingField("format") }
  let legacy = match fields.get("format") {
    Some(Number(n, ..)) if n == layout.format.to_double() => false
    Some(Number(1.0, ..)) if layout.legacy => true
    Some(other) => raise UnknownFormat(other.stringify())
    None => raise MissingField("format")
  }
  let name_text = string_field(fields, layout.name_key.text())
  let name = match BundleName::parse(name_text) {
    Some(name) if layout.names.contains(name) && (!legacy || name == HtmlDesign) =>
      name
    _ => raise WrongName(name_text)
  }
  let version = string_field(fields, "version")
  if legacy {
    let module_name = string_field(fields, "module")
    guard module_name == "moonrockz/openspec-ext" else {
      raise WrongModule(module_name)
    }
    let files = locked_files(fields)
    let allowed = [
      "format",
      layout.name_key.text(),
      "module",
      "version",
      "files",
    ]
    for key, _ in fields {
      guard allowed.contains(key) else { raise UnknownTopLevelField(key) }
    }
    return {
      name,
      writer: Script,
      selection: Selection::empty(),
      unknown: [],
      files,
    }
  }
  let module_name = string_field(fields, "tool")
  let parsed = @contracts.Version::Version(version) catch {
    _ => raise InvalidVersion(version)
  }
  let tool = Tool(module_name, parsed) catch {
    _ => raise InvalidToolName(module_name)
  }
  let (selection, unknown) = match layout.selection {
    None => (Selection::empty(), [])
    Some(rules) => lock_selection(fields, rules, layout.required_keys)
  }
  let files = locked_files(fields)
  let allowed = ["format", layout.name_key.text(), "tool", "version", "files"]
  if layout.selection is Some(_) {
    allowed.push("selection")
  }
  for key, _ in fields {
    guard allowed.contains(key) else { raise UnknownTopLevelField(key) }
  }
  { name, writer: WrittenBy(tool), selection, unknown, files, }
}

///|
/// The lock that `tool` writes for the validated `target`, in the order of the bundle. The text
/// depends only on the layout, the bundle, the tool and the selection, and always parses back
/// under the target's layout with no unknown choices.
pub fn lock_text(target : LockTarget, tool : Tool) -> String {
  let layout = target.layout
  let bundle = target.bundle
  let selection = target.selection
  let hashes : Map[String, Json] = Map([])
  for file in bundle.files {
    hashes.set(file.path.text(), Json::string(Digest::of(file.content).text()))
  }
  let fields : Map[String, Json] = Map([])
  fields.set("format", Json::number(layout.format.to_double()))
  fields.set(layout.name_key.text(), Json::string(bundle.name.text()))
  fields.set("tool", Json::string(tool.module_name()))
  fields.set("version", Json::string(tool.version().to_string()))
  if layout.selection is Some(_) {
    let chosen : Map[String, Json] = Map([])
    for entry in selection.entries {
      chosen.set(entry.0, Json::array(entry.1.map(s => Json::string(s))))
    }
    fields.set("selection", Json::object(chosen))
  }
  fields.set("files", Json::object(hashes))
  Json::object(fields).stringify(indent=2) + "\n"
}

///|
/// The previous lock of an install or a check, read at the boundary.
pub enum PreviousLock {
  /// The repository has no lock.
  NoLock
  /// The lock text is not a supported lock.
  Unsupported(LockError)
  /// The parsed lock.
  Locked(BundleLock)
}

///|
/// Read the lock text of `layout`, or `None` when the repository has no lock.
pub fn read_lock(layout : LockLayout, text : String?) -> PreviousLock {
  match text {
    None => NoLock
    Some(text) =>
      try parse_lock(layout, text) catch {
        error => Unsupported(error)
      } noraise {
        lock => Locked(lock)
      }
  }
}
