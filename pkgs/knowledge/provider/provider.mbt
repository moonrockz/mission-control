///|
/// Whether a store entry is a file, a directory, or an entry that the store
/// cannot read.
#derive(Eq, Debug)
pub(all) enum EntryKind {
  File
  Directory
  /// The store cannot read the kind of the entry, with the reason of the store.
  /// The store never reads or follows such an entry.
  Unreadable(String)
}

///|
/// One entry of a directory listing.
#derive(Eq, Debug)
pub(all) struct StoreEntry {
  name : @okf.EntryName
  kind : EntryKind
}

///|
/// Where a store error happened, relative to the store root. A store error
/// never names a host path.
#derive(Eq, Debug)
pub(all) enum StoreLocation {
  FileAt(@okf.StorePath)
  DirectoryAt(@okf.StoreDir)
}

///|
pub fn StoreLocation::to_string(self : StoreLocation) -> String {
  match self {
    FileAt(path) => path.to_string()
    DirectoryAt(dir) => if dir.is_root() { "." } else { dir.to_string() }
  }
}

///|
pub impl Show for StoreLocation with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// Raised by a document store.
#derive(Eq, Debug)
pub(all) suberror StoreError {
  /// The file or directory does not exist.
  NotFound(StoreLocation)
  /// The store does not allow the operation at the location.
  PermissionDenied(StoreLocation)
  /// A path text that is not valid for the store, for example because it
  /// escapes the root.
  InvalidPath(String)
  /// Any other failure, with the location and a message.
  Failed(StoreLocation, String)
}

///|
/// The root of a store, such as a host directory or a browser directory name.
/// It is not blank.
#derive(Eq, Hash, Debug)
struct StoreRoot {
  text : String
}

///|
/// Raised when a store root breaks its rule.
#derive(Eq, Debug)
pub(all) suberror RootError {
  /// The root is empty or only white space.
  BlankRoot(String)
}

///|
/// Checks a store root. A trailing `/` is removed, except from `/` itself and
/// from a Windows drive, because `C:` is not the root of the drive `C:/`.
pub fn StoreRoot::StoreRoot(text : String) -> StoreRoot raise RootError {
  if text.trim(chars=" \t").length() == 0 {
    raise BlankRoot(text)
  }
  let text = match text {
    "/" | ['A'..<='Z' | 'a'..<='z', ':', '/'] => text
    [.. rest, '/'] => rest.to_owned()
    _ => text
  }
  { text, }
}

///|
pub fn StoreRoot::to_string(self : StoreRoot) -> String {
  self.text
}

///|
pub impl Show for StoreRoot with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The host path of `segments` under the root.
pub fn StoreRoot::join(
  self : StoreRoot,
  segments : ArrayView[String],
) -> String {
  if segments.is_empty() {
    self.text
  } else if self.text.has_suffix("/") {
    self.text + segments.iter().collect().join("/")
  } else {
    self.text + "/" + segments.iter().collect().join("/")
  }
}

///|
/// The separators of a path in a message.
let separators : String = "/\\"

///|
/// True when the code unit at `i` of `text` is one of `chars`.
fn is_one_of(text : String, i : Int32, chars : String) -> Bool {
  chars.iter().any(c => c.to_int() == text[i].to_int())
}

///|
/// The index after the run of `/` and `\` that starts at `i`.
fn after_separators(text : String, i : Int32) -> Int32 {
  let mut i = i
  while i < text.length() && is_one_of(text, i, separators) {
    i += 1
  }
  i
}

///|
/// The index after `root` when `message` has it at `start`. A run of separators
/// in the root matches each run of separators in the message: Windows can give
/// `C:/kb` back as `C:\kb`, and an escaped message has `C:\\kb`.
fn after_root(message : String, start : Int32, root : String) -> Int32? {
  // Compare code units, so that no slice splits a surrogate pair.
  let mut i = start
  let mut r = 0
  while r < root.length() {
    if i >= message.length() {
      return None
    }
    let root_next = after_separators(root, r)
    let next = after_separators(message, i)
    if root_next > r && next > i {
      r = root_next
      i = next
    } else if root[r] == message[i] {
      r += 1
      i += 1
    } else {
      return None
    }
  }
  Some(i)
}

///|
/// `message` with each host path under the root made relative to it, so that
/// it names no host path: `<root>/a.md` becomes `a.md`, and the root alone
/// becomes `.`. The root text counts only where a path starts (at the start
/// of the message, or after a space, a quote or `(`) and where it ends (at
/// a separator, at the end of the message, or before a space, a quote, `)`, `,`
/// or `:`). Other text that contains the root text does not change.
///
/// `/` and `\` are both separators here, one or more at a time, because a host
/// or an error text can change them. This is safe for a message. It is not a
/// check that a path is inside the root.
pub fn StoreRoot::relative_message(
  self : StoreRoot,
  message : String,
) -> String {
  // Empty for the root `/`.
  let base = self.text.trim_end(chars=separators).to_owned()
  let starts = " \t\n'\"`("
  let ends = " \t\n'\"`),:"
  let out = StringBuilder()
  let n = message.length()
  // The start of the text that is not yet copied.
  let mut copied = 0
  let mut i = 0
  while i < n {
    let at_start = i == 0 || is_one_of(message, i - 1, starts)
    if at_start && after_root(message, i, base) is Some(end) {
      let name = after_separators(message, end)
      let is_end = name == n || is_one_of(message, name, ends)
      // An escaped quote also starts with `\`, so the root `/` needs a `/`.
      let is_below = name > end &&
        !is_end &&
        (base.length() > 0 || is_one_of(message, end, "/"))
      if is_below {
        out.write_view(message[copied:i])
        i = name
        copied = i
        continue
      }
      if base.length() > 0 && is_end {
        out.write_view(message[copied:i])
        out.write_string(".")
        i = end
        copied = i
        continue
      }
    }
    i += 1
  }
  out.write_view(message[copied:n])
  out.to_string()
}

///|
/// Reads and writes documents. Paths are relative to the root of the store and
/// never escape it. Implementations must list entries in a stable order.
pub(open) trait DocumentStore {
  /// The entries of a directory.
  async fn list(Self, @okf.StoreDir) -> Array[StoreEntry] raise StoreError
  async fn read_text(Self, @okf.StorePath) -> String raise StoreError
  async fn read_bytes(Self, @okf.StorePath) -> Bytes raise StoreError
  /// Writes text, and creates missing parent directories.
  async fn write_text(Self, @okf.StorePath, String) -> Unit raise StoreError
  /// Writes bytes, and creates missing parent directories.
  async fn write_bytes(Self, @okf.StorePath, Bytes) -> Unit raise StoreError
  /// Deletes a file. Deleting a missing file is not an error.
  async fn delete(Self, @okf.StorePath) -> Unit raise StoreError
  /// The modification time of a file, when the store knows it.
  async fn modified(Self, @okf.StorePath) -> @okf.Instant? raise StoreError
}

///|
/// Validates a path for a store: `/` and `\` are both separators, and a path
/// that escapes the root is refused.
pub fn safe_path(text : String) -> @okf.StorePath raise StoreError {
  @okf.StorePath(text) catch {
    _ => raise InvalidPath(text)
  }
}

///|
/// Reads every file under `under` into a document set. Markdown files are read
/// as text and other files as bytes; `assets=false` leaves other files out. An
/// entry that the store cannot read raises `Failed` with its path and reason.
pub async fn load_set(
  store : &DocumentStore,
  under~ : @okf.StoreDir = @okf.StoreDir::root(),
  assets~ : Bool = true,
) -> @okf.DocumentSet raise StoreError {
  let entries : Array[@okf.FileEntry] = []
  async fn walk(dir : @okf.StoreDir) -> Unit raise StoreError {
    for entry in store.list(dir) {
      match entry.kind {
        Directory => walk(dir.child(entry.name))
        File => {
          let path = dir.file(entry.name)
          if @okf.is_markdown_name(entry.name.to_string()) {
            entries.push({ path, content: Text(store.read_text(path)), })
          } else if assets {
            entries.push({ path, content: Bytes(store.read_bytes(path)), })
          }
        }
        // The entry can be a Markdown file or a folder of them, so a load
        // never skips it.
        Unreadable(reason) => raise Failed(FileAt(dir.file(entry.name)), reason)
      }
    }
  }
  walk(under)
  @okf.DocumentSet(entries)
}

///|
/// Discovers the bundles under `under` in a store.
pub async fn load(
  store : &DocumentStore,
  under~ : @okf.StoreDir = @okf.StoreDir::root(),
  options~ : @okf.Options = @okf.Options::default(),
  profiles~ : ArrayView[&@knowledge.Profile] = [],
) -> @okf.Knowledge raise StoreError {
  let set = load_set(store, under~)
  @knowledge.discover(set, under~, options~, profiles~)
}

///|
/// Loads the bundle at `root` in a store.
pub async fn load_bundle(
  store : &DocumentStore,
  root~ : @okf.StoreDir = @okf.StoreDir::root(),
  options~ : @okf.Options = @okf.Options::default(),
  profiles~ : ArrayView[&@knowledge.Profile] = [],
) -> @okf.Bundle raise StoreError {
  let set = load_set(store, under=root)
  @knowledge.load_bundle(set, root~, options~, profiles~)
}

///|
/// Writes each change of a plan to a store and returns the number of writes
/// and deletes. A plan never holds an update that changes nothing.
pub async fn apply(
  plan : @edit.EditPlan,
  store : &DocumentStore,
) -> Int32 raise StoreError {
  let mut count = 0
  for change in plan.changes() {
    match change {
      Create(path~, text~) | Update(path~, after=text, ..) =>
        store.write_text(path, text)
      CreateBinary(path~, bytes~) => store.write_bytes(path, bytes)
      Delete(path~) => store.delete(path)
    }
    count += 1
  }
  count
}

///|
/// Whether a derived index matches the knowledge it was built from.
#derive(Eq, Debug)
pub(all) enum IndexStatus {
  /// The index was never built.
  Missing
  Fresh
  /// The index differs from the knowledge, with a reason.
  Stale(String)
}

///|
/// The metadata that an index records at build time: a schema version of at
/// least 1 and a document count of at least 0.
#derive(Eq, Debug)
pub struct IndexMetadata {
  schema_version : Int32
  built_at : @okf.Instant
  document_count : Int32
}

///|
/// Checks index metadata. Raises `InvalidMetadata` for a schema version below
/// 1 or a negative document count.
pub fn IndexMetadata::IndexMetadata(
  schema_version~ : Int32,
  built_at~ : @okf.Instant,
  document_count~ : Int32,
) -> IndexMetadata raise IndexError {
  if schema_version < 1 || document_count < 0 {
    raise InvalidMetadata(schema_version~, document_count~)
  }
  { schema_version, built_at, document_count, }
}

///|
/// Raised by index and search providers.
#derive(Eq, Debug)
pub(all) suberror IndexError {
  /// The index was never built.
  NotBuilt
  /// Index metadata with a schema version below 1 or a negative document count.
  InvalidMetadata(schema_version~ : Int32, document_count~ : Int32)
  /// Any other failure.
  IndexFailed(String)
}

///|
/// A derived index over loaded knowledge. An implementation can keep it in
/// memory, or in a database such as SQLite or RocksDB.
pub(open) trait IndexProvider {
  /// Builds the index from the knowledge, recording the instant of `clock`.
  async fn build(Self, @okf.Knowledge, &@okf.Clock) -> IndexMetadata raise IndexError
  /// Compares the index with the knowledge.
  async fn status(Self, @okf.Knowledge) -> IndexStatus raise IndexError
  /// The metadata of the last build.
  async fn metadata(Self) -> IndexMetadata? raise IndexError
  /// The concepts that match every filter.
  async fn documents(Self, ArrayView[@okf.Filter]) -> Array[@okf.DocKey] raise IndexError
  /// The values of a facet with their counts.
  async fn facet(Self, @okf.Facet) -> Array[(String, Int32)] raise IndexError
  /// The links from a document.
  async fn links_from(Self, @okf.DocKey) -> Array[@okf.Edge] raise IndexError
  /// The resolved links to a document.
  async fn backlinks(Self, @okf.DocKey) -> Array[@okf.Edge] raise IndexError
  /// The outline of a document.
  async fn headings(Self, @okf.DocKey) -> Array[@okf.Heading] raise IndexError
  /// The `sources` of a document.
  async fn sources(Self, @okf.DocKey) -> Array[@okf.Source] raise IndexError
}

///|
/// Ranked search over an index.
pub(open) trait SearchProvider {
  async fn search(Self, @okf.SearchRequest) -> Array[@okf.SearchHit] raise IndexError
}

///|
/// A fingerprint of the documents of the knowledge, to detect changes.
pub fn fingerprint(knowledge : @okf.Knowledge) -> Map[@okf.DocKey, Int32] {
  let out : Map[@okf.DocKey, Int32] = Map([])
  for pair in knowledge.documents() {
    out[@okf.DocKey::of(pair.0, pair.1)] = pair.1.text().hash()
  }
  out
}

///|
pub extend EntryKind with Eq::{not_equal, equal}

///|
pub extend EntryKind with @debug.Debug::{to_repr}

///|
pub extend StoreEntry with Eq::{not_equal, equal}

///|
pub extend StoreEntry with @debug.Debug::{to_repr}

///|
pub extend StoreError with Eq::{not_equal, equal}

///|
pub extend StoreError with @debug.Debug::{to_repr}

///|
pub extend IndexStatus with Eq::{not_equal, equal}

///|
pub extend IndexStatus with @debug.Debug::{to_repr}

///|
pub extend IndexMetadata with Eq::{not_equal, equal}

///|
pub extend IndexMetadata with @debug.Debug::{to_repr}

///|
pub extend IndexError with Eq::{not_equal, equal}

///|
pub extend IndexError with @debug.Debug::{to_repr}

///|
pub extend StoreLocation with Eq::{not_equal, equal}

///|
pub extend StoreLocation with @debug.Debug::{to_repr}

///|
pub extend StoreLocation with Show::{output}

///|
pub extend StoreRoot with Eq::{not_equal, equal}

///|
pub extend StoreRoot with Hash::{hash, hash_combine}

///|
pub extend StoreRoot with @debug.Debug::{to_repr}

///|
pub extend RootError with Eq::{not_equal, equal}

///|
pub extend RootError with @debug.Debug::{to_repr}

///|
pub extend StoreRoot with Show::{output}
