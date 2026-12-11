///|
/// A managed path and its bytes.
pub struct ManagedFile {
  priv path : ManagedPath
  priv content : Bytes
}

///|
/// A file of a bundle. The bytes are written as they are on each system.
pub fn ManagedFile::ManagedFile(
  path : ManagedPath,
  content : Bytes,
) -> ManagedFile {
  { path, content, }
}

///|
/// The repository-relative path.
pub fn ManagedFile::path(self : ManagedFile) -> ManagedPath {
  self.path
}

///|
/// The bytes of the file.
pub fn ManagedFile::content(self : ManagedFile) -> Bytes {
  self.content
}

///|
/// Why a list of files is not a bundle.
pub suberror BundleError {
  /// Two files have the same path.
  DuplicatePath(ManagedPath)
}

///|
pub impl Show for BundleError with fn output(self, logger) {
  match self {
    DuplicatePath(path) =>
      logger.write_string("the bundle has \{path} two times")
  }
}

///|
/// The files of one selection of a bundle in the order of the bundle, and the known paths: each
/// path that the bundle manages for any selection of this release or managed in an earlier
/// release. An install deletes only a known path.
pub struct Bundle {
  priv name : BundleName
  priv files : Array[ManagedFile]
  priv known : Array[ManagedPath]
}

///|
/// Make a bundle. `files` is in the order of the bundle. The known paths are the paths of
/// `files`, then each path of `known` that is not one of them, in the given order.
pub fn Bundle::Bundle(
  name : BundleName,
  files~ : Array[ManagedFile],
  known~ : Array[ManagedPath],
) -> Bundle raise BundleError {
  let seen : Set[ManagedPath] = Set([])
  let paths = []
  for file in files {
    guard !seen.contains(file.path) else { raise DuplicatePath(file.path) }
    seen.insert(file.path)
    paths.push(file.path)
  }
  for path in known {
    if !seen.contains(path) {
      seen.insert(path)
      paths.push(path)
    }
  }
  { name, files: files.copy(), known: paths, }
}

///|
/// The name of the bundle.
pub fn Bundle::name(self : Bundle) -> BundleName {
  self.name
}

///|
/// A copy of the files, in the order of the bundle.
pub fn Bundle::files(self : Bundle) -> Array[ManagedFile] {
  self.files.copy()
}

///|
/// A copy of the known paths: the files first, then the other known paths.
pub fn Bundle::known(self : Bundle) -> Array[ManagedPath] {
  self.known.copy()
}

///|
/// The file of the bundle at `path`, if any.
pub fn Bundle::file(self : Bundle, path : ManagedPath) -> ManagedFile? {
  self.files.iter().find_first(file => file.path == path)
}

///|
/// Whether the bundle knows `path` as a file of any selection or of an earlier release.
pub fn Bundle::knows(self : Bundle, path : ManagedPath) -> Bool {
  self.known.contains(path)
}

///|
/// Why a list of selection entries is not a valid selection.
pub suberror SelectionError {
  /// Two entries have the same key.
  DuplicateKey(String)
}

///|
/// A message that names the rule.
pub fn SelectionError::message(self : SelectionError) -> String {
  match self {
    DuplicateKey(key) => "the selection has the key \{key.escape()} two times"
  }
}

///|
pub impl Show for SelectionError with fn output(self, logger) {
  logger.write_string(self.message())
}

///|
/// The choices of an install that a lock records, such as the agent tools of the factory bundle:
/// each unique key with its values, in a fixed order. Free text: the lock layout decides which
/// keys and values a tool version knows.
#derive(Eq)
pub struct Selection {
  priv entries : Array[(String, Array[String])]
}

///|
/// A selection with these unique keys and values, in this order. Refuses duplicate keys so `get`
/// and `lock_text` always agree.
pub fn Selection::Selection(
  entries : Array[(String, Array[String])],
) -> Selection raise SelectionError {
  let seen : Set[String] = Set([])
  let out = []
  for entry in entries {
    guard !seen.contains(entry.0) else { raise DuplicateKey(entry.0) }
    seen.insert(entry.0)
    out.push((entry.0, entry.1.copy()))
  }
  { entries: out, }
}

///|
/// A selection with one key and its values. Valid by construction because one key cannot repeat.
pub fn Selection::single(key : String, values : Array[String]) -> Selection {
  { entries: [(key, values.copy())], }
}

///|
/// The selection of a bundle that has no choices.
pub fn Selection::empty() -> Selection {
  { entries: [], }
}

///|
/// A copy of the values of `key`, if the selection has the key.
pub fn Selection::get(self : Selection, key : String) -> Array[String]? {
  for entry in self.entries {
    if entry.0 == key {
      return Some(entry.1.copy())
    }
  }
  None
}

///|
/// A copy of the keys and values, in order.
pub fn Selection::entries(self : Selection) -> Array[(String, Array[String])] {
  self.entries.map(entry => (entry.0, entry.1.copy()))
}

///|
/// The bytes with each CRLF replaced by LF.
fn lf_form(content : Bytes) -> Bytes {
  let out = Buffer(capacity=content.length())
  let n = content.length()
  for i in 0..<n {
    let b = content[i]
    if b == b'\r' && i + 1 < n && content[i + 1] == b'\n' {
      continue
    }
    out.write_byte(b)
  }
  out.to_bytes()
}

///|
/// Whether the bytes differ from `reference` only because they have CRLF in place of LF:
/// the bytes are different, and their LF form is the reference.
fn only_line_endings(content : Bytes, reference : Bytes) -> Bool {
  content != reference && lf_form(content) == reference
}

///|
/// Whether the bytes differ from the `recorded` digest only because they have CRLF in place of
/// LF.
fn only_line_endings_of_digest(content : Bytes, recorded : Digest) -> Bool {
  Digest::of(content) != recorded && Digest::of(lf_form(content)) == recorded
}
