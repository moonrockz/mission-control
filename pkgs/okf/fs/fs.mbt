///|
/// What a file system store can reach: the inside of one directory, or the whole
/// machine.
priv enum Reach {
  /// Every path must resolve inside the root, following symlinks. Errors name
  /// locations relative to the root, never host paths.
  Inside(@provider.StoreRoot)
  /// Each path of the machine, in a layout of its store paths. A link can go to
  /// each place, also to another drive.
  Machine(@provider.MachineLayout)
}

///|
/// The code that `FsStore` and `MachineStore` share.
priv struct Files {
  reach : Reach
}

///|
/// A document store over a directory of the local file system, for the
/// native and wasm targets. Every path must resolve inside the root, following
/// symlinks; a path that leaves it is refused with `PermissionDenied`. Errors
/// name locations relative to the root, never host paths. A listing leaves out
/// each name that starts with `.`, on each system, and on Windows each entry
/// with the attribute "hidden".
struct FsStore {
  root : @provider.StoreRoot
  files : Files
}

///|
/// A store rooted at the directory `root`.
pub fn FsStore::FsStore(root : @provider.StoreRoot) -> FsStore {
  { root, files: { reach: Inside(root), }, }
}

///|
pub fn FsStore::root(self : FsStore) -> @provider.StoreRoot {
  self.root
}

///|
/// A document store over the whole file system of the machine, for the native
/// and wasm targets. With the layout `RootSlash`, the store path `home/a.md` is
/// `/home/a.md`. With the layout `WindowsDrives`, the first name of a store path
/// is a drive: `C:/Users/a.md` is `C:\Users\a.md`, and a store path whose first
/// name is not a drive is not found. The store follows each link, also to
/// another drive. An error names the full store path, and its message keeps
/// each path that the system gave. Its listings hide the same entries as
/// `FsStore`.
struct MachineStore {
  layout : @provider.MachineLayout
  files : Files
}

///|
/// The store of the whole machine, with the layout of its store paths.
pub fn MachineStore::MachineStore(
  layout : @provider.MachineLayout,
) -> MachineStore {
  { layout, files: { reach: Machine(layout), }, }
}

///|
pub fn MachineStore::layout(self : MachineStore) -> @provider.MachineLayout {
  self.layout
}

///|
/// The host path of the segments, or `None` when the machine layout has no
/// file for them: a store path on Windows whose first name is not a drive.
fn Files::full(self : Files, segments : ArrayView[String]) -> String? {
  match self.reach {
    Inside(root) => Some(root.join(segments))
    Machine(layout) =>
      match layout.split(segments) {
        Some((Root, rest)) => Some("/" + rest.iter().collect().join("/"))
        Some((Drive(letter), rest)) =>
          Some("\{letter}:/" + rest.iter().collect().join("/"))
        None => None
      }
  }
}

///|
fn Files::dir(
  self : Files,
  dir : @okf.StoreDir,
) -> String raise @provider.StoreError {
  match self.full(dir.segments().iter().collect()) {
    Some(full) => full
    None => raise NotFound(DirectoryAt(dir))
  }
}

///|
fn Files::file(
  self : Files,
  path : @okf.StorePath,
) -> String raise @provider.StoreError {
  match self.full(path.segments().iter().collect()) {
    Some(full) => full
    None => raise NotFound(FileAt(path))
  }
}

///|
/// The text of an error of the system. Inside a root, the root is removed, so
/// that the text names no host path. On the machine, the text keeps each path.
fn Files::reason(self : Files, error : Error) -> String {
  match self.reach {
    Inside(root) => root.relative_message(error.to_string())
    // A store of the machine gives the text of the system, such as `Access is denied.`,
    // and the caller names the path.
    Machine(_) =>
      match error {
        @os_error.OSError(errno, ..) => system_text(errno)
        other => other.to_string()
      }
  }
}

///|
/// The text of the system for an error number, such as `Access is denied.`.
/// `moonbitlang/async` gives the text only through `Show`, which writes
/// `OSError("<context>: <text>")` as a quoted string; with an empty context only
/// the text remains.
fn system_text(errno : Int32) -> String {
  let shown = @os_error.OSError(errno, context="").to_string()
  guard shown.strip_prefix("OSError(\": ") is Some(rest) &&
    rest.strip_suffix("\")") is Some(quoted) else {
    return shown
  }
  quoted
  .to_owned()
  .replace_all(old="\\\"", new="\"")
  .replace_all(old="\\\\", new="\\")
}

///|
/// A failure at `at`.
fn Files::failed(
  self : Files,
  at : @provider.StoreLocation,
  error : Error,
) -> @provider.StoreError {
  Failed(at, self.reason(error))
}

///|
async fn Files::exists(
  self : Files,
  at : @provider.StoreLocation,
  full : String,
) -> Bool raise @provider.StoreError {
  @fs.exists(full) catch {
    e => raise self.failed(at, e)
  }
}

///|
fn parent_of(path : String) -> String? {
  match path.rev_find("/") {
    Some(0) => Some("/")
    Some(i) => Some(path[:i].to_owned())
    None => None
  }
}

///|
/// The real path of `full`, the host path of `at`.
async fn Files::real_path(
  self : Files,
  at : @provider.StoreLocation,
  full : String,
) -> RealPath raise @provider.StoreError {
  let real = @fs.realpath(full) catch { e => raise self.failed(at, e) }
  RealPath(real)
}

///|
/// The real path of the root, or `None` on the machine, which has no root to
/// stay inside.
async fn Files::real_root(self : Files) -> RealPath? raise @provider.StoreError {
  guard self.reach is Inside(root) else { return None }
  let at = @provider.StoreLocation::DirectoryAt(@okf.StoreDir::root())
  let root = root.to_string()
  if !self.exists(at, root) {
    raise NotFound(at)
  }
  Some(self.real_path(at, root))
}

///|
/// Refuses `full`, the host path of `at`, when it or its nearest existing
/// parent resolves outside the root after symlinks are followed. The machine
/// refuses nothing.
async fn Files::confine(
  self : Files,
  at : @provider.StoreLocation,
  full : String,
) -> Unit raise @provider.StoreError {
  guard self.real_root() is Some(root) else { return }
  let mut current = full
  while true {
    if self.exists(at, current) {
      if !self.real_path(at, current).is_inside(root) {
        raise PermissionDenied(at)
      }
      return
    }
    match parent_of(current) {
      Some(parent) if parent != current => current = parent
      _ => return
    }
  }
}

///|
/// The kind of the entry `child` of a listing, or `None` when the listing
/// leaves it out: a link that is broken or that leaves the root, and an entry
/// that is not a file or a directory. An entry whose kind the system cannot
/// read is `Unreadable`, with the reason of the system.
async fn Files::entry_kind(
  self : Files,
  root : RealPath?,
  child_at : @provider.StoreLocation,
  child : String,
) -> @provider.EntryKind? noraise {
  let kind = @fs.kind(child, follow_symlink=false) catch {
    e => return Some(Unreadable(self.reason(e)))
  }
  let kind = match kind {
    SymLink => {
      // A broken link is not listed. Inside a root, a link is listed only when
      // it resolves inside the root.
      let target_exists = (Some(@fs.exists(child)) catch {
        e => return Some(Unreadable(self.reason(e)))
      }).unwrap_or(false)
      guard target_exists else { return None }
      if root is Some(root) {
        let real = self.real_path(child_at, child) catch {
          Failed(_, reason) => return Some(Unreadable(reason))
          _ => return None
        }
        guard real.is_inside(root) else { return None }
      }
      @fs.kind(child) catch {
        e => return Some(Unreadable(self.reason(e)))
      }
    }
    other => other
  }
  match kind {
    Directory => Some(Directory)
    Regular => Some(File)
    _ => None
  }
}

///|
async fn Files::list(
  self : Files,
  dir : @okf.StoreDir,
) -> Array[@provider.StoreEntry] raise @provider.StoreError {
  let at = @provider.StoreLocation::DirectoryAt(dir)
  // The root of a machine with drives has no folder: the drives are not files.
  if self.reach is Machine(WindowsDrives) && dir.is_root() {
    return []
  }
  let full = self.dir(dir)
  if !self.exists(at, full) {
    raise NotFound(at)
  }
  self.confine(at, full)
  let root = self.real_root()
  let names = @fs.readdir(full, include_hidden=false, sort=true) catch {
    e => raise self.failed(at, e)
  }
  let base = if full.has_suffix("/") { full } else { full + "/" }
  let out = []
  for name in names {
    // A name that starts with `.` is hidden on each system.
    if name.has_prefix(".") {
      continue
    }
    // A host name that is not one valid segment is not part of the store.
    let entry = @okf.EntryName(name) catch { _ => continue }
    let child_at = @provider.StoreLocation::FileAt(dir.file(entry))
    match self.entry_kind(root, child_at, base + name) {
      Some(kind) => out.push(@provider.StoreEntry::{ name: entry, kind, })
      None => ()
    }
  }
  out.sort_by((a, b) => {
    @okf.lexical_compare(a.name.to_string(), b.name.to_string())
  })
  out
}

///|
async fn Files::read_text(
  self : Files,
  path : @okf.StorePath,
) -> String raise @provider.StoreError {
  let at = @provider.StoreLocation::FileAt(path)
  let full = self.file(path)
  if !self.exists(at, full) {
    raise NotFound(at)
  }
  self.confine(at, full)
  let data = @fs.read_file(full) catch { e => raise self.failed(at, e) }
  data.text() catch {
    e => raise self.failed(at, e)
  }
}

///|
async fn Files::read_bytes(
  self : Files,
  path : @okf.StorePath,
) -> Bytes raise @provider.StoreError {
  let at = @provider.StoreLocation::FileAt(path)
  let full = self.file(path)
  if !self.exists(at, full) {
    raise NotFound(at)
  }
  self.confine(at, full)
  let data = @fs.read_file(full) catch { e => raise self.failed(at, e) }
  data.binary()
}

///|
async fn Files::prepare_write(
  self : Files,
  path : @okf.StorePath,
) -> String raise @provider.StoreError {
  let full = self.file(path)
  let parent = path.parent()
  if !parent.is_root() {
    let dir_at = @provider.StoreLocation::DirectoryAt(parent)
    let dir = self.dir(parent)
    self.confine(dir_at, dir)
    @fs.mkdir(dir, recursive=true, allow_exist=true) catch {
      e => raise self.failed(dir_at, e)
    }
  }
  self.confine(FileAt(path), full)
  full
}

///|
async fn Files::write_text(
  self : Files,
  path : @okf.StorePath,
  text : String,
) -> Unit raise @provider.StoreError {
  let full = self.prepare_write(path)
  @fs.write_file(full, text, create_mode=CreateOrTruncate) catch {
    e => raise self.failed(FileAt(path), e)
  }
}

///|
async fn Files::write_bytes(
  self : Files,
  path : @okf.StorePath,
  bytes : Bytes,
) -> Unit raise @provider.StoreError {
  let full = self.prepare_write(path)
  @fs.write_file(full, bytes, create_mode=CreateOrTruncate) catch {
    e => raise self.failed(FileAt(path), e)
  }
}

///|
async fn Files::delete(
  self : Files,
  path : @okf.StorePath,
) -> Unit raise @provider.StoreError {
  let at = @provider.StoreLocation::FileAt(path)
  let full = self.file(path)
  // Deleting a symlink removes the link, so only its directory must be inside.
  match parent_of(full) {
    Some(parent) => self.confine(at, parent)
    None => ()
  }
  let present = self.exists(at, full) ||
    (@fs.kind(full, follow_symlink=false) catch { _ => Unknown }) is SymLink
  if present {
    @fs.remove(full) catch {
      e => raise self.failed(at, e)
    }
  }
}

///|
async fn Files::modified(
  self : Files,
  path : @okf.StorePath,
) -> @okf.Instant? raise @provider.StoreError {
  let at = @provider.StoreLocation::FileAt(path)
  let full = self.file(path)
  if !self.exists(at, full) {
    raise NotFound(at)
  }
  self.confine(at, full)
  let (sec, nsec) = @fs.mtime(full) catch { e => raise self.failed(at, e) }
  Some(@okf.Instant::of_millis(sec * 1000L + (nsec / 1000000).to_int64()))
}

///|
pub impl @provider.DocumentStore for FsStore with fn list(self, dir) {
  self.files.list(dir)
}

///|
pub impl @provider.DocumentStore for FsStore with fn read_text(self, path) {
  self.files.read_text(path)
}

///|
pub impl @provider.DocumentStore for FsStore with fn read_bytes(self, path) {
  self.files.read_bytes(path)
}

///|
pub impl @provider.DocumentStore for FsStore with fn write_text(
  self,
  path,
  text,
) {
  self.files.write_text(path, text)
}

///|
pub impl @provider.DocumentStore for FsStore with fn write_bytes(
  self,
  path,
  bytes,
) {
  self.files.write_bytes(path, bytes)
}

///|
pub impl @provider.DocumentStore for FsStore with fn delete(self, path) {
  self.files.delete(path)
}

///|
pub impl @provider.DocumentStore for FsStore with fn modified(self, path) {
  self.files.modified(path)
}

///|
pub impl @provider.DocumentStore for MachineStore with fn list(self, dir) {
  self.files.list(dir)
}

///|
pub impl @provider.DocumentStore for MachineStore with fn read_text(self, path) {
  self.files.read_text(path)
}

///|
pub impl @provider.DocumentStore for MachineStore with fn read_bytes(self, path) {
  self.files.read_bytes(path)
}

///|
pub impl @provider.DocumentStore for MachineStore with fn write_text(
  self,
  path,
  text,
) {
  self.files.write_text(path, text)
}

///|
pub impl @provider.DocumentStore for MachineStore with fn write_bytes(
  self,
  path,
  bytes,
) {
  self.files.write_bytes(path, bytes)
}

///|
pub impl @provider.DocumentStore for MachineStore with fn delete(self, path) {
  self.files.delete(path)
}

///|
pub impl @provider.DocumentStore for MachineStore with fn modified(self, path) {
  self.files.modified(path)
}

///|
pub extend FsStore with @provider.DocumentStore::{
  read_bytes,
  list,
  write_bytes,
  delete,
  modified,
  read_text,
  write_text,
}

///|
pub extend MachineStore with @provider.DocumentStore::{
  read_bytes,
  list,
  write_bytes,
  delete,
  modified,
  read_text,
  write_text,
}
