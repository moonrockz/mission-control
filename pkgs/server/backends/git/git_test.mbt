///|
fn[T] run_inquiry(
  inquiry : @core.Inquiry[T],
  on_run : (@core.ToolCall) -> @core.ToolAnswer,
  on_look : (@core.FolderPath) -> @core.Looked,
) -> T {
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      Run(call, next) => step = next(on_run(call))
      Look(path, next) => step = next(on_look(path))
      Names(_, next) => step = next(Missing)
      ReadFile(_, next) | ReadFileUpTo(_, _, next) => step = next(Missing)
      RealPath(path, next) => step = next(Resolved(path))
    }
  }
  panic()
}

///|
let sha1 : String = "1111111111111111111111111111111111111111"

///|
let zero_sha1 : String = "0000000000000000000000000000000000000000"

///|
test "parse_worktree_list parses normal, detached, unborn, prunable and skips bare stanzas" {
  let raw = [
      "worktree /code/payments.git",
      "bare",
      "",
      "worktree /code/payments",
      "HEAD \{sha1}",
      "branch refs/heads/main",
      "",
      "worktree /worktrees/payments-billing",
      "HEAD \{sha1}",
      "detached",
      "locked reason here",
      "",
      "worktree /worktrees/payments-new",
      "HEAD \{zero_sha1}",
      "branch refs/heads/feat/v2",
      "prunable gitdir file points to non-existent location",
      "",
    ].join("\u{0}") +
    "\u{0}"
  let parsed = @git.parse_worktree_list(raw, Linux)
  assert_eq(parsed.length(), 3)
  assert_eq(parsed[0].root.to_string(), "/code/payments")
  assert_eq(
    parsed[0].position,
    @app.Position::OnLine(
      line=@app.LineName::LineName("main"),
      revision=@app.RevisionId::RevisionId(sha1),
    ),
  )
  assert_eq(parsed[1].root.to_string(), "/worktrees/payments-billing")
  assert_eq(
    parsed[1].position,
    @app.Position::Detached(revision=@app.RevisionId::RevisionId(sha1)),
  )
  assert_true(parsed[1].locked)
  assert_eq(parsed[2].root.to_string(), "/worktrees/payments-new")
  assert_eq(
    parsed[2].position,
    @app.Position::Unborn(line=@app.LineName::LineName("feat/v2")),
  )
  assert_true(parsed[2].prunable)
}

///|
test "GitBackend locates checkout subfolders, bare repos, and submodules" {
  let backends = @core.Backends::Backends([@git.GitBackend::GitBackend()])
  // Subfolder inside checkout resolves to enclosing checkout root & store.
  let sub = @core.ValidatedFolder::of_path(
    @core.FolderPath::FolderPath("/code/payments/services/api", Linux),
  )
  let located_sub = run_inquiry(
    backends.locate(sub),
    call => {
      if call.args.contains("--is-bare-repository") {
        Exited(code=0, stdout="/code/payments/.git\nfalse\n", stderr="")
      } else {
        Exited(code=0, stdout="/code/payments\n", stderr="")
      }
    },
    _ => Folder,
  )
  assert_eq(
    located_sub,
    Checkout(
      backend=@app.BackendId::git(),
      store=@core.FolderPath::FolderPath("/code/payments/.git", Linux),
      root=@core.FolderPath::FolderPath("/code/payments", Linux),
    ),
  )
  // Bare repository resolves to BareStore without calling --show-toplevel.
  let bare = @core.ValidatedFolder::of_path(
    @core.FolderPath::FolderPath("/code/archive.git", Linux),
  )
  let mut saw_toplevel = false
  let located_bare = run_inquiry(
    backends.locate(bare),
    call => {
      if call.args.contains("--show-toplevel") {
        saw_toplevel = true
      }
      Exited(code=0, stdout="/code/archive.git\ntrue\n", stderr="")
    },
    _ => Folder,
  )
  assert_false(saw_toplevel)
  assert_eq(
    located_bare,
    BareStore(
      backend=@app.BackendId::git(),
      store=@core.FolderPath::FolderPath("/code/archive.git", Linux),
    ),
  )
  // Submodule resolves to its own store under .git/modules/...
  let submod = @core.ValidatedFolder::of_path(
    @core.FolderPath::FolderPath("/code/payments/vendor/shared-lib", Linux),
  )
  let located_submod = run_inquiry(
    backends.locate(submod),
    call => {
      if call.args.contains("--is-bare-repository") {
        Exited(
          code=0,
          stdout="/code/payments/.git/modules/vendor/shared-lib\nfalse\n",
          stderr="",
        )
      } else {
        Exited(code=0, stdout="/code/payments/vendor/shared-lib\n", stderr="")
      }
    },
    _ => Folder,
  )
  assert_eq(
    located_submod,
    Checkout(
      backend=@app.BackendId::git(),
      store=@core.FolderPath::FolderPath(
        "/code/payments/.git/modules/vendor/shared-lib",
        Linux,
      ),
      root=@core.FolderPath::FolderPath(
        "/code/payments/vendor/shared-lib",
        Linux,
      ),
    ),
  )
}

///|
test "parse_git_remote_caption extracts owner/repo from SSH and HTTPS remotes" {
  assert_eq(
    @git.parse_git_remote_caption(
      "git@github.com:moonrockz/mission-control.git",
    ),
    Some(@app.ProjectCaption::ProjectCaption("moonrockz/mission-control")),
  )
  assert_eq(
    @git.parse_git_remote_caption(
      "https://user:token@github.com/acme/payments.git\n",
    ),
    Some(@app.ProjectCaption::ProjectCaption("acme/payments")),
  )
  assert_eq(
    @git.parse_git_remote_caption("ssh://git@gitlab.com/org/sub/repo.git"),
    Some(@app.ProjectCaption::ProjectCaption("sub/repo")),
  )
  assert_eq(@git.parse_git_remote_caption("   "), None)
}
