///|
/// A provider retrieves only the exact release requested by the resolver.
/// The resolver verifies the bytes regardless of their source.
pub(open) trait StandardsProvider {
  async fn acquire(Self, @standards.Pin) -> @standards.Snapshot
}

///|
/// The caller selected a directory containing selection.json and its sources.
priv struct SelectedSources {
  root : @extension.RepositoryPath
  download : async (@standards.ArtifactUrl) -> Bytes
}

///|
async fn standards_root(path : @extension.RepositoryPath) -> String {
  guard inspect_path(path.text()) is Directory else {
    raise CannotInspect("\{path.text()}: expected a directory, not a link")
  }
  @fs.realpath(path.text())
}

///|
/// Read from one regular file. Limit the allocation even if the file grows.
async fn standard_bytes(path : String, limit : Int32) -> Bytes {
  guard @fs.kind(path, follow_symlink=false) is Regular else {
    raise CannotInspect("\{path}: expected a regular file")
  }
  let file = @fs.open(path, mode=ReadOnly)
  defer file.close()
  let size = file.size()
  guard file.kind() is Regular && size >= 0L && size <= limit.to_int64() else {
    raise CannotInspect("\{path}: file exceeds the \{limit} byte limit")
  }
  let bytes = if size == 0L {
    b""
  } else {
    file.read_exactly_at(size.to_int(), position=0L)
  }
  guard file.size() == size else {
    raise CannotInspect("\{path}: size changed while reading")
  }
  bytes
}

///|
async fn standards_text(path : String, limit : Int32) -> String {
  let bytes = standard_bytes(path, limit)
  @utf8.decode(bytes) catch {
    _ => raise CannotInspect("\{path}: invalid UTF-8")
  }
}

///|
/// Live inspection reads a bounded directory. It never opens the consumer lock.
pub async fn inspect_standards(
  root : @extension.RepositoryPath,
) -> @standards.Snapshot {
  let folder = standards_root(root)
  let files : Array[@standards.File] = []
  let mut remaining = @standards.max_bytes
  let mut count = 0
  async fn walk(dir : String, prefix : String) -> Unit {
    let stream = @fs.opendir(dir)
    defer stream.close()
    while stream.next() is Some(entry) {
      count += 1
      guard count <= @standards.max_files * 2 else {
        raise CannotInspect("\{dir}: too many entries")
      }
      let path = @standards.Path(prefix + entry.name)
      let full = join_segment(@async.platform, dir, entry.name)
      match @fs.kind(full, follow_symlink=false) {
        Directory => walk(full, path.text() + "/")
        Regular => {
          guard files.length() < @standards.max_files else {
            raise CannotInspect("\{full}: too many files")
          }
          let bytes = standard_bytes(
            full,
            @standards.max_file_bytes.min(remaining),
          )
          remaining -= bytes.length()
          files.push({ path, bytes, })
        }
        _ => raise CannotInspect("\{full}: refused link or special file")
      }
    }
  }
  walk(folder, "")
  @standards.Snapshot(ReadOnlyArray::from_array(files))
}

///|
async fn selected_path(
  root : String,
  path : @standards.Path,
  directory~ : Bool,
) -> String {
  let origin = @bundle.ManagedPath(path.text())
  let kind = guard_path(@async.platform, root, origin, inspect_path)
  guard (directory && kind is Directory) || (!directory && kind is NonDirectory) else {
    raise CannotInspect("\{path.text()}: missing source or wrong type")
  }
  join_managed(@async.platform, root, origin)
}

///|
impl StandardsProvider for SelectedSources with fn acquire(self, pin) {
  let root = self.root.text()
  match pin.source {
    Directory => {
      let folder = selected_path(root, pin.directory, directory=true)
      inspect_standards(@extension.RepositoryPath(folder))
    }
    Git(repo) => committed_standards(root, repo, pin.directory)
    Package(pkg) => {
      let bytes = match pkg.location {
        Local(path) =>
          standard_bytes(
            selected_path(root, path, directory=false),
            @package_data.max_package_bytes,
          )
        Https(url) => (self.download)(url)
      }
      @package_data.unpack(pkg, pin.directory, bytes)
    }
  }
}

///|
/// Fetch reachable releases in dependency order. The provider cannot grant
/// approval to another release or introduce an unselected source.
pub async fn resolve_standards(
  selection : @standards.Selection,
  provider : &StandardsProvider,
) -> @standards.Graph {
  let available = []
  for ;; {
    match selection.resolve(ReadOnlyArray::from_array(available)) {
      Complete(graph) => return graph
      Need(pin) => {
        let snapshot = provider.acquire(pin) catch {
          e => raise CannotInspect("\{pin.id.text()} at \{pin.origin()}: \{e}")
        }
        guard snapshot.manifest.id == pin.id else {
          raise CannotInspect(
            "\{pin.origin()}: expected \{pin.id.text()}, found \{snapshot.manifest.id.text()}",
          )
        }
        available.push(snapshot)
      }
    }
  }
}

///|
async fn selected_graph(
  folder : @extension.RepositoryPath,
  download : async (@standards.ArtifactUrl) -> Bytes,
) -> @standards.Graph {
  let root = standards_root(folder)
  let path = join_segment(@async.platform, root, "selection.json")
  let selection = @standards.Selection(
    standards_text(path, @standards.max_file_bytes),
  )
  resolve_standards(selection, SelectedSources::{
    download,
    root: @extension.RepositoryPath(root),
  })
}
