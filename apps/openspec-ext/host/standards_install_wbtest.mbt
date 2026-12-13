///|
async test "transfers require their tool and isolate its settings" {
  let folder = @fs.tmpdir(prefix="standards-transfer")
  defer @fs.rmdir(folder, recursive=true)
  for name in ["git", "curl"] {
    let problem = error_text(() => ignore(transfer_program(name, folder, {})))
    @expect.expect(problem.contains("missing " + name), label=problem).to_be_true()
  }
  let env = @env.get_env_vars()
  let settings = [
    "GIT_DIR", "GIT_CONFIG_COUNT", "CURL_HOME", "GIT_CONFIG_GLOBAL", "HOME",
  ]
  for key in settings {
    env[key] = "machine"
  }
  let tool = transfer_program("git", folder, env)
  for key in settings {
    @expect.expect(tool.env.get(key) == Some("machine")).to_be_false()
  }
  @expect.expect(tool.env.get("GIT_CONFIG_NOSYSTEM")).to_equal(Some("1"))
}

///|
async fn release_for_update(base : String, version : String) -> Unit {
  let source = path_in(base, "shared")
  @fs.mkdir(source, allow_exist=true)
  let id = "team/shared@" + version
  let manifest =
    $|{"format":1,"id":"\{id}","dependencies":[],"requires":[],"exports":{"guide.md":"Documentation"}}
  @fs.write_file(path_in(source, "standards.json"), manifest)
  @fs.write_file(path_in(source, "guide.md"), version)
  let copy = inspect_standards(@extension.RepositoryPath(source))
  let selection =
    $|{"format":1,"roots":["\{id}"],"sources":[{"id":"\{id}","directory":"shared","sha256":"\{copy.digest.text()}"}]}
  @fs.write_file(path_in(base, "selection.json"), selection)
}

///|
async test "interruption after staging leaves the old lock active and permits retry" {
  let root = @fs.tmpdir(prefix="standards-interrupt")
  defer @fs.rmdir(root, recursive=true)
  let repo = @extension.RepositoryPath(root)
  release_for_update(root, "1.0.0")
  let first = standards(repo, Install(Some(repo)))
  let before = active_lock(root)
  release_for_update(root, "1.0.1")
  let failure = error_text(() => {
    ignore(
      standards_with(repo, Update(repo), () => {
        let during = standards(repo, Check)
        @expect.expect(during.nodes[0].pin.id.text()).to_equal(
          first.nodes[0].pin.id.text(),
        )
        fail("stop before commit")
      }),
    )
  })
  let previous = active_lock(root)
  @expect.expect_all(e => {
    e.expect(failure.contains("stop before commit")).to_be_true()
    e.expect(previous).to_equal(before)
  })
  let after = standards(repo, Update(repo))
  @expect.expect(after.nodes[0].pin.id.text()).to_equal("team/shared@1.0.1")
  let file = path_in(
    root,
    snapshot_dir(after.nodes[0].pin.digest).text() + "/guide.md",
  )
  @fs.write_file(file, "local edit")
  let refused = error_text(() => ignore(standards(repo, Install(None))))
  let edited = @fs.read_file(file).text()
  @expect.expect_all(e => {
    e.expect(refused.contains("snapshot")).to_be_true()
    e.expect(edited).to_equal("local edit")
  })
}

///|
async test "a standards publisher cannot select a linked file" {
  let root = @fs.tmpdir(prefix="standards-links")
  defer @fs.rmdir(root, recursive=true)
  let repo = @extension.RepositoryPath(root)
  release_for_update(root, "1.0.0")
  let file = path_in(root, "shared/guide.md")
  @fs.remove(file)
  if !file_link(path_in(root, "selection.json"), file) {
    // Windows without link permission. The helper reports the skip and owner.
    return
  }
  let error = error_text(() => ignore(standards(repo, Install(Some(repo)))))
  let lock = active_lock(root)
  @expect.expect_all(e => {
    e.expect(error.contains("link")).to_be_true()
    e.expect(lock).to_equal(None)
  })
}
