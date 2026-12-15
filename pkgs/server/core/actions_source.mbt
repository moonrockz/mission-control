///|
/// A specific attempt or the latest attempt of one repository run.
#derive(Eq, Debug)
pub struct ActionLocator {
  priv repo : String
  priv run : ActionNumber
  priv attempt : ActionNumber?
}

///|
/// Preserve the exact decimal spelling across JSON and JavaScript.
#derive(Eq, Debug)
priv struct ActionNumber {
  text : String
}

///|
fn ActionNumber::ActionNumber(
  text : String,
) -> ActionNumber raise GhOutputError {
  guard text.length() <= 19 &&
    !text.is_empty() &&
    !text.has_prefix("0") &&
    (Some(@string.parse_int64(text)) catch { _ => None }) is Some(n) &&
    n > 0L &&
    n.to_string() == text else {
    raise GhOutputError("expected a positive GitHub Actions integer")
  }
  { text, }
}

///|
/// Accept a GitHub run URL with an optional attempt number.
pub fn ActionLocator::parse(url : String) -> ActionLocator? {
  guard url.length() <= 256 else { return None }
  let (owner, repo, run, attempt) = match
    url.split("/").map(s => s.to_owned()).to_array() {
    ["https:", "", "github.com", owner, repo, "actions", "runs", run] =>
      (owner, repo, run, None)
    [
      "https:",
      "",
      "github.com",
      owner,
      repo,
      "actions",
      "runs",
      run,
      "attempts",
      attempt,
    ] =>
      (owner, repo, run, Some(ActionNumber(attempt)) catch { _ => return None })
    _ => return None
  }
  guard valid_repo_part(owner) && valid_repo_part(repo) else { return None }
  let run = ActionNumber(run) catch { _ => return None }
  Some({ repo: owner + "/" + repo, run, attempt, })
}

///|
fn ActionLocator::path(self : ActionLocator) -> String {
  self.repo +
  "/actions/runs/" +
  self.run.text +
  self.attempt.map(n => "/attempts/" + n.text).unwrap_or("")
}

///|
/// Read raw bytes through the bounded work reader. Filtering in gh loses integer precision.
pub fn ActionLocator::args(self : ActionLocator) -> Array[String] {
  ["api", "--hostname", "github.com", "--method", "GET", "repos/" + self.path()]
}

///|
/// Accept only the exact read command for a run or attempt.
pub fn is_action_read(args : ReadOnlyArray[String]) -> Bool {
  guard args.length() == 6 &&
    args[5].has_prefix("repos/") &&
    ActionLocator::parse("https://github.com/" + args[5][6:].to_owned())
    is Some(locator) else {
    return false
  }
  args == ReadOnlyArray::from_array(locator.args())
}

///|
fn action_decimal(field : Json?) -> ActionNumber raise GhOutputError {
  guard field is Some(Number(_, repr=Some(raw))) else {
    raise GhOutputError("invalid GitHub Actions integer")
  }
  ActionNumber(raw)
}

///|
/// Read a completed failure for this selection from the GitHub API.
pub fn ActionLocator::decode(
  self : ActionLocator,
  text : String,
) -> FailedAttempt raise GhOutputError {
  guard text.length() <= 32768 &&
    (Some(
      @json.parse(text, reject_duplicate_keys=true, preserve_number_repr=true),
    ) catch {
      _ => None
    })
    is Some(Object(body)) &&
    !body.contains("errors") &&
    body.get("repository") is Some(Object(repository)) &&
    repository.get("full_name") is Some(String(repo)) &&
    repo.to_lower() == self.repo.to_lower() &&
    body.get("html_url") is Some(String(url)) &&
    ActionLocator::parse(url) is Some(link) &&
    link.repo.to_lower() == self.repo.to_lower() &&
    link.run == self.run &&
    body.get("head_sha") is Some(String(head_sha)) &&
    body.get("status") is Some(String(status)) &&
    body.get("conclusion") is Some(String(conclusion)) else {
    raise GhOutputError("invalid GitHub Actions response")
  }
  let run_id = action_decimal(body.get("id"))
  let attempt = action_decimal(body.get("run_attempt"))
  guard run_id == self.run &&
    (self.attempt is None || self.attempt == Some(attempt)) &&
    (link.attempt is None || link.attempt == Some(attempt)) else {
    raise GhOutputError("wrong GitHub Actions attempt")
  }
  let workflow_id = action_decimal(body.get("workflow_id"))
  let name = match body.get("name") {
    Some(Null) => workflow_id.text
    Some(String(name)) => name
    _ => raise GhOutputError("missing workflow name")
  }
  failed_attempt(
    link,
    action_decimal(repository.get("id")),
    attempt,
    workflow_id,
    name,
    head_sha,
    status,
    conclusion,
  )
}

///|
/// A source can return only a complete failed attempt.
pub(open) trait ActionSource {
  fn failed_attempt(Self, FolderPath, ActionLocator) -> Inquiry[
    Result[FailedAttempt, GitHubFailure],
  ]
}

///|
pub impl ActionSource for GhCliSource with fn failed_attempt(_, folder, locator) {
  gh_call(folder, locator.args(), text => locator.decode(text))
}
