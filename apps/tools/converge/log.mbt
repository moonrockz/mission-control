///|
/// Git gave output that the parser cannot read.
#derive(Eq, Debug)
pub suberror LogError {
  /// The text names the part of the output that is not correct.
  BadOutput(String)
}

///|
/// The name of a commit: the hexadecimal object name that Git gives, from 4 to
/// 64 characters.
#derive(Eq, Debug)
pub struct CommitId {
  priv text : String
}

///|
/// Parses an object name of Git.
pub fn CommitId::CommitId(text : String) -> CommitId raise LogError {
  guard text.length() >= 4 &&
    text.length() <= 64 &&
    text.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
    raise BadOutput("not a commit name: \{text}")
  }
  { text, }
}

///|
/// The object name as Git wrote it.
pub fn CommitId::text(self : CommitId) -> String {
  self.text
}

///|
/// The kind of a file of the repository. A requirement file is under
/// `openspec/changes/`. Each other file is a delivery file.
#derive(Eq, Debug)
pub(all) enum FileKind {
  Requirement
  Delivery
}

///|
/// One `/`-separated segment of a path of Git. A segment whose bytes are not
/// UTF-8 stays `RawBytes`, so `change_folder` never mistakes its escaped
/// spelling for a real folder name while valid UTF-8 parent folders still
/// decode.
#derive(Eq, Debug)
priv enum PathSegment {
  Utf8(String)
  RawBytes(String)
}

///|
/// The path of a file of the repository, as `git log --numstat` gives it,
/// with `/` between the names. Git puts a path with special characters
/// between quotes and writes those characters as escapes. Each segment is
/// decoded on its own, so the `tasks.md` file of a change with the name
/// `añadir` has the path that Git reads back even when a file inside it has
/// a byte that is not UTF-8.
#derive(Eq, Debug)
pub struct RepoFile {
  priv segments : ReadOnlyArray[PathSegment]
  priv text : String
}

///|
/// Writes `bytes` with the escapes of `quote_c_style` of Git, without outer
/// quotes.
fn escape_c_bytes(bytes : BytesView) -> String {
  let out = StringBuilder()
  for b in bytes {
    match b {
      b'\x07' => out.write_string("\\a")
      b'\x08' => out.write_string("\\b")
      b'\t' => out.write_string("\\t")
      b'\n' => out.write_string("\\n")
      b'\x0b' => out.write_string("\\v")
      b'\x0c' => out.write_string("\\f")
      b'\r' => out.write_string("\\r")
      b'"' => out.write_string("\\\"")
      b'\\' => out.write_string("\\\\")
      _ =>
        if b < b' ' || b >= b'\x7f' {
          let value = b.to_int()
          out.write_char('\\')
          out.write_string((value / 64).to_string())
          out.write_string((value / 8 % 8).to_string())
          out.write_string((value % 8).to_string())
        } else {
          out.write_char(b.to_int().unsafe_to_char())
        }
    }
  }
  out.to_string()
}

///|
/// Makes the path from one path field of `--numstat`. A field between quotes
/// has the escapes of `quote_c_style` of Git: `\a`, `\b`, `\t`, `\n`, `\v`,
/// `\f`, `\r`, `\"`, `\\`, and `\` with three octal digits for one byte. Each
/// `/`-separated segment is decoded as UTF-8 on its own; a segment whose
/// bytes are not UTF-8 stays `RawBytes` in its escaped form.
fn RepoFile::from_numstat(field : StringView) -> RepoFile raise LogError {
  guard field.length() >= 2 && field.has_prefix("\"") && field.has_suffix("\"") else {
    let text = field.to_owned()
    let segments = ReadOnlyArray::from_array(
      text.split("/").map(part => PathSegment::Utf8(part.to_owned())).collect(),
    )
    return { segments, text, }
  }
  let quoted = field[1:field.length() - 1]
  let bytes = Buffer()
  let chars = quoted.iter().collect()
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    i += 1
    guard c == '\\' else {
      bytes.write_string_utf8(c.to_string())
      continue
    }
    guard i < chars.length() else {
      raise BadOutput("an escape at the end of a path: \{field}")
    }
    let next = chars[i]
    i += 1
    match next {
      'a' => bytes.write_byte(b'\x07')
      'b' => bytes.write_byte(b'\x08')
      't' => bytes.write_byte(b'\t')
      'n' => bytes.write_byte(b'\n')
      'v' => bytes.write_byte(b'\x0b')
      'f' => bytes.write_byte(b'\x0c')
      'r' => bytes.write_byte(b'\r')
      '"' | '\\' => bytes.write_byte(next.to_int().to_byte())
      '0'..<='3' => {
        guard i + 1 < chars.length() &&
          chars[i] is ('0'..<='7') &&
          chars[i + 1] is ('0'..<='7') else {
          raise BadOutput("not an octal escape in a path: \{field}")
        }
        let value = (next.to_int() - '0') * 64 +
          (chars[i].to_int() - '0') * 8 +
          (chars[i + 1].to_int() - '0')
        bytes.write_byte(value.to_byte())
        i += 2
      }
      _ => raise BadOutput("not an escape of Git in a path: \{field}")
    }
  }
  let raw = bytes.contents()
  let segments : Array[PathSegment] = []
  let mut start = 0
  for pos in 0..<=raw.length() {
    if pos == raw.length() || raw[pos] == b'/' {
      let slice = raw[start:pos]
      let segment = PathSegment::Utf8(@utf8.decode(slice)) catch {
        _ => PathSegment::RawBytes(escape_c_bytes(slice))
      }
      segments.push(segment)
      start = pos + 1
    }
  }
  let text = segments
    .map(segment => {
      match segment {
        Utf8(part) | RawBytes(part) => part
      }
    })
    .join("/")
  { segments: ReadOnlyArray::from_array(segments), text, }
}

///|
/// The path text.
pub fn RepoFile::text(self : RepoFile) -> String {
  self.text
}

///|
/// The kind of the file.
pub fn RepoFile::kind(self : RepoFile) -> FileKind {
  match self.segments[:] {
    [Utf8("openspec"), Utf8("changes"), _, ..] => Requirement
    _ => Delivery
  }
}

///|
/// The lines that one commit adds to and removes from one file. A binary file
/// has no lines, so it has `None` for both.
#derive(Eq, Debug)
pub struct FileChange {
  path : RepoFile
  added : Int32?
  removed : Int32?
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
/// One commit that is not a merge commit, with the files that it changes.
#derive(Eq, Debug)
pub struct Commit {
  id : CommitId
  changes : ReadOnlyArray[FileChange]
}

///|
/// True when the commit adds or removes a line of a delivery file, or
/// changes a binary delivery file.
pub fn Commit::delivers(self : Commit) -> Bool {
  self.changes
  .iter()
  .any(change => change.path.kind() is Delivery && change.changes_content())
}

///|
/// The lines that the commit adds to the files of `kind`.
pub fn Commit::added(self : Commit, kind : FileKind) -> Int32 {
  self.changes
  .iter()
  .filter(change => change.path.kind() == kind)
  .fold(init=0, (sum, change) => sum + change.added.unwrap_or(0))
}

///|
/// The text before the name of each commit in the output of `git log` with
/// `log_args`.
pub let commit_marker : String = "@@commit "

///|
/// The arguments of `git log` for the commits from `merge_base` to `HEAD`.
/// Each option fixes a part of the output that a setting of Git can change:
///
/// - `-c core.quotePath=true`: a path with other characters is quoted.
/// - `-c core.attributesFile=`: the attribute file of the user does not mark
///   a requirement file as binary.
/// - `-c core.bigFileThreshold=512m`: a low threshold in user or repository
///   config does not mark a text file as binary.
/// - `--no-renames`: a moved file is a removal and an addition.
/// - `--no-show-signature`, `--no-color`: no signature lines and no colors.
/// - `--diff-algorithm=myers`: user or repository `diff.algorithm` does not
///   change line counts.
/// - `--no-ext-diff`, `--no-textconv`: no external program changes the counts.
/// - `--no-relative`: paths start at the root of the repository.
/// - `--ignore-submodules=none`: a changed submodule has a line.
///
/// The attribute file of the system needs `GIT_ATTR_NOSYSTEM=1` in the
/// environment of the call. The package `converge/git` sets it.
pub fn log_args(merge_base : CommitId) -> Array[String] {
  [
    "-c",
    "core.quotePath=true",
    "-c",
    "core.attributesFile=",
    "-c",
    "core.bigFileThreshold=512m",
    "log",
    "--no-merges",
    "--no-renames",
    "--date-order",
    "--no-show-signature",
    "--numstat",
    "--diff-algorithm=myers",
    "--no-color",
    "--no-ext-diff",
    "--no-textconv",
    "--no-relative",
    "--ignore-submodules=none",
    "--format=\{commit_marker}%H",
    "\{merge_base.text}..HEAD",
    "--",
  ]
}

///|
/// Parses the output of `git log` with `log_args`. The commits keep the order
/// of Git: the newest commit first.
pub fn parse_log(text : String) -> Array[Commit] raise LogError {
  let commits = []
  let mut id : CommitId? = None
  let mut changes : Array[FileChange] = []
  fn finish(id : CommitId?, changes : Array[FileChange]) {
    if id is Some(id) {
      commits.push({ id, changes: ReadOnlyArray::from_array(changes), })
    }
  }

  for raw in text.replace_all(old="\r\n", new="\n").split("\n") {
    let line = raw.to_owned()
    if line.is_empty() {
      continue
    }
    if line.has_prefix(commit_marker) {
      finish(id, changes)
      id = Some(CommitId(line[commit_marker.length():].to_owned()))
      changes = []
      continue
    }
    guard id is Some(_) else {
      raise BadOutput("a file before a commit: \{line}")
    }
    guard line.split("\t").collect()[:] is [added, removed, path] &&
      !path.is_empty() else {
      raise BadOutput("not a line of --numstat: \{line}")
    }
    changes.push({
      path: RepoFile::from_numstat(path),
      added: line_count(added.to_owned()),
      removed: line_count(removed.to_owned()),
    })
  }
  finish(id, changes)
  commits
}

///|
/// A count of lines from `--numstat`: a number, or `-` for a binary file.
fn line_count(text : String) -> Int32? raise LogError {
  if text == "-" {
    return None
  }
  guard !text.is_empty() &&
    text.length() <= 9 &&
    text.iter().all(c => c is ('0'..<='9')) else {
    raise BadOutput("not a count of lines: \{text}")
  }
  Some(text.iter().fold(init=0, (sum, c) => sum * 10 + (c.to_int() - '0')))
}
