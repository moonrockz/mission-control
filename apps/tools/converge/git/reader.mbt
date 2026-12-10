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
/// Runs Git in the repository and gives the exit code, the bytes of the
/// standard output and the text of the standard error. A byte of the standard
/// error that is not UTF-8 becomes U+FFFD, because the text is only for a
/// person.
async fn GitReader::run(
  self : GitReader,
  args : Array[String],
) -> (Int32, Bytes, String) raise ConvergeReadError {
  let (inherit_env, extra_env) = match self.environment {
    Caller => (true, Map([]))
    Exactly(variables) => (false, Map::from_iter(variables.iter()))
  }
  extra_env["GIT_ATTR_NOSYSTEM"] = "1"
  let (code, out, err) = @process.collect_output(
    "git",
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
  args : Array[String],
) -> Bytes raise ConvergeReadError {
  let (code, out, err) = self.run(args)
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
  args : Array[String],
) -> String raise ConvergeReadError {
  output_text(args, self.git_bytes(args))
}

///|
/// The text of the `tasks.md` file of `folder` at `HEAD`, or `None` when
/// `HEAD` has no file there. `cat-file` reads the object of the commit, so no
/// `textconv` driver changes the text, and a folder with the name `tasks.md`
/// has the type `tree` and is not a file.
///
/// A byte of the file that is not UTF-8 becomes U+FFFD. The task markers are
/// ASCII, so this does not change a count.
async fn GitReader::tasks_at_head(
  self : GitReader,
  folder : @converge.ChangeFolder,
) -> String? raise ConvergeReadError {
  let object = "HEAD:\{folder.tasks_file()}"
  let (code, out, _) = self.run(["cat-file", "-t", object])
  guard code == 0 && @utf8.decode_lossy(out).trim() == "blob" else {
    return None
  }
  Some(@utf8.decode_lossy(self.git_bytes(["cat-file", "blob", object])))
}

///|
/// Reads the branch at `HEAD` after its merge base with `base`, and makes its
/// report.
pub async fn GitReader::read_report(
  self : GitReader,
  base : @converge.BaseRef,
) -> @converge.Report raise ConvergeReadError {
  let merge_base_text = self.git(["merge-base", base.text(), "HEAD"])
  let merge_base = @converge.CommitId(merge_base_text.trim().to_owned()) catch {
    BadOutput(text) => raise UnreadableOutput(text)
  }
  let log = self.git(@converge.log_args(merge_base))
  let commits = @converge.parse_log(log) catch {
    BadOutput(text) => raise UnreadableOutput(text)
  }
  let tasks = []
  for folder in @converge.change_folders(commits[:]) {
    if self.tasks_at_head(folder) is Some(text) {
      tasks.push(@converge.TaskCount::of(folder, text))
    }
  }
  @converge.Report(commits[:], tasks)
}
