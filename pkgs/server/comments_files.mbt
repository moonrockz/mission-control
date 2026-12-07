// The files of the comments of a workspace: `.mission-control/comments.jsonl`,
// `.mission-control/resources.jsonl` and `.mission-control/.gitattributes`.
//
// The server reads the kind of each of these paths without a link before it
// reads, makes or appends: `.mission-control/` must be a folder or missing, and
// each file must be a regular file or missing. A link, a junction on Windows, a
// pipe, a socket and a wrong kind are refused. A check of the real path is not
// sufficient for a file that the server appends to: a link to a file that does
// not exist has no real path, and an append would make the file at the end of
// the link, outside the workspace.
//
// Not protected: a hard link from a log to a file outside the workspace. It has
// the kind of a regular file, its real path is in the workspace, and the file
// API gives no count of links. Git cannot commit a hard link, so only a person
// or a tool with write access to the machine can make one.

///|
/// The read limit of a log: 16 MiB, the same as the limit of a dictionary file.
let log_read_limit : Int64 = 16_777_216L

///|
/// The size limit of a document with comments: 2 MiB.
let document_size_limit : Int64 = 2_097_152L

///|
/// The rights of a log and of `.gitattributes` on Linux and macOS: the files
/// are in the repository, so each user can read them.
let comments_file_mode : Int32 = 0o644

///|
/// The kind that a path of the comments must have when it exists.
priv enum WantedKind {
  WantFolder
  WantFile
}

///|
/// The paths of the comments of a workspace.
priv struct CommentsPaths {
  /// The root of the workspace, as the project list has it.
  root : @core.FolderPath
  /// The real path of the root.
  real_root : @core.FolderPath
  /// `.mission-control`.
  folder : @core.FolderPath
  /// `.mission-control/comments.jsonl`.
  comments : @core.FolderPath
  /// `.mission-control/resources.jsonl`.
  resources : @core.FolderPath
  /// `.mission-control/.gitattributes`.
  attributes : @core.FolderPath
  /// `.mission-control/notes.jsonl`, the notes log of v0.9.0. Only
  /// `convert_notes_log` reads it.
  notes : @core.FolderPath
}

///|
/// A path below the root that the code names. It is valid by construction.
fn constant_tree_path(text : String) -> @app.TreePath {
  @app.TreePath(text) catch {
    _ => abort("\{text} is a valid tree path")
  }
}

///|
/// The paths of the comments below the root of a workspace. Refuses a root that
/// does not exist.
async fn CommentsPaths::CommentsPaths(
  root : @core.FolderPath,
) -> CommentsPaths raise Refusal {
  let real_root = real_path(root) catch {
    error if is_missing(error) =>
      raise Refusal("Workspace folder is missing: \{root.to_string()}.")
    error =>
      raise Refusal("Cannot access workspace folder: \{reason_of(error)}.")
  }
  let below = (text : String) => root.join_tree(constant_tree_path(text))
  {
    root,
    real_root,
    folder: below(".mission-control"),
    comments: below(".mission-control/comments.jsonl"),
    resources: below(".mission-control/resources.jsonl"),
    attributes: below(".mission-control/.gitattributes"),
    notes: below(".mission-control/notes.jsonl"),
  }
}

///|
/// The name of a path of the comments for a message, such as
/// `.mission-control/comments.jsonl`.
fn CommentsPaths::label(
  self : CommentsPaths,
  path : @core.FolderPath,
) -> String {
  if path == self.folder {
    ".mission-control"
  } else if path == self.comments {
    ".mission-control/comments.jsonl"
  } else if path == self.resources {
    ".mission-control/resources.jsonl"
  } else if path == self.notes {
    ".mission-control/notes.jsonl"
  } else {
    ".mission-control/.gitattributes"
  }
}

///|
/// Reads the kind of a path of the comments without a link, and gives `true` when
/// the path exists. Refuses a kind that is not `wanted`, and a path whose real
/// path leaves the workspace.
async fn CommentsPaths::check_kind(
  self : CommentsPaths,
  path : @core.FolderPath,
  wanted : WantedKind,
) -> Bool raise Refusal {
  let label = self.label(path)
  let kind = @fs.kind(path.to_string(), follow_symlink=false) catch {
    error if is_missing(error) => return false
    error =>
      raise Refusal("Cannot read the kind of \{label}: \{reason_of(error)}.")
  }
  match (wanted, kind) {
    (WantFolder, Directory) | (WantFile, Regular) => ()
    (_, SymLink) =>
      raise Refusal(
        "Refused to use \{label}: it is a link. Comments do not follow links in .mission-control.",
      )
    (WantFolder, _) =>
      raise Refusal("Refused to use \{label}: it is not a folder.")
    (WantFile, _) =>
      raise Refusal("Refused to use \{label}: it is not a regular file.")
  }
  let real = real_path(path) catch {
    error =>
      raise Refusal(
        "Could not verify canonical path of \{label}: \{reason_of(error)}.",
      )
  }
  if !self.real_root.contains(real) {
    raise Refusal(
      "Refused to access outside workspace root: \{label} escapes workspace.",
    )
  }
  true
}

///|
/// Checks the kind of each path of the comments before a read or a write.
async fn CommentsPaths::check(self : CommentsPaths) -> Unit raise Refusal {
  if self.check_kind(self.folder, WantFolder) {
    for path in [self.comments, self.resources, self.attributes] {
      self.check_kind(path, WantFile) |> ignore
    }
  }
}

///|
/// The state of the notes log of v0.9.0, from the kind of its path without a
/// link. Does not read the file. The caller checked the kind of the folder.
async fn CommentsPaths::notes_log(
  self : CommentsPaths,
) -> @app.NotesLog raise Refusal {
  let label = self.label(self.notes)
  let kind = @fs.kind(self.notes.to_string(), follow_symlink=false) catch {
    error if is_missing(error) => return NoNotesLog
    error =>
      raise Refusal("Cannot read the kind of \{label}: \{reason_of(error)}.")
  }
  match kind {
    Regular => NotesLogFound
    _ => NotesLogBlocked
  }
}

///|
/// The problem for a notes log of v0.9.0 in the reply.
fn notes_log_problem(state : @app.NotesLog) -> String? {
  match state {
    NoNotesLog => None
    NotesLogFound =>
      Some(
        ".mission-control/notes.jsonl is a notes log of Mission Control 0.9.0. Its comments are not shown, and new comments cannot be written, until it is converted. Use Convert to convert it.",
      )
    NotesLogBlocked =>
      Some(
        ".mission-control/notes.jsonl is not a regular file, so it cannot be converted. New comments cannot be written until it is removed or replaced.",
      )
  }
}

///|
/// Why the commands that write are refused while a notes log of v0.9.0 exists:
/// a write makes new identifiers, and the identifier source does not read that
/// log, so a new identifier could be one that the old log has.
fn notes_log_block(state : @app.NotesLog) -> String? {
  match state {
    NoNotesLog => None
    NotesLogFound =>
      Some(
        ".mission-control/notes.jsonl of Mission Control 0.9.0 must be converted first. Use Convert in the Comments tab.",
      )
    NotesLogBlocked =>
      Some(
        ".mission-control/notes.jsonl is not a regular file. Remove or replace it first.",
      )
  }
}

///|
/// The bytes of a file, read with a limit.
priv enum FileBytes {
  /// Nothing is at the path.
  NoFile
  /// The file is larger than the limit.
  OverLimit
  Content(Bytes)
}

///|
/// Reads the bytes of the regular file at `path`, at most `limit` bytes.
/// Raises the error of the system, and `Refusal` for a path that is not a
/// regular file.
async fn read_limited(path : String, limit : Int64) -> FileBytes {
  let file = @fs.open(path, mode=ReadOnly) catch {
    error if is_missing(error) => return NoFile
    error => raise error
  }
  defer file.close()
  guard file.kind() is Regular else {
    raise Refusal("\{path} is not a regular file.")
  }
  if file.size() > limit {
    return OverLimit
  }
  let chunks : Array[Bytes] = []
  let mut total : Int64 = 0L
  while file.read_some(max_len=65536) is Some(chunk) {
    total += chunk.length().to_int64()
    if total > limit {
      return OverLimit
    }
    chunks.push(chunk)
  }
  let out = FixedArray::make(total.to_int(), b'\x00')
  let mut offset = 0
  for chunk in chunks {
    out.blit_from_bytes(offset, chunk, 0, chunk.length())
    offset += chunk.length()
  }
  Content(Bytes::from_array(out[:]))
}

///|
/// The text of a log.
priv enum LogText {
  /// The log does not exist.
  NoLog
  /// The text of the log, decoded as UTF-8.
  LogOf(String)
  /// The log is larger than the read limit, so it is not read.
  LogTooLarge
}

///|
/// Reads a log of the comments. The caller checked the kind of its path.
async fn CommentsPaths::read_log(
  self : CommentsPaths,
  path : @core.FolderPath,
) -> LogText raise Refusal {
  let label = self.label(path)
  let read = read_limited(path.to_string(), log_read_limit) catch {
    Refusal(_) as refusal => raise refusal
    error => raise Refusal("Failed reading \{label}: \{reason_of(error)}.")
  }
  match read {
    NoFile => NoLog
    OverLimit => LogTooLarge
    Content(bytes) => LogOf(@utf8.decode_lossy(bytes[:]))
  }
}

///|
/// Checks the kinds of the paths of the comments, and reads a log.
async fn CommentsPaths::read_checked(
  self : CommentsPaths,
  path : @core.FolderPath,
) -> LogText raise Refusal {
  self.check()
  self.read_log(path)
}

///|
/// The text for a log that is larger than the read limit.
fn too_large_log_text(label : String) -> String {
  "\{label} is larger than 16 MiB, so it was not read. Commands that write comments are refused until the file is smaller."
}

///|
/// Makes `.mission-control` when it does not exist, and checks its kind.
async fn CommentsPaths::ensure_folder(
  self : CommentsPaths,
) -> Unit raise Refusal {
  ensure_folder(self.folder.to_string()) catch {
    error =>
      raise Refusal(
        "Could not create .mission-control folder: \{reason_of(error)}",
      )
  }
  if !self.check_kind(self.folder, WantFolder) {
    raise Refusal("Could not verify canonical path of .mission-control.")
  }
}

///|
/// Adds the line `*.jsonl text eol=lf merge=union` to
/// `.mission-control/.gitattributes` when the file does not have it. Each other
/// line of the file stays. The file is written by a move of a new file over
/// the name, so a reader sees the old text or the new text.
async fn CommentsPaths::keep_attributes(
  self : CommentsPaths,
) -> Unit raise Refusal {
  self.check_kind(self.attributes, WantFile) |> ignore
  let label = self.label(self.attributes)
  let read = read_limited(self.attributes.to_string(), log_read_limit) catch {
    Refusal(_) as refusal => raise refusal
    error => raise Refusal("Failed reading \{label}: \{reason_of(error)}.")
  }
  let text = match read {
    NoFile => ""
    OverLimit => raise Refusal("\{label} is larger than 16 MiB.")
    Content(bytes) => @utf8.decode_lossy(bytes[:])
  }
  guard @core.with_jsonl_attributes(text) is Some(updated) else { return }
  write_config_file(self.attributes.to_string(), updated) catch {
    error => raise Refusal("Failed writing \{label}: \{reason_of(error)}")
  }
}

///|
/// The size in bytes of a log of `size` bytes that ends with `last_byte` after
/// the append of `lines`: the bytes in UTF-8 of the text that the append writes,
/// with the line feed that it puts first when the log does not end with one.
fn projected_log_size(
  size : Int64,
  last_byte : Byte?,
  lines : ArrayView[String],
) -> Int64 {
  let text = @resource.append_text(last_byte~, lines)
  size + @utf8.encode(text).length().to_int64()
}

///|
/// The text of a refused append that would make a log larger than the read
/// limit.
fn log_limit_refusal_text(label : String) -> String {
  "The write would make \{label} larger than 16 MiB, so it was refused and no file was changed. A log larger than 16 MiB cannot be read."
}

///|
/// The end of a log before an append: its size and its last byte. Refuses a log
/// that is larger than the read limit.
async fn CommentsPaths::log_end(
  self : CommentsPaths,
  path : @core.FolderPath,
) -> (Int64, Byte?) raise Refusal {
  let label = self.label(path)
  log_end_of(path.to_string(), label) catch {
    Refusal(_) as refusal => raise refusal
    error => raise Refusal("Failed reading \{label}: \{reason_of(error)}.")
  }
}

///|
/// Refuses an append of `lines` that would make the log at `path` larger than
/// the read limit. Changes no file.
async fn CommentsPaths::check_append(
  self : CommentsPaths,
  path : @core.FolderPath,
  lines : Array[String],
) -> Unit raise Refusal {
  guard !lines.is_empty() else { return }
  // The kind first: a link is refused before it is opened.
  self.check_kind(path, WantFile) |> ignore
  let (size, last_byte) = self.log_end(path)
  if projected_log_size(size, last_byte, lines[:]) > log_read_limit {
    raise Refusal(log_limit_refusal_text(self.label(path)))
  }
}

///|
/// Appends lines to a log of the comments, after the check of the kinds, of the
/// size after the append and of the line of `.gitattributes`. The log is never
/// written again in place. When the last byte of a log that is not empty is not
/// a line feed, a line feed comes first. All lines go in one write, each with
/// its line feed. An append that would make the log larger than the read limit
/// is refused before a file changes.
async fn CommentsPaths::append(
  self : CommentsPaths,
  path : @core.FolderPath,
  lines : Array[String],
) -> Unit raise Refusal {
  guard !lines.is_empty() else { return }
  let label = self.label(path)
  self.check()
  self.check_append(path, lines)
  self.ensure_folder()
  self.keep_attributes()
  self.check_kind(path, WantFile) |> ignore
  let (_, last_byte) = self.log_end(path)
  let text = @resource.append_text(last_byte~, lines[:])
  try {
    let file = @fs.open(
      path.to_string(),
      mode=WriteOnly,
      append=true,
      create_mode=OpenOrCreate,
      permission=comments_file_mode,
    )
    defer file.close()
    guard file.kind() is Regular else {
      raise Refusal("Refused to use \{label}: it is not a regular file.")
    }
    file.write(text)
  } catch {
    Refusal(_) as refusal => raise refusal
    error => raise Refusal("Failed writing \{label}: \{reason_of(error)}.")
  }
}

///|
/// The size of a log and its last byte, or `None` for the last byte when the
/// log is empty or does not exist. Refuses a log that is larger than the read
/// limit.
async fn log_end_of(path : String, label : String) -> (Int64, Byte?) {
  let file = @fs.open(path, mode=ReadOnly) catch {
    error if is_missing(error) => return (0L, None)
    error => raise error
  }
  defer file.close()
  let size = file.size()
  if size > log_read_limit {
    raise Refusal(too_large_log_text(label))
  }
  guard size > 0L else { return (0L, None) }
  let last = file.read_exactly_at(1, position=size - 1L)
  (size, Some(last[0]))
}

///|
/// The comment log of a workspace, `.mission-control/comments.jsonl`: the store
/// `workspace` of the registry of comment stores.
priv struct FileCommentStore {
  paths : CommentsPaths
}

///|
impl @store.CommentStore for FileCommentStore with fn id(_) {
  @resource.StoreId::workspace()
}

///|
impl @store.CommentStore for FileCommentStore with fn writable(_) {
  true
}

///|
impl @store.CommentStore for FileCommentStore with fn read(self) {
  let paths = self.paths
  let text = paths.read_checked(paths.comments) catch {
    Refusal(message) => raise @store.StoreError::StoreFailed(message~)
  }
  match text {
    NoLog => @resource.LogRead(events=[])
    LogOf(text) => @resource.read_comment_log(text)
    LogTooLarge =>
      raise @store.StoreError::StoreFailed(
        message=too_large_log_text(paths.label(paths.comments)),
      )
  }
}

///|
impl @store.CommentStore for FileCommentStore with fn append(self, events) {
  let lines = events.iter().map(event => event.to_line()).collect()
  self.paths.append(self.paths.comments, lines) catch {
    Refusal(message) => raise @store.StoreError::StoreFailed(message~)
  }
}

///|
/// The binding log of a workspace, `.mission-control/resources.jsonl`.
priv struct FileBindingLog {
  paths : CommentsPaths
}

///|
impl @store.BindingLog for FileBindingLog with fn read(self) {
  let paths = self.paths
  let text = paths.read_checked(paths.resources) catch {
    Refusal(message) => raise @store.StoreError::StoreFailed(message~)
  }
  match text {
    NoLog => @resource.LogRead(events=[])
    LogOf(text) => @resource.read_binding_log(text)
    LogTooLarge =>
      raise StoreFailed(
        message=too_large_log_text(paths.label(paths.resources)),
      )
  }
}

///|
impl @store.BindingLog for FileBindingLog with fn append(self, events) {
  let lines = events.iter().map(event => event.to_line()).collect()
  self.paths.append(self.paths.resources, lines) catch {
    Refusal(message) => raise @store.StoreError::StoreFailed(message~)
  }
}
