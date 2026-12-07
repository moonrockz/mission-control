///|
async fn Workspace::git(self : Workspace, args : Array[String]) -> String {
  let (code, out, err) = @process.collect_output(
    "git",
    args,
    cwd=self.root.to_string(),
    extra_env={
      "GIT_CONFIG_NOSYSTEM": "1",
      "GIT_CONFIG_GLOBAL": self.at(@app.TreePath("missing-git-config")),
      "GIT_ATTR_NOSYSTEM": "1",
    },
    no_console_window=true,
  )
  assert_eq(code, 0, msg="git \{args.join(" ")}: \{err.text()}")
  out.text()
}

///|
fn configure_git_steps(world : CommentsWorld, setup : @moonspec.Setup) -> Unit {
  setup.given0("the workspace is a Git repository", () => {
    world.step(workspace => {
      workspace.git(["init", "--quiet", "--initial-branch=main", "--template="])
      |> ignore
      for setting in @core.isolated_git_settings() {
        workspace.git(["config", setting.name, setting.value]) |> ignore
      }
    })
  })
  setup.given1("its Git user.email is {string}", (email : String) => {
    world.step(workspace => {
      workspace.git(["config", "user.email", email]) |> ignore
    })
  })
  setup.given0("core.autocrlf is true", () => {
    world.step(workspace => {
      workspace.git(["config", "core.autocrlf", "true"]) |> ignore
    })
  })
  setup.given1(
    "the proposal and its document comment {string} are committed on main",
    (body : String) => {
      world.step(workspace => {
        workspace.document_comment(body)
        workspace.git([
          "add",
          "--",
          workspace.proposal().to_string(),
          ".mission-control",
        ])
        |> ignore
        workspace.git(["commit", "-m", "Add the proposal and its first comment"])
        |> ignore
      })
    },
  )
  setup.when2("branch {string} adds the comment {string}", (
    branch : String,
    body : String,
  ) => {
    world.step(workspace => {
      workspace.git(["switch", "-c", branch, "main"]) |> ignore
      workspace.document_comment(body)
      workspace.git(["add", "--", comments_log]) |> ignore
      workspace.git(["commit", "-m", "Add a review comment"]) |> ignore
    })
  })
  setup.when2("Git merges {string} into {string}", (
    from : String,
    into : String,
  ) => {
    world.step(workspace => {
      workspace.git(["switch", into]) |> ignore
      workspace.git(["merge", "--no-edit", from]) |> ignore
    })
  })
  setup.then0("Git has a merge commit and no unmerged paths", () => {
    world.step(workspace => {
      let parents = workspace.git(["show", "-s", "--format=%P", "HEAD"])
      let unmerged = workspace.git(["ls-files", "--unmerged"])
      @expect.expect_all(s => {
        s.expect(parents.trim().split(" ").count()).to_equal(2)
        s.expect(unmerged).to_equal("")
      })
    })
  })
  setup.then0("a fresh checkout of the comment log has only LF line endings", () => {
    world.step(workspace => {
      let path = workspace.at(@app.TreePath(comments_log))
      @fs.remove(path)
      workspace.git(["checkout", "HEAD", "--", comments_log]) |> ignore
      let log = @fs.read_file(path).text()
      @expect.expect_all(s => {
        s.expect(log.contains("\r")).to_equal(false)
        s.expect(log.has_suffix("\n")).to_equal(true)
        s.expect(log.iter().filter(char => char == '\n').count()).to_equal(3)
      })
    })
  })
  setup.then3("the server folds {string}, {string}, and {string}", (
    base : String,
    first : String,
    second : String,
  ) => {
    world.step(workspace => {
      let bodies = workspace
        .listed()
        .threads()
        .iter()
        .map(thread => thread.root.text)
        .collect()
      @expect.expect_all(s => {
        s.expect(bodies.length()).to_equal(3)
        s.expect(bodies.contains(base)).to_equal(true)
        s.expect(bodies.contains(first)).to_equal(true)
        s.expect(bodies.contains(second)).to_equal(true)
      })
    })
  })
}
