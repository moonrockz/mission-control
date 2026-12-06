///|
/// A step that did not work. The text is a sentence for people.
priv suberror StepError {
  StepError(String)
}

///|
/// The separator of the names in an absolute path.
fn separator_of(path : String) -> String {
  if path is ['/', ..] {
    "/"
  } else {
    "\\"
  }
}

///|
/// Adds names to an absolute path. Each name has no separator, or `/` between its parts.
fn join(folder : String, names : String) -> String {
  let separator = separator_of(folder)
  "\{folder}\{separator}\{names.replace_all(old="/", new=separator)}"
}

///|
/// The folder above an absolute path.
fn parent(path : String) -> String {
  match path.rev_split_once(separator_of(path)) {
    Some((folder, _)) => folder.to_owned()
    None => path
  }
}

///|
/// What is at a path, without the target of a link. `None` is nothing.
async fn kind_of(path : String) -> @fs.FileKind? {
  Some(@fs.kind(path, follow_symlink=false)) catch {
    @os_error.OSError(_) as error if error.is_ENOENT() => None
    error => raise StepError("\{path} cannot be read: \{error}")
  }
}

///|
/// Deletes a file, or a folder with its content. A link goes, and its target stays.
/// The function reads the kind of each path without the target of a link, so this
/// rule does not depend on what `@fs.rmdir(recursive=true)` does with a link.
async fn remove_tree(path : String) -> Unit {
  match kind_of(path) {
    None => ()
    Some(Directory) => {
      for name in @fs.readdir(path) {
        remove_tree(join(path, name))
      }
      @fs.rmdir(path)
    }
    // A junction is a folder for Windows.
    Some(SymLink) => @fs.remove(path) catch { _ => @fs.rmdir(path) }
    Some(_) => @fs.remove(path)
  }
}

///|
/// How long the installation tries a change of a folder, in milliseconds. On Windows a
/// virus scanner can have a new file open for a moment.
let retry_limit : Int64 = 10_000

///|
/// Does a change of a folder, and tries it again for some time. A folder that is not there
/// does not come back.
async fn retry(what : String, change : async () -> Unit) -> Unit {
  let end = @async.now() + retry_limit
  for ;; {
    change() catch {
      error => {
        let is_missing = match error {
          @os_error.OSError(_) as error => error.is_ENOENT()
          _ => false
        }
        guard !is_missing && @async.now() < end else {
          raise StepError("\{what} did not work: \{error}")
        }
        @async.sleep(200)
        continue
      }
    }
    break
  }
}

///|
async fn remove(path : String) -> Unit {
  retry("The removal of \{path}", () => remove_tree(path))
}

///|
async fn move_path(from : String, to : String) -> Unit {
  retry("The move of \{from} to \{to}", () => {
    @fs.rename(from, to, replace=false)
  })
}

///|
async fn make_folder(path : String) -> Unit {
  @fs.mkdir(path, permission=0o700, recursive=true, allow_exist=true) catch {
    error => raise StepError("\{path} cannot be made: \{error}")
  }
}

///|
/// Raises an error when a path has something else than a file or a folder of an
/// installation. A link could lead the installation to another folder.
async fn check_kind(path : String, kind : @fs.FileKind, what : String) -> Unit {
  guard kind_of(path) is Some(found) else { return }
  guard found == kind else {
    raise StepError(
      "\{path} is not a \{what}. Remove it, and run the command again.",
    )
  }
}

///|
/// Opens the file of a lock. The system gives the lock back when the file closes or the
/// process ends, also after a crash.
async fn open_lock(path : String) -> @fs.File {
  check_kind(path, Regular, "file")
  @fs.open(path, mode=ReadWrite, create_mode=OpenOrCreate, permission=0o600) catch {
    error => raise StepError("\{path} cannot be opened: \{error}")
  }
}

///|
/// The bytes of a file, or of all files in a folder. A link counts as one byte, so that a
/// folder without one of its links has another size. A path with nothing has none.
async fn tree_size(path : String) -> UInt64 {
  match kind_of(path) {
    Some(Directory) => {
      let mut size = 0UL
      for name in @fs.readdir(path) {
        size += tree_size(join(path, name))
      }
      size
    }
    Some(Regular) => {
      let file = @fs.open(path, mode=ReadOnly)
      defer file.close()
      file.size().reinterpret_as_uint64()
    }
    Some(_) => 1UL
    None => 0UL
  }
}

///|
/// The bytes of the engine files in the folder of an app.
async fn engine_size(
  folder : String,
  paths : Iter[@desktop.EnginePath],
) -> UInt64 {
  let mut size = 0UL
  for path in paths {
    size += tree_size(join(folder, path.to_string()))
  }
  size
}

///|
/// Copies a file, or a folder with its content, to a path where nothing is.
async fn copy_tree(
  from : String,
  to : String,
  platform : @core.Platform,
) -> Unit {
  make_folder(parent(to))
  if !(platform is Windows) {
    // A clone on macOS, which needs no time and no space. It also keeps the permissions.
    let options = if platform is MacOs { "-Rpc" } else { "-Rp" }
    run_tool("/bin/cp", [options, from, to])
    return
  }
  match @fs.kind(from) {
    Directory => {
      @fs.mkdir(to)
      for name in @fs.readdir(from) {
        copy_tree(join(from, name), join(to, name), platform)
      }
    }
    _ => {
      let input = @fs.open(from, mode=ReadOnly)
      defer input.close()
      let output = @fs.open(to, mode=WriteOnly, create_mode=CreateNew)
      defer output.close()
      while input.read_some(max_len=0x100000) is Some(bytes) {
        output.write(bytes)
      }
    }
  }
}

///|
/// Runs a tool of the system without a window. `program` is a full path, so that no program
/// of the working directory runs.
async fn run_tool(
  program : String,
  args : ArrayView[String],
  env~ : Map[String, String] = Map([]),
) -> Unit {
  let (code, output) = @process.collect_output_merged(
    program,
    args.iter().collect(),
    extra_env=env,
    no_console_window=true,
  ) catch {
    error => raise StepError("\{program} did not start: \{error}")
  }
  guard code == 0 else {
    let text = output.text() catch { _ => "" }
    raise StepError(
      "\{program} failed with exit code \{code}. \{text.trim()}"
      .trim_end()
      .to_owned(),
    )
  }
}
