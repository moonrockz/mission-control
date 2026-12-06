// `remove_tree` on the real file system of the machine. The rules of the other
// platforms have their tests in `core/tree_removal_test.mbt`.

///|
/// A new folder for a test of `remove_tree`, which the test removes.
async fn folder_to_remove() -> @core.FolderPath {
  @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-remove-")),
    test_platform(),
  )
}

///|
async test "remove_tree removes a Git repository, whose object files are read-only" {
  let folder = folder_to_remove()
  let repo = folder.to_string()
  init_repository(repo)
  @fs.write_file(below(repo, "README.md"), "# Read-only objects\n")
  run_git(repo, ["add", "README.md"])
  run_git(repo, ["commit", "--quiet", "--message", "one"])
  remove_tree(folder)
  assert_false(@fs.exists(repo))
}

///|
async test "remove_tree removes a tree with a folder that the owner cannot change" {
  // Windows has no such right for a folder: its read-only flag is for files.
  guard !(@async.platform is Windows) else { return }
  let folder = folder_to_remove()
  let locked = below(folder.to_string(), "locked")
  @fs.mkdir(below(locked, "deep"), recursive=true)
  @fs.write_file(below(below(locked, "deep"), "file.txt"), "text")
  @fs.chmod(below(locked, "deep"), 0o555)
  @fs.chmod(locked, 0o555)
  remove_tree(folder)
  assert_false(@fs.exists(folder.to_string()))
}

///|
async test "remove_tree removes a link, and the folder of the link stays" {
  let folder = folder_to_remove()
  let kept = folder_to_remove()
  defer remove_tree(kept)
  let kept_file = below(kept.to_string(), "kept.txt")
  @fs.write_file(kept_file, "kept")
  @fs.mkdir(below(folder.to_string(), "sub"))
  @fs.symlink(
    target=kept.to_string(),
    below(below(folder.to_string(), "sub"), "link"),
  )
  remove_tree(folder)
  assert_false(@fs.exists(folder.to_string()))
  assert_true(@fs.exists(kept_file))
}

///|
async test "remove_tree removes a folder that is a link, and the folder of the link stays" {
  let folder = folder_to_remove()
  defer remove_tree(folder)
  let kept = below(folder.to_string(), "kept")
  @fs.mkdir(kept)
  let kept_file = below(kept, "kept.txt")
  @fs.write_file(kept_file, "kept")
  let link = below(folder.to_string(), "link")
  @fs.symlink(target=kept, link)
  remove_tree(@core.FolderPath(link, test_platform()))
  assert_false(@fs.exists(link))
  assert_true(@fs.exists(kept_file))
}

///|
/// Gives a file the read-only flag of Windows.
async fn make_read_only(path : String) -> Unit {
  let (code, _, err) = @process.collect_output(
    "attrib",
    ["+R", path],
    no_console_window=true,
  )
  assert_eq(code, 0, msg="attrib +R \{path}: \{err.text()}")
}

///|
async test "on Windows remove_tree does not change a file out of the tree" {
  guard @async.platform is Windows else { return }
  let folder = folder_to_remove()
  let kept = folder_to_remove()
  defer remove_tree(kept)
  let kept_file = below(kept.to_string(), "kept.txt")
  @fs.write_file(kept_file, "kept")
  make_read_only(kept_file)
  // The read-only file comes before the link in the folder, so a removal that
  // stops at the first failure leaves the link for the program of the system.
  let locked = below(folder.to_string(), "a-read-only.txt")
  @fs.write_file(locked, "locked")
  make_read_only(locked)
  // A junction, which the program of the system goes into.
  @fs.symlink(target=kept.to_string(), below(folder.to_string(), "z-link"))
  remove_tree(folder)
  assert_false(@fs.exists(folder.to_string()))
  // The file out of the tree keeps its flag, so Windows does not delete it.
  let deleted = try @fs.remove(kept_file) catch {
    _ => false
  } noraise {
    _ => true
  }
  assert_false(deleted)
}

///|
async test "on Linux and macOS remove_tree does not change a folder out of the tree" {
  guard !(@async.platform is Windows) else { return }
  let folder = folder_to_remove()
  let kept = folder_to_remove()
  defer remove_tree(kept)
  let closed = below(kept.to_string(), "closed")
  @fs.mkdir(closed)
  @fs.chmod(closed, 0o555)
  // The owner cannot delete the link, because the folder of the link is
  // closed. So the link stays for the program of the system.
  let locked = below(folder.to_string(), "locked")
  @fs.mkdir(locked)
  @fs.symlink(target=kept.to_string(), below(locked, "link"))
  @fs.chmod(locked, 0o555)
  remove_tree(folder)
  assert_false(@fs.exists(folder.to_string()))
  assert_eq(mode_of(closed), "555")
}

///|
async test "remove_tree does nothing for a folder that is not there" {
  let folder = folder_to_remove()
  remove_tree(folder)
  remove_tree(folder)
  assert_false(@fs.exists(folder.to_string()))
}
