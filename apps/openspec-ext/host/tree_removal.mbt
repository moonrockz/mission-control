///|
/// Removes a folder that Git wrote, with all that it has. A folder that is
/// not there is not an error.
///
/// Git writes its object files read-only, and Windows does not delete a
/// read-only file, so `@fs.rmdir(recursive=true)` fails there for a
/// repository (CODING_STANDARDS.md, the cross-platform rules). When the
/// removal fails, the function runs the program of the system that lets the
/// owner delete each file, and removes the tree again.
///
/// `attrib` on Windows goes into a link and changes files out of the tree, so
/// the function deletes each link of the tree first. This package cannot use
/// `remove_tree` of `pkgs/server`: the tools release depends only on released
/// modules.
///
/// A cancellation does not stop the removal, so a `defer` of the caller can run it.
pub async fn remove_tree(root : @extension.RepositoryPath) -> Unit nocancel {
  let path = root.text()
  @async.protect_from_cancel(() => {
    let kind = @fs.kind(path, follow_symlink=false) catch {
      @os_error.OSError(_) as error if error.is_ENOENT() => return
      error => raise error
    }
    guard kind is Directory else {
      remove_link_or_file(path)
      return
    }
    remove_links(path)
    @fs.rmdir(path, recursive=true) catch {
      _ => {
        let (program, args) = if @async.platform is Windows {
          ("attrib", ["-R", "-H", "-S", "\{path}\\*", "/S", "/D"])
        } else {
          ("chmod", ["-R", "u+rwX", path])
        }
        // The program can fail. The second removal gives the error.
        if resolve_executable(ProgramName(program)) is Some(exe) {
          ignore(
            @process.run(exe.text(), args, no_console_window=true) catch {
              _ => 1
            },
          )
        }
        @fs.rmdir(path, recursive=true, allow_missing=true)
      }
    }
  })
}

///|
/// Deletes each link in the tree of `path`. The target of a link stays.
async fn remove_links(path : String) -> Unit {
  match @fs.kind(path, follow_symlink=false) {
    SymLink => remove_link_or_file(path)
    Directory =>
      for name in @fs.readdir(path) {
        remove_links(join_segment(@async.platform, path, name))
      }
    _ => ()
  }
}

///|
/// Deletes a file or a link. A junction is a folder for Windows, so `remove`
/// can fail for it, and `rmdir` deletes it without its target.
async fn remove_link_or_file(path : String) -> Unit {
  @fs.remove(path) catch {
    _ => @fs.rmdir(path)
  }
}
