// The Git reader of `factory converge` against real Git, in repositories in
// temporary folders. Each Git call of a fixture, and each call of the reader,
// gets the environment of `fixture_environment`: no local Git variable of the
// caller (such as `GIT_DIR` in a Git hook), no setting of the system or of the
// user, and no search for a repository above the temporary folder.

///|
/// A repository in a temporary folder, on the branch `work`, which starts at
/// the first commit of `main`.
priv struct Fixture {
  /// The temporary folder. It has the repository and the global settings.
  folder : @core.FolderPath
  /// The folder of the repository.
  root : @core.FolderPath
  /// The environment of each Git call.
  env : Map[String, String]
}

///|
/// Sets `name` in `env`, and removes each other key with the same name in a
/// different case on Windows, where names of variables ignore case.
fn set_variable(
  env : Map[String, String],
  name : String,
  value : String,
  platform : @core.Platform,
) -> Unit {
  if platform is Windows {
    let same = env
      .keys()
      .filter(key => key != name && key.to_upper() == name.to_upper())
      .collect()
    for key in same {
      env.remove(key)
    }
  }
  env[name] = value
}

///|
/// The environment of the Git calls of a fixture in `folder`: the environment
/// of the caller without the variables that `git rev-parse --local-env-vars`
/// names (with a match that ignores case on Windows), with the settings of the
/// system and of the user turned off, and with `GIT_CEILING_DIRECTORIES` at
/// `folder`.
async fn fixture_environment(
  folder : @core.FolderPath,
  platform : @core.Platform,
) -> Map[String, String] {
  let inherited = @env.get_env_vars()
  let (code, out, err) = @process.collect_output(
    "git",
    ["rev-parse", "--local-env-vars"],
    inherit_env=false,
    extra_env=inherited,
    no_console_window=true,
  )
  guard code == 0 else {
    fail("git rev-parse --local-env-vars exited with \{code}: \{err.text()}")
  }
  let local_names = out
    .text()
    .split("\n")
    .map(name => name.trim().to_owned())
    .filter(name => !name.is_empty())
    .map(name => if platform is Windows { name.to_upper() } else { name })
    .collect()
  @expect.expect(local_names.contains("GIT_DIR")).to_equal(true)
  let env = Map([])
  for name, value in inherited {
    let probe = if platform is Windows { name.to_upper() } else { name }
    if !local_names.contains(probe) {
      env[name] = value
    }
  }
  let config = folder.join_tree(@app.TreePath("gitconfig"))
  @fs.write_file(config.to_string(), "", create_mode=CreateOrTruncate)
  set_variable(env, "GIT_CONFIG_NOSYSTEM", "1", platform)
  set_variable(env, "GIT_ATTR_NOSYSTEM", "1", platform)
  set_variable(env, "GIT_CONFIG_GLOBAL", config.to_string(), platform)
  set_variable(env, "GIT_CEILING_DIRECTORIES", folder.to_string(), platform)
  env
}

///|
/// Runs Git in the repository with the environment of the fixture, and gives
/// its standard output.
async fn Fixture::git(self : Fixture, args : Array[String]) -> String {
  let (code, out, err) = @process.collect_output(
    "git",
    args,
    inherit_env=false,
    extra_env=self.env,
    cwd=self.root.to_string(),
    no_console_window=true,
  )
  guard code == 0 else {
    fail("git \{args.join(" ")} exited with \{code}: \{err.text()}")
  }
  out.text()
}

///|
/// Writes a file with the bytes `content` and makes a commit of that file
/// only.
async fn Fixture::commit_bytes(
  self : Fixture,
  path : String,
  content : Bytes,
) -> Unit {
  let file = self.root.join_tree(@app.TreePath(path))
  guard file.parent() is Some(parent) else { fail("no folder for \{path}") }
  @fs.mkdir(parent.to_string(), recursive=true, allow_exist=true)
  @fs.write_file(file.to_string(), content, create_mode=CreateOrTruncate)
  ignore(self.git(["add", "--", path]))
  ignore(self.git(["commit", "--quiet", "--message", path]))
}

///|
/// Writes a file and makes a commit of that file only.
async fn Fixture::commit(self : Fixture, path : String, text : String) -> Unit {
  self.commit_bytes(path, @utf8.encode(text))
}

///|
/// A reader of the repository with the environment of the fixture.
fn Fixture::reader(self : Fixture) -> @converge_git.GitReader raise {
  @converge_git.GitReader(
    @extension.RepositoryPath(self.root.to_string()),
    environment=Exactly(self.env),
  )
}

///|
/// The report of the branch `work` after its merge base with `base`.
async fn Fixture::report(self : Fixture, base : String) -> @converge.Report {
  self.reader().read_report(@converge.BaseRef(base))
}

///|
/// The error of the reader for the base `base`, or `None` when it reads the
/// branch.
async fn Fixture::read_error(
  self : Fixture,
  base : String,
) -> @converge_git.ConvergeReadError? {
  let reader = self.reader()
  let base = @converge.BaseRef(base)
  try {
    reader.read_report(base) |> ignore
    None
  } catch {
    error => Some(error)
  }
}

///|
/// Runs `run` with a new repository that has one commit on `main` and the
/// branch `work` at the same commit, checked out. The function removes the
/// temporary folder after the run.
async fn with_repository(run : async (Fixture) -> Unit) -> Unit {
  let platform = @server.machine_platform()
  let folder = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-converge-")),
    platform,
  )
  defer @server.remove_tree(folder)
  let root = folder.join_tree(@app.TreePath("repo"))
  @fs.mkdir(root.to_string())
  let fixture = { folder, root, env: fixture_environment(folder, platform), }
  ignore(
    fixture.git(["init", "--quiet", "--initial-branch=main", "--template="]),
  )
  for setting in @core.isolated_git_settings() {
    ignore(fixture.git(["config", setting.name, setting.value]))
  }
  fixture.commit("apps/main.mbt", "one\n")
  ignore(fixture.git(["switch", "--quiet", "--create", "work"]))
  run(fixture)
}

///|
/// `count` lines of text.
fn lines(count : Int32) -> String {
  let text = StringBuilder()
  for i in 0..<count {
    text.write_string("line \{i}\n")
  }
  text.to_string()
}

///|
async test "a merge from the base adds no commit of the base" {
  with_repository(fixture => {
    fixture.commit("openspec/changes/a/proposal.md", "one\ntwo\n")
    ignore(fixture.git(["switch", "--quiet", "main"]))
    fixture.commit("apps/other.mbt", "a\nb\nc\n")
    ignore(fixture.git(["switch", "--quiet", "work"]))
    ignore(fixture.git(["merge", "--quiet", "--no-ff", "--no-edit", "main"]))
    fixture.commit("openspec/changes/a/tasks.md", "- [x] 1.1 A\n- [ ] 1.2 B\n")
    @expect.expect(fixture.report("main").render()).to_equal(
      (
        #|commits: 2
        #|requirement lines: 4
        #|delivery lines: 0
        #|commits after the last delivery commit: 2
        #|requirement lines after the last delivery commit: 4
        #|tasks of a: 1 ticked, 1 open
      ),
    )
  })
}

///|
async test "a moved file and a binary file are delivery" {
  with_repository(fixture => {
    fixture.commit("openspec/changes/a/proposal.md", "one\n")
    ignore(fixture.git(["mv", "apps/main.mbt", "apps/moved.mbt"]))
    ignore(fixture.git(["commit", "--quiet", "--message", "move"]))
    let moved = fixture.report("main")
    fixture.commit("openspec/changes/a/design.md", "two\n")
    fixture.commit("apps/icon.png", "\u{0}\u{1}\u{2}")
    let binary = fixture.report("main")
    @expect.expect_all(s => {
      s.expect(moved.commits_since_delivery, label=moved.render()).to_equal(0)
      s.expect(binary.commits_since_delivery, label=binary.render()).to_equal(0)
      s.expect(binary.commits, label=binary.render()).to_equal(4)
    })
  })
}

///|
async test "a branch at its base has no commits" {
  with_repository(fixture => {
    @expect.expect(fixture.report("main").render()).to_equal(
      (
        #|commits: 0
        #|requirement lines: 0
        #|delivery lines: 0
        #|commits after the last delivery commit: 0
        #|requirement lines after the last delivery commit: 0
      ),
    )
  })
}

///|
async test "Git errors give the error of Git" {
  with_repository(fixture => {
    let unknown = fixture.read_error("no-such-branch")
    ignore(fixture.git(["switch", "--quiet", "--orphan", "other"]))
    fixture.commit("apps/other.mbt", "other\n")
    let unrelated = fixture.read_error("main")
    @expect.expect_all(s => {
      s
      .expect(
        unknown is Some(GitFailed(text)) && text.contains("no-such-branch"),
        label=unknown.map(error => error.message()).unwrap_or(""),
      )
      .to_equal(true)
      s
      .expect(
        unrelated is Some(GitFailed(text)) && text.contains("merge-base"),
        label=unrelated.map(error => error.message()).unwrap_or(""),
      )
      .to_equal(true)
    })
  })
}

///|
async test "the settings of Git do not change the report" {
  with_repository(fixture => {
    fixture.commit("openspec/changes/a/specs/\u{e9}/spec.md", lines(900))
    ignore(fixture.git(["mv", "apps/main.mbt", "apps/moved.mbt"]))
    ignore(fixture.git(["commit", "--quiet", "--message", "move"]))
    fixture.commit("openspec/changes/a/tasks.md", "- [x] 1.1 A\n")
    let before = fixture.report("main").render()
    for
      setting in [
        ("core.quotePath", "false"),
        ("color.ui", "always"),
        ("diff.renames", "copies"),
        ("log.showSignature", "true"),
      ] {
      ignore(fixture.git(["config", setting.0, setting.1]))
    }
    let after = fixture.report("main").render()
    @expect.expect_all(s => {
      s
      .expect(before)
      .to_equal(
        (
          #|commits: 3
          #|requirement lines: 901
          #|delivery lines: 1
          #|commits after the last delivery commit: 1
          #|requirement lines after the last delivery commit: 1
          #|tasks of a: 1 ticked, 0 open
        ),
      )
      s.expect(after).to_equal(before)
    })
  })
}

///|
async test "a submodule change is delivery when the settings ignore submodules" {
  with_repository(fixture => {
    let first = fixture.git(["rev-parse", "HEAD"]).trim().to_owned()
    ignore(
      fixture.git([
        "update-index",
        "--add",
        "--cacheinfo",
        "160000,\{first},vendor/sub",
      ]),
    )
    ignore(fixture.git(["commit", "--quiet", "--message", "add submodule"]))
    ignore(fixture.git(["tag", "start"]))
    fixture.commit("openspec/changes/a/proposal.md", lines(900))
    let second = fixture.git(["rev-parse", "HEAD"]).trim().to_owned()
    ignore(
      fixture.git(["update-index", "--cacheinfo", "160000,\{second},vendor/sub"]),
    )
    ignore(fixture.git(["commit", "--quiet", "--message", "move submodule"]))
    ignore(fixture.git(["config", "diff.ignoreSubmodules", "all"]))
    let report = fixture.report("start")
    @expect.expect_all(s => {
      s.expect(report.commits, label=report.render()).to_equal(2)
      s.expect(report.commits_since_delivery, label=report.render()).to_equal(0)
    })
  })
}

///|
async test "the attribute file of the user does not make a requirement binary" {
  with_repository(fixture => {
    let attributes = fixture.folder.join_tree(@app.TreePath("attributes"))
    @fs.write_file(
      attributes.to_string(),
      "*.md binary\n",
      create_mode=CreateOrTruncate,
    )
    ignore(
      fixture.git([
        "config",
        "--global",
        "core.attributesFile",
        attributes.to_string(),
      ]),
    )
    // The global setting is in effect for Git in the repository.
    @expect.expect(
      fixture.git(["config", "core.attributesFile"]).trim().to_owned(),
    ).to_equal(attributes.to_string())
    fixture.commit("openspec/changes/add-widget/proposal.md", lines(3))
    let report = fixture.report("main")
    @expect.expect(report.requirement_lines, label=report.render()).to_equal(3)
  })
}

///|
async test "a folder with the name tasks.md has no task count" {
  with_repository(fixture => {
    fixture.commit(
      "openspec/changes/add-widget/tasks.md/notes.md", "- [x] 1.1 A\n- [ ] 1.2 B\n",
    )
    let report = fixture.report("main")
    @expect.expect_all(s => {
      s.expect(report.requirement_lines, label=report.render()).to_equal(2)
      s.expect(report.tasks.length(), label=report.render()).to_equal(0)
    })
  })
}

///|
/// The text of `git status --porcelain --ignored` and of the branches of the
/// repository.
async fn Fixture::state(self : Fixture) -> String {
  self.git(["status", "--porcelain", "--ignored"]) +
  self.git(["branch", "--list", "--all", "--format=%(refname)"])
}

///|
async test "the reader reads a repository without a ledger and creates none" {
  with_repository(fixture => {
    fixture.commit("openspec/changes/add-widget/proposal.md", lines(3))
    let before = fixture.state()
    let report = fixture.report("main")
    let after = fixture.state()
    let ledger = fixture.root.join_tree(@app.TreePath(".dev/factory"))
    let ledger_exists = @fs.exists(ledger.to_string())
    @expect.expect_all(s => {
      s.expect(report.requirement_lines, label=report.render()).to_equal(3)
      s.expect(ledger_exists).to_equal(false)
      s.expect(after.contains("factory-ledger"), label=after).to_equal(false)
      s.expect(after).to_equal(before)
    })
  })
}

///|
/// Runs `run` with a repository whose branch `work` has one requirement commit
/// of 3 lines, and with a `.config` that `prepare` makes and does not commit.
async fn with_ledger_settings(
  prepare : async (Fixture) -> Unit,
  run : async (Fixture) -> Unit,
) -> Unit {
  with_repository(fixture => {
    fixture.commit("openspec/changes/add-widget/proposal.md", lines(3))
    prepare(fixture)
    run(fixture)
  })
}

///|
async test "the reader ignores a .config that is a link" {
  // A `.config` that is a link stops each ledger command. On Windows the link
  // is a junction. `@server.remove_tree` removes it with the temporary folder,
  // and does not go into it.
  with_ledger_settings(
    fixture => {
      let elsewhere = fixture.folder.join_tree(@app.TreePath("elsewhere"))
      @fs.mkdir(elsewhere.to_string())
      @fs.symlink(
        target=elsewhere.to_string(),
        fixture.root.join_tree(@app.TreePath(".config")).to_string(),
      )
    },
    fixture => {
      let report = fixture.report("main")
      @expect.expect(report.requirement_lines, label=report.render()).to_equal(
        3,
      )
    },
  )
}

///|
async test "the reader ignores a factory-owners.json that is not valid" {
  with_ledger_settings(
    fixture => {
      let config = fixture.root.join_tree(@app.TreePath(".config"))
      @fs.mkdir(config.to_string())
      @fs.write_file(
        config.join_tree(@app.TreePath("factory-owners.json")).to_string(),
        "{ not json",
        create_mode=CreateOrTruncate,
      )
    },
    fixture => {
      let report = fixture.report("main")
      @expect.expect(report.requirement_lines, label=report.render()).to_equal(
        3,
      )
    },
  )
}

///|
async test "a report over a budget names the budget" {
  with_repository(fixture => {
    fixture.commit("openspec/changes/add-widget/proposal.md", lines(3))
    let options = @converge.Options::parse(
      ["--base", "main", "--max-lines", "2"][:],
    )
    let exceeded = fixture.report("main").exceeded(options)
    @expect.expect(exceeded.map(budget => budget.describe())).to_equal([
      "line budget exceeded: 3 requirement lines after the last delivery commit, budget 2",
    ])
  })
}

///|
async test "a tasks.md with a byte that is not UTF-8 has its task count" {
  with_repository(fixture => {
    fixture.commit_bytes(
      "openspec/changes/a/tasks.md", b"- [x] 1.1 A\n- [ ] 1.2 B \xff\xfe\n- [ ] 1.3 C\n",
    )
    @expect.expect(fixture.report("main").render()).to_equal(
      (
        #|commits: 1
        #|requirement lines: 3
        #|delivery lines: 0
        #|commits after the last delivery commit: 1
        #|requirement lines after the last delivery commit: 3
        #|tasks of a: 1 ticked, 2 open
      ),
    )
  })
}

///|
async test "a change with a name that is not ASCII has its task count" {
  with_repository(fixture => {
    fixture.commit(
      "openspec/changes/a\u{f1}adir/tasks.md", "- [x] 1.1 A\n- [ ] 1.2 B\n",
    )
    let report = fixture.report("main")
    @expect.expect_all(s => {
      s
      .expect(report.render())
      .to_equal(
        (
          #|commits: 1
          #|requirement lines: 2
          #|delivery lines: 0
          #|commits after the last delivery commit: 1
          #|requirement lines after the last delivery commit: 2
          #|tasks of añadir: 1 ticked, 1 open
        ),
      )
      s
      .expect(report.tasks.iter().map(task => task.change()).collect())
      .to_equal(["a\u{f1}adir"])
    })
  })
}

///|
async test "a non-UTF-8 filename in a non-ASCII change folder still reports its existing tasks.md" {
  with_repository(fixture => {
    fixture.commit(
      "openspec/changes/a\u{f1}adir/tasks.md", "- [x] 1.1 A\n- [ ] 1.2 B\n",
    )
    ignore(fixture.git(["branch", "-f", "main", "HEAD"]))
    let stream_file = fixture.folder.join_tree(@app.TreePath("import.fi"))
    let stream =
      #|commit refs/heads/work
      #|committer Test <test@example.com> 1700000000 +0000
      #|data 8
      #|raw path
      #|from refs/heads/work^0
      #|M 100644 inline "openspec/changes/a\303\261adir/specs/\377.md"
      #|data 6
      #|hello
      #|
    @fs.write_file(
      stream_file.to_string(),
      stream,
      create_mode=CreateOrTruncate,
    )
    let stdin = @process.redirect_from_file(stream_file.to_string())
    let (code, _, err) = @process.collect_output(
      "git",
      ["fast-import", "--quiet"],
      inherit_env=false,
      extra_env=fixture.env,
      stdin~,
      cwd=fixture.root.to_string(),
      no_console_window=true,
    )
    guard code == 0 else {
      fail("git fast-import exited with \{code}: \{err.text()}")
    }
    let report = fixture.report("main")
    @expect.expect_all(s => {
      s
      .expect(report.render())
      .to_equal(
        (
          #|commits: 1
          #|requirement lines: 1
          #|delivery lines: 0
          #|commits after the last delivery commit: 1
          #|requirement lines after the last delivery commit: 1
          #|tasks of añadir: 1 ticked, 1 open
        ),
      )
      s
      .expect(report.tasks.iter().map(task => task.change()).collect())
      .to_equal(["a\u{f1}adir"])
    })
  })
}

///|
async test "diff.algorithm in repository or global config does not change line counts" {
  with_repository(fixture => {
    fixture.commit("openspec/changes/a/proposal.md", "d\nd\nd\na\nb\nd\n")
    ignore(fixture.git(["tag", "start"]))
    fixture.commit(
      "openspec/changes/a/proposal.md", "e\nc\nb\nd\ne\nc\nd\nc\nd\n",
    )
    let baseline = fixture.report("start")
    ignore(fixture.git(["config", "diff.algorithm", "histogram"]))
    let repo_histogram = fixture.report("start")
    ignore(fixture.git(["config", "diff.algorithm", "patience"]))
    let repo_patience = fixture.report("start")
    ignore(fixture.git(["config", "--unset", "diff.algorithm"]))
    ignore(fixture.git(["config", "--global", "diff.algorithm", "histogram"]))
    let global_histogram = fixture.report("start")
    @expect.expect_all(s => {
      s.expect(baseline.requirement_lines, label=baseline.render()).to_equal(6)
      s
      .expect(repo_histogram.requirement_lines, label=repo_histogram.render())
      .to_equal(baseline.requirement_lines)
      s
      .expect(repo_patience.requirement_lines, label=repo_patience.render())
      .to_equal(baseline.requirement_lines)
      s
      .expect(
        global_histogram.requirement_lines,
        label=global_histogram.render(),
      )
      .to_equal(baseline.requirement_lines)
    })
  })
}

///|
async test "core.bigFileThreshold in global or repository config does not mark a requirement file binary" {
  with_repository(fixture => {
    ignore(fixture.git(["config", "--global", "core.bigFileThreshold", "10"]))
    ignore(fixture.git(["config", "core.bigFileThreshold", "10"]))
    fixture.commit("openspec/changes/a/proposal.md", lines(3))
    let report = fixture.report("main")
    @expect.expect(report.requirement_lines, label=report.render()).to_equal(3)
  })
}

///|
// Note: `core.precomposeUnicode` only affects Git on macOS (it is a no-op on Linux).
async test "core.precomposeUnicode=true still reports tasks.md in a decomposed UTF-8 change folder" {
  with_repository(fixture => {
    ignore(fixture.git(["config", "core.precomposeUnicode", "true"]))
    let stream_file = fixture.folder.join_tree(@app.TreePath("import-nfd.fi"))
    let stream =
      #|commit refs/heads/work
      #|committer Test <test@example.com> 1700000000 +0000
      #|data 8
      #|nfd path
      #|from refs/heads/work^0
      #|M 100644 inline "openspec/changes/cafe\314\201/tasks.md"
      #|data 24
      #|- [x] 1.1 A
      #|- [ ] 1.2 B
      #|
    @fs.write_file(
      stream_file.to_string(),
      stream,
      create_mode=CreateOrTruncate,
    )
    let stdin = @process.redirect_from_file(stream_file.to_string())
    let (code, _, err) = @process.collect_output(
      "git",
      ["fast-import", "--quiet"],
      inherit_env=false,
      extra_env=fixture.env,
      stdin~,
      cwd=fixture.root.to_string(),
      no_console_window=true,
    )
    guard code == 0 else {
      fail("git fast-import exited with \{code}: \{err.text()}")
    }
    let report = fixture.report("main")
    @expect.expect_all(s => {
      s.expect(report.requirement_lines, label=report.render()).to_equal(2)
      s.expect(report.tasks.length(), label=report.render()).to_equal(1)
      s
      .expect(report.tasks.iter().map(task => task.change()).collect())
      .to_equal(["cafe\u{301}"])
      s
      .expect(
        report.tasks.iter().map(task => (task.ticked, task.open)).collect(),
      )
      .to_equal([(1, 1)])
    })
  })
}
