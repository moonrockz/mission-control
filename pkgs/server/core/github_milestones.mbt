// The reader of GitHub milestones (`map-github-milestones`, design SRC-2). It
// has two fixed queries and no mutation. The machine runs only the exact
// arguments that this file makes.

///|
/// A repository of `github.com` with a valid owner and a valid name.
priv struct GitHubPlace {
  owner : String
  name : String
}

///|
/// Reads `<owner>/<name>`.
fn GitHubPlace::parse(text : String) -> GitHubPlace? {
  guard text.split("/").map(part => part.to_owned()).to_array() is [owner, name] &&
    valid_repo_part(owner) &&
    valid_repo_part(name) else {
    return None
  }
  Some({ owner, name, })
}

///|
fn GitHubPlace::to_string(self : GitHubPlace) -> String {
  "\{self.owner}/\{self.name}"
}

///|
/// Reads the address of a Git remote on `github.com`.
fn GitHubPlace::of_remote(url : String) -> GitHubPlace? {
  let url = url.trim().to_owned()
  for
    start in [
      "https://github.com/", "ssh://git@github.com/", "git@github.com:", "http://github.com/",
    ] {
    if url.strip_prefix(start) is Some(rest) {
      let rest = rest.strip_suffix("/").unwrap_or(rest)
      return GitHubPlace::parse(
        rest.strip_suffix(".git").unwrap_or(rest).to_owned(),
      )
    }
  }
  None
}

///|
/// A positive number of at most 9 digits, with no zero at the start.
fn milestone_number(text : String) -> Int32? {
  guard !text.is_empty() &&
    text.length() <= 9 &&
    !text.has_prefix("0") &&
    text.iter().all(c => c is ('0'..<='9')) else {
    return None
  }
  Some(@string.parse_int(text)) catch {
    _ => None
  }
}

///|
/// One milestone of a repository.
priv struct MilestoneLocator {
  place : GitHubPlace
  number : Int32
}

///|
/// Reads the address of a GitHub milestone. GitHub does not look at capital
/// letters, at a `/` at the end, at a query or at a fragment, so the locator does
/// not have them.
fn MilestoneLocator::parse(text : String) -> MilestoneLocator? {
  let end = text
    .iter()
    .take_while(c => !(c is ('?' | '#')))
    .fold(init=0, (n, c) => n + c.utf16_len())
  let path = text[:end].to_owned().to_lower()
  let path = path.strip_suffix("/").map(rest => rest.to_owned()).unwrap_or(path)
  guard path.split("/").map(part => part.to_owned()).to_array()
    is [
      "https:",
      "",
      "github.com"
      | "www.github.com",
      owner,
      name,
      "milestone",
      number,
    ] &&
    GitHubPlace::parse("\{owner}/\{name}") is Some(place) &&
    milestone_number(number) is Some(number) else {
    return None
  }
  Some({ place, number, })
}

///|
/// The standard form. It has small letters, because GitHub gives the name of a
/// repository with the capital letters of its owner.
fn MilestoneLocator::address(self : MilestoneLocator) -> CounterpartAddress {
  let place = self.place.to_string().to_lower()
  let text = "https://github.com/\{place}/milestone/\{self.number}"
  match @planning.MappedAddress::parse(text) {
    Some(address) => CounterpartAddress::standard(address)
    None => abort("the address of a GitHub milestone is a mapped address")
  }
}

///|
/// The place after which a page of a list starts. GitHub makes it from base64.
priv struct PageCursor {
  text : String
}

///|
fn PageCursor::parse(text : String) -> PageCursor? {
  guard !text.is_empty() &&
    text.length() <= 256 &&
    text
    .iter()
    .all(c => {
      c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '+' | '/' | '=' | '-' | '_')
    }) else {
    return None
  }
  Some({ text, })
}

///|
let milestone_query =
  #|query Counterpart($owner: String!, $name: String!, $number: Int!, $items: String, $pulls: String) {
  #|  repository(owner: $owner, name: $name) {
  #|    nameWithOwner
  #|    milestone(number: $number) {
  #|      number title state
  #|      closedItems: issues(states: CLOSED) { totalCount }
  #|      items: issues(first: 100, after: $items) {
  #|        totalCount
  #|        pageInfo { hasNextPage endCursor }
  #|        nodes { id number title state }
  #|      }
  #|      mergedPulls: pullRequests(states: MERGED) { totalCount }
  #|      pulls: pullRequests(first: 100, after: $pulls) {
  #|        totalCount
  #|        pageInfo { hasNextPage endCursor }
  #|        nodes { number merged title state }
  #|      }
  #|    }
  #|  }
  #|}

///|
let open_milestones_query =
  #|query CounterpartChoices($owner: String!, $name: String!) {
  #|  repository(owner: $owner, name: $name) {
  #|    nameWithOwner
  #|    milestones(first: 50, states: OPEN, orderBy: {field: DUE_DATE, direction: ASC}) {
  #|      pageInfo { hasNextPage }
  #|      nodes { number title dueOn }
  #|    }
  #|  }
  #|}

///|
/// The start of each call. `-f` keeps a value as a text. `-F` changes the type of
/// a value and reads a file after `@`, so only the number has it.
fn graphql_arguments(query : String, place : GitHubPlace) -> Array[String] {
  [
    "api",
    "--hostname",
    "github.com",
    "--method",
    "POST",
    "graphql",
    "-f",
    "query=" + query,
    "-f",
    "owner=" + place.owner,
    "-f",
    "name=" + place.name,
  ]
}

///|
fn milestone_arguments(
  locator : MilestoneLocator,
  items : PageCursor?,
  pulls : PageCursor?,
) -> Array[String] {
  let args = graphql_arguments(milestone_query, locator.place)
  args.push("-F")
  args.push("number=\{locator.number}")
  if items is Some(cursor) {
    args.push("-f")
    args.push("items=" + cursor.text)
  }
  if pulls is Some(cursor) {
    args.push("-f")
    args.push("pulls=" + cursor.text)
  }
  args
}

///|
/// The value of an argument such as `owner=acme`.
fn argument_value(args : ReadOnlyArray[String], name : String) -> String? {
  for arg in args {
    if arg.strip_prefix(name + "=") is Some(value) {
      return Some(value.to_owned())
    }
  }
  None
}

///|
/// True only for the arguments that this file makes. The function reads the
/// variables, makes the arguments again and compares each one.
pub fn is_counterpart_read(args : ReadOnlyArray[String]) -> Bool {
  guard argument_value(args, "owner") is Some(owner) &&
    argument_value(args, "name") is Some(name) &&
    GitHubPlace::parse("\{owner}/\{name}") is Some(place) else {
    return false
  }
  guard argument_value(args, "number") is Some(number) else {
    return args ==
      ReadOnlyArray::from_array(graphql_arguments(open_milestones_query, place))
  }
  guard milestone_number(number) is Some(number) else { return false }
  fn cursor(name : String) -> PageCursor? {
    argument_value(args, name).bind(PageCursor::parse)
  }
  args ==
  ReadOnlyArray::from_array(
    milestone_arguments({ place, number, }, cursor("items"), cursor("pulls")),
  )
}

///|
let gh_not_installed = "The GitHub command `gh` is not installed. Install it, then refresh."

///|
let gh_without_login = "The GitHub command has no login. Run `gh auth login`, then refresh."

///|
let gh_no_answer = "GitHub did not answer. Refresh to try again."

///|
let gh_no_milestone = "GitHub has no milestone at this address, or your login cannot see it."

///|
let gh_wrong_answer = "Mission Control did not understand the answer of GitHub. Refresh to try again."

///|
/// What GitHub replied to one query.
priv enum GitHubReply {
  Repository(Map[String, Json])
  /// The repository does not exist, or the login cannot see it.
  NoRepository
}

///|
/// Reads the reply to a query. Any other error and any part that is missing is
/// not a reply.
fn github_reply(text : String) -> GitHubReply raise GhOutputError {
  guard text.length() <= counterpart_page_bytes &&
    !@app.json_text_exceeds_depth(text, 16) else {
    raise GhOutputError("the answer is too large")
  }
  let json = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => raise GhOutputError("the text is not JSON")
  }
  match json {
    {
      "data": { "repository": Object(fields), .. },
      "errors"? : None
      | Some(Array([])),
      ..
    } => Repository(fields)
    {
      "data": { "repository": Null, .. },
      "errors": Array([{ "type": "NOT_FOUND", "path": ["repository"], .. }]),
      ..
    } => NoRepository
    _ => raise GhOutputError("the answer has no repository")
  }
}

///|
/// Runs one query and reads its reply. `gh` ends with code 1 when GitHub reports
/// an error and then has the reason in its output, so this function reads the
/// output also in that case.
fn[T] counterpart_query(
  folder : FolderPath,
  args : Array[String],
  read : (GitHubReply) -> Result[T, CounterpartFailure] raise GhOutputError,
) -> Inquiry[Result[T, CounterpartFailure]] {
  let call = ToolCall(
    program=ToolName::gh(),
    args=ReadOnlyArray::from_array(args),
    cwd=folder,
  )
  Run(call, answer => {
    let result : Result[T, CounterpartFailure] = match answer {
      NotInstalled => Err({ reason: gh_not_installed, })
      Exited(code=4, ..) => Err({ reason: gh_without_login, })
      Exited(code=0, stdout~, ..) =>
        read(github_reply(stdout)) catch {
          _ => Err({ reason: gh_wrong_answer, })
        }
      Exited(code=1, stdout~, ..) =>
        match (Some(github_reply(stdout)) catch { _ => None }) {
          Some(NoRepository) =>
            read(NoRepository) catch {
              _ => Err({ reason: gh_no_answer, })
            }
          _ => Err({ reason: gh_no_answer, })
        }
      TimedOut | Failed(_) | Exited(..) | ExitedBytes(..) =>
        Err({ reason: gh_no_answer, })
    }
    Done(result)
  })
}

///|
fn count_of(json : Json?) -> Int32 raise GhOutputError {
  guard json is Some({ "totalCount": Number(value, ..), .. }) &&
    value >= 0.0 &&
    value <= 1.0e9 &&
    value.floor() == value else {
    raise GhOutputError("a total is missing")
  }
  value.to_int()
}

///|
/// One page of a list: the total, the items and the start of the next page.
priv struct GitHubPage[T] {
  total : Int32
  items : Array[T]
  next : PageCursor?
  /// The end of this page. The next call keeps it when this list is complete and
  /// the other one is not.
  end : PageCursor?
}

///|
fn[T] page_of(
  json : Json?,
  item : (Json) -> T raise GhOutputError,
) -> GitHubPage[T] raise GhOutputError {
  let total = count_of(json)
  guard json
    is Some(
      {
        "pageInfo": { "hasNextPage": more, "endCursor": end, .. },
        "nodes": Array(nodes),
        ..
      },
    ) &&
    nodes.length() <= 100 else {
    raise GhOutputError("a list is not complete")
  }
  let end = match end {
    Null => None
    String(text) =>
      match PageCursor::parse(text) {
        Some(cursor) => Some(cursor)
        None => raise GhOutputError("a page has a wrong end")
      }
    _ => raise GhOutputError("a page has a wrong end")
  }
  let next = match more {
    False => None
    True => {
      guard end is Some(_) && !nodes.is_empty() else {
        raise GhOutputError("a page has no end")
      }
      end
    }
    _ => raise GhOutputError("a list is not complete")
  }
  let items : Array[T] = []
  for node in nodes {
    items.push(item(node))
  }
  { total, items, next, end, }
}

///|
/// One page of a milestone.
priv struct MilestonePage {
  title : String
  locator : MilestoneLocator
  repository : @app.WireRepositorySlug
  state : @app.CounterpartState
  closed_items : Int32
  merged_pulls : Int32
  items : GitHubPage[(OutsideWorkItem, Json)]
  pulls : GitHubPage[(@app.WirePullRequestNumber, Bool, Json)]
}

///|
fn issue_item(json : Json) -> (OutsideWorkItem, Json) raise GhOutputError {
  guard json is { "id": String(id), .. } else {
    raise GhOutputError("an issue has no ID")
  }
  check_github_node(id)
  match OutsideWorkItem::parse(id) {
    Some(item) => (item, json)
    None => raise GhOutputError("an issue has no ID")
  }
}

///|
fn pull_item(
  json : Json,
) -> (@app.WirePullRequestNumber, Bool, Json) raise GhOutputError {
  guard json is { "number": Number(number, ..), "merged": merged, .. } &&
    merged is (True | False) &&
    number >= 1.0 &&
    number <= 1.0e9 &&
    number.floor() == number else {
    raise GhOutputError("a pull request is not complete")
  }
  let number = @app.WirePullRequestNumber(number.to_int()) catch {
    _ => raise GhOutputError("a pull request is not complete")
  }
  (number, merged is True, json)
}

///|
/// Reads one page. `None` when the repository has no such milestone.
fn milestone_page(
  locator : MilestoneLocator,
  repository : Map[String, Json],
) -> MilestonePage? raise GhOutputError {
  guard repository.get("nameWithOwner") is Some(String(name)) &&
    GitHubPlace::parse(name) is Some(place) else {
    raise GhOutputError("the repository has no name")
  }
  let repository_name = @app.WireRepositorySlug(name) catch {
    _ => raise GhOutputError("the repository has no name")
  }
  match repository.get("milestone") {
    Some(Null) => None
    Some(Object(fields)) => {
      guard fields.get("number") is Some(Number(number, ..)) &&
        number == locator.number.to_double() &&
        fields.get("title") is Some(String(title)) &&
        github_label(title) else {
        raise GhOutputError("the milestone is not complete")
      }
      let state : @app.CounterpartState = match fields.get("state") {
        Some(String("OPEN")) => Open
        Some(String("CLOSED")) => Closed
        _ => raise GhOutputError("the milestone has no state")
      }
      Some({
        title,
        locator: { place, number: locator.number, },
        repository: repository_name,
        state,
        closed_items: count_of(fields.get("closedItems")),
        merged_pulls: count_of(fields.get("mergedPulls")),
        items: page_of(fields.get("items"), issue_item),
        pulls: page_of(fields.get("pulls"), pull_item),
      })
    }
    _ => raise GhOutputError("the answer has no milestone")
  }
}

///|
let github_forge : @app.WireForgeHost = @app.WireForgeHost("github.com") catch {
  _ => abort("github.com is a valid host")
}

///|
/// The pages that one read can have: 10 pages of 100 items are the limit of the
/// items.
let milestone_page_limit : Int32 = counterpart_item_limit / 100

///|
/// Reads the page at the two cursors and each page after it. `found` has the
/// items of the earlier pages by a key, so an item that moves between two pages
/// counts one time.
fn read_milestone(
  folder : FolderPath,
  locator : MilestoneLocator,
  items : PageCursor?,
  pulls : PageCursor?,
  found : Map[String, CounterpartItem],
  page_number : Int32,
) -> Inquiry[Result[CounterpartSnapshot, CounterpartFailure]] {
  counterpart_query(folder, milestone_arguments(locator, items, pulls), reply => {
    match reply {
      NoRepository => Err({ reason: gh_no_milestone, })
      Repository(fields) =>
        match milestone_page(locator, fields) {
          Some(page) => Ok(page)
          None => Err({ reason: gh_no_milestone, })
        }
    }
  }).then(result => {
    let page = match result {
      Ok(page) => page
      Err(failure) => return Done(Err(failure))
    }
    let snapshot = (items : CounterpartItems) => CounterpartSnapshot::{
      title: page.title,
      address: page.locator.address(),
      state: page.state,
      totals: {
        work_items: page.items.total,
        closed_work_items: page.closed_items,
        pull_requests: page.pulls.total,
        merged_pull_requests: page.merged_pulls,
      },
      items,
    }
    if page.items.total > counterpart_item_limit ||
      page.pulls.total > counterpart_item_limit {
      return Done(Ok(snapshot(TooMany)))
    }
    // Each resume of an inquiry can run again, so it never changes `found`.
    let found = found.copy()
    for pair in page.items.items {
      let (item, json) = pair
      found["item:\{item.to_string()}"] = describe_item(
        WorkItem(item),
        page.repository,
        json,
        false,
        false,
      )
    }
    for pull in page.pulls.items {
      let (number, merged, json) = pull
      found["pull:\{number.to_int()}"] = describe_item(
        PullRequest(
          forge=github_forge,
          repository=page.repository,
          number~,
          merged~,
        ),
        page.repository,
        json,
        true,
        merged,
      )
    }
    if page.items.next is None && page.pulls.next is None {
      return Done(
        Ok(snapshot(All(ReadOnlyArray::from_array(found.values().collect())))),
      )
    }
    if page_number >= milestone_page_limit {
      // The lists became longer during the read.
      return Done(Err({ reason: gh_no_answer, }))
    }
    read_milestone(
      folder,
      locator,
      if page.items.end is Some(_) {
        page.items.end
      } else {
        items
      },
      if page.pulls.end is Some(_) {
        page.pulls.end
      } else {
        pulls
      },
      found,
      page_number + 1,
    )
  })
}

///|
/// The open milestones of a repository.
fn open_milestones(
  folder : FolderPath,
  place : GitHubPlace,
) -> Inquiry[Result[CounterpartList, CounterpartFailure]] {
  counterpart_query(folder, graphql_arguments(open_milestones_query, place), reply => {
    let repository = match reply {
      Repository(fields) => fields
      NoRepository =>
        return Err({
          reason: "GitHub has no repository `\{place.to_string()}`, or your login cannot see it.",
        })
    }
    guard repository.get("nameWithOwner") is Some(String(name)) &&
      GitHubPlace::parse(name) is Some(place) &&
      repository.get("milestones")
      is Some(
        { "pageInfo": { "hasNextPage": more, .. }, "nodes": Array(nodes), .. },
      ) &&
      more is (True | False) else {
      raise GhOutputError("the list is not complete")
    }
    let choices : Array[@app.CounterpartChoice] = []
    for node in nodes {
      guard node
        is {
          "number": Number(number, ..),
          "title": String(title),
          "dueOn": due,
          ..
        } &&
        github_label(title) &&
        number >= 1.0 &&
        number <= 1.0e9 &&
        number.floor() == number else {
        raise GhOutputError("a milestone is not complete")
      }
      let due = match due {
        Null => None
        String(text) if text.length() >= 10 &&
          @planning.TargetDate::parse(text[:10].to_owned()) is Some(date) =>
          Some(date.to_string())
        _ => raise GhOutputError("a milestone has a wrong date")
      }
      choices.push({
        address: MilestoneLocator::{ place, number: number.to_int(), }
        .address()
        .to_string(),
        title,
        due,
      })
    }
    Ok({
      place: place.to_string(),
      choices: ReadOnlyArray::from_array(choices),
      more: more is True,
    })
  })
}

///|
/// GitHub milestones, read with the GitHub command of the user.
pub struct GitHubMilestones {}

///|
pub fn GitHubMilestones::GitHubMilestones() -> GitHubMilestones {
  GitHubMilestones::{ }
}

///|
pub impl CounterpartSource for GitHubMilestones with fn label(_) {
  "GitHub milestone"
}

///|
pub impl CounterpartSource for GitHubMilestones with fn address(_, address) {
  MilestoneLocator::parse(address.to_string()).map(MilestoneLocator::address)
}

///|
pub impl CounterpartSource for GitHubMilestones with fn read(_, folder, address) {
  match MilestoneLocator::parse(address.to_string()) {
    Some(locator) => read_milestone(folder, locator, None, None, Map([]), 1)
    None => Done(Err({ reason: gh_no_milestone, }))
  }
}

///|
pub impl CounterpartSource for GitHubMilestones with fn choices(_, folder, from) {
  if from is Some(text) {
    return match GitHubPlace::parse(text.trim().to_owned()) {
      Some(place) => open_milestones(folder, place)
      None =>
        Done(
          Err({
            reason: "`\{text}` is not a GitHub repository. Write it as `<owner>/<name>`.",
          }),
        )
    }
  }
  let call = ToolCall(
    program=ToolName::git(),
    args=["config", "--get", "remote.origin.url"],
    cwd=folder,
  )
  Run(call, answer => {
    match answer {
      Exited(code=0, stdout~, ..) if GitHubPlace::of_remote(stdout)
        is Some(place) => open_milestones(folder, place)
      _ =>
        Done(
          Err({
            reason: "The project has no remote `origin` on GitHub. Give the repository as `<owner>/<name>`.",
          }),
        )
    }
  })
}

///|
pub impl CounterpartSource for GitHubMilestones with fn work_item(
  _,
  workspace,
  item,
) {
  Some(IssueKey(workspace, item.to_string()).work_item()) catch {
    _ => None
  }
}
