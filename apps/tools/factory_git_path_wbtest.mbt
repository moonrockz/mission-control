///|
/// Regression tests verifying that ledger Git helpers (`run_git`,
/// `compute_repo_input_digest`, `must_read_blob_from_rev`) resolve `git`
/// strictly from absolute `PATH` directories and never execute a decoy
/// `git.exe` / `git` planted in the repository or current directory.
async test "factory git helpers reject relative-only PATH and ignore decoy git in repository" {
  let work = @async_fs.tmpdir(prefix="mc-tools-git-path-")
  defer remove_tree(work)
  let repo = "\{work}/repo"
  @async_fs.mkdir(repo)
  let clean_env = clean_git_environment()
  let (init_code, _, init_err) = run_git(["init", "-q", repo], clean_env)
  assert_eq(init_code, 0, msg=init_err)
  let sep = if @async.platform is Windows { "\\" } else { "/" }
  let decoy = if @async.platform is Windows {
    "\{repo}\{sep}git.exe"
  } else {
    "\{repo}\{sep}git"
  }
  if @async.platform is Windows {
    // Plant a non-valid decoy `git.exe` in the repository root.
    @async_fs.write_file(decoy, b"not-a-valid-pe", create_mode=CreateOrTruncate)
  } else {
    @async_fs.write_file(
      decoy,
      "#!/bin/sh\necho hijacked\nexit 1\n",
      create_mode=CreateOrTruncate,
      permission=0o755,
    )
  }
  // 1. With only relative/empty PATH entries, resolving git must fail closed
  //    rather than falling back to bare `"git"` or CWD.
  let relative_path = if @async.platform is Windows {
    ";.;.\\bin;C:relative;"
  } else {
    ":.:./bin:relative:"
  }
  let relative_env : Map[String, String] = Map([("PATH", relative_path)])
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

  // 2. With the real absolute PATH, `compute_repo_input_digest` and `run_git`
  //    must execute the real git from PATH despite the decoy in `repo`.
  let (ver_code, ver_out, _) = run_git(["-C", repo, "--version"], clean_env)
  assert_eq(ver_code, 0)
  assert_true(ver_out.contains("git version"))
  let digest = compute_repo_input_digest(repo, clean_env)
  assert_true(digest.as_string().has_prefix("sha256:"))
  assert_eq(digest.as_string().length(), 71)
}
