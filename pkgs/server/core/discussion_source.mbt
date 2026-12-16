///|
/// A repository Discussion address with a positive GraphQL Int number.
#derive(Eq, Debug)
pub struct DiscussionLocator {
  priv owner : String
  priv repo : String
  priv number : Int32
}

///|
/// Accept only the complete, unadorned github.com repository link.
pub fn DiscussionLocator::parse(text : String) -> DiscussionLocator? {
  guard text.length() <= 256 &&
    text.split("/").map(s => s.to_owned()).to_array()
    is ["https:", "", "github.com", owner, repo, "discussions", digits] &&
    owner.to_lower() != "orgs" &&
    valid_repo_part(owner) &&
    valid_repo_part(repo) &&
    digits.length() <= 10 &&
    !digits.has_prefix("0") else {
    return None
  }
  let number = @string.parse_int(digits) catch { _ => return None }
  guard number > 0 && number.to_string() == digits else { return None }
  Some({ owner, repo, number, })
}

///|
/// Full URL for the selected Discussion.
pub fn DiscussionLocator::url(self : DiscussionLocator) -> String {
  "https://github.com/\{self.owner}/\{self.repo}/discussions/\{self.number}"
}

///|
let discussion_query =
  #|query IntakeDiscussion($owner: String!, $repo: String!, $number: Int!) {
  #|  repository(owner: $owner, name: $repo) {
  #|    discussion(number: $number) { id number url title isAnswered }
  #|  }
  #|}

///|
/// Keep names literal. Only the validated number uses gh field conversion.
pub fn DiscussionLocator::args(self : DiscussionLocator) -> Array[String] {
  [
    "api",
    "--hostname",
    "github.com",
    "--method",
    "POST",
    "graphql",
    "-f",
    "query=" + discussion_query,
    "-f",
    "owner=" + self.owner,
    "-f",
    "repo=" + self.repo,
    "-F",
    "number=" + self.number.to_string(),
  ]
}

///|
/// Compare the whole call with one constructed from validated variables.
pub fn is_discussion_read(args : ReadOnlyArray[String]) -> Bool {
  guard args.length() == 14 &&
    args[9].has_prefix("owner=") &&
    args[11].has_prefix("repo=") &&
    args[13].has_prefix("number=") else {
    return false
  }
  let url = "https://github.com/" +
    args[9][6:].to_owned() +
    "/" +
    args[11][5:].to_owned() +
    "/discussions/" +
    args[13][7:].to_owned()
  guard DiscussionLocator::parse(url) is Some(locator) else { return false }
  args == ReadOnlyArray::from_array(locator.args())
}

///|
/// Reject partial observations even when the API returns usable data.
pub fn DiscussionLocator::decode(
  self : DiscussionLocator,
  text : String,
) -> @app.DiscussionSnapshot raise GhOutputError {
  guard text.length() <= 32768 &&
    (Some(@json.parse(text, reject_duplicate_keys=true)) catch { _ => None })
    is Some(Object(root)) &&
    root.get("errors") is (None | Some(Array([]))) &&
    root.get("data")
    is Some({ "repository": { "discussion": Object(d), .. }, .. }) &&
    d.get("id") is Some(String(node_id)) &&
    d.get("url") is Some(String(url)) &&
    DiscussionLocator::parse(url) is Some(found) &&
    found.url().to_lower() == self.url().to_lower() &&
    d.get("number") == Some(Json::number(self.number.to_double())) &&
    d.get("title") is Some(String(title)) &&
    safe_discussion_title(title) &&
    d.get("isAnswered") is Some(True | False) else {
    raise GhOutputError("expected the selected GitHub Discussion")
  }
  check_github_node(node_id)
  { url, node_id, title, answered: d.get("isAnswered") is Some(True), }
}

///|
fn safe_discussion_title(title : String) -> Bool {
  !title.trim().is_empty() && title.length() <= 4096 && !has_control_char(title)
}

///|
/// Validate the display fields of a saved observation before reuse.
pub fn check_discussion_snapshot(
  snapshot : @app.DiscussionSnapshot,
) -> Unit raise GhOutputError {
  guard DiscussionLocator::parse(snapshot.url) is Some(_) &&
    safe_discussion_title(snapshot.title) else {
    raise GhOutputError("Invalid saved Discussion.")
  }
}

///|
/// Read only the selected Discussion.
pub(open) trait DiscussionSource {
  fn discussion(Self, FolderPath, DiscussionLocator) -> Inquiry[
    Result[@app.DiscussionSnapshot, GitHubFailure],
  ]
}

///|
pub impl DiscussionSource for GhCliSource with fn discussion(_, folder, locator) {
  gh_call(folder, locator.args(), text => locator.decode(text))
}

///|
/// Stable Discussion identity within one project workspace.
pub struct DiscussionKey {
  priv target : @app.WorkspaceRef
  priv node : String
}

///|
/// Validate the opaque ID before deriving a work key.
pub fn DiscussionKey::DiscussionKey(
  target : @app.WorkspaceRef,
  node : String,
) -> DiscussionKey raise GhOutputError {
  check_github_node(node)
  { target, node, }
}

///|
/// Use a separate file prefix so older readers skip Discussions.
pub fn DiscussionKey::prefix(target : @app.WorkspaceRef) -> String {
  "discussions-" +
  @runs.sha256_hex(@utf8.encode(target.to_json().stringify())) +
  "-"
}

///|
/// Keep the URL out of the ID so a repository can move.
pub fn DiscussionKey::work_item(
  self : DiscussionKey,
) -> @app.WorkItemRef raise @app.LiveRunWireError {
  @app.WorkItemRef(
    "work-discussion-" +
    @runs.sha256_hex(
      @utf8.encode(
        DiscussionKey::prefix(self.target) +
        "github.com/discussion/" +
        self.node,
      ),
    ),
  )
}
