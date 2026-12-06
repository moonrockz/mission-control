///|
/// Removes a folder and all that it has. A folder that is not there is not an
/// error. A link in the tree goes, and the folder or file of the link stays.
///
/// Use this function, and not `@fs.rmdir(recursive=true)`, for a tree that a
/// tool wrote: Git, an archive or a package manager. Such a tree can have a
/// file or a folder that the system does not delete at once. When a deletion
/// fails, the function runs `@core.unlock_call` for the platform, and deletes
/// again. On Windows it then tries for a short time, because another program,
/// such as a virus scanner, can have a file open.
///
/// Raises `@core.TreeRemovalError` for a root, and the error of the system
/// when a part of the tree stays.
pub async fn remove_tree(folder : @core.FolderPath) -> Unit nocancel {
  let unlock = @core.unlock_call(folder)
  let path = folder.to_string()
  @async.protect_from_cancel(() => {
    delete_tree(path, folder.separator()) catch {
      _ => {
        // The program can fail, for example when a part of the tree is gone.
        // The second deletion gives the error for a part that stays.
        ignore(
          @process.collect_output(
            unlock.program,
            unlock.args.iter().collect(),
            no_console_window=true,
          ) catch {
            _ => (0, "", "")
          },
        )
        retry_in_use(() => delete_tree(path, folder.separator()))
      }
    }
  })
}

///|
/// Deletes a file, a link, or a folder with all that it has. It does not go
/// into a link: `@fs.rmdir(recursive=true)` deletes the content of the folder
/// of a junction on Windows.
async fn delete_tree(path : String, separator : String) -> Unit {
  let kind = @fs.kind(path, follow_symlink=false) catch {
    @os_error.OSError(_) as error if error.is_ENOENT() => return
    error => raise error
  }
  match kind {
    Directory => {
      for name in @fs.readdir(path) {
        delete_tree(path + separator + name, separator)
      }
      @fs.rmdir(path, allow_missing=true)
    }
    // A junction is a folder for Windows.
    SymLink =>
      @fs.remove(path, allow_missing=true) catch {
        _ => @fs.rmdir(path, allow_missing=true)
      }
    _ => @fs.remove(path, allow_missing=true)
  }
}
