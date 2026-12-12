// The port for GitHub and its first adapter, `GhCliSource` (design GH-1,
// RUN-3, ACC-1). The rules of the pull requests of a run work on the values of
// the port, not on the output of a tool.

///|
/// A rule of the login of a GitHub account.
#derive(Eq, Debug)
pub(all) enum GitHubLoginRule {
  /// The text is empty.
  Empty
  /// The text has more than 39 characters.
  TooLong
  /// The text has a character that is not an ASCII letter, a digit or `-`.
  Character
}

///|
/// Raised when a text is not the login of a GitHub account.
#derive(Eq, Debug)
pub(all) suberror GitHubLoginError {
  /// The text, and the first rule that it breaks.
  InvalidGitHubLogin(text~ : String, rule~ : GitHubLoginRule)
}

///|
/// The login of a GitHub account, such as `octocat`.
#derive(Eq, Debug)
struct GitHubLogin {
  text : String
}

///|
/// Parses the login of a GitHub account: 1 to 39 ASCII letters, digits and
/// `-`.
pub fn GitHubLogin::GitHubLogin(
  text : String,
) -> GitHubLogin raise GitHubLoginError {
  guard !text.is_empty() else { raise InvalidGitHubLogin(text~, rule=Empty) }
  guard text.length() <= 39 else {
    raise InvalidGitHubLogin(text~, rule=TooLong)
  }
  guard text.iter().all(c => c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-')) else {
    raise InvalidGitHubLogin(text~, rule=Character)
  }
  { text, }
}

///|
/// The text of the login.
pub fn GitHubLogin::to_string(self : GitHubLogin) -> String {
  self.text
}

///|
pub impl Show for GitHubLogin with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Why a GitHub source gave no answer.
#derive(Eq, Debug)
pub(all) enum GitHubFailure {
  /// The tool of the source is not installed.
  NotInstalled
  /// The source has no login for the host.
  NoLogin
  /// The source failed. The text says why, for people.
  Failed(String)
}

///|
/// The reason of the failure, for people.
pub fn GitHubFailure::reason(self : GitHubFailure) -> String {
  match self {
    NotInstalled => "gh is not installed"
    NoLogin => "gh has no login for github.com"
    Failed(detail) => "gh failed: \{detail}"
  }
}

///|
/// An open pull request as a GitHub source gives it, with the fact that its
/// head branch is in a fork.
#derive(Eq, Debug)
pub(all) struct OpenPullRequest {
  pull_request : @app.PullRequest
  /// True when the head branch is in a different repository, such as a fork.
  cross_repository : Bool
}

///|
/// A merged pull request as a GitHub source gives it, with its head branch and
/// the fact that its head branch is in a fork.
#derive(Eq, Debug)
pub(all) struct MergedPullRequest {
  merge : @app.Merge
  /// The name of the head branch.
  head_branch : @app.LineName
  /// True when the head branch is in a different repository, such as a fork.
  cross_repository : Bool
}

///|
/// The most merged pull requests that one read gives: the newest 100.
pub let merged_pull_request_limit : Int32 = 100

///|
/// The port for GitHub. Each read from GitHub goes through it. An adapter
/// describes its reads as pure `Inquiry` values, and the shell runs them.
pub(open) trait GitHubSource {
  /// The adapter, which the reply names.
  fn adapter(Self) -> @app.GitHubAdapter
  /// The open pull requests of the repository in `folder`.
  fn open_pull_requests(Self, FolderPath) -> Inquiry[
    Result[ReadOnlyArray[OpenPullRequest], GitHubFailure],
  ]
  /// The newest merged pull requests of the repository in `folder`, at most
  /// `merged_pull_request_limit` (design RUN-6).
  fn merged_pull_requests(Self, FolderPath) -> Inquiry[
    Result[ReadOnlyArray[MergedPullRequest], GitHubFailure],
  ]
  /// The login of the active account for `github.com`. The tool runs in
  /// `folder`.
  fn active_login(Self, FolderPath) -> Inquiry[
    Result[GitHubLogin, GitHubFailure],
  ]
}

///|
/// The pull requests of a project as one read of a GitHub source gave them.
#derive(Eq, Debug)
pub(all) enum GitHubReport {
  /// The source answered. `merges` has the newest merged pull requests. The
  /// parked runs use all of them, and `recent_merges` keeps the merges of the
  /// 24 hours before a request.
  Known(
    adapter~ : @app.GitHubAdapter,
    open~ : ReadOnlyArray[OpenPullRequest],
    merges~ : ReadOnlyArray[MergedPullRequest],
  )
  /// No source answered. The text says why, for people.
  Unknown(String)
}

///|
/// The length of the window of the recent merges: 24 hours, in milliseconds.
pub let recent_merge_window_millis : Int64 = 24L * 60L * 60L * 1000L

///|
/// Reads the open pull requests and the newest merged pull requests from
/// `source`: two reads in all. A failure of one read makes the report
/// `Unknown`.
pub fn pull_request_report(
  source : &GitHubSource,
  folder : FolderPath,
) -> Inquiry[GitHubReport] {
  source
  .open_pull_requests(folder)
  .then(open => {
    match open {
      Err(failure) => Done(Unknown(failure.reason()))
      Ok(open) =>
        source
        .merged_pull_requests(folder)
        .map(merges => {
          match merges {
            Err(failure) => Unknown(failure.reason())
            Ok(merges) => Known(adapter=source.adapter(), open~, merges~)
          }
        })
    }
  })
}

///|
/// The pull request state of a report for the reply.
pub fn GitHubReport::state(self : GitHubReport) -> @app.PullRequestState {
  match self {
    Known(adapter~, ..) => Known(adapter)
    Unknown(reason) => Unknown(reason)
  }
}

///|
/// Each open pull request of the project, also from a fork, in the order of
/// the source.
pub fn GitHubReport::open_pull_requests(
  self : GitHubReport,
) -> ReadOnlyArray[@app.PullRequest] {
  match self {
    Known(open~, ..) =>
      ReadOnlyArray::from_iter(open.iter().map(item => item.pull_request))
    Unknown(_) => []
  }
}

///|
/// The open pull request whose head is `branch` in the same repository. A
/// pull request from a fork with the same branch name is not the pull request
/// of the branch.
pub fn GitHubReport::pull_request_of(
  self : GitHubReport,
  branch : @app.LineName,
) -> @app.PullRequest? {
  match self {
    Known(open~, ..) =>
      open
      .iter()
      .find_first(item => {
        !item.cross_repository && item.pull_request.head_branch == branch
      })
      .map(item => item.pull_request)
    Unknown(_) => None
  }
}

///|
/// The merges of the 24 hours before `now`, the newest first.
pub fn GitHubReport::recent_merges(
  self : GitHubReport,
  now~ : @app.UnixMillis,
) -> ReadOnlyArray[@app.Merge] {
  match self {
    Known(merges~, ..) => {
      let start = now.to_int64() - recent_merge_window_millis
      let recent = merges
        .iter()
        .map(item => item.merge)
        .filter(merge => {
          let at = merge.merged_at.to_int64()
          at >= start && at <= now.to_int64()
        })
        .collect()
      recent.sort_by((a, b) => Compare::compare(b.merged_at, a.merged_at))
      ReadOnlyArray::from_array(recent)
    }
    Unknown(_) => []
  }
}

///|
/// The newest merged pull request of the same repository whose head is
/// `branch`, or `None`. A pull request from a fork with the same branch name
/// is not a pull request of the branch.
pub fn GitHubReport::merged_pull_request_of(
  self : GitHubReport,
  branch : @app.LineName,
) -> @app.PullRequestNumber? {
  guard self is Known(merges~, ..) else { return None }
  let mut newest : @app.Merge? = None
  for item in merges {
    guard !item.cross_repository && item.head_branch == branch else { continue }
    newest = match newest {
      Some(merge) if merge.merged_at >= item.merge.merged_at => Some(merge)
      _ => Some(item.merge)
    }
  }
  newest.map(merge => merge.number)
}

///|
/// What the report says of the pull requests of `branch`, for the rule of a
/// parked branch.
pub fn GitHubReport::branch_pull_requests(
  self : GitHubReport,
  branch : @app.LineName,
) -> @runs.BranchPullRequests {
  {
    state: self.state(),
    open: self.pull_request_of(branch),
    merged: self.merged_pull_request_of(branch),
  }
}

///|
/// The adapter of the port that runs the `gh` command of the GitHub CLI. It
/// needs no token: `gh` uses its own login. It reads only the fields that the
/// rules need.
pub(all) struct GhCliSource {}

///|
/// The fields of an open pull request that `GhCliSource` asks `gh` for.
let open_fields : String = "number,title,headRefName,isDraft,isCrossRepository,url"

///|
/// The fields of a merged pull request that `GhCliSource` asks `gh` for.
let merged_fields : String = "number,title,headRefName,isCrossRepository,mergedAt,url"

///|
/// The arguments of `gh` for the open pull requests.
pub fn GhCliSource::open_arguments() -> Array[String] {
  ["pr", "list", "--state", "open", "--limit", "100", "--json", open_fields]
}

///|
/// The arguments of `gh` for the newest merged pull requests. Without a sort,
/// `gh pr list` gives them newest first by the time of creation, and a pull
/// request that was opened long ago and merged today is not in the list. A
/// merge updates a pull request, so the sort by the time of the last update
/// keeps each recent merge in the list. (`sort:merged-desc` is not a sort of
/// `gh`: it ignores it.)
pub fn GhCliSource::merged_arguments() -> Array[String] {
  [
    "pr",
    "list",
    "--state",
    "merged",
    "--search",
    "sort:updated-desc",
    "--limit",
    merged_pull_request_limit.to_string(),
    "--json",
    merged_fields,
  ]
}

///|
/// The arguments of `gh` for the active account of `github.com`. They never
/// ask for the token.
pub fn GhCliSource::login_arguments() -> Array[String] {
  ["auth", "status", "--active", "--hostname", "github.com", "--json", "hosts"]
}

///|
/// Runs `gh` with `args` in `folder` and parses the standard output of a
/// successful call. Exit code 4 of `gh` means that it has no login.
fn[T] gh_call(
  folder : FolderPath,
  args : Array[String],
  parse : (String) -> T raise GhOutputError,
) -> Inquiry[Result[T, GitHubFailure]] {
  let call = ToolCall(
    program=ToolName::gh(),
    args=ReadOnlyArray::from_array(args),
    cwd=folder,
  )
  Run(call, answer => {
    let result : Result[T, GitHubFailure] = match answer {
      NotInstalled => Err(NotInstalled)
      TimedOut => Err(Failed("gh timed out"))
      Failed(reason) => Err(Failed(reason))
      Exited(code=4, ..) => Err(NoLogin)
      Exited(code=0, stdout~, ..) =>
        Ok(parse(stdout)) catch {
          GhOutputError(detail) =>
            Err(Failed("the output is not correct: \{detail}"))
        }
      Exited(code~, stderr~, ..) | ExitedBytes(code~, stderr~, ..) => {
        let detail = stderr.trim().to_owned()
        Err(
          Failed(
            if detail.is_empty() {
              "gh exited with code \{code}"
            } else {
              detail
            },
          ),
        )
      }
    }
    Done(result)
  })
}

///|
pub impl GitHubSource for GhCliSource with fn adapter(_) {
  GhCli
}

///|
pub impl GitHubSource for GhCliSource with fn open_pull_requests(_, folder) {
  gh_call(folder, GhCliSource::open_arguments(), parse_open_pull_requests)
}

///|
pub impl GitHubSource for GhCliSource with fn merged_pull_requests(_, folder) {
  gh_call(folder, GhCliSource::merged_arguments(), parse_merged_pull_requests)
}

///|
pub impl GitHubSource for GhCliSource with fn active_login(_, folder) {
  gh_call(folder, GhCliSource::login_arguments(), parse_active_login).map(result => {
    match result {
      Ok(Some(login)) => Ok(login)
      Ok(None) => Err(NoLogin)
      Err(failure) => Err(failure)
    }
  })
}

///|
/// Raised when the output of `gh` is not the JSON that `GhCliSource` asked
/// for. The text names the place and the rule, for people.
#derive(Eq, Debug)
pub(all) suberror GhOutputError {
  GhOutputError(String)
}

///|
fn gh_json(text : String) -> Json raise GhOutputError {
  @json.parse(text) catch {
    _ => raise GhOutputError("the text is not JSON")
  }
}

///|
fn gh_items(json : Json) -> Array[Map[String, Json]] raise GhOutputError {
  guard json is Array(items) else {
    raise GhOutputError("the value is not a list")
  }
  items.map(item => {
    guard item is Object(fields) else {
      raise GhOutputError("an item is not an object")
    }
    fields
  })
}

///|
fn gh_string(
  fields : Map[String, Json],
  name : String,
) -> String raise GhOutputError {
  guard fields.get(name) is Some(String(text)) else {
    raise GhOutputError("the field \{name} is not a text")
  }
  text
}

///|
fn gh_bool(
  fields : Map[String, Json],
  name : String,
) -> Bool raise GhOutputError {
  match fields.get(name) {
    Some(True) => true
    Some(False) => false
    _ => raise GhOutputError("the field \{name} is not true or false")
  }
}

///|
fn gh_number(
  fields : Map[String, Json],
) -> @app.PullRequestNumber raise GhOutputError {
  guard fields.get("number") is Some(Number(value, ..)) &&
    value >= 1.0 &&
    value <= 2147483647.0 &&
    value == value.floor() else {
    raise GhOutputError("the field number is not a pull request number")
  }
  @app.PullRequestNumber::PullRequestNumber(value.to_int()) catch {
    _ => raise GhOutputError("the field number is not a pull request number")
  }
}

///|
/// Parses the JSON of `gh pr list` with the fields of the open pull requests.
pub fn parse_open_pull_requests(
  text : String,
) -> ReadOnlyArray[OpenPullRequest] raise GhOutputError {
  let items = gh_items(gh_json(text)).map(fields => {
    let head = gh_string(fields, "headRefName")
    let head_branch = @app.LineName::LineName(head) catch {
      _ => raise GhOutputError("the field headRefName is not a branch name")
    }
    let pull_request : @app.PullRequest = {
      number: gh_number(fields),
      title: gh_string(fields, "title"),
      draft: gh_bool(fields, "isDraft"),
      url: gh_string(fields, "url"),
      head_branch,
    }
    { pull_request, cross_repository: gh_bool(fields, "isCrossRepository"), }
  })
  ReadOnlyArray::from_array(items)
}

///|
/// Parses the JSON of `gh pr list` with the fields of the merged pull
/// requests.
pub fn parse_merged_pull_requests(
  text : String,
) -> ReadOnlyArray[MergedPullRequest] raise GhOutputError {
  let items = gh_items(gh_json(text)).map(fields => {
    let merged_at = parse_offset_datetime(gh_string(fields, "mergedAt")) catch {
      _ => raise GhOutputError("the field mergedAt is not a time")
    }
    let head_branch = @app.LineName::LineName(gh_string(fields, "headRefName")) catch {
      _ => raise GhOutputError("the field headRefName is not a branch name")
    }
    let merge : @app.Merge = {
      number: gh_number(fields),
      title: gh_string(fields, "title"),
      url: gh_string(fields, "url"),
      merged_at,
    }
    {
      merge,
      head_branch,
      cross_repository: gh_bool(fields, "isCrossRepository"),
    }
  })
  ReadOnlyArray::from_array(items)
}

///|
/// Parses the JSON of `gh auth status --json hosts` and gives the login of the
/// active account of `github.com` whose state is `success`, or `None`. It
/// reads only the fields `active`, `login` and `state`: the other fields, and
/// each field that a later `gh` adds, do not leave this function.
pub fn parse_active_login(text : String) -> GitHubLogin? raise GhOutputError {
  guard gh_json(text) is Object(root) &&
    root.get("hosts") is Some(Object(hosts)) else {
    raise GhOutputError("the value has no hosts")
  }
  guard hosts.get("github.com") is Some(accounts) else { return None }
  for fields in gh_items(accounts) {
    let active = match fields.get("active") {
      Some(True) => true
      _ => false
    }
    if active && fields.get("state") is Some(String("success")) {
      let login = gh_string(fields, "login")
      return Some(GitHubLogin::GitHubLogin(login)) catch {
        _ => raise GhOutputError("the field login is not a GitHub login")
      }
    }
  }
  None
}

///|
pub extend GitHubLoginRule with Eq::{not_equal, equal}

///|
pub extend GitHubLoginRule with @debug.Debug::{to_repr}

///|
pub extend GitHubLoginError with Eq::{not_equal, equal}

///|
pub extend GitHubLoginError with @debug.Debug::{to_repr}

///|
pub extend GitHubLogin with Eq::{not_equal, equal}

///|
pub extend GitHubLogin with @debug.Debug::{to_repr}

///|
pub extend GitHubLogin with Show::{output}

///|
pub extend GitHubFailure with Eq::{not_equal, equal}

///|
pub extend GitHubFailure with @debug.Debug::{to_repr}

///|
pub extend OpenPullRequest with Eq::{not_equal, equal}

///|
pub extend OpenPullRequest with @debug.Debug::{to_repr}

///|
pub extend MergedPullRequest with Eq::{not_equal, equal}

///|
pub extend MergedPullRequest with @debug.Debug::{to_repr}

///|
pub extend GitHubReport with Eq::{not_equal, equal}

///|
pub extend GitHubReport with @debug.Debug::{to_repr}

///|
pub extend GhOutputError with Eq::{not_equal, equal}

///|
pub extend GhOutputError with @debug.Debug::{to_repr}

///|
pub extend GhCliSource with GitHubSource::{
  adapter,
  open_pull_requests,
  merged_pull_requests,
  active_login,
}
