///|
/// The kind of a part of a guarded path, from an inspection that does not follow a link.
priv enum PathKind {
  /// The part does not exist (`ENOENT`).
  Missing
  /// The part is a symbolic link.
  Link
  /// The part exists and is a directory.
  Directory
  /// The part exists and is neither a link nor a directory.
  NonDirectory
}

///|
/// The state of a path after `guard_path` inspected every segment and confirmed no link exists.
priv enum GuardedKind {
  /// The path or one of its parent directories does not exist.
  Missing
  /// Every segment up to and including the leaf exists, no segment is a symbolic link, and the
  /// leaf is a directory.
  Directory
  /// Every segment up to and including the leaf exists, no segment is a symbolic link, and the
  /// leaf is not a directory.
  NonDirectory
}

///|
/// How `create_sibling_temp` names the temporary sibling file of a destination path.
priv enum TempNaming {
  /// A prefixed sibling temporary file (`.mc-tmp-<attempt>-<leaf>`), valid for any `ManagedPath`.
  SiblingTemp
  /// The lock staging path (`dest.next()` on the first attempt, then `.mc-next-<attempt>-<leaf>`).
  LockNext
}

///|
/// The separator of `root` on `platform`: `\` on Windows or for an extended-length Windows root
/// (`\\?\...`), and `/` on Linux and macOS.
fn path_separator(platform : @types.Platform, root : String) -> String {
  if platform is Windows || root.has_prefix("\\\\?\\") {
    "\\"
  } else {
    "/"
  }
}

///|
/// Join a base path and one segment on `platform`, without duplicating a trailing separator.
fn join_segment(
  platform : @types.Platform,
  base : String,
  segment : String,
) -> String {
  let sep = path_separator(platform, base)
  if base.has_suffix(sep) || (sep == "\\" && base.has_suffix("/")) {
    base + segment
  } else {
    base + sep + segment
  }
}

///|
/// Join a repository root and a managed path on `platform`, using `\` on Windows or for an
/// extended-length Windows root (`\\?\...`), and `/` on POSIX.
fn join_managed(
  platform : @types.Platform,
  root : String,
  path : @bundle.ManagedPath,
) -> String {
  let mut current = root
  for segment in path.segments() {
    current = join_segment(platform, current, segment)
  }
  current
}

///|
/// The parent directory of `path` as a managed path, or `None` for a single-segment path.
fn parent_managed(path : @bundle.ManagedPath) -> @bundle.ManagedPath? {
  let segments = path.segments()
  if segments.length() <= 1 {
    None
  } else {
    Some(fixed(segments[:segments.length() - 1].join("/")))
  }
}

///|
/// Inspect `path` without following a link. Only `ENOENT` means that the path does not exist;
/// each other error stops the command, because the guard fails closed.
async fn inspect_path(path : String) -> PathKind {
  inspect_with(p => @fs.kind(p, follow_symlink=false), path)
}

///|
/// Inspect `path` with the kind function `kind`. Tests pass a kind function that fails, so the
/// rule runs on each system.
async fn inspect_with(
  kind : async (String) -> @fs.FileKind,
  path : String,
) -> PathKind {
  let found = kind(path) catch {
    @os_error.OSError(_) as error if error.is_ENOENT() => return Missing
    error => raise CannotInspect("\{path}: \{error}")
  }
  match found {
    SymLink => Link
    Directory => Directory
    _ => NonDirectory
  }
}

///|
/// Refuse `path` under `root` when it or a directory on it is a symbolic link, before any read,
/// write or delete through it. Stops at the first missing segment and reports whether the path
/// is missing, a directory, or a non-directory file.
async fn guard_path(
  platform : @types.Platform,
  root : String,
  path : @bundle.ManagedPath,
  inspect : async (String) -> PathKind,
) -> GuardedKind {
  let mut current = root
  let mut leaf : GuardedKind = Missing
  for segment in path.segments() {
    current = join_segment(platform, current, segment)
    match inspect(current) {
      Missing => return Missing
      Link => raise Symlink(current)
      Directory => leaf = Directory
      NonDirectory => leaf = NonDirectory
    }
  }
  leaf
}

///|
/// The bytes of `path` under `root` after the guard, or `None` when the file does not exist.
/// Guards every segment against symbolic links before opening and closes the handle via `defer`.
async fn read_guarded(
  platform : @types.Platform,
  root : String,
  path : @bundle.ManagedPath,
  inspect : async (String) -> PathKind,
) -> Bytes? {
  match guard_path(platform, root, path, inspect) {
    Missing => None
    Directory | NonDirectory => {
      let full = join_managed(platform, root, path)
      let file = @fs.open(full, mode=ReadOnly) catch {
        @os_error.OSError(_) as error if error.is_ENOENT() => return None
        error => raise error
      }
      defer file.close()
      // `@fs.open` follows symbolic links (`moonbitlang/async/fs` exposes no
      // `O_NOFOLLOW`), so the pre-open `guard_path` above is the symlink check.
      Some(file.read_all().binary())
    }
  }
}

///|
/// Create `dir` under `root` one segment at a time. Inspects each segment without following a link
/// before creating it with `recursive=false`, requires every existing segment to be a directory,
/// and re-inspects on a creation race (`EEXIST`).
async fn mkdir_guarded(
  platform : @types.Platform,
  root : String,
  dir : @bundle.ManagedPath,
  inspect : async (String) -> PathKind,
) -> Unit {
  let mut current = root
  for segment in dir.segments() {
    current = join_segment(platform, current, segment)
    match inspect(current) {
      Link => raise Symlink(current)
      Directory => continue
      NonDirectory => raise CannotInspect("\{current}: not a directory")
      Missing =>
        @fs.mkdir(current, recursive=false, allow_exist=false) catch {
          @os_error.OSError(_) as error if error.is_EEXIST() =>
            match inspect(current) {
              Link => raise Symlink(current)
              Directory => ()
              NonDirectory => raise CannotInspect("\{current}: not a directory")
              Missing => raise error
            }
          error => raise error
        }
    }
  }
}

///|
/// Replace the leaf segment of `dest` with `leaf`, producing a sibling managed path.
fn sibling_managed(
  dest : @bundle.ManagedPath,
  leaf : String,
) -> @bundle.ManagedPath {
  let segments = dest.segments()
  segments[segments.length() - 1] = leaf
  fixed(segments.join("/"))
}

///|
/// Create a fresh sibling temporary file for `dest` under `root` with `CreateNew`, guarding each
/// candidate path against symlinks before opening it.
async fn create_sibling_temp(
  platform : @types.Platform,
  root : String,
  dest : @bundle.ManagedPath,
  naming : TempNaming,
  inspect : async (String) -> PathKind,
) -> (@bundle.ManagedPath, String, @fs.File) {
  let segments = dest.segments()
  let leaf = segments[segments.length() - 1]
  for attempt in 0..<64 {
    let tmp_path = match naming {
      SiblingTemp => sibling_managed(dest, ".mc-tmp-\{attempt}-\{leaf}")
      LockNext =>
        if attempt == 0 {
          dest.next()
        } else {
          sibling_managed(dest, ".mc-next-\{attempt}-\{leaf}")
        }
    }
    let _ = guard_path(platform, root, tmp_path, inspect)
    let tmp_full = join_managed(platform, root, tmp_path)
    let opened = Some(@fs.open(tmp_full, mode=WriteOnly, create_mode=CreateNew)) catch {
      @os_error.OSError(_) as error if error.is_EEXIST() => None
      error => raise error
    }
    if opened is Some(file) {
      return (tmp_path, tmp_full, file)
    }
  }
  raise CannotInspect(
    "\{join_managed(platform, root, dest)}: cannot create temporary file",
  )
}

///|
/// Atomically write `content` to `dest` under `root` through a fresh sibling temporary file
/// created with `CreateNew`. Flushes file data with `file.sync()` before closing and renaming,
/// guards both the temp file and destination leaf before renaming, and removes the temp file on
/// any failure before rename only after re-guarding `tmp_path` so cleanup never follows a
/// symlinked parent.
async fn write_atomic_guarded(
  platform : @types.Platform,
  root : String,
  dest : @bundle.ManagedPath,
  content : Bytes,
  inspect : async (String) -> PathKind,
  naming : TempNaming,
  before_rename : async (@bundle.ManagedPath, String) -> Unit,
) -> Unit {
  let _ = guard_path(platform, root, dest, inspect)
  let (tmp_path, tmp_full, file) = create_sibling_temp(
    platform, root, dest, naming, inspect,
  )
  let mut renamed = false
  defer (if !renamed {
    @async.protect_from_cancel(() => {
      if guard_path(platform, root, tmp_path, inspect) is NonDirectory {
        @fs.remove(tmp_full, allow_missing=true)
      }
    }) catch {
      _ => ()
    }
  })
  {
    defer file.close()
    file.write(content)
    file.sync()
  }
  before_rename(dest, tmp_full)
  let _ = guard_path(platform, root, tmp_path, inspect)
  let _ = guard_path(platform, root, dest, inspect)
  let dest_full = join_managed(platform, root, dest)
  @fs.rename(tmp_full, dest_full, replace=true)
  renamed = true
}

///|
/// Write a consumer-owned choice file (`choice.writes`) under `root`. When the destination already
/// exists as a non-directory file, update it in place with `TruncateExisting` after guarding so
/// existing POSIX permissions (such as `0600`) are preserved; when missing, create it atomically
/// through a sibling temporary file.
async fn write_choice_guarded(
  platform : @types.Platform,
  root : String,
  dest : @bundle.ManagedPath,
  content : Bytes,
  inspect : async (String) -> PathKind,
  before_rename : async (@bundle.ManagedPath, String) -> Unit,
) -> Unit {
  match guard_path(platform, root, dest, inspect) {
    Missing =>
      write_atomic_guarded(
        platform,
        root,
        dest,
        content,
        inspect,
        SiblingTemp,
        before_rename,
      )
    Directory =>
      raise CannotInspect(
        "\{join_managed(platform, root, dest)}: is a directory",
      )
    NonDirectory => {
      let full = join_managed(platform, root, dest)
      let file = @fs.open(full, mode=WriteOnly, create_mode=TruncateExisting) catch {
        @os_error.OSError(_) as error if error.is_ENOENT() => {
          write_atomic_guarded(
            platform,
            root,
            dest,
            content,
            inspect,
            SiblingTemp,
            before_rename,
          )
          return
        }
        error => raise error
      }
      defer file.close()
      // `file.kind()` inspects the opened target, not a symlink swapped before `open`
      // (`moonbitlang/async/fs` exposes no `O_NOFOLLOW`), so the leaf guard above is the check.
      file.write(content)
    }
  }
}

///|
/// Delete `path` under `root` after re-running the symlink guard directly before removal.
async fn remove_guarded(
  platform : @types.Platform,
  root : String,
  path : @bundle.ManagedPath,
  inspect : async (String) -> PathKind,
) -> Unit {
  match guard_path(platform, root, path, inspect) {
    Missing => ()
    Directory | NonDirectory =>
      @fs.remove(join_managed(platform, root, path), allow_missing=true)
  }
}

///|
/// A fixed path of the host. Each one is a managed path that the tests parse.
fn fixed(text : String) -> @bundle.ManagedPath {
  @bundle.ManagedPath(text) catch {
    error => abort("fixed path \{text}: \{error}")
  }
}
