///|
fn run_lifecycle_fake(
  inquiry : @core.Inquiry[@core.LifecycleOutcome],
  handler : (@core.ToolCall) -> @core.ToolAnswer,
) -> @core.LifecycleOutcome {
  let mut cur = inquiry
  while true {
    match cur {
      Done(v) => return v
      Run(call, resume_fn) => cur = resume_fn(handler(call))
      Look(_, resume_fn) => cur = resume_fn(Folder)
      Names(_, resume_fn) => cur = resume_fn(Entries([]))
      ReadFile(_, resume_fn) | ReadFileUpTo(_, _, resume_fn) =>
        cur = resume_fn(Missing)
      RealPath(p, resume_fn) => cur = resume_fn(Resolved(p))
    }
  } nobreak {
    abort("unreachable")
  }
}

///|
test "git_reset_worktree refuses dirty tree without hard flag and resets with hard flag" {
  let root = @core.FolderPath("/repo/wt-1", Linux)
  let dirty_refused = run_lifecycle_fake(
    @core.git_reset_worktree(root, hard=false),
    call => {
      if call.args.contains("status") {
        Exited(code=0, stdout=" M README.md\n", stderr="")
      } else {
        Exited(code=0, stdout="", stderr="")
      }
    },
  )
  assert_true(dirty_refused is Refused(_))

  let mut saw_reset = false
  let hard_ok = run_lifecycle_fake(
    @core.git_reset_worktree(root, target=Some("HEAD~1"), hard=true),
    call => {
      if call.args.contains("reset") && call.args.contains("HEAD~1") {
        saw_reset = true
      }
      Exited(code=0, stdout="", stderr="")
    },
  )
  assert_true(saw_reset)
  assert_true(hard_ok is Succeeded(_))
}

///|
test "git_create_worktree and git_rename_worktree reject invalid branch names" {
  let store = @core.FolderPath("/repo/.git", Linux)
  let bad_create = run_lifecycle_fake(
    @core.git_create_worktree(store, "/repo-wt", "--evil"),
    _ => Exited(code=0, stdout="", stderr=""),
  )
  assert_true(bad_create is Refused(_))

  let bad_rename = run_lifecycle_fake(
    @core.git_rename_worktree(store, "bad..branch"),
    _ => Exited(code=0, stdout="", stderr=""),
  )
  assert_true(bad_rename is Refused(_))
}

///|
test "git_create_worktree rejects option injection in path, start_point, and ref chars" {
  let store = @core.FolderPath("/repo/.git", Linux)
  let bad_path = run_lifecycle_fake(
    @core.git_create_worktree(store, "--detach", "feat/ok"),
    _ => Exited(code=0, stdout="", stderr=""),
  )
  assert_true(bad_path is Refused(_))

  let bad_start = run_lifecycle_fake(
    @core.git_create_worktree(
      store,
      "/repo-wt",
      "feat/ok",
      start_point=Some("--force"),
    ),
    _ => Exited(code=0, stdout="", stderr=""),
  )
  assert_true(bad_start is Refused(_))

  let bad_ref = run_lifecycle_fake(
    @core.git_create_worktree(store, "/repo-wt", "feat@{1}"),
    _ => Exited(code=0, stdout="", stderr=""),
  )
  assert_true(bad_ref is Refused(_))
}
