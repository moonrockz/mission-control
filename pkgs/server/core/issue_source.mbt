///|
#derive(Eq, Debug)
pub struct IssueLocator {
  priv repo : String
  priv number : String
}

///|
fn valid_repo_part(part : String) -> Bool {
  if part.is_empty() || part.length() > 100 || part == "." || part == ".." {
    return false
  }
  for c in part {
    if !(c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_' | '.')) {
      return false
    }
  }
  true
}

///|
pub fn IssueLocator::parse(text : String) -> IssueLocator? {
  if text.length() > 256 {
    return None
  }
  guard text.split("/").map(s => s.to_owned()).to_array()
    is ["https:", "", "github.com", owner, repo, "issues", number] else {
    return None
  }
  if !valid_repo_part(owner) ||
    !valid_repo_part(repo) ||
    number.is_empty() ||
    number.length() > 10 ||
    number.has_prefix("0") {
    return None
  }
  for c in number {
    if !(c is ('0'..<='9')) {
      return None
    }
  }
  Some({ repo: owner + "/" + repo, number, })
}

///|
pub fn IssueLocator::url(self : IssueLocator) -> String {
  "https://github.com/\{self.repo}/issues/\{self.number}"
}

///|
let issue_projection = "{url:.html_url,node_id,title,state,repository_url,number:(.number|tostring),pull_request:has(\"pull_request\")}"

// One construction site shared by the inquiry and the machine boundary.

///|
pub fn IssueLocator::args(self : IssueLocator) -> Array[String] {
  [
    "api",
    "--hostname",
    "github.com",
    "--method",
    "GET",
    "repos/\{self.repo}/issues/\{self.number}",
    "--jq",
    issue_projection,
  ]
}

///|
pub fn is_issue_read(args : ReadOnlyArray[String]) -> Bool {
  guard args.length() == 8 && args[5].has_prefix("repos/") else { return false }
  guard IssueLocator::parse("https://github.com/" + args[5][6:].to_owned())
    is Some(locator) else {
    return false
  }
  args == ReadOnlyArray::from_array(locator.args())
}

///|
pub(all) enum IssueReadFailure {
  PullRequest
  Unavailable(GitHubFailure)
}

///|
pub(open) trait IssueSource {
  fn issue(Self, FolderPath, IssueLocator) -> Inquiry[
    Result[@app.IssueSnapshot, IssueReadFailure],
  ]
}

///|
pub fn IssueLocator::decode(
  self : IssueLocator,
  text : String,
) -> @app.IssueSnapshot raise GhOutputError {
  guard text.length() <= 32768 &&
    (Some(@json.parse(text)) catch { _ => None }) is Some(Object(obj)) &&
    obj.get("pull_request") is Some(False) &&
    obj.get("repository_url") is Some(String(repo)) &&
    repo.to_lower() == "https://api.github.com/repos/" + self.repo.to_lower() &&
    obj.get("number") == Some(Json::string(self.number)) &&
    obj.get("url") is Some(String(url)) &&
    url.to_lower() == self.url().to_lower() &&
    obj.get("node_id") is Some(String(node_id)) &&
    !node_id.is_empty() &&
    node_id.length() <= 256 &&
    obj.get("title") is Some(String(title)) &&
    !title.trim().is_empty() &&
    title.length() <= 4096 &&
    obj.get("state") is Some(String(state)) &&
    (state == "open" || state == "closed") else {
    raise GhOutputError("expected the selected GitHub issue")
  }
  for c in node_id {
    if !(c
      is ('A'..<='Z' | 'a'..<='z' | '0'..<='9' | '-' | '_' | '=' | '+' | '/')) {
      raise GhOutputError("invalid issue identity")
    }
  }
  if has_control_char(title) {
    raise GhOutputError("invalid title")
  }
  { url, node_id, title, state, }
}

///|
pub impl IssueSource for GhCliSource with fn issue(_, folder, locator) {
  gh_call(folder, locator.args(), text => {
    if (Some(@json.parse(text)) catch { _ => None }) is Some(Object(obj)) &&
      obj.get("pull_request") is Some(True) {
      None
    } else {
      Some(locator.decode(text))
    }
  }).map(result => {
    match result {
      Ok(None) => Err(PullRequest)
      Ok(Some(issue)) => Ok(issue)
      Err(err) => Err(Unavailable(err))
    }
  })
}

///|
/// The issue number, title and repository can all change independently of
/// the provider's opaque ID. Each instance has its own private key space.
pub struct IssueKey {
  priv target : @app.WorkspaceRef
  priv node : String
}

///|
pub fn IssueKey::IssueKey(
  target : @app.WorkspaceRef,
  node : String,
) -> IssueKey raise GhOutputError {
  if node.is_empty() || node.length() > 256 {
    raise GhOutputError("invalid issue identity")
  }
  for c in node {
    if !(c
      is ('A'..<='Z' | 'a'..<='z' | '0'..<='9' | '-' | '_' | '=' | '+' | '/')) {
      raise GhOutputError("invalid issue identity")
    }
  }
  { target, node, }
}

///|
pub fn IssueKey::prefix(target : @app.WorkspaceRef) -> String {
  "issues-" + @runs.sha256_hex(@utf8.encode(target.to_json().stringify())) + "-"
}

///|
pub fn IssueKey::work_item(
  self : IssueKey,
) -> @app.WorkItemRef raise @app.LiveRunWireError {
  @app.WorkItemRef(
    "work-" +
    @runs.sha256_hex(
      @utf8.encode(
        IssueKey::prefix(self.target) + "github.com/issue/" + self.node,
      ),
    ),
  )
}
