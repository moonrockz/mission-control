///|
/// Dedicated root-level `.gitattributes` host helpers.
///
/// `ManagedPath` intentionally forbids `.git*` segments so untrusted lock files
/// can never read, write, or delete Git metadata. Only these fixed root-level
/// helpers inspect or update `<repo>/.gitattributes`, refusing symlinks and
/// directories before any read or atomic write.

///|
let gitattributes_filename : String = ".gitattributes"

///|
/// Read `<root>/.gitattributes` as UTF-8 text after guarding against symlinks
/// and directories. Returns `None` when the file does not exist.
async fn read_gitattributes_guarded(
  platform : @types.Platform,
  root : String,
  inspect : async (String) -> PathKind,
) -> String? {
  let full = join_segment(platform, root, gitattributes_filename)
  match inspect(full) {
    Missing => None
    Link => raise Symlink(full)
    Directory => raise CannotInspect("\{full}: is a directory")
    NonDirectory => {
      let file = @fs.open(full, mode=ReadOnly) catch {
        @os_error.OSError(_) as error if error.is_ENOENT() => return None
        error => raise error
      }
      defer file.close()
      Some(@utf8.decode_lossy(file.read_all().binary()))
    }
  }
}

///|
/// Atomically write `<root>/.gitattributes` through a fresh sibling temporary
/// file created with `CreateNew`, guarding both the temp file and destination
/// against symlinks and directories before renaming.
async fn write_gitattributes_guarded(
  platform : @types.Platform,
  root : String,
  content : Bytes,
  inspect : async (String) -> PathKind,
) -> Unit {
  let dest_full = join_segment(platform, root, gitattributes_filename)
  match inspect(dest_full) {
    Link => raise Symlink(dest_full)
    Directory => raise CannotInspect("\{dest_full}: is a directory")
    Missing | NonDirectory => ()
  }
  let mut opened_tmp : (String, @fs.File)? = None
  for attempt in 0..<64 {
    let tmp_name = ".mc-tmp-\{attempt}-gitattributes"
    let tmp_full = join_segment(platform, root, tmp_name)
    match inspect(tmp_full) {
      Link => raise Symlink(tmp_full)
      Directory | NonDirectory => continue
      Missing => {
        let opened = Some(
          @fs.open(tmp_full, mode=WriteOnly, create_mode=CreateNew),
        ) catch {
          @os_error.OSError(_) as error if error.is_EEXIST() => None
          error => raise error
        }
        if opened is Some(file) {
          opened_tmp = Some((tmp_full, file))
          break
        }
      }
    }
  }
  guard opened_tmp is Some((tmp_full, file)) else {
    raise CannotInspect("\{dest_full}: cannot create temporary file")
  }
  let mut renamed = false
  defer (if !renamed {
    @async.protect_from_cancel(() => {
      if inspect(tmp_full) is NonDirectory {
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
  match inspect(tmp_full) {
    Link => raise Symlink(tmp_full)
    NonDirectory => ()
    _ => raise CannotInspect("\{tmp_full}: temporary file vanished")
  }
  match inspect(dest_full) {
    Link => raise Symlink(dest_full)
    Directory => raise CannotInspect("\{dest_full}: is a directory")
    Missing | NonDirectory => ()
  }
  @fs.rename(tmp_full, dest_full, replace=true)
  renamed = true
}
