///|
/// Installation is idempotent. Only an explicit update can change the selection.
pub(all) enum StandardsAction {
  Install(@extension.RepositoryPath?)
  Update(@extension.RepositoryPath)
  Check
}

///|
let standards_lock : @bundle.ManagedPath = fixed(
  ".mission-control/standards.lock.json",
)

///|
let standards_dir : @bundle.ManagedPath = fixed(".mission-control/standards")

///|
let dictionary_dir : @bundle.ManagedPath = fixed(".mission-control/dictionary")

///|
fn snapshot_dir(digest : @bundle.Digest) -> @bundle.ManagedPath {
  fixed(standards_dir.text() + "/" + digest.text())
}

///|
async fn active_lock(root : String) -> String? {
  let platform = @async.platform
  match guard_path(platform, root, standards_lock, inspect_path) {
    Missing => None
    Directory => raise CannotInspect("standards.lock.json is a directory")
    NonDirectory =>
      Some(
        standards_text(
          join_managed(platform, root, standards_lock),
          @standards.max_lock_bytes,
        ),
      )
  }
}

///|
async fn verify_snapshots(root : String, lock : @standards.Lock) -> Unit {
  let platform = @async.platform
  let mut total = 0
  for node in lock.nodes {
    let dir = snapshot_dir(node.pin.digest)
    guard guard_path(platform, root, dir, inspect_path) is Directory else {
      raise CannotInspect(
        "missing snapshot for \{node.pin.id.text()}: \{dir.text()}",
      )
    }
    let path = @extension.RepositoryPath(join_managed(platform, root, dir))
    let snapshot = inspect_standards(path) catch {
      e => raise CannotInspect("\{node.pin.id.text()}: \{e}")
    }
    total += snapshot.size
    guard total <= @standards.max_bytes else {
      raise CannotInspect("installed graph too large")
    }
    node.check(snapshot)
  }
}

///|
/// A directory rename publishes a complete, digest-addressed copy. The lock
/// still names the old graph. A retry can ignore an abandoned staging folder.
async fn stage_snapshot(root : String, snapshot : @standards.Snapshot) -> Unit {
  let platform = @async.platform
  let dest = snapshot_dir(snapshot.digest)
  if !(guard_path(platform, root, dest, inspect_path) is Missing) {
    // Verify every existing copy together with new copies before activation.
    return
  }
  for i in 0..<64 {
    let temp = sibling_managed(dest, ".stage-\{i}")
    if !(guard_path(platform, root, temp, inspect_path) is Missing) {
      continue
    }
    let folder = join_managed(platform, root, temp)
    @fs.mkdir(folder)
    for file in snapshot.files {
      let path = @bundle.ManagedPath(temp.text() + "/" + file.path.text())
      if parent_managed(path) is Some(parent) {
        mkdir_guarded(platform, root, parent, inspect_path)
      }
      guard guard_path(platform, root, path, inspect_path) is Missing else {
        raise CannotInspect("unexpected staging file: \{path.text()}")
      }
      @fs.write_file(
        join_managed(platform, root, path),
        file.bytes,
        create_mode=CreateNew,
      )
    }
    guard guard_path(platform, root, temp, inspect_path) is Directory &&
      guard_path(platform, root, dest, inspect_path) is Missing else {
      raise CannotInspect("snapshot directory changed: \{dest.text()}")
    }
    @fs.rename(folder, join_managed(platform, root, dest), replace=false)
    return
  }
  raise CannotInspect("no free staging folder under \{standards_dir.text()}")
}

///|
/// Only the installer may create this fixed Git metadata file. Payload
/// paths pass the stricter portable path constructor.
async fn checkout_rule(root : String, create~ : Bool) -> Unit {
  let platform = @async.platform
  guard guard_path(platform, root, standards_dir, inspect_path) is Directory else {
    raise CannotInspect("missing \{standards_dir.text()}")
  }
  let path = join_segment(
    platform,
    join_managed(platform, root, standards_dir),
    ".gitattributes",
  )
  let bytes = b"* -text\n"
  if create && inspect_path(path) is Missing {
    @fs.write_file(path, bytes, create_mode=CreateNew)
  }
  guard standard_bytes(path, 64) == bytes else {
    raise CannotInspect("conflicting \{path}")
  }
}

///|
/// Check an installation or publish the verified selection. No provider is
/// consulted when a check or a repeat install reads the active lock.
pub async fn standards(
  repo : @extension.RepositoryPath,
  action : StandardsAction,
  download~ : async (@standards.ArtifactUrl) -> Bytes = download_package,
) -> @standards.Lock {
  standards_with(repo, action, () => (), download~)
}

///|
async fn standards_with(
  repo : @extension.RepositoryPath,
  action : StandardsAction,
  before_commit : async () -> Unit,
  download~ : async (@standards.ArtifactUrl) -> Bytes = download_package,
) -> @standards.Lock {
  let platform = @async.platform
  let root = standards_root(repo)
  let previous = active_lock(root)
  let old = match previous {
    Some(text) => {
      let lock = @standards.Lock(text)
      checkout_rule(root, create=false)
      verify_snapshots(root, lock)
      Some(lock)
    }
    None => None
  }
  let folder = match (old, action) {
    (Some(lock), Check) => return lock
    (Some(lock), Install(_)) => {
      mkdir_guarded(platform, root, dictionary_dir, inspect_path)
      return lock
    }
    (None, Install(Some(folder))) | (Some(_), Update(folder)) => folder
    (None, Install(None)) =>
      raise CannotInspect("first install needs --selection DIR")
    (None, _) => raise CannotInspect("missing \{standards_lock.text()}")
  }
  let graph = selected_graph(folder, download)
  if old is Some(old) {
    old.check_update(graph)
  }
  let text = graph.encode()
  let lock = @standards.Lock(text)
  mkdir_guarded(platform, root, standards_dir, inspect_path)
  let writer = fixed(".mission-control/standards/.writer")
  let writer_path = join_managed(platform, root, writer)
  if !(guard_path(platform, root, writer, inspect_path) is Missing) &&
    !(@fs.kind(writer_path, follow_symlink=false) is Regular) {
    raise CannotInspect("invalid standards writer file")
  }
  let file = @fs.open(writer_path, mode=ReadWrite, create_mode=OpenOrCreate)
  defer file.close()
  guard file.try_lock(Exclusive) else {
    raise CannotInspect("another standards install is active")
  }
  guard active_lock(root) == previous else {
    raise CannotInspect("standards lock changed, retry")
  }
  checkout_rule(root, create=true)
  for node in graph.nodes {
    stage_snapshot(root, node.snapshot)
  }
  verify_snapshots(root, lock)
  mkdir_guarded(platform, root, dictionary_dir, inspect_path)
  write_atomic_guarded(
    platform,
    root,
    standards_lock,
    @utf8.encode(text),
    inspect_path,
    LockNext,
    (_, _) => {
      before_commit()
      guard active_lock(root) == previous else {
        raise CannotInspect("standards lock changed before commit")
      }
    },
  )
  lock
}
