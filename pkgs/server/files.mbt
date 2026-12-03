///|
/// The rights of a private file on Linux and macOS: the current user can read and
/// write it.
let private_file_mode : Int32 = 0o600

///|
/// The rights of a private folder on Linux and macOS.
let private_folder_mode : Int32 = 0o700

///|
/// How long a write waits before it tries again to replace a file in use.
let replace_delay_millis : Int32 = 25

///|
/// How many times a write tries again. The wait is 1 second in total.
let replace_retries : Int32 = 40

///|
/// Writes a file that only the current user can read. On Windows the rights of
/// the folder apply.
///
/// The text goes to a new file in the same folder, which then replaces the old
/// file. A reader sees the old text or the new text, and a crash leaves a
/// complete file. After a failure, the old file is the same and the new file is
/// gone.
///
/// A cancellation does not stop a write that started. The cancellation is in
/// effect after the write.
async fn write_private(path : String, text : String) -> Unit nocancel {
  @async.protect_from_cancel <| () => {
    let (made, file) = create_beside(path)
    errdefer (@fs.remove(made, allow_missing=true) catch { _ => () })
    // Windows can replace a file only after the writer closes it.
    {
      defer file.close()
      file.write(text)
    }
    replace_file(made, path)
  }
}

///|
/// Makes a new empty file in the folder of `path`, and gives its path.
///
/// The name has the first number that is free. Two writers thus never use the
/// same file, and a file that a crash left is not used, because it can have
/// other rights.
async fn create_beside(path : String) -> (String, @fs.File) {
  for number = 1; ; number = number + 1 {
    let made = "\{path}.new-\{number}"
    let file = @fs.open(
      made,
      mode=WriteOnly,
      create_mode=CreateNew,
      permission=private_file_mode,
      sync=Data,
    ) catch {
      @os_error.OSError(_) as error if error.is_EEXIST() => continue number + 1
      error => raise error
    }
    return (made, file)
  }
}

///|
/// Replaces the file at `path`. On Windows this fails for a moment while another
/// program, such as a virus scanner, has one of the files open. The function then
/// tries again for a short time.
async fn replace_file(made : String, path : String) -> Unit {
  @async.retry(
    FixedDelay(replace_delay_millis),
    max_retry=replace_retries,
    fatal_error=error => !is_in_use(error),
    () => @fs.rename(made, path, replace=true),
  )
}

///|
/// True when a Windows error can be gone after a moment.
fn is_in_use(error : Error) -> Bool {
  guard @async.platform is Windows else { return false }
  // ERROR_ACCESS_DENIED, ERROR_SHARING_VIOLATION and ERROR_LOCK_VIOLATION.
  error is @os_error.OSError(5 | 32 | 33, ..)
}

///|
/// Makes a folder that only the current user can use, and the folders above it
/// that do not exist. A folder that exists gets the same rights. On Windows the
/// rights of the parent folder apply.
// Only tests use this function until serve does (OpenSpec 3.4, second half).
// Remove the attribute then.
#warnings("-unused_value")
async fn make_private_folder(path : String) -> Unit {
  @fs.mkdir(
    path,
    permission=private_folder_mode,
    recursive=true,
    allow_exist=true,
  )
  if !(@async.platform is Windows) {
    @fs.chmod(path, private_folder_mode)
  }
}

///|
/// Reads the path of a folder that exists, from a text that a person gives. The
/// result follows each link and has the letters that the file system has, so two
/// ways to write one folder give one path.
async fn canonical_folder(
  text : String,
  platform : @core.Platform,
) -> @core.FolderPath raise Refusal {
  let folder = @core.FolderPath(text, platform) catch {
    EmptyPath => raise Refusal("Use a full path. The path is empty.")
    RelativePath(text) => raise Refusal("Use a full path. \{text} is relative.")
  }
  let path = folder.to_string()
  let real = try {
    guard @fs.kind(path) is Directory else {
      raise Refusal("\{path} is not a folder")
    }
    @fs.realpath(path)
  } catch {
    Refusal(_) as refusal => raise refusal
    error if is_missing(error) => raise Refusal("\{path} does not exist")
    error => raise Refusal("\{path} cannot be used: \{reason_of(error)}")
  } noraise {
    real => real
  }
  // Windows can give a path with the prefix `\\?\`. The parser removes it.
  @core.FolderPath(real, platform) catch {
    EmptyPath | RelativePath(_) =>
      raise Refusal("\{path} cannot be used: its real path is \{real}")
  }
}

///|
/// Whether the folder of a project exists at this moment. A file at the path is
/// not the folder.
async fn folder_state(folder : @core.FolderPath) -> @app.FolderState noraise {
  try @fs.kind(folder.to_string()) catch {
    // The system says that something is there, or does not say that it is not.
    @os_error.OSError(_) as error if error.is_EACCES() => Present
    // Nothing is there, or the drive or the network share is not there.
    _ => Missing
  } noraise {
    Directory => Present
    _ => Missing
  }
}

///|
/// True when nothing is at the path. The second error is for a path below a
/// file, such as `/code/notes.txt/a`.
fn is_missing(error : Error) -> Bool {
  match error {
    @os_error.OSError(_) as error => error.is_ENOENT() || error.is_ENOTDIR()
    _ => false
  }
}

///|
/// The reason of a failure as a text for people, such as `Permission denied`.
///
/// `OSError` gives the text of the system only as
/// `OSError("<context>: <text>")`, so the function makes the error again without
/// a context, and removes the part around the text.
fn reason_of(error : Error) -> String {
  let text = match error {
    @os_error.OSError(code, ..) =>
      @os_error.OSError(code, context="").to_string()
    _ => error.to_string()
  }
  match text.strip_prefix("OSError(\": ") {
    Some(rest) =>
      match rest.strip_suffix("\")") {
        Some(reason) => reason.to_owned()
        None => text
      }
    None => text
  }
}
