///|
/// A rejected input. The message gives its location and the failed rule.
pub(all) suberror Problem {
  Invalid(String)
}

///|
pub impl Show for Problem with fn output(self, logger) {
  match self {
    Invalid(message) => logger.write_string(message)
  }
}

///|
/// An exact release of a named bundle.
#derive(Eq, Hash, Compare)
pub struct Release {
  priv name : String
  priv version : @contracts.Version
}

///|
/// Parse publisher/name@major.minor.patch. Use the same identifier alphabet
/// and version limits as the tools installer.
pub fn Release::Release(text : String) -> Release raise Problem {
  guard text.length() <= 128 && text.find("@") is Some(i) else {
    raise Invalid("expected publisher/name@version: \{text}")
  }
  let name = text[:i].to_owned()
  let version = @contracts.Version::Version(text[i + 1:].to_owned()) catch {
    _ => raise Invalid("an exact version is required: \{text}")
  }
  ignore(
    @managed.Tool(name, version) catch {
      _ => raise Invalid("invalid publisher/name: \{text}")
    },
  )
  { name, version, }
}

///|
/// The unversioned key for conflict checks and RDF bases.
pub fn Release::name(self : Release) -> String {
  self.name
}

///|
/// The portable release identifier.
pub fn Release::text(self : Release) -> String {
  "\{self.name}@\{self.version}"
}

///|
fn releases(
  ids : Array[String],
  context : String,
) -> ReadOnlyArray[Release] raise Problem {
  guard ids.length() <= max_nodes else {
    raise Invalid("\{context}: too many releases")
  }
  let values = ids.map(id => Release(id))
  values.sort()
  for i in 1..<values.length() {
    guard values[i] != values[i - 1] else {
      raise Invalid("\{context}: duplicate release \{values[i].text()}")
    }
  }
  ReadOnlyArray::from_array(values)
}

///|
/// A portable path under a selected directory. No hidden or non-ASCII
/// segments can carry repository settings or alias another spelling.
#derive(Eq, Hash, Compare)
pub struct Path {
  priv path : @managed.ManagedPath
}

///|
/// Parse a source, export or snapshot path before passing it to a host.
pub fn Path::Path(text : String) -> Path raise Problem {
  let path = @managed.ManagedPath(text) catch {
    e => raise Invalid(e.message())
  }
  let parts = path.segments()
  guard text.length() <= 192 && parts.length() <= 12 else {
    raise Invalid("path exceeds 192 characters or 12 levels: \{text}")
  }
  for part in parts {
    guard !part.has_prefix(".") &&
      part
      .iter()
      .all(c => c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_' | '.')) else {
      raise Invalid("expected a portable visible name: \{text}")
    }
  }
  { path, }
}

///|
/// The path with a slash between segments.
pub fn Path::text(self : Path) -> String {
  self.path.text()
}

///|
/// The maximum number of distinct sources in one graph.
pub let max_nodes : Int32 = 64

///|
/// The maximum number of files in one directory tree, including its manifest.
pub let max_files : Int32 = 256

///|
/// The byte limit of one file.
pub let max_file_bytes : Int32 = 1024 * 1024

///|
/// The byte limit of the whole installation.
pub let max_bytes : Int32 = 16 * 1024 * 1024

///|
/// A path and its exact contents from a source provider.
pub(all) struct File {
  path : Path
  bytes : Bytes
}

///|
/// Sort the input without mutating the caller's file list. Reject collisions
/// on each path prefix, including a file used as a directory.
fn ordered(files : ReadOnlyArray[File]) -> Array[File] raise Problem {
  guard files.length() <= max_files else { raise Invalid("too many files") }
  let sorted = files.iter().collect()
  sorted.sort_by((a, b) => Compare::compare(a.path, b.path))
  let mut total = 0
  for file in sorted {
    let text = file.path.text()
    guard file.bytes.length() <= max_file_bytes else {
      raise Invalid("\{text}: file too large")
    }
    total += file.bytes.length()
    guard total <= max_bytes else { raise Invalid("\{text}: bundle too large") }
  }
  check_tree(sorted.iter().map(f => f.path), directories=Iter::empty())
  sorted
}

///|
/// Check names across a complete tree. Explicit directories can also
/// appear as implied prefixes of other entries.
pub fn check_tree(
  files : Iter[Path],
  directories~ : Iter[Path],
) -> Unit raise Problem {
  let spellings : Map[String, String] = Map([])
  let leaves : Map[String, Unit] = Map([])
  let declared : Map[String, Unit] = Map([])
  fn record(path : Path, directory : Bool) -> Unit raise Problem {
    let text = path.text()
    guard !declared.contains(text) &&
      (directory || !spellings.contains(text.to_lower())) else {
      raise Invalid("path collision: \{text}")
    }
    declared[text] = ()
    let mut prefix = ""
    for part in path.path.segments() {
      prefix = if prefix.is_empty() { part } else { prefix + "/" + part }
      let key = prefix.to_lower()
      if spellings.get(key) is Some(first) &&
        (first != prefix || leaves.contains(key)) {
        raise Invalid("path collision: \{first} and \{text}")
      }
      spellings[key] = prefix
    }
    if !directory {
      leaves[text.to_lower()] = ()
    }
  }
  for dir in directories {
    record(dir, true)
  }
  for file in files {
    record(file, false)
  }
}

///|
/// Compute SHA-256 over sorted, length-prefixed paths and bytes.
pub fn content_digest(
  files : ReadOnlyArray[File],
) -> @managed.Digest raise Problem {
  digest_of(ordered(files))
}

///|
fn digest_of(files : Array[File]) -> @managed.Digest {
  let data = @buffer.Buffer()
  for file in files {
    let path = @utf8.encode(file.path.text())
    data.write_int_be(path.length())
    data.write_bytesview(path)
    data.write_int_be(file.bytes.length())
    data.write_bytesview(file.bytes)
  }
  @managed.Digest::of(data.to_bytes())
}
