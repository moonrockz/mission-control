///|
/// Regression tests verifying that ledger Git helpers (`run_git`,
/// `compute_repo_input_digest`, `must_read_blob_from_rev`) resolve `git`
/// strictly from absolute `PATH` directories and fail closed when `PATH`
/// contains only relative or empty entries.
async test "factory git helpers reject relative-only PATH and succeed with isolated git config" {
  let work = @async_fs.tmpdir(prefix="mc-tools-git-path-")
  defer @host.remove_tree(@extension.RepositoryPath(work))
  let repo = "\{work}/repo"
  let hooks_dir = "\{work}/empty-hooks"
  let empty_gitconfig = "\{work}/empty.gitconfig"
  @async_fs.mkdir(repo)
  @async_fs.mkdir(hooks_dir)
  @async_fs.write_file(empty_gitconfig, "", create_mode=CreateOrTruncate)
  // Isolate system and global Git configuration per CODING_STANDARDS.md#6.
  let clean_env = clean_git_environment()
  clean_env["GIT_CONFIG_NOSYSTEM"] = "1"
  clean_env["GIT_ATTR_NOSYSTEM"] = "1"
  clean_env["GIT_CONFIG_GLOBAL"] = empty_gitconfig
  let (init_code, _, init_err) = run_git(["init", "-q", repo], clean_env)
  assert_eq(init_code, 0, msg=init_err)
  // 1. With only relative/empty PATH entries, every ledger Git helper must fail
  //    closed rather than falling back to bare `"git"` (which Windows
  //    CreateProcessW would search in the current working directory).
  let relative_path = if @async.platform is Windows {
    ";.;.\\bin;C:relative;"
  } else {
    ":.:./bin:relative:"
  }
  let relative_env : Map[String, String] = Map([
    ("PATH", relative_path),
    ("GIT_CONFIG_NOSYSTEM", "1"),
    ("GIT_ATTR_NOSYSTEM", "1"),
    ("GIT_CONFIG_GLOBAL", empty_gitconfig),
  ])
  let run_err : String? = try {
    ignore(run_git(["--version"], relative_env))
    None
  } catch {
    err => Some(err.to_string())
  }
  guard run_err is Some(msg) else {
    fail("expected run_git to fail when PATH has no absolute git directory")
  }
  assert_true(msg.contains("git was not found on PATH"))

  let digest_err : String? = try {
    ignore(compute_repo_input_digest(repo, relative_env))
    None
  } catch {
    err => Some(err.to_string())
  }
  guard digest_err is Some(dmsg) else {
    fail(
      "expected compute_repo_input_digest to fail when PATH has no absolute git directory",
    )
  }
  assert_true(dmsg.contains("git was not found on PATH"))

  let blob_err : String? = try {
    ignore(
      must_read_blob_from_rev(
        repo, hooks_dir, "HEAD", "README.md", relative_env,
      ),
    )
    None
  } catch {
    err => Some(err.to_string())
  }
  guard blob_err is Some(bmsg) else {
    fail(
      "expected must_read_blob_from_rev to fail when PATH has no absolute git directory",
    )
  }
  assert_true(bmsg.contains("git was not found on PATH"))

  // 2. With a valid absolute PATH, `resolve_git_bin`, `run_git`, and
  //    `compute_repo_input_digest` execute the resolved absolute binary.
  let resolved = resolve_git_bin(clean_env)
  assert_true(
    resolved.text().contains("/") || resolved.text().contains("\\"),
    msg=resolved.text(),
  )
  let (ver_code, ver_out, _) = run_git(["-C", repo, "--version"], clean_env)
  assert_eq(ver_code, 0)
  assert_true(ver_out.contains("git version"))
  let digest = compute_repo_input_digest(repo, clean_env)
  assert_true(digest.as_string().has_prefix("sha256:"))
  assert_eq(digest.as_string().length(), 71)
}
