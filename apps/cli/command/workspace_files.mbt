// The file port of the dictionary commands: the read operations of a
// workspace, the creation of a folder, and the replacement of a file in one
// step. The shell gives the files of the machine. `MemoryFiles` gives files in
// memory for the tests.

///|
/// The result of a change of the files of a workspace.
#derive(Eq, Debug)
pub(all) enum FileChange {
  Changed
  /// The reason of the system, as a text for people.
  Failed(String)
}

///|
/// The files of a workspace, with the paths of the platform. The dictionary
/// commands read and write through it.
pub(open) trait WorkspaceFiles {
  async fn look(Self, @core.FolderPath) -> @core.Looked noraise
  async fn names(Self, @core.FolderPath) -> @core.Listing noraise
  async fn read_file(Self, @core.FolderPath, @core.ReadLimit) -> @core.FileText noraise
  /// The path after the system follows each link.
  async fn real_path(Self, @core.FolderPath) -> @core.RealPathAnswer noraise
  /// Makes one folder in a folder that exists. A folder that exists is no
  /// failure.
  async fn make_folder(Self, @core.FolderPath) -> FileChange noraise
  /// Replaces the file in one step, so that a reader gets the old text or the
  /// new text. On Linux and on macOS, each user can read the new file and only
  /// the owner can write it.
  async fn write_file(Self, @core.FolderPath, String) -> FileChange noraise
}

///|
/// Answers an inquiry of the core with the files of the workspace. The
/// dictionary commands run no tool, so a step that runs a tool gets the answer
/// that the tool is not installed.
async fn[T] Host::ask(self : Host, inquiry : @core.Inquiry[T]) -> T noraise {
  let files = self.workspace_files
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      Run(_, resume_fn) => step = resume_fn(NotInstalled)
      Look(path, resume_fn) => step = resume_fn(files.look(path))
      Names(path, resume_fn) => step = resume_fn(files.names(path))
      ReadFile(path, resume_fn) =>
        step = resume_fn(files.read_file(path, @core.ReadLimit::standard()))
      ReadFileUpTo(path, limit, resume_fn) =>
        step = resume_fn(files.read_file(path, limit))
      RealPath(path, resume_fn) => step = resume_fn(files.real_path(path))
    }
  }
  panic()
}

///|
/// What is at a path of `MemoryFiles`.
priv enum MemoryEntry {
  FolderEntry
  FileEntry(String)
  /// A link to a path. The target can be a path that has no entry.
  LinkEntry(@core.FolderPath)
}

///|
/// The files of a workspace in memory, for the tests of the dictionary
/// commands. Each path is absolute, and a link is an entry that names its
/// target. The keys follow the rule of the platform of a path, so the case of
/// letters does not count on Windows.
pub struct MemoryFiles {
  priv entries : Map[String, (@core.FolderPath, MemoryEntry)]
  /// The reason for each file that the system refuses to read, by the key of
  /// its real path.
  priv unreadable : Map[String, String]
  /// The reason for which each change fails, when the files refuse a change.
  priv mut refusal : String?
  /// The text that a second writer gives to a file after the next read of the
  /// file, by the key of its real path.
  priv after_read : Map[String, String]
  /// The text of a file that a second writer makes after the next answer that
  /// nothing is at its path, by the key of the path.
  priv after_missing : Map[String, (@core.FolderPath, String)]
}

///|
/// No file.
pub fn MemoryFiles::new() -> MemoryFiles {
  {
    entries: Map([]),
    unreadable: Map([]),
    refusal: None,
    after_read: Map([]),
    after_missing: Map([]),
  }
}

///|
/// Adds each folder above `path` that the files do not have.
fn MemoryFiles::add_parents(
  self : MemoryFiles,
  path : @core.FolderPath,
) -> Unit {
  let mut current = path.parent()
  while current is Some(folder) {
    if !self.entries.contains(folder.canonical_key()) {
      self.entries[folder.canonical_key()] = (folder, FolderEntry)
    }
    current = folder.parent()
  }
}

///|
/// Adds a folder, and the folders above it.
pub fn MemoryFiles::add_folder(
  self : MemoryFiles,
  path : @core.FolderPath,
) -> Unit {
  self.add_parents(path)
  self.entries[path.canonical_key()] = (path, FolderEntry)
}

///|
/// Adds or replaces a file, and adds the folders above it.
pub fn MemoryFiles::add_file(
  self : MemoryFiles,
  path : @core.FolderPath,
  text : String,
) -> Unit {
  self.add_parents(path)
  self.entries[path.canonical_key()] = (path, FileEntry(text))
}

///|
/// Adds a link at `path` to `target`, and the folders above `path`.
pub fn MemoryFiles::add_link(
  self : MemoryFiles,
  path : @core.FolderPath,
  target : @core.FolderPath,
) -> Unit {
  self.add_parents(path)
  self.entries[path.canonical_key()] = (path, LinkEntry(target))
}

///|
/// Makes the system refuse each read of the file at `path`, with this reason.
pub fn MemoryFiles::refuse_read(
  self : MemoryFiles,
  path : @core.FolderPath,
  reason : String,
) -> Unit {
  self.unreadable[path.canonical_key()] = reason
}

///|
/// Makes each later change fail with this reason.
pub fn MemoryFiles::refuse_changes(self : MemoryFiles, reason : String) -> Unit {
  self.refusal = Some(reason)
}

///|
/// Gives the file at `path` the text `text` after the next read of the file,
/// as a second writer does.
pub fn MemoryFiles::change_after_read(
  self : MemoryFiles,
  path : @core.FolderPath,
  text : String,
) -> Unit {
  self.after_read[path.canonical_key()] = text
}

///|
/// Makes the file at `path` with the text `text` after the next answer that
/// nothing is at `path`, as a second writer does.
pub fn MemoryFiles::create_after_missing(
  self : MemoryFiles,
  path : @core.FolderPath,
  text : String,
) -> Unit {
  self.after_missing[path.canonical_key()] = (path, text)
}

///|
/// The text of the file at `path`, after each link. `None` when no file is
/// there.
pub fn MemoryFiles::text(
  self : MemoryFiles,
  path : @core.FolderPath,
) -> String? {
  guard self.resolved(path, 0) is Some(real) else { return None }
  match self.entries.get(real.canonical_key()) {
    Some((_, FileEntry(text))) => Some(text)
    _ => None
  }
}

///|
/// True when a folder is at `path`, after each link.
pub fn MemoryFiles::has_folder(
  self : MemoryFiles,
  path : @core.FolderPath,
) -> Bool {
  self.resolved(path, 0) is Some(real) &&
  self.entries.get(real.canonical_key()) is Some((_, FolderEntry))
}

///|
/// The path of each file, in the order in which the files got them.
pub fn MemoryFiles::file_paths(self : MemoryFiles) -> Array[@core.FolderPath] {
  let out : Array[@core.FolderPath] = []
  for _, entry in self.entries {
    if entry is (path, FileEntry(_)) {
      out.push(path)
    }
  }
  out
}

///|
/// The most links that one path can follow.
let memory_link_limit : Int32 = 16

///|
/// The path after each link of each folder above it and of the path. `None`
/// for a chain of links that does not end. The result can be a path that has
/// no entry.
fn MemoryFiles::resolved(
  self : MemoryFiles,
  path : @core.FolderPath,
  followed : Int32,
) -> @core.FolderPath? {
  guard followed <= memory_link_limit else { return None }
  // The path and each folder above it, the root first.
  let chain : Array[@core.FolderPath] = [path]
  let mut above = path.parent()
  while above is Some(folder) {
    chain.push(folder)
    above = folder.parent()
  }
  chain.rev_in_place()
  let mut current = chain[0]
  for index in 1..<chain.length() {
    let name = chain[index].name()
    let next = @core.FolderPath::resolve(name, current) catch {
      _ => return None
    }
    current = match self.entries.get(next.canonical_key()) {
      Some((_, LinkEntry(target))) =>
        match self.resolved(target, followed + 1) {
          Some(real) => real
          None => return None
        }
      _ => next
    }
  }
  Some(current)
}

///|
/// The entry at a path, after each link.
fn MemoryFiles::entry_at(
  self : MemoryFiles,
  path : @core.FolderPath,
) -> (@core.FolderPath, MemoryEntry)? {
  guard self.resolved(path, 0) is Some(real) else { return None }
  // A path without a folder above it is the root of a file system.
  if real.parent() is None {
    return Some((real, FolderEntry))
  }
  self.entries.get(real.canonical_key())
}

///|
pub impl WorkspaceFiles for MemoryFiles with fn look(self, path) {
  match self.entry_at(path) {
    Some((_, FolderEntry)) => Folder
    Some((_, FileEntry(_))) => File
    _ => Missing
  }
}

///|
pub impl WorkspaceFiles for MemoryFiles with fn names(self, path) {
  guard self.entry_at(path) is Some((real, FolderEntry)) else { return Missing }
  let key = real.canonical_key()
  let names : Array[String] = []
  for _, entry in self.entries {
    let (child, _) = entry
    if child.parent() is Some(folder) && folder.canonical_key() == key {
      names.push(child.name())
    }
  }
  Entries(ReadOnlyArray::from_array(names))
}

///|
pub impl WorkspaceFiles for MemoryFiles with fn read_file(self, path, limit) {
  match self.entry_at(path) {
    Some((real, FileEntry(text))) =>
      match self.unreadable.get(real.canonical_key()) {
        Some(reason) => Failed(reason)
        None =>
          if @utf8.encode(text).length() > limit.bytes() {
            TooLarge
          } else {
            let key = real.canonical_key()
            if self.after_read.get(key) is Some(next) {
              self.after_read.remove(key)
              self.entries[key] = (real, FileEntry(next))
            }
            Found(text)
          }
      }
    Some((_, FolderEntry)) => Failed("path is not a regular file")
    _ => Missing
  }
}

///|
pub impl WorkspaceFiles for MemoryFiles with fn real_path(self, path) {
  match self.entry_at(path) {
    Some((real, _)) => Resolved(real)
    None => {
      let key = path.canonical_key()
      if self.after_missing.get(key) is Some((made, text)) {
        self.after_missing.remove(key)
        self.add_file(made, text)
      }
      Missing
    }
  }
}

///|
pub impl WorkspaceFiles for MemoryFiles with fn make_folder(self, path) {
  if self.refusal is Some(reason) {
    return Failed(reason)
  }
  guard path.parent() is Some(parent) && self.has_folder(parent) else {
    return Failed("No such file or directory")
  }
  match self.entry_at(path) {
    Some((_, FolderEntry)) => Changed
    Some(_) => Failed("File exists")
    None => {
      self.entries[path.canonical_key()] = (path, FolderEntry)
      Changed
    }
  }
}

///|
pub impl WorkspaceFiles for MemoryFiles with fn write_file(self, path, text) {
  if self.refusal is Some(reason) {
    return Failed(reason)
  }
  guard path.parent() is Some(parent) && self.has_folder(parent) else {
    return Failed("No such file or directory")
  }
  match self.entry_at(path) {
    Some((_, FolderEntry)) => Failed("Is a directory")
    // The replacement of a link replaces the link, as a rename does.
    _ => {
      self.entries[path.canonical_key()] = (path, FileEntry(text))
      Changed
    }
  }
}

///|
pub extend FileChange with Eq::{not_equal, equal}

///|
pub extend FileChange with @debug.Debug::{to_repr}

///|
pub extend MemoryFiles with WorkspaceFiles::{
  look,
  names,
  read_file,
  real_path,
  make_folder,
  write_file,
}
