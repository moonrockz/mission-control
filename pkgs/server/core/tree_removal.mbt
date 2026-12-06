///|
/// Raised when a folder tree must not be removed.
#derive(Eq, Debug)
pub(all) suberror TreeRemovalError {
  /// The folder is the root of a file system, a drive or a share.
  RootFolder(FolderPath)
}

///|
/// A call of a program of the system that lets the owner delete each file and
/// folder in a folder tree.
#derive(Eq, Debug)
pub(all) struct UnlockCall {
  program : String
  args : ReadOnlyArray[String]
}

///|
/// The call that lets the owner delete each file and folder in the tree of
/// `folder`, by the rules of the platform of `folder`. A removal that fails
/// runs this call, and then removes the tree again.
///
/// - Windows does not delete a file that has the read-only flag. Git writes
///   its object files with this flag. `attrib` clears the flag, and also the
///   hidden and the system flag, because it does not change a file that has
///   one of them.
/// - Linux and macOS do not delete a file from a folder that the owner cannot
///   change. `chmod` gives the owner this right. It does not follow links.
///
/// Raises `RootFolder` for a root, so that no caller removes a file system.
pub fn unlock_call(folder : FolderPath) -> UnlockCall raise TreeRemovalError {
  guard !folder.names.is_empty() else { raise RootFolder(folder) }
  let path = folder.to_string()
  match folder.platform {
    Windows =>
      { program: "attrib", args: ["-R", "-H", "-S", "\{path}\\*", "/S", "/D"], }
    Linux | MacOs => { program: "chmod", args: ["-R", "u+rwX", path], }
  }
}
