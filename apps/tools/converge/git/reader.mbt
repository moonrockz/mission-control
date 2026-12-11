///|
/// The shell of `factory converge`: it starts Git in a repository and gives
/// the text of Git to the pure core in `converge`. It starts no program other
/// than `git`.

///|
/// Git could not read the branch, or gave output that the core cannot read.
#derive(Debug)
pub(all) suberror ConvergeReadError {
  /// Git exited with an error. The text is the error of Git.
  GitFailed(String)
  /// The program `git` did not start. The text is the error of the system.
  GitNotStarted(String)
  /// Git gave output that the core cannot read.
  UnreadableOutput(String)
}

///|
/// The text of the error, for a person.
pub fn ConvergeReadError::message(self : ConvergeReadError) -> String {
  match self {
    GitFailed(text) | UnreadableOutput(text) => text
    GitNotStarted(text) => "git did not start: \{text}"
  }
}

///|
/// The environment of each Git call of a reader.
pub(all) enum GitEnvironment {
  /// The environment of the caller. The command uses this one: a `GIT_DIR`
  /// of the caller names the repository that the caller is in.
  Caller
  /// Only these variables. A test uses this one, so that the variables of the
  /// caller, such as `GIT_DIR` in a Git hook, do not change the repository
  /// that the reader reads.
  Exactly(Map[String, String])
}

///|
/// Reads the convergence facts of the branch of one repository.
pub struct GitReader {
  priv root : @extension.RepositoryPath
  priv environment : GitEnvironment
}

///|
/// A reader of the repository in the folder `root`. The reader adds
/// `GIT_ATTR_NOSYSTEM=1` to `environment`, so the attribute file of the
/// system does not change the line counts.
pub fn GitReader::GitReader(
  root : @extension.RepositoryPath,
  environment~ : GitEnvironment = Caller,
) -> GitReader {
  let environment = match environment {
    Caller => Caller
    // A copy, so a change of the map of the caller does not change the reader.
    Exactly(variables) => Exactly(Map::from_iter(variables.iter()))
  }
  { root, environment, }
}

///|
/// Resolves `git` from absolute `PATH` directories in `env` on `platform`
/// using `is_executable`. On Windows, only `git.exe` is accepted (never `.cmd`
/// or `.bat`, which `moonbitlang/async` cannot spawn directly and which would
/// route arguments through `cmd.exe`). Raises `GitNotStarted` when no absolute
/// entry holds a matching executable.
async fn resolve_git(
  platform : @types.Platform,
  env : Map[String, String],
  is_executable : async (String) -> Bool noraise,
) -> String raise ConvergeReadError {
  let program = @host.ProgramName("git") catch {
    err => raise GitNotStarted(err.message())
  }
  match @host.resolve_executable_with(platform, env, program, is_executable) {
    Some(found) => found.text()
    None => raise GitNotStarted("git was not found on PATH")
  }
}

///|
/// True when `path` resolves (following symlinks) to a regular file that is
/// executable on `platform`.
async fn is_git_executable(
  platform : @types.Platform,
  path : String,
) -> Bool noraise {
  @host.is_executable_file(platform, path)
}

///|
/// Resolves the `git` binary once for this reader's environment.
async fn GitReader::resolve_git_bin(
  self : GitReader,
) -> String raise ConvergeReadError {
  let search_env = match self.environment {
    Caller => @env.get_env_vars()
    Exactly(variables) => variables
  }
  let platform = @async.platform
  resolve_git(platform, search_env, path => is_git_executable(platform, path))
}

///|
/// Runs Git in the repository and gives the exit code, the bytes of the
/// standard output and the text of the standard error. A byte of the standard
/// error that is not UTF-8 becomes U+FFFD, because the text is only for a
/// person.
async fn GitReader::run(
  self : GitReader,
  git_bin : String,
  args : Array[String],
) -> (Int32, Bytes, String) raise ConvergeReadError {
  let (inherit_env, extra_env) = match self.environment {
    Caller => (true, Map([]))
    Exactly(variables) => (false, Map::from_iter(variables.iter()))
  }
  extra_env["GIT_ATTR_NOSYSTEM"] = "1"
  let (code, out, err) = @process.collect_output(
    git_bin,
    args,
    extra_env~,
    inherit_env~,
    cwd=self.root.text(),
    no_console_window=true,
  ) catch {
    error => raise GitNotStarted("\{error}")
  }
  (code, out.binary(), @utf8.decode_lossy(err.binary()))
}

///|
/// Runs Git and gives the bytes of its standard output, or raises the error
/// of Git.
async fn GitReader::git_bytes(
  self : GitReader,
  git_bin : String,
  args : Array[String],
) -> Bytes raise ConvergeReadError {
  let (code, out, err) = self.run(git_bin, args)
  guard code == 0 else {
    let error = err.trim().to_owned()
    raise GitFailed(
      if error.is_empty() {
        "git \{args.join(" ")} failed with exit code \{code}"
      } else {
        error
      },
    )
  }
  out
}

///|
/// The text of the standard output of the Git call with `args`. Output that
/// is not UTF-8 raises `UnreadableOutput`, which names the call.
fn output_text(
  args : Array[String],
  out : Bytes,
) -> String raise ConvergeReadError {
  @utf8.decode(out) catch {
    _ =>
      raise UnreadableOutput("git \{args.join(" ")}: the output is not UTF-8")
  }
}

///|
/// Runs Git and gives the text of its standard output, or raises the error of
/// Git.
async fn GitReader::git(
  self : GitReader,
  git_bin : String,
  args : Array[String],
) -> String raise ConvergeReadError {
  output_text(args, self.git_bytes(git_bin, args))
}

///|
/// The text of the `tasks.md` file of `folder` at `HEAD`, or `None` when
/// `HEAD` has no file there. `cat-file` reads the object of the commit, so no
/// `textconv` driver changes the text, `-c core.precomposeUnicode=false` keeps
/// decomposed UTF-8 folder names as Git recorded them, and a folder with the
/// name `tasks.md` has the type `tree` and is not a file.
///
/// A byte of the file that is not UTF-8 becomes U+FFFD. The task markers are
/// ASCII, so this does not change a count.
async fn GitReader::tasks_at_head(
  self : GitReader,
  git_bin : String,
  folder : @converge.ChangeFolder,
) -> String? raise ConvergeReadError {
  let object = "HEAD:\{folder.tasks_file()}"
  let (code, out, _) = self.run(git_bin, [
    "-c", "core.precomposeUnicode=false", "cat-file", "-t", object,
  ])
  guard code == 0 && @utf8.decode_lossy(out).trim() == "blob" else {
    return None
  }
  Some(
    @utf8.decode_lossy(
      self.git_bytes(git_bin, [
        "-c", "core.precomposeUnicode=false", "cat-file", "blob", object,
      ]),
    ),
  )
}

///|
/// Reads the branch at `HEAD` after its merge base with `base`, and makes its
/// report.
pub async fn GitReader::read_report(
  self : GitReader,
  base : @converge.BaseRef,
) -> @converge.Report raise ConvergeReadError {
  let git_bin = self.resolve_git_bin()
  let merge_base_text = self.git(git_bin, ["merge-base", base.text(), "HEAD"])
  let merge_base = @converge.CommitId(merge_base_text.trim().to_owned()) catch {
    BadOutput(text) => raise UnreadableOutput(text)
  }
  let log = self.git(git_bin, @converge.log_args(merge_base))
  let commits = @converge.parse_log(log) catch {
    BadOutput(text) => raise UnreadableOutput(text)
  }
  let tasks = []
  for folder in @converge.change_folders(commits[:]) {
    if self.tasks_at_head(git_bin, folder) is Some(text) {
      tasks.push(@converge.TaskCount::of(folder, text))
    }
  }
  @converge.Report(commits[:], tasks)
}
