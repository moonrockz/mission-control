///|
/// What a check compares the repository with.
pub(all) enum CheckLevel {
  /// The digests that the lock records. Independent of the tool version.
  SnapshotLevel
  /// The digests, then the tool of the lock, the file set and the bytes of this bundle.
  BundleLevel(Tool)
}

///|
/// One problem that a check found, with structured data and no text. Each caller formats it.
pub enum Problem {
  /// The lock or a managed file is not there.
  MissingFile(ManagedPath)
  /// The lock is not a supported lock, or it selects a key or a value that this version does not
  /// know in a bundle check of the same version.
  UnsupportedLock
  /// The lock is OpenSpec format 1 of the bundled script.
  LegacyLock
  /// The files of the lock are not the files of the bundle.
  FileSet
  /// The lock has no digest for a file of the bundle.
  MissingDigest(ManagedPath)
  /// A managed file differs from its recorded digest.
  Drift(ManagedPath)
  /// A managed file differs from its recorded digest only by CRLF in place of LF.
  LineEndings(ManagedPath)
  /// The lock records a different tool or version.
  ToolVersion(recorded~ : Tool, expected~ : Tool)
  /// A managed file has its recorded digest but differs from the bundle of the tool.
  BundleDrift(ManagedPath, Tool)
}

///|
/// A stable code for JSON reports.
pub fn Problem::code(self : Problem) -> String {
  match self {
    MissingFile(_) => "missing-file"
    UnsupportedLock => "unsupported-lock"
    LegacyLock => "legacy-lock"
    FileSet => "file-set"
    MissingDigest(_) => "missing-digest"
    Drift(_) => "drift"
    LineEndings(_) => "line-endings"
    ToolVersion(..) => "tool-version"
    BundleDrift(_, _) => "bundle-drift"
  }
}

///|
/// The path of a file problem. A problem of the lock gives `None`: the caller knows the lock path.
pub fn Problem::file_path(self : Problem) -> ManagedPath? {
  match self {
    MissingFile(path)
    | MissingDigest(path)
    | Drift(path)
    | LineEndings(path)
    | BundleDrift(path, _) => Some(path)
    UnsupportedLock | LegacyLock | FileSet | ToolVersion(..) => None
  }
}

///|
fn digest_problem(
  path : ManagedPath,
  bytes : Bytes,
  recorded : Digest,
) -> Problem? {
  if Digest::of(bytes) == recorded {
    None
  } else if only_line_endings_of_digest(bytes, recorded) {
    Some(LineEndings(path))
  } else {
    Some(Drift(path))
  }
}

///|
priv struct LockDecision {
  problems : Array[Problem]
  locked : BundleLock?
  compared : (Bundle, Tool)?
}

///|
/// Decide what the lock means for a check at `level`. Both `check` and `check_reads` use this
/// single decision so the host reads no locked file when the lock itself is unsupported.
fn decide_lock(
  layout : LockLayout,
  bundle : (Selection) -> Bundle,
  expected : BundleName,
  lock : String?,
  level : CheckLevel,
) -> LockDecision {
  let problems = []
  let parsed : BundleLock? = match lock {
    None => {
      problems.push(MissingFile(layout.path))
      None
    }
    Some(text) =>
      try parse_lock(layout, text) catch {
        _ => {
          problems.push(UnsupportedLock)
          None
        }
      } noraise {
        lock if lock.name != expected => {
          problems.push(UnsupportedLock)
          None
        }
        { writer: Script, .. } => {
          problems.push(LegacyLock)
          None
        }
        lock => Some(lock)
      }
  }
  // After a tool mismatch, each changed file would also differ from this bundle. The mismatch
  // alone says what to do, so the bundle is compared only for the same tool.
  let (locked, compared) : (BundleLock?, (Bundle, Tool)?) = match parsed {
    None => (None, None)
    Some(lock) => {
      guard lock.writer is WrittenBy(recorded) else { (None, None) }
      match level {
        BundleLevel(tool) if recorded != tool => {
          problems.push(ToolVersion(recorded~, expected=tool))
          (Some(lock), None)
        }
        BundleLevel(_) if !lock.unknown.is_empty() ||
          !layout.selection_valid_at_same_version(lock.selection) => {
          problems.push(UnsupportedLock)
          (None, None)
        }
        BundleLevel(tool) => (Some(lock), Some((bundle(lock.selection), tool)))
        SnapshotLevel => (Some(lock), None)
      }
    }
  }
  { problems, locked, compared, }
}

///|
/// Check a repository from the lock text and the bytes that the host read (`None` is a missing
/// file). `bundle` gives the files of the bundle for a selection. The problems come in a fixed
/// order: the lock, then the managed files. The caller adds its own problems after them.
///
/// For the fixed file set, the files are the files of the bundle in its order, and a missing file
/// is reported whatever the lock is. For the locked files, they are the files that the lock
/// records, in path order. A bundle check with a lock of a different tool reports `ToolVersion`
/// first and then only the problems of the snapshot check. The function reads no file.
pub fn check(
  layout~ : LockLayout,
  bundle~ : (Selection) -> Bundle,
  expected~ : BundleName,
  lock~ : String?,
  file~ : (ManagedPath) -> Bytes?,
  level~ : CheckLevel,
) -> Array[Problem] {
  let decision = decide_lock(layout, bundle, expected, lock, level)
  let problems = decision.problems
  let locked = decision.locked
  let compared = decision.compared
  match layout.snapshot {
    FixedSet => {
      let fixed = bundle(Selection::empty())
      if locked is Some(lock) && lock.files.length() != fixed.files.length() {
        problems.push(FileSet)
      }
      for managed in fixed.files {
        let recorded = locked.bind(lock => lock.digest(managed.path))
        if locked is Some(_) && recorded is None {
          problems.push(MissingDigest(managed.path))
        }
        match (file(managed.path), recorded) {
          (None, _) => problems.push(MissingFile(managed.path))
          (Some(_), None) => ()
          (Some(bytes), Some(digest)) =>
            match digest_problem(managed.path, bytes, digest) {
              Some(problem) => problems.push(problem)
              None =>
                if compared is Some((_, tool)) && bytes != managed.content {
                  problems.push(BundleDrift(managed.path, tool))
                }
            }
        }
      }
    }
    LockedFiles => {
      guard locked is Some(lock) else { return problems }
      if compared is Some((current, _)) {
        let wanted = current.files.map(f => f.path)
        let have = lock.files.map(entry => entry.0)
        wanted.sort()
        have.sort()
        if wanted != have {
          problems.push(FileSet)
        }
      }
      let entries = lock.files.copy()
      entries.sort_by((a, b) => Compare::compare(a.0, b.0))
      for entry in entries {
        let (path, digest) = entry
        match file(path) {
          None => problems.push(MissingFile(path))
          Some(bytes) =>
            match digest_problem(path, bytes, digest) {
              Some(problem) => problems.push(problem)
              None =>
                if compared is Some((current, tool)) &&
                  current.file(path) is Some(managed) &&
                  bytes != managed.content {
                  problems.push(BundleDrift(path, tool))
                }
            }
        }
      }
    }
  }
  problems
}

///|
/// The managed paths that `check` reads: the files of the bundle for the fixed set, else the
/// files that a valid lock decision records, in path order. A host reads only these paths and the
/// lock, so an unsupported lock (including an unknown selection at the same tool version) reads no
/// locked file.
pub fn check_reads(
  layout~ : LockLayout,
  bundle~ : (Selection) -> Bundle,
  expected~ : BundleName,
  lock~ : String?,
  level~ : CheckLevel,
) -> Array[ManagedPath] {
  match layout.snapshot {
    FixedSet => bundle(Selection::empty()).files.map(file => file.path)
    LockedFiles =>
      match decide_lock(layout, bundle, expected, lock, level).locked {
        Some(parsed) => {
          let paths = parsed.files.map(entry => entry.0)
          paths.sort()
          paths
        }
        None => []
      }
  }
}
