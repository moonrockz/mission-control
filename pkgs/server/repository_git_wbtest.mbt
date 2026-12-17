///|
async fn with_setup_checkout(
  run : async (@core.FolderPath, @core.FolderPath) -> Unit,
) -> Unit {
  with_folder("mc-setup-git-", async fn(dir) {
    let base = @core.FolderPath(dir, test_platform())
    let root = base.child("checkout")
    @fs.mkdir(root.to_string())
    setup_git(root, ["init", "--quiet", "--initial-branch=main", "--template="])
    run(root, base.child("other"))
  })
}

///|
async test "setup verifies the expected store for main and linked worktrees" {
  with_setup_checkout(async fn(root, other) {
    let store = root.child(".git")
    verify_setup_checkout(root, store)
    setup_git(root, ["commit", "--allow-empty", "-qm", "Initial"])
    setup_git(root, [
      "worktree",
      "add",
      "--quiet",
      "--detach",
      other.to_string(),
    ])
    verify_setup_checkout(other, store)
    ignore(refusal_of(() => verify_setup_checkout(other, other.child(".git"))))
    ignore(refusal_of(() => verify_setup_checkout(root, other)))
    let nested = root.child("nested")
    @fs.mkdir(nested.to_string())
    ignore(refusal_of(() => verify_setup_checkout(nested, store)))
    setup_git(root, ["config", "core.worktree", nested.to_string()])
    ignore(refusal_of(() => verify_setup_checkout(root, store)))
  })
}

///|
async test "setup protects staged files on an unborn branch and both kinds of deletion after a commit" {
  with_setup_checkout(async fn(root, _) {
    let dir = root.to_string()
    let files = ["kb/index.md", "kb/product.md", "openspec/config.yaml"]
    let empty = setup_tracked_paths(root, files)
    write_below(dir, "kb/product.md", "Product")
    write_below(dir, "kb/index.md", "Index")
    setup_git(root, ["add", "--", "kb"])
    @fs.remove(root.child("kb").child("index.md").to_string())
    let staged = setup_tracked_paths(root, files)
    setup_git(root, ["commit", "-qm", "Knowledge"])
    setup_git(root, ["rm", "-q", "--", "kb/product.md"])
    let index = root.child(".git").child("index").to_string()
    let before = @fs.read_file(index).binary()
    let deleted = setup_tracked_paths(root, files)
    let after = @fs.read_file(index).binary()
    @expect.expect_all(s => {
      s.expect(empty).to_equal([])
      s.expect(staged).to_equal(["kb/index.md", "kb/product.md"])
      s.expect(deleted).to_equal(staged)
      s.expect(after).to_equal(before)
    })
  })
}

///|
async test "setup protects deleted files where a parent directory would be created" {
  with_setup_checkout(async fn(root, _) {
    let dir = root.to_string()
    write_below(dir, ".mission-control/dictionary", "file")
    write_below(dir, "kb/guide.md", "other")
    setup_git(root, ["add", "--", ".mission-control", "kb"])
    setup_git(root, ["commit", "-qm", "Knowledge"])
    setup_git(root, ["rm", "-q", "--", ".mission-control/dictionary"])
    let path = ".mission-control/dictionary/local.ttl"
    assert_eq(
      setup_tracked_paths(root, [
        path, "kb/index.md", ".mission-control/workflows/local.yaml",
      ]),
      [path],
    )
  })
}

///|
async test "setup refuses to report a damaged index as an empty checkout" {
  with_setup_checkout(async fn(root, _) {
    write_below(root.to_string(), ".git/index", "damaged")
    ignore(refusal_of(() => ignore(setup_tracked_paths(root, ["kb/index.md"]))))
  })
}
