// A real Git repository in a temporary folder, with the settings of the
// machine turned off, and the derivation of its runs by the server.

///|
/// The time of the first commit of each repository, in seconds.
let first_commit_seconds : Int64 = 1796800000L

///|
priv struct Repository {
  /// The folder of the repository.
  root : @core.FolderPath
  /// The environment of each Git call: no setting of the system or of the
  /// user, and no search for a repository above the folder of the test.
  env : Map[String, String]
  /// The name of the branch of the base.
  mut base_branch : String
  /// The time of the next commit, in seconds.
  mut clock : Int64
  /// The reply of the last `list_runs`.
  mut reply : @app.ProjectRuns?
  /// The time of the last reply, in milliseconds.
  mut elapsed : Int64
  /// The references and the settings before the last `list_runs`.
  mut state_before : String
  /// The merged pull requests of the fake GitHub source. With none, the
  /// source is not used and the pull request state is `Unknown`.
  merged : Array[@core.MergedPullRequest]
}

///|
/// Runs `run` with a new folder that has an empty folder `repo`, and removes
/// the folder after it.
async fn with_repository(run : async (Repository) -> Unit) -> Unit {
  let platform = @server.machine_platform()
  let folder = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-runs-")),
    platform,
  )
  defer @server.remove_tree(folder)
  let root = folder.join_tree(@app.TreePath("repo"))
  @fs.mkdir(root.to_string())
  let config = folder.join_tree(@app.TreePath("gitconfig"))
  @fs.write_file(config.to_string(), "", create_mode=CreateOrTruncate)
  run({
    root,
    env: {
      "GIT_CONFIG_NOSYSTEM": "1",
      "GIT_ATTR_NOSYSTEM": "1",
      "GIT_CONFIG_GLOBAL": config.to_string(),
      "GIT_CEILING_DIRECTORIES": folder.to_string(),
    },
    base_branch: "main",
    clock: first_commit_seconds,
    reply: None,
    elapsed: 0L,
    state_before: "",
    merged: [],
  })
}

///|
/// Runs Git in the repository with the dates of the clock, and gives its
/// standard output.
async fn Repository::git(self : Repository, args : Array[String]) -> String {
  let env = Map([])
  for name, value in self.env {
    env[name] = value
  }
  let date = "@\{self.clock} +0000"
  env["GIT_AUTHOR_DATE"] = date
  env["GIT_COMMITTER_DATE"] = date
  let (code, out, err) = @process.collect_output(
    "git",
    args,
    extra_env=env,
    cwd=self.root.to_string(),
    no_console_window=true,
  )
  guard code == 0 else {
    fail("git \{args.join(" ")} exited with \{code}: \{err.text()}")
  }
  out.text()
}

///|
/// Makes the repository with the isolated settings and one commit on
/// `branch`.
async fn Repository::init(self : Repository, branch : String) -> Unit {
  ignore(
    self.git(["init", "--quiet", "--initial-branch=\{branch}", "--template="]),
  )
  for setting in @core.isolated_git_settings() {
    ignore(self.git(["config", setting.name, setting.value]))
  }
  self.base_branch = branch
  self.commit_lines("README.md", 1)
}

///|
/// Writes a file with `count` new lines after its lines and makes a commit
/// on the current branch.
async fn Repository::commit_lines(
  self : Repository,
  path : String,
  count : Int32,
) -> Unit {
  let file = self.root.join_tree(@app.TreePath(path))
  guard file.parent() is Some(parent) else { fail("no folder for \{path}") }
  @fs.mkdir(parent.to_string(), recursive=true, allow_exist=true)
  let before = @fs.read_file(file.to_string()).text() catch { _ => "" }
  let text = StringBuilder()
  text.write_string(before)
  for i in 0..<count {
    text.write_string("line \{i} of \{path} at \{self.clock}\n")
  }
  @fs.write_file(
    file.to_string(),
    text.to_string(),
    create_mode=CreateOrTruncate,
  )
  ignore(self.git(["add", "--", path]))
  ignore(self.git(["commit", "--quiet", "--message", "Change \{path}"]))
  self.clock += 60L
}

///|
/// Makes `branch` the current branch, from the base when it is new.
async fn Repository::switch_to(self : Repository, branch : String) -> Unit {
  let (code, _, _) = @process.collect_output(
    "git",
    ["rev-parse", "--verify", "--quiet", "refs/heads/\{branch}"],
    extra_env=self.env,
    cwd=self.root.to_string(),
    no_console_window=true,
  )
  if code == 0 {
    ignore(self.git(["switch", "--quiet", branch]))
  } else {
    ignore(
      self.git(["switch", "--quiet", "--create", branch, self.base_branch]),
    )
  }
}

///|
/// The references and the settings of the repository, as text.
async fn Repository::state(self : Repository) -> String {
  let git_folder = self.root.join_tree(@app.TreePath(".git")).to_string()
  guard @fs.exists(git_folder) else { return "" }
  let refs = self.git(["for-each-ref", "--format=%(refname) %(objectname)"])
  let config = @fs.read_file(
    self.root.join_tree(@app.TreePath(".git/config")).to_string(),
  ).text() catch {
    _ => ""
  }
  let head = @fs.read_file(
    self.root.join_tree(@app.TreePath(".git/HEAD")).to_string(),
  ).text() catch {
    _ => ""
  }
  "\{refs}\n\{config}\n\{head}"
}

///|
/// Asks the server for the runs of the repository, as the handler of
/// `list_runs` does, and keeps the reply and its time. The GitHub source is a
/// fake that gives the merged pull requests of the scenario, or no source.
async fn Repository::list_runs(self : Repository) -> Unit {
  self.state_before = self.state()
  let now = @app.UnixMillis::UnixMillis((self.clock + 3600L) * 1000L)
  @async.with_task_group(reads => {
    let machine = @server.RealMachine(reads, tool_env=self.env)
    let start = @async.now()
    let reply = @server.derive_runs(
      machine,
      self.root,
      pull_requests=() => {
        if self.merged.is_empty() {
          Unknown("gh is not used in the acceptance tests")
        } else {
          Known(
            adapter=GhCli,
            open=[],
            merges=ReadOnlyArray::from_array(self.merged),
          )
        }
      },
      now~,
    )
    self.elapsed = @async.now() - start
    self.reply = Some(reply)
  })
}

///|
/// The report of the last reply.
fn Repository::report(self : Repository) -> @app.RunsReport raise {
  match self.reply {
    Some(Available(report)) => report
    Some(Unavailable(reason)) => fail("the runs are unavailable: \{reason}")
    None => fail("the server did not list the runs")
  }
}

///|
/// The run of the last reply with the name.
fn Repository::run_named(self : Repository, name : String) -> @app.Run raise {
  match
    self.report().runs.iter().find_first(run => run.name.to_string() == name) {
    Some(run) => run
    None => fail("the reply has no run \"\{name}\"")
  }
}

///|
/// The parked run of the last reply with the name.
fn Repository::parked_named(
  self : Repository,
  name : String,
) -> @app.ParkedRun raise {
  match
    self.report().parked
    .iter()
    .find_first(run => run.name().to_string() == name) {
    Some(run) => run
    None => fail("the reply has no parked run \"\{name}\"")
  }
}
