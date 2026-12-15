///|
/// A specific attempt or the latest attempt of one repository run.
#derive(Eq, Debug)
pub struct ActionLocator {
  priv repo : String
  priv run : String
  priv attempt : String?
}

///|
fn action_number(text : String) -> Bool {
  guard text.length() <= 19 && !text.is_empty() && !text.has_prefix("0") else {
    return false
  }
  let n = @string.parse_int64(text) catch { _ => return false }
  n > 0L && n.to_string() == text
}

///|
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
    ] if action_number(attempt) => (owner, repo, run, Some(attempt))
    _ => return None
  }
  guard valid_repo_part(owner) && valid_repo_part(repo) && action_number(run) else {
    return None
  }
  Some({ repo: owner + "/" + repo, run, attempt, })
}

///|
fn ActionLocator::path(self : ActionLocator) -> String {
  self.repo +
  "/actions/runs/" +
  self.run +
  self.attempt.map(n => "/attempts/" + n).unwrap_or("")
}

///|
/// Read raw bytes through the bounded work reader. Filtering in gh loses integer precision.
pub fn ActionLocator::args(self : ActionLocator) -> Array[String] {
  ["api", "--hostname", "github.com", "--method", "GET", "repos/" + self.path()]
}

///|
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
fn action_decimal(field : Json?) -> String raise GhOutputError {
  guard field is Some(Number(_, repr=Some(raw))) && action_number(raw) else {
    raise GhOutputError("invalid GitHub Actions integer")
  }
  raw
}

///|
/// Check the same observation at the provider, private store and CLI boundaries.
pub fn check_action_snapshot(
  row : @app.ActionSnapshot,
) -> Unit raise GhOutputError {
  guard ActionLocator::parse(row.url) is Some(locator) &&
    locator.run == row.run_id &&
    locator.attempt == Some(row.attempt) &&
    action_number(row.repository_id) &&
    action_number(row.workflow_id) &&
    row.head_sha.length() == 40 &&
    row.head_sha.iter().all(c => c is ('0'..<='9' | 'a'..<='f' | 'A'..<='F')) &&
    row.name.iter().count() <= 256 &&
    github_label(row.name) &&
    row.status == "completed" &&
    row.conclusion == "failure" else {
    raise GhOutputError("expected one failed attempt")
  }
}

///|
pub fn ActionLocator::decode(
  self : ActionLocator,
  text : String,
) -> @app.ActionSnapshot raise GhOutputError {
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
    Some(Null) => workflow_id
    Some(String(name)) => name
    _ => raise GhOutputError("missing workflow name")
  }
  let row : @app.ActionSnapshot = {
    url: "https://github.com/" + { ..link, attempt: Some(attempt), }.path(),
    repository_id: action_decimal(repository.get("id")),
    run_id,
    attempt,
    workflow_id,
    name,
    head_sha,
    status,
    conclusion,
    confirmation: None,
  }
  check_action_snapshot(row)
  row
}

///|
pub(open) trait ActionSource {
  fn failed_attempt(Self, FolderPath, ActionLocator) -> Inquiry[
    Result[@app.ActionSnapshot, GitHubFailure],
  ]
}

///|
pub impl ActionSource for GhCliSource with fn failed_attempt(_, folder, locator) {
  gh_call(folder, locator.args(), text => locator.decode(text))
}

///|
/// Numeric identity survives a node ID migration. An explicit attempt always
/// refers to the same item, including after a later attempt has succeeded.
pub fn action_work_id(
  target : @app.WorkspaceRef,
  row : @app.ActionSnapshot,
) -> @app.WorkItemRef raise {
  check_action_snapshot(row)
  let key : Json = [
    "work.actions/1",
    target.to_json(),
    Json::string(row.repository_id),
    Json::string(row.run_id),
    Json::string(row.attempt),
  ]
  @app.WorkItemRef(
    "work-actions-" + @runs.sha256_hex(@utf8.encode(key.stringify())),
  )
}

///|
pub fn action_reference(
  folder : InstanceFolder,
  id : @app.WorkItemRef,
  row : @app.ActionSnapshot,
) -> String {
  let fields : Json = [
    "work.actions.selection/1",
    Json::string(@runs.sha256_hex(@utf8.encode(folder.path()))),
    Json::string(id.to_string()),
    Json::string(row.url),
    Json::string(row.workflow_id),
    Json::string(row.name),
    Json::string(row.head_sha),
    Json::string(row.status),
    Json::string(row.conclusion),
  ]
  @runs.sha256_hex(@utf8.encode(fields.stringify()))
}

///|
/// A run URL can select any attempt. A pinned URL must match the exact attempt.
pub fn ActionLocator::matches(
  self : ActionLocator,
  row : @app.ActionSnapshot,
) -> Bool {
  ActionLocator::parse(row.url) is Some(link) &&
  self.repo.to_lower() == link.repo.to_lower() &&
  self.run == link.run &&
  (self.attempt is None || self.attempt == link.attempt)
}
