///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum GitHubList {
  Issues
  Discussions
  PullRequests
}

///|
pub fn GitHubList::all() -> ReadOnlyArray[GitHubList] {
  [Issues, Discussions, PullRequests]
}

///|
pub fn GitHubList::label(self : GitHubList) -> String {
  match self {
    Issues => "Issues"
    Discussions => "Discussions"
    PullRequests => "Pull requests"
  }
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum GitHubReadMethod {
  Pat
  Device
  Saved
}

///|
pub fn GitHubReadMethod::label(self : GitHubReadMethod) -> String {
  match self {
    Pat => "Personal access token"
    Device => "Device approval"
    Saved => "Saved credential"
  }
}

///|
/// The private review binds a nonempty set, in display order, to one subject.
#derive(Eq, Debug)
pub struct GitHubReadPlan {
  subject : GitHubUserId
  repository : WireRepositorySlug
  lists : ReadOnlyArray[GitHubList]
  credential : GitHubReadMethod
}

///|
pub fn GitHubReadPlan::GitHubReadPlan(
  id : String,
  repository : String,
  lists : ReadOnlyArray[GitHubList],
  credential : GitHubReadMethod,
) -> GitHubReadPlan raise {
  let ordered = GitHubList::all().filter(l => lists.contains(l))
  guard !ordered.is_empty() && ordered.length() == lists.length() else {
    fail("Choose one or more distinct lists.")
  }
  {
    subject: GitHubUserId(id),
    repository: WireRepositorySlug(repository),
    lists: ordered,
    credential,
  }
}

///|
pub impl ToJson for GitHubReadPlan with fn to_json(self) {
  {
    "id": Json::string(self.subject.to_string()),
    "repository": self.repository.to_json(),
    "lists": ToJson::to_json(self.lists),
    "credential": ToJson::to_json(self.credential),
  }
}

///|
pub fn GitHubReadPlan::parse(json : Json) -> GitHubReadPlan raise {
  guard json
    is {
      "id": String(id),
      "repository": String(repository),
      "lists": Array(lists),
      "credential": credential,
      ..
    } &&
    json is Object(fields) &&
    fields.length() == 4 &&
    lists.length() <= 3 else {
    fail("Invalid selection.")
  }
  GitHubReadPlan(
    id,
    repository,
    ReadOnlyArray::from_array(lists.map(l => @json.from_json(l))),
    @json.from_json(credential),
  )
}

///|
pub fn GitHubReadPlan::summary(self : GitHubReadPlan) -> String {
  self.repository.to_string() +
  " · " +
  self.lists.iter().map(l => l.label()).to_array().join(", ") +
  " · " +
  self.credential.label()
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum GitHubReadOutcome {
  Readable
  PublicRead
  Disabled
  Unconfirmed
  Unavailable
  Omitted
}

///|
pub fn GitHubReadOutcome::label(self : GitHubReadOutcome) -> String {
  match self {
    Readable => "Readable"
    PublicRead =>
      "Readable · Public repository. This does not prove private access."
    Disabled => "Disabled · Ask a repository administrator about this feature."
    Unconfirmed =>
      "Access unconfirmed · Check the name and credential permissions."
    Unavailable =>
      "Could not check · GitHub may be busy or rate limited. Try later."
    Omitted => "Not checked"
  }
}

///|
/// Ephemeral evidence. No list contents, node identifiers or provider messages.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct GitHubReadReport {
  identity : GitHubIdentity
  repository : WireRepositorySlug
  checked : UnixMillis
  issues : GitHubReadOutcome
  discussions : GitHubReadOutcome
  pulls : GitHubReadOutcome
}

///|
pub fn GitHubReadReport::result(
  self : GitHubReadReport,
  list : GitHubList,
) -> GitHubReadOutcome {
  match list {
    Issues => self.issues
    Discussions => self.discussions
    PullRequests => self.pulls
  }
}

///|
pub fn GitHubReadReport::matches(
  self : GitHubReadReport,
  plan : GitHubReadPlan,
) -> Bool {
  self.identity.id == plan.subject.to_string() &&
  self.repository == plan.repository &&
  GitHubList::all()
  .iter()
  .all(l => (self.result(l) != Omitted) == plan.lists.contains(l))
}

///|
pub fn GitHubReadReport::heading(self : GitHubReadReport) -> String {
  self.repository.to_string() +
  " · @" +
  self.identity.login +
  " · ID " +
  self.identity.id +
  " · " +
  self.checked.iso8601()
}

///|
/// Use only explicit GitHub repository addresses in the selected catalog.
pub fn github_catalog_repositories(
  addresses : ReadOnlyArray[String],
) -> ReadOnlyArray[WireRepositorySlug] {
  let out = []
  for url in addresses {
    guard url.strip_prefix("https://github.com/") is Some(path) else {
      continue
    }
    let name = path.strip_suffix("/").unwrap_or(path)
    let repo = WireRepositorySlug(name.to_owned()) catch { _ => continue }
    if !out.contains(repo) {
      out.push(repo)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
pub fn SetupReport::github_repositories(
  self : SetupReport,
) -> Array[WireRepositorySlug] {
  let names = []
  for item in self.overviews {
    for name in item.github_repositories {
      if !names.contains(name) {
        names.push(name)
      }
    }
  }
  names
}

///|
/// Suggest only exact GitHub URLs supplied by work already visible to the user.
pub fn github_work_repository(
  url : String,
) -> (WireRepositorySlug, GitHubList)? {
  guard url.split("/").map(v => v.to_owned()).to_array()
    is ["https:", "", "github.com", owner, name, kind, number, ..] &&
    !number.is_empty() &&
    number.iter().all(c => c is ('0'..<='9')) else {
    return None
  }
  let list : GitHubList = match kind {
    "issues" => Issues
    "discussions" => Discussions
    "pull" => PullRequests
    _ => return None
  }
  let repo = WireRepositorySlug(owner + "/" + name) catch { _ => return None }
  Some((repo, list))
}
