// Pure cross-platform real-path Git containment rules for the live workflow run
// store (design LRUN-1).
//
// Operates exclusively on typed `FolderPath` values carrying their `Platform`
// (Linux, MacOs, Windows) with zero I/O, so every platform's case-folding,
// drive letters, `\\?\` verbatim prefixes, and `\\server\share` UNC paths are
// verified on all four MoonBit targets.

///|
/// Returns every ancestor folder of `path` from `path` itself up to the
/// filesystem root (inclusive).
pub fn ancestor_folders(path : FolderPath) -> ReadOnlyArray[FolderPath] {
  let out : Array[FolderPath] = []
  let mut cur : FolderPath? = Some(path)
  while cur is Some(folder) {
    out.push(folder)
    cur = folder.parent()
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Joins a list of not-yet-created suffix folder names onto a physically
/// resolved ancestor `FolderPath`.
pub fn rejoin_real_path(
  resolved_ancestor : FolderPath,
  missing_suffix : ArrayView[String],
) -> FolderPath {
  let names : Array[String] = []
  for seg in missing_suffix {
    if !seg.is_empty() && seg != "." {
      names.push(seg)
    }
  }
  resolved_ancestor.join(names)
}

///|
/// Joins a single child name (such as `.git` or `project.lock`) onto a
/// `FolderPath` using its platform separator.
pub fn FolderPath::child(self : FolderPath, name : String) -> FolderPath {
  self.join([name])
}

///|
/// Pure physical containment check refusing any live-run store path that lies
/// inside (or equals) either a discovered Git repository root (`git_roots`,
/// from `.git` directory or worktree file probes) or any registered project
/// workspace/bare-repository root (`workspace_roots`).
///
/// Returns `Ok(())` when `resolved_store` is strictly outside every Git
/// repository and workspace root, or `Err(containing_root)` naming the first
/// containing root found.
pub fn check_store_outside_git(
  resolved_store : FolderPath,
  git_roots : ReadOnlyArray[FolderPath],
  workspace_roots : ReadOnlyArray[FolderPath],
) -> Result[Unit, FolderPath] {
  for git_root in git_roots {
    if git_root.contains(resolved_store) {
      return Err(git_root)
    }
  }
  for ws_root in workspace_roots {
    if ws_root.contains(resolved_store) {
      return Err(ws_root)
    }
  }
  Ok(())
}
