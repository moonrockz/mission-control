///|
/// Why an install stops before it writes or deletes a file. The refusals that come from the lock
/// come before each refusal that comes from a file.
pub(all) suberror Refusal {
  /// A destination file has bytes that are not the new content and not the recorded digest.
  LocalEdit(ManagedPath)
  /// A destination file is the new content or has the recorded digest after each CRLF becomes LF.
  LineEndings(ManagedPath)
  /// A retired file differs from the digest that the previous lock records.
  EditedRetired(ManagedPath)
  /// The previous lock records a path that the bundle does not know.
  UnknownLockedPath(ManagedPath)
  /// The previous lock is not a supported lock.
  UnsupportedLock(LockError)
  /// The previous lock selects a key or a value that this tool version does not know.
  UnknownSelection(UnknownChoice)
  /// The previous lock names a different bundle from the install.
  SchemaChange(locked~ : BundleName, selected~ : BundleName)
  /// The first factory install has no selection of agent tools.
  FirstInstallNeedsAgents
}

///|
/// What an install writes and deletes, and the lock that it writes last.
pub struct InstallPlan {
  priv writes : Array[ManagedFile]
  priv deletes : Array[ManagedPath]
  priv lock : String
}

///|
/// A copy of the files whose bytes on disk differ from the bundle, in the order of the bundle.
pub fn InstallPlan::writes(self : InstallPlan) -> Array[ManagedFile] {
  self.writes.copy()
}

///|
/// A copy of the retired files to delete, in the order of the known paths.
pub fn InstallPlan::deletes(self : InstallPlan) -> Array[ManagedPath] {
  self.deletes.copy()
}

///|
/// The lock text, which the host writes after each write and delete.
pub fn InstallPlan::lock(self : InstallPlan) -> String {
  self.lock
}

///|
/// The refusal that comes from the previous lock, if any. It needs no file.
pub fn lock_refusal(bundle : Bundle, previous : PreviousLock) -> Refusal? {
  match previous {
    NoLock => None
    Unsupported(error) => Some(UnsupportedLock(error))
    Locked(lock) => {
      if lock.name != bundle.name {
        return Some(SchemaChange(locked=lock.name, selected=bundle.name))
      }
      if lock.unknown.get(0) is Some(choice) {
        return Some(UnknownSelection(choice))
      }
      for entry in lock.files {
        if !bundle.knows(entry.0) {
          return Some(UnknownLockedPath(entry.0))
        }
      }
      None
    }
  }
}

///|
/// The retired paths that the previous lock records, in the order of the known paths.
fn recorded_retired(
  bundle : Bundle,
  previous : PreviousLock,
) -> Array[ManagedPath] {
  guard previous is Locked(lock) else { return [] }
  bundle.known.filter(path => {
    bundle.file(path) is None && lock.digest(path) is Some(_)
  })
}

///|
/// The paths that `plan_install` reads: none after a refusal of the lock, else each file of the
/// bundle and each retired path that the previous lock records. A host reads only these paths, so
/// it never inspects a path that no lock records.
pub fn install_reads(
  bundle : Bundle,
  previous : PreviousLock,
) -> Array[ManagedPath] {
  guard lock_refusal(bundle, previous) is None else { return [] }
  [..bundle.files.map(file => file.path), ..recorded_retired(bundle, previous)]
}

///|
/// Plan an install of the validated `target` by `tool`, from the previous lock and the bytes on
/// disk (`current` gives `None` for no file). The plan reads no file: `current` is called only
/// for the paths of `install_reads`. A refusal plans no write and no delete.
pub fn plan_install(
  target~ : LockTarget,
  tool~ : Tool,
  previous~ : PreviousLock,
  current~ : (ManagedPath) -> Bytes?,
) -> InstallPlan raise Refusal {
  let bundle = target.bundle
  if lock_refusal(bundle, previous) is Some(refusal) {
    raise refusal
  }
  let recorded = (path : ManagedPath) => {
    match previous {
      Locked(lock) => lock.digest(path)
      _ => None
    }
  }
  let writes = []
  for file in bundle.files {
    match current(file.path) {
      None => writes.push(file)
      Some(bytes) if bytes == file.content => ()
      Some(bytes) => {
        let digest = recorded(file.path)
        if digest == Some(Digest::of(bytes)) {
          writes.push(file)
        } else if only_line_endings(bytes, file.content) ||
          (digest is Some(d) && only_line_endings_of_digest(bytes, d)) {
          raise LineEndings(file.path)
        } else {
          raise LocalEdit(file.path)
        }
      }
    }
  }
  let deletes = []
  for path in recorded_retired(bundle, previous) {
    match current(path) {
      None => ()
      Some(bytes) =>
        if recorded(path) == Some(Digest::of(bytes)) {
          deletes.push(path)
        } else {
          raise EditedRetired(path)
        }
    }
  }
  { writes, deletes, lock: lock_text(target, tool), }
}
