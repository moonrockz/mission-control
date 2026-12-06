///|
/// Raised when a folder tree must not be removed.
#derive(Eq, Debug)
pub(all) suberror TreeRemovalError {
  /// The folder is the root of a file system, a drive or a share.
  RootFolder(FolderPath)
}

///|
/// What the program of an `UnlockCall` does with a link below the folder that
/// it gets.
#derive(Eq, Debug)
pub(all) enum LinkEffect {
  /// The program also changes the files and folders that the link points to,
  /// and they can be out of the tree.
  ChangesTarget
  /// The program changes nothing through the link.
  LeavesTarget
}

///|
/// A call of a program of the system that lets the owner delete each file and
/// folder in a folder tree. Only `unlock_call` makes one.
#derive(Eq, Debug)
pub struct UnlockCall {
  program : String
  args : ReadOnlyArray[String]
  /// What the program does with a link below the folder.
  links : LinkEffect
}

///|
/// What stays of a folder tree after a removal that failed.
#derive(Eq, Debug)
pub(all) enum TreeRemains {
  /// Files or folders stay, and no link stays.
  NoLink
  /// A link stays.
  WithLink
}

///|
/// The call that lets the owner delete each file and folder in the tree of
/// `folder`, by the rules of the platform of `folder`. A removal that fails
/// runs this call, and then removes the tree again.
///
/// - Windows does not delete a file that has the read-only flag. Git writes
///   its object files with this flag. `attrib` clears the flag, and also the
///   hidden and the system flag, because it does not change a file that has
///   one of them. `attrib` goes into each link, also with `/L`.
/// - Linux and macOS do not delete a file from a folder that the owner cannot
///   change. `chmod` gives the owner this right. It does not go into a link
///   below the folder.
///
/// The folder that the call gets must not be a link, because each of the two
/// programs follows it. Ask `UnlockCall::is_safe_for` before the call runs.
///
/// Raises `RootFolder` for a root, so that no caller removes a file system.
pub fn unlock_call(folder : FolderPath) -> UnlockCall raise TreeRemovalError {
  guard !folder.names.is_empty() else { raise RootFolder(folder) }
  let path = folder.to_string()
  match folder.platform {
    Windows =>
      {
        program: "attrib",
        args: ["-R", "-H", "-S", "\{path}\\*", "/S", "/D"],
        links: ChangesTarget,
      }
    Linux | MacOs =>
      { program: "chmod", args: ["-R", "u+rwX", path], links: LeavesTarget, }
  }
}

///|
/// True when the call changes only files and folders of the tree, for a tree
/// that has `remains` after a removal. The folder of the tree is not a link.
pub fn UnlockCall::is_safe_for(
  self : UnlockCall,
  remains : TreeRemains,
) -> Bool {
  match (remains, self.links) {
    (NoLink, _) | (WithLink, LeavesTarget) => true
    (WithLink, ChangesTarget) => false
  }
}
