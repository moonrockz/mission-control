// The parse of `git log --numstat` output and the kind of each file (design
// RUN-1). This package has no I/O: it reads the text that Git prints.

///|
/// The text at the start of the line of each commit in the output of `git log`
/// with `log_format`.
pub let commit_marker : String = "@@commit "

///|
/// The `--format` option of `git log` for `parse_log`: one line for each
/// commit with the marker, the object ID and the committer time in seconds,
/// such as `@@commit 0123...cdef 1796839893`.
pub let log_format : String = "--format=@@commit %H %ct"

///|
/// The arguments of `git` (with no program name) that print the commits from
/// `base` to `tip` for `parse_log`. The settings make the output the same on
/// each machine: a setting of the user, such as `log.showSignature=true`,
/// cannot change it. The object IDs come before `--`, so no text of a branch
/// name can become an option.
pub fn log_arguments(
  base : @app.RevisionId,
  tip : @app.RevisionId,
) -> Array[String] {
  [
    "-c",
    "core.quotePath=true",
    "-c",
    "log.showSignature=false",
    "log",
    "--no-merges",
    "--no-renames",
    "--date-order",
    "--no-show-signature",
    "--numstat",
    "--no-color",
    "--no-ext-diff",
    "--no-textconv",
    "--no-relative",
    log_format,
    "\{base}..\{tip}",
    "--",
  ]
}

///|
/// The arguments of `git` (with no program name) that print the commits for
/// multiple tips and a negated base read from standard input for `parse_log`.
/// Keeps the exact formatting and diff flags of `log_arguments`.
pub fn log_batch_arguments() -> Array[String] {
  [
    "-c", "core.quotePath=true", "-c", "log.showSignature=false", "log", "--no-merges",
    "--no-renames", "--date-order", "--no-show-signature", "--numstat", "--no-color",
    "--no-ext-diff", "--no-textconv", "--no-relative", log_format, "--stdin", "--",
  ]
}

///|
/// The folder of the OpenSpec changes.
let changes_prefix : String = "openspec/changes/"

///|
/// The folder of the changes that are done.
let archive_prefix : String = "openspec/changes/archive/"

///|
/// The kind of a file of the repository.
#derive(Eq, Debug)
pub(all) enum FileKind {
  /// A file under `openspec/changes/`, except under
  /// `openspec/changes/archive/`.
  Requirement
  /// Each other file, also a file of a change in the archive.
  Delivery
}

///|
/// The kind of the file at `path`, a path with `/` from the root of the
/// repository. An archive commit moves a whole change into
/// `openspec/changes/archive/`, so these files are delivery files.
pub fn FileKind::of(path : String) -> FileKind {
  if path.has_prefix(changes_prefix) && !path.has_prefix(archive_prefix) {
    Requirement
  } else {
    Delivery
  }
}

///|
/// The change whose folder has the file at `path`, or `None`. A file in
/// `openspec/changes/archive/` has no change, and a folder whose name is not a
/// change name, such as a name with a space, is no change.
pub fn change_of(path : String) -> @app.ChangeName? {
  guard FileKind::of(path) is Requirement else { return None }
  let parts = path.split("/").collect()
  guard parts is [_, _, name, _, ..] else { return None }
  Some(@app.ChangeName::ChangeName(name.to_owned())) catch {
    _ => None
  }
}

///|
/// The lines that one commit adds to and removes from one file. A binary file
/// has `None` for both counts.
#derive(Eq, Debug)
pub struct FileChange {
  /// The path from the root of the repository, with `/`.
  path : String
  added : Int32?
  removed : Int32?
  kind : FileKind
  /// The change whose folder has the file.
  change : @app.ChangeName?
}

///|
/// Makes the change of one file. The kind and the change come from the path.
pub fn FileChange::FileChange(
  path : String,
  added~ : Int32?,
  removed~ : Int32?,
) -> FileChange {
  { path, added, removed, kind: FileKind::of(path), change: change_of(path), }
}

///|
/// True when the change adds or removes a line, or changes a binary file.
pub fn FileChange::changes_content(self : FileChange) -> Bool {
  match (self.added, self.removed) {
    (Some(added), Some(removed)) => added + removed > 0
    _ => true
  }
}

///|
/// One commit that is not a merge commit, with the change of each file.
#derive(Eq, Debug)
pub struct Commit {
  id : @app.RevisionId
  committed_at : @app.UnixMillis
  changes : ReadOnlyArray[FileChange]
}

///|
/// Makes a commit.
pub fn Commit::Commit(
  id : @app.RevisionId,
  committed_at~ : @app.UnixMillis,
  changes~ : Array[FileChange],
) -> Commit {
  { id, committed_at, changes: ReadOnlyArray::from_array(changes), }
}

///|
/// True when the commit adds or removes a line of a delivery file, or changes
/// a binary delivery file.
pub fn Commit::delivers(self : Commit) -> Bool {
  self.changes
  .iter()
  .any(change => change.kind is Delivery && change.changes_content())
}

///|
/// The lines that the commit adds to the files of this kind.
pub fn Commit::added(self : Commit, kind : FileKind) -> Int32 {
  self.changes
  .iter()
  .filter(change => change.kind == kind)
  .fold(init=0, (sum, change) => sum + change.added.unwrap_or(0))
}

///|
/// Raised when the output of `git log` is not the output of `log_arguments`.
#derive(Eq, Debug)
pub(all) suberror LogError {
  /// A line of a file before the line of a commit.
  FileBeforeCommit(String)
  /// A line after the marker that is not an object ID and a time.
  NotCommitLine(String)
  /// A line that is not `added<TAB>removed<TAB>path`.
  NotNumstat(String)
}

///|
/// Parses the output of `git log` with `log_arguments`. The commits keep the
/// order of Git: the newest commit first.
pub fn parse_log(text : String) -> Array[Commit] raise LogError {
  let commits = []
  let mut head : (@app.RevisionId, @app.UnixMillis)? = None
  let mut changes : Array[FileChange] = []
  for raw in text.split("\n") {
    let line = if raw.has_suffix("\r") { raw[:raw.length() - 1] } else { raw }
    if line.is_empty() {
      continue
    }
    if line.has_prefix(commit_marker) {
      if head is Some((id, committed_at)) {
        commits.push(Commit(id, committed_at~, changes~))
      }
      head = Some(commit_line(line[commit_marker.length():]))
      changes = []
      continue
    }
    guard head is Some(_) else { raise FileBeforeCommit(line.to_owned()) }
    changes.push(numstat_line(line))
  }
  if head is Some((id, committed_at)) {
    commits.push(Commit(id, committed_at~, changes~))
  }
  commits
}

///|
/// Parses the object ID and the committer time after the marker.
fn commit_line(
  rest : StringView,
) -> (@app.RevisionId, @app.UnixMillis) raise LogError {
  guard rest.split(" ").collect() is [id, seconds] &&
    seconds_of(seconds) is Some(seconds) else {
    raise NotCommitLine(rest.to_owned())
  }
  let id = @app.RevisionId::RevisionId(id.to_owned()) catch {
    _ => raise NotCommitLine(rest.to_owned())
  }
  let committed_at = @app.UnixMillis::UnixMillis(seconds * 1000L) catch {
    _ => raise NotCommitLine(rest.to_owned())
  }
  (id, committed_at)
}

///|
/// A count of seconds: 1 to 12 digits.
fn seconds_of(text : StringView) -> Int64? {
  guard !text.is_empty() &&
    text.length() <= 12 &&
    text.iter().all(c => c is ('0'..<='9')) else {
    return None
  }
  Some(
    text
    .iter()
    .fold(init=0L, (sum, c) => sum * 10L + (c.to_int() - '0').to_int64()),
  )
}

///|
/// Parses one line of `--numstat`.
fn numstat_line(line : StringView) -> FileChange raise LogError {
  guard line.split("\t").collect() is [added, removed, path] &&
    !path.is_empty() &&
    count(added) is Some(added) &&
    count(removed) is Some(removed) &&
    unquote(path) is Some(path) else {
    raise NotNumstat(line.to_owned())
  }
  FileChange(path, added~, removed~)
}

///|
/// A count of lines: 1 to 9 digits, or `-` for a binary file. `None` is not a
/// count, `Some(None)` is a binary file.
fn count(text : StringView) -> Int32?? {
  if text == "-" {
    return Some(None)
  }
  guard !text.is_empty() &&
    text.length() <= 9 &&
    text.iter().all(c => c is ('0'..<='9')) else {
    return None
  }
  Some(
    Some(text.iter().fold(init=0, (sum, c) => sum * 10 + (c.to_int() - '0'))),
  )
}

///|
/// A path that Git prints with `core.quotePath=true`, such as a line of
/// `git ls-tree --name-only`, as its text. `None` is a quoted path that is not
/// correct.
pub fn unquote_path(path : String) -> String? {
  unquote(path[:])
}

///|
/// A path of `--numstat`. With `core.quotePath=true`, Git puts a path with a
/// control character, `"`, `\` or a byte above 0x7f between quotes, and writes
/// these characters as C escapes, such as `\303\251` for `é`. `None` is a
/// quoted path that is not correct.
fn unquote(path : StringView) -> String? {
  guard path.length() >= 2 && path.has_prefix("\"") && path.has_suffix("\"") else {
    return Some(path.to_owned())
  }
  let inner : Array[Char] = path[1:path.length() - 1].iter().collect()
  let bytes : Array[Byte] = []
  let mut i = 0
  while i < inner.length() {
    let c = inner[i]
    if c != '\\' {
      for byte in @utf8.encode(c.to_string()) {
        bytes.push(byte)
      }
      i += 1
      continue
    }
    guard inner.get(i + 1) is Some(next) else { return None }
    match next {
      '0'..<='7' => {
        guard i + 3 < inner.length() &&
          inner[i + 2] is ('0'..<='7') &&
          inner[i + 3] is ('0'..<='7') else {
          return None
        }
        let value = (next.to_int() - '0') * 64 +
          (inner[i + 2].to_int() - '0') * 8 +
          (inner[i + 3].to_int() - '0')
        guard value <= 255 else { return None }
        bytes.push(value.to_byte())
        i += 4
      }
      _ => {
        let byte : Byte = match next {
          '\\' => b'\\'
          '"' => b'"'
          'a' => b'\x07'
          'b' => b'\x08'
          'f' => b'\x0c'
          'n' => b'\n'
          'r' => b'\r'
          't' => b'\t'
          'v' => b'\x0b'
          _ => return None
        }
        bytes.push(byte)
        i += 2
      }
    }
  }
  Some(@utf8.decode(Bytes::from_array(bytes)[:])) catch {
    _ => None
  }
}
