///|
/// Removes a folder and all that it has. A folder that is not there is not an
/// error. A link in the tree goes, and the folder or file of the link stays.
/// When `folder` is a link, only the link goes.
///
/// Use this function, and not `@fs.rmdir(recursive=true)`, for a tree that a
/// tool wrote: Git, an archive or a package manager. Such a tree can have a
/// file or a folder that the system does not delete at once. When a deletion
/// fails, the function runs `@core.unlock_call` for the platform, and deletes
/// again. On Windows it then tries for a short time, because another program,
/// such as a virus scanner, can have a file open.
///
/// The first deletion removes each part that it can, and each link with them.
/// The program of `@core.unlock_call` runs only when it changes nothing out of
/// the tree: `@core.UnlockCall::is_safe_for` decides this. So a link that the
/// system does not delete stops the removal on Windows.
///
/// Raises `@core.TreeRemovalError` for a root, and the error of the system
/// when a part of the tree stays.
pub async fn remove_tree(folder : @core.FolderPath) -> Unit nocancel {
  let unlock = @core.unlock_call(folder)
  let path = folder.to_string()
  let separator = folder.separator()
  @async.protect_from_cancel(() => {
    let kind = @fs.kind(path, follow_symlink=false) catch {
      @os_error.OSError(_) as error if error.is_ENOENT() => return
      error => raise error
    }
    // The program of `unlock` follows a link that it gets, so a link, and a
    // file, goes without it.
    guard kind is Directory else {
      retry_in_use(() => @fs.remove(path, allow_missing=true))
      return
    }
    let (remains, error) = match sweep(path, separator) {
      Nothing => return
      Parts(error) => (@core.TreeRemains::NoLink, error)
      Link(error) => (@core.TreeRemains::WithLink, error)
    }
    guard unlock.is_safe_for(remains) else { raise error }
    // The program can fail, for example when a part of the tree is gone. The
    // second deletion gives the error for a part that stays.
    ignore(
      @process.collect_output(
        unlock.program,
        unlock.args.iter().collect(),
        no_console_window=true,
      ) catch {
        _ => (0, "", "")
      },
    )
    retry_in_use(() => {
      match sweep(path, separator) {
        Nothing => ()
        Parts(error) | Link(error) => raise error
      }
    })
  })
}

///|
/// What stays of a tree after one `sweep`.
priv enum Remains {
  Nothing
  /// Files or folders stay, and no link stays. The error is the first one.
  Parts(Error)
  /// A link stays. The error is the one of the first link.
  Link(Error)
}

///|
/// What stays after two parts of one tree.
fn Remains::with_part(self : Remains, other : Remains) -> Remains {
  match (self, other) {
    (Nothing, remains) | (remains, Nothing) => remains
    (Link(error), _) | (Parts(_), Link(error)) => Link(error)
    (Parts(error), Parts(_)) => Parts(error)
  }
}

///|
/// Deletes a file, a link, or a folder with all that it has, and continues
/// after a part that it cannot delete. So each link that the system can delete
/// is gone after it. It does not go into a link.
async fn sweep(path : String, separator : String) -> Remains {
  let kind = @fs.kind(path, follow_symlink=false) catch {
    @os_error.OSError(_) as error if error.is_ENOENT() => return Nothing
    error => return Parts(error)
  }
  match kind {
    Directory => {
      let names = @fs.readdir(path) catch { error => return Parts(error) }
      let mut remains = Nothing
      for name in names {
        remains = remains.with_part(sweep(path + separator + name, separator))
      }
      // The error of a part is the cause when the folder is not empty.
      guard remains is Nothing else { return remains }
      try @fs.rmdir(path, allow_missing=true) catch {
        error => Parts(error)
      } noraise {
        _ => Nothing
      }
    }
    // `@fs.remove` also deletes a junction, which is a folder for Windows.
    SymLink =>
      try @fs.remove(path, allow_missing=true) catch {
        error => Link(error)
      } noraise {
        _ => Nothing
      }
    _ =>
      try @fs.remove(path, allow_missing=true) catch {
        error => Parts(error)
      } noraise {
        _ => Nothing
      }
  }
}
