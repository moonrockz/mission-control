// Open-closed `WorkSource` port, `GhWorkSource`, workspace-confined
// `JiraFixtureWorkSource`, and pure actor filtering / deduplication / outage
// fold for `list_workspace_work` (design WRK-1).

///|
/// Maximum Jira fixture file size read from a workspace (1 MiB).
pub let max_jira_fixture_bytes : Int32 = 1_048_576

///|
/// Query context passed to every `WorkSource` adapter.
#derive(Eq, Debug)
pub(all) struct WorkQueryContext {
  config : WorkspaceWorkConfig
}

///|
/// Raw normalized work item returned by a `WorkSource` adapter before actor
/// filtering and cross-source deduplication.
#derive(Eq, Debug)
pub(all) struct RawWorkItem {
  id : String
  title : String
  summary : String
  kind : @app.WorkItemKind
  status : String
  source_kind : @app.WorkSourceKind
  external_id : String
  url : String?
  assignee : String?
  assignee_github : String?
  github_node : String?
  assigned_to_actor : Bool
  unassigned_visible : Bool
  activity : String?
  revision : String?
  updated_at : String?
  external_links : ReadOnlyArray[String]
  product_path : String?
  capability_path : String?
  component_path : String?
  linked_documents : ReadOnlyArray[String]
}

///|
/// Outcome of querying one `WorkSource` adapter. `Unavailable` may still carry
/// `actor_login` when authentication succeeded before work retrieval failed.
#derive(Eq, Debug)
pub(all) enum WorkSourceFetchResult {
  Fetched(items~ : ReadOnlyArray[RawWorkItem], actor_login~ : String?)
  Unavailable(reason~ : String, actor_login~ : String?)
  NotConfigured
}

///|
/// Open-closed port for personal work sources (GitHub CLI, Jira fixtures, and
/// future trackers). Adapters describe reads as pure `Inquiry` values.
pub(open) trait WorkSource {
  fn source_kind(Self) -> @app.WorkSourceKind
  fn source_label(Self) -> String
  fn fetch_work(Self, FolderPath, WorkQueryContext) -> Inquiry[
    WorkSourceFetchResult,
  ]
}

///|
/// Errors raised when constructing validated connected-work domain values.
#derive(Eq, Debug)
pub(all) suberror WorkValueError {
  EmptyWorkValue(field~ : String)
  InvalidWorkValue(field~ : String, raw~ : String, reason~ : String)
}

///|
fn has_control_char(text : String) -> Bool {
  for ch in text {
    let code = ch.to_int()
    if code < 0x20 || code == 0x7f {
      return true
    }
  }
  false
}

///|
/// Validated non-empty, control-character-free canonical work external ID
/// (such as `"acme/demo#42"` or `"DEMO-12"`).
#derive(Eq, Debug)
pub struct WorkExternalId {
  priv value : String
}

///|
pub fn WorkExternalId::WorkExternalId(
  raw : String,
) -> WorkExternalId raise WorkValueError {
  let trimmed = raw.trim().to_owned()
  guard !trimmed.is_empty() else { raise EmptyWorkValue(field="external_id") }
  guard !has_control_char(trimmed) else {
    raise InvalidWorkValue(
      field="external_id",
      raw~,
      reason="must not contain control characters",
    )
  }
  { value: trimmed, }
}

///|
pub fn WorkExternalId::to_string(self : WorkExternalId) -> String {
  self.value
}

///|
/// Validated non-empty, control-character-free work actor identifier.
#derive(Eq, Debug)
pub struct WorkActorName {
  priv value : String
}

///|
pub fn WorkActorName::WorkActorName(
  raw : String,
) -> WorkActorName raise WorkValueError {
  let trimmed = raw.trim().to_owned()
  guard !trimmed.is_empty() else { raise EmptyWorkValue(field="actor") }
  guard !has_control_char(trimmed) else {
    raise InvalidWorkValue(
      field="actor",
      raw~,
      reason="must not contain control characters",
    )
  }
  { value: trimmed, }
}

///|
pub fn WorkActorName::to_string(self : WorkActorName) -> String {
  self.value
}

///|
/// GitHub CLI work source adapter (active only when `[work] github_assignments = true`).
pub struct GhWorkSource {}

///|
pub fn GhWorkSource::GhWorkSource() -> GhWorkSource {
  GhWorkSource::{ }
}

///|
/// Jira JSON fixture work source adapter (active only when `[work] jira_fixture` is set).
pub struct JiraFixtureWorkSource {}

///|
pub fn JiraFixtureWorkSource::JiraFixtureWorkSource() -> JiraFixtureWorkSource {
  JiraFixtureWorkSource::{ }
}

///|
let gh_work_issue_fields : String = "id,number,title,url,state,updatedAt,labels,assignees"

///|
let gh_work_pr_fields : String = "number,title,url,state,updatedAt,headRefOid,headRefName,isDraft,labels,body"

///|
fn trim_non_empty(raw : String?) -> String? {
  match raw {
    Some(text) => {
      let t = text.trim().to_owned()
      if t.is_empty() {
        None
      } else {
        Some(t)
      }
    }
    None => None
  }
}

///|
fn json_opt_str(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(String(s)) => trim_non_empty(Some(s))
    _ => None
  }
}

///|
fn json_str_list(
  obj : Map[String, Json],
  key : String,
) -> ReadOnlyArray[String] {
  let out : Array[String] = []
  match obj.get(key) {
    Some(Array(items)) =>
      for item in items {
        if item is String(s) {
          let t = s.trim().to_owned()
          if !t.is_empty() && !out.contains(t) {
            out.push(t)
          }
        }
      }
    _ => ()
  }
  ReadOnlyArray::from_array(out)
}

///|
fn json_opt_bool(obj : Map[String, Json], key : String) -> Bool {
  match obj.get(key) {
    Some(True) => true
    _ => false
  }
}

///|
fn json_int_text(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n.to_int().to_string())
    Some(String(s)) => trim_non_empty(Some(s))
    _ => None
  }
}

///|
fn first_line_summary(raw : String?) -> String {
  match raw {
    None => ""
    Some(text) => {
      for line in text.split("\n") {
        let trimmed = line.trim().to_owned()
        if !trimmed.is_empty() {
          return trimmed
        }
      }
      ""
    }
  }
}

///|
/// Parses `gh api user --jq .login` standard output into a trimmed login.
pub fn parse_gh_user_login(stdout : String) -> String raise GhOutputError {
  let trimmed = stdout.trim().to_owned()
  guard !trimmed.is_empty() else {
    raise GhOutputError("gh api user returned an empty login")
  }
  // Reject multi-line or invalid login strings.
  let login = GitHubLogin(trimmed) catch {
    _ => raise GhOutputError("invalid GitHub login `\{trimmed}`")
  }
  login.to_string()
}

///|
/// Extracts lowercase `owner/repo` from a GitHub issue or pull request URL such
/// as `https://github.com/acme/demo/pull/42`, returning `None` when the URL
/// does not have that structure.
fn github_repo_slug_from_url(url : String?) -> String? {
  guard url is Some(raw) else { return None }
  let trimmed = raw.trim().to_owned()
  let without_scheme = if trimmed.has_prefix("https://") {
    trimmed[8:].to_owned()
  } else if trimmed.has_prefix("http://") {
    trimmed[7:].to_owned()
  } else {
    return None
  }
  let parts : Array[String] = []
  for part in without_scheme.split("/") {
    let seg = part.to_owned()
    if !seg.is_empty() {
      parts.push(seg)
    }
  }
  if parts.length() >= 4 && (parts[3] == "issues" || parts[3] == "pull") {
    let owner = parts[1].to_lower()
    let repo = parts[2].to_lower()
    if !owner.is_empty() && !repo.is_empty() {
      return Some("\{owner}/\{repo}")
    }
  }
  None
}

///|
fn github_canonical_external_id(url : String?, num : String) -> String {
  match github_repo_slug_from_url(url) {
    Some(slug) => "\{slug}#\{num}"
    None => "gh#\{num}"
  }
}

///|
/// Parses recorded `gh issue list --assignee @me --json ...` output into raw
/// work items (`activity = Some("issue-assignment")`, `revision = None`).
pub fn parse_gh_assigned_issues(
  stdout : String,
  login : String,
) -> ReadOnlyArray[RawWorkItem] raise GhOutputError {
  let root = gh_json(stdout)
  let out : Array[RawWorkItem] = []
  for obj in gh_items(root) {
    let num = match json_int_text(obj, "number") {
      Some(n) => n
      None => continue
    }
    let title = json_opt_str(obj, "title").unwrap_or("Issue #\{num}")
    let url = json_opt_str(obj, "url")
    let status = json_opt_str(obj, "state").unwrap_or("OPEN").to_lower()
    let updated_at = json_opt_str(obj, "updatedAt")
    let summary = first_line_summary(json_opt_str(obj, "body"))
    let external_id = github_canonical_external_id(url, num)
    out.push({
      id: external_id,
      title,
      summary,
      kind: Issue,
      status,
      source_kind: GitHub,
      external_id,
      url,
      assignee: Some(login),
      assignee_github: Some(login),
      github_node: json_opt_str(obj, "id"),
      assigned_to_actor: true,
      unassigned_visible: false,
      activity: Some("issue-assignment"),
      revision: None,
      updated_at,
      external_links: [],
      product_path: None,
      capability_path: None,
      component_path: None,
      linked_documents: [],
    })
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Parses recorded `gh pr list --search "is:open assignee:@me" --json ...`
/// output into raw work items (`activity = Some("pull-request-review")`,
/// `revision = Some(headRefOid)` when non-empty).
pub fn parse_gh_assigned_prs(
  stdout : String,
  login : String,
) -> ReadOnlyArray[RawWorkItem] raise GhOutputError {
  let root = gh_json(stdout)
  let out : Array[RawWorkItem] = []
  for obj in gh_items(root) {
    let num = match json_int_text(obj, "number") {
      Some(n) => n
      None => continue
    }
    let title = json_opt_str(obj, "title").unwrap_or("Pull request #\{num}")
    let url = json_opt_str(obj, "url")
    let is_draft = json_opt_bool(obj, "isDraft")
    let status = if is_draft {
      "draft"
    } else {
      json_opt_str(obj, "state").unwrap_or("OPEN").to_lower()
    }
    let updated_at = json_opt_str(obj, "updatedAt")
    let revision = json_opt_str(obj, "headRefOid")
    let summary = first_line_summary(json_opt_str(obj, "body"))
    let external_id = github_canonical_external_id(url, num)
    out.push({
      id: external_id,
      title,
      summary,
      kind: PullRequest,
      status,
      source_kind: GitHub,
      external_id,
      url,
      assignee: Some(login),
      assignee_github: Some(login),
      github_node: None,
      assigned_to_actor: true,
      unassigned_visible: false,
      activity: Some("pull-request-review"),
      revision,
      updated_at,
      external_links: [],
      product_path: None,
      capability_path: None,
      component_path: None,
      linked_documents: [],
    })
  }
  ReadOnlyArray::from_array(out)
}

///|
pub impl WorkSource for GhWorkSource with fn source_kind(_) {
  GitHub
}

///|
pub impl WorkSource for GhWorkSource with fn source_label(_) {
  "GitHub"
}

///|
pub impl WorkSource for GhWorkSource with fn fetch_work(_, workspace_root, ctx) {
  if !ctx.config.github_assignments {
    return Done(NotConfigured)
  }
  gh_call(
    workspace_root,
    ["api", "user", "--jq", ".login"],
    parse_gh_user_login,
  ).then(login_res => {
    match login_res {
      Err(failure) =>
        Done(Unavailable(reason=failure.reason(), actor_login=None))
      Ok(login) =>
        gh_call(
          workspace_root,
          ["issue", "list", "--assignee", "@me", "--json", gh_work_issue_fields],
          text => parse_gh_assigned_issues(text, login),
        ).then(issues_res => {
          match issues_res {
            Err(failure) =>
              Done(
                Unavailable(reason=failure.reason(), actor_login=Some(login)),
              )
            Ok(issues) =>
              gh_call(
                workspace_root,
                [
                  "pr", "list", "--search", "is:open assignee:@me", "--json", gh_work_pr_fields,
                ],
                text => parse_gh_assigned_prs(text, login),
              ).map(prs_res => {
                match prs_res {
                  Err(failure) =>
                    Unavailable(
                      reason=failure.reason(),
                      actor_login=Some(login),
                    )
                  Ok(prs) => {
                    let combined : Array[RawWorkItem] = []
                    for item in issues {
                      combined.push(item)
                    }
                    for item in prs {
                      combined.push(item)
                    }
                    Fetched(
                      items=ReadOnlyArray::from_array(combined),
                      actor_login=Some(login),
                    )
                  }
                }
              })
          }
        })
    }
  })
}

///|
/// Parses a Jira fixture JSON file (`{"items": [...]}` or `[...]`) into raw
/// work items.
pub fn parse_jira_fixture_items(
  text : String,
) -> Result[ReadOnlyArray[RawWorkItem], String] {
  let root = @json.parse(text) catch {
    err => return Err("Jira fixture JSON is invalid: \{err}")
  }
  let raw_array : Array[Json] = match root {
    Array(items) => items
    Object(obj) =>
      match obj.get("items") {
        Some(Array(items)) => items
        _ =>
          return Err(
            "Jira fixture JSON must be an array or an object with an `items` array.",
          )
      }
    _ =>
      return Err(
        "Jira fixture JSON must be an array or an object with an `items` array.",
      )
  }
  let out : Array[RawWorkItem] = []
  for idx, entry in raw_array {
    guard entry is Object(obj) else {
      return Err("Jira fixture item [\{idx}] must be a JSON object.")
    }
    guard json_opt_str(obj, "id") is Some(raw_id) else {
      return Err("Jira fixture item [\{idx}] is missing a non-empty `id`.")
    }
    let id = (WorkExternalId(raw_id) catch {
      _ =>
        return Err(
          "Jira fixture item [\{idx}] has an invalid `id` `\{raw_id}`.",
        )
    }).to_string()
    guard json_opt_str(obj, "title") is Some(title) else {
      return Err("Jira fixture item `\{id}` is missing a non-empty `title`.")
    }
    let kind : @app.WorkItemKind = match json_opt_str(obj, "kind") {
      None => Task
      Some(raw_kind) =>
        match raw_kind.to_lower() {
          "issue" => Issue
          "pr" | "pull_request" | "pull-request" => PullRequest
          "task" | "story" | "bug" => Task
          _ => Custom(raw_kind)
        }
    }
    out.push({
      id,
      title,
      summary: json_opt_str(obj, "summary").unwrap_or(""),
      kind,
      status: json_opt_str(obj, "status").unwrap_or("open"),
      source_kind: JiraFixture,
      external_id: id,
      url: json_opt_str(obj, "url"),
      assignee: json_opt_str(obj, "assignee"),
      assignee_github: json_opt_str(obj, "assignee_github"),
      github_node: None,
      assigned_to_actor: json_opt_bool(obj, "assigned_to_actor"),
      unassigned_visible: json_opt_bool(obj, "unassigned_visible"),
      activity: json_opt_str(obj, "activity"),
      revision: json_opt_str(obj, "revision"),
      updated_at: json_opt_str(obj, "updated_at"),
      external_links: json_str_list(obj, "external_links"),
      product_path: json_opt_str(obj, "product_path"),
      capability_path: json_opt_str(obj, "capability_path"),
      component_path: json_opt_str(obj, "component_path"),
      linked_documents: json_str_list(obj, "linked_documents"),
    })
  }
  Ok(ReadOnlyArray::from_array(out))
}

///|
/// Validates a workspace-relative fixture path using `@app.TreePath`: rejects
/// empty paths, absolute paths, drive letters/colons, backslashes, and `.`/`..`
/// traversal segments.
fn parse_relative_workspace_tree_path(
  rel : String,
  label : String,
) -> Result[@app.TreePath, String] {
  let trimmed = rel.trim().to_owned()
  let parsed = @app.TreePath(trimmed) catch {
    InvalidTreePath(rule~, ..) =>
      return Err(
        match rule {
          Empty => "\{label} must not be empty."
          AbsolutePath | ColonNotAllowed =>
            "\{label} `\{rel}` must be relative to the workspace."
          PathTraversal | DotSegment =>
            "\{label} `\{rel}` must stay inside the workspace root."
          BackslashNotAllowed =>
            "\{label} `\{rel}` must use forward slashes `/`."
          EmptySegment =>
            "\{label} `\{rel}` must not contain empty path segments."
          ControlChar =>
            "\{label} `\{rel}` must not contain control characters."
          TooLong => "\{label} `\{rel}` is too long."
        },
      )
  }
  Ok(parsed)
}

///|
fn parse_fixture_tree_path(rel : String) -> Result[@app.TreePath, String] {
  parse_relative_workspace_tree_path(rel, "Jira fixture path")
}

///|
pub impl WorkSource for JiraFixtureWorkSource with fn source_kind(_) {
  JiraFixture
}

///|
pub impl WorkSource for JiraFixtureWorkSource with fn source_label(_) {
  "Jira fixture"
}

///|
pub impl WorkSource for JiraFixtureWorkSource with fn fetch_work(
  _,
  workspace_root,
  ctx,
) {
  guard ctx.config.jira_fixture is Some(rel_path) else {
    return Done(NotConfigured)
  }
  let tree_path = match parse_fixture_tree_path(rel_path) {
    Ok(p) => p
    Err(reason) => return Done(Unavailable(reason~, actor_login=None))
  }
  let target = workspace_root.join_tree(tree_path)
  RealPath(workspace_root, root_ans => {
    guard root_ans is Resolved(real_root) else {
      return Done(
        Unavailable(
          reason="Workspace root could not be resolved to verify Jira fixture containment.",
          actor_login=None,
        ),
      )
    }
    RealPath(target, target_ans => {
      match target_ans {
        Missing =>
          Done(
            Unavailable(
              reason="Jira fixture `\{rel_path}` was not found.",
              actor_login=None,
            ),
          )
        TimedOut =>
          Done(
            Unavailable(
              reason="Timed out resolving Jira fixture `\{rel_path}`.",
              actor_login=None,
            ),
          )
        Failed(err) =>
          Done(
            Unavailable(
              reason="Cannot resolve Jira fixture `\{rel_path}`: \{err}",
              actor_login=None,
            ),
          )
        Resolved(real_target) => {
          guard real_root.contains(real_target) else {
            return Done(
              Unavailable(
                reason="Jira fixture `\{rel_path}` escapes the workspace root.",
                actor_login=None,
              ),
            )
          }
          ReadFileUpTo(real_target, ReadLimit::locked(max_jira_fixture_bytes), read_ans => {
            let result : WorkSourceFetchResult = match read_ans {
              Missing =>
                Unavailable(
                  reason="Jira fixture `\{rel_path}` was not found.",
                  actor_login=None,
                )
              TooLarge =>
                Unavailable(
                  reason="Jira fixture `\{rel_path}` exceeds the 1 MiB size limit.",
                  actor_login=None,
                )
              TimedOut =>
                Unavailable(
                  reason="Timed out reading Jira fixture `\{rel_path}`.",
                  actor_login=None,
                )
              Failed(err) =>
                Unavailable(
                  reason="Cannot read Jira fixture `\{rel_path}`: \{err}",
                  actor_login=None,
                )
              Found(content) =>
                match parse_jira_fixture_items(content) {
                  Ok(items) => Fetched(items~, actor_login=None)
                  Err(reason) => Unavailable(reason~, actor_login=None)
                }
            }
            Done(result)
          })
        }
      }
    })
  })
}

///|
/// Strict known-actor matcher: matches only explicit `assignee` or
/// `assignee_github` fields. Visibility flags (`assigned_to_actor`,
/// `unassigned_visible`) apply only to the unknown-actor read-only path.
fn actor_matches(raw : RawWorkItem, actor_lower : String) -> Bool {
  match raw.assignee {
    Some(a) if a.trim().to_owned().to_lower() == actor_lower => return true
    _ => ()
  }
  match raw.assignee_github {
    Some(g) if g.trim().to_owned().to_lower() == actor_lower => return true
    _ => ()
  }
  false
}

///|
fn pick_fresher_timestamp(a : String?, b : String?) -> String? {
  match (a, b) {
    (None, None) => None
    (Some(x), None) => Some(x)
    (None, Some(y)) => Some(y)
    (Some(x), Some(y)) =>
      if y.lexical_compare(x) > 0 {
        Some(y)
      } else {
        Some(x)
      }
  }
}

///|
fn first_some(a : String?, b : String?) -> String? {
  match a {
    Some(_) => a
    None => b
  }
}

///|
fn merge_source_links(
  a : ReadOnlyArray[@app.WorkItemSourceLink],
  b : ReadOnlyArray[@app.WorkItemSourceLink],
) -> ReadOnlyArray[@app.WorkItemSourceLink] {
  let out : Array[@app.WorkItemSourceLink] = []
  for l in a {
    if !out.contains(l) {
      out.push(l)
    }
  }
  for l in b {
    if !out.contains(l) {
      out.push(l)
    }
  }
  out.sort_by(@app.WorkItemSourceLink::compare)
  ReadOnlyArray::from_array(out)
}

///|
fn merge_string_arrays(
  a : ReadOnlyArray[String],
  b : ReadOnlyArray[String],
) -> ReadOnlyArray[String] {
  let out : Array[String] = []
  for s in a {
    if !out.contains(s) {
      out.push(s)
    }
  }
  for s in b {
    if !out.contains(s) {
      out.push(s)
    }
  }
  out.sort_by(code_point_compare)
  ReadOnlyArray::from_array(out)
}

///|
priv struct MergedEntry {
  item : @app.WorkItem
  external_links : ReadOnlyArray[String]
}

///|
fn same_non_empty_opt(a : String?, b : String?) -> Bool {
  match (a, b) {
    (Some(x), Some(y)) => {
      let tx = x.trim().to_owned()
      let ty = y.trim().to_owned()
      !tx.is_empty() && tx == ty
    }
    _ => false
  }
}

///|
fn links_contain_id(links : ReadOnlyArray[String], id : String) -> Bool {
  let needle = id.trim().to_owned().to_lower()
  if needle.is_empty() {
    return false
  }
  links.iter().any(l => l.trim().to_owned().to_lower() == needle)
}

///|
fn entry_links_to(a : MergedEntry, b : MergedEntry) -> Bool {
  if links_contain_id(a.external_links, b.item.external_id) {
    return true
  }
  if b.item.source_kind is GitHub {
    match b.item.external_id.rev_find("#") {
      Some(at) if at > 0 => {
        let bare = "gh" + b.item.external_id[at:].to_owned()
        if links_contain_id(a.external_links, bare) {
          return true
        }
      }
      _ => ()
    }
  }
  match b.item.url {
    Some(u) => links_contain_id(a.external_links, u)
    None => false
  }
}

///|
fn can_cross_source_merge(a : MergedEntry, b : MergedEntry) -> Bool {
  if a.item.source_kind == b.item.source_kind {
    return false
  }
  let explicit_link = entry_links_to(a, b) || entry_links_to(b, a)
  if !explicit_link {
    return false
  }
  same_non_empty_opt(a.item.activity, b.item.activity) &&
  same_non_empty_opt(a.item.revision, b.item.revision)
}

///|
fn combine_entries(a : MergedEntry, b : MergedEntry) -> MergedEntry {
  // Prefer Jira/explicit tracker metadata when present, keeping freshest
  // updated_at and union of source links and linked documents.
  let b_fresher = match (a.item.updated_at, b.item.updated_at) {
    (Some(ts_a), Some(ts_b)) => ts_b.lexical_compare(ts_a) > 0
    (None, Some(_)) => true
    _ => false
  }
  let primary = if a.item.source_kind == b.item.source_kind {
    if b_fresher {
      b.item
    } else {
      a.item
    }
  } else if a.item.source_kind is JiraFixture {
    a.item
  } else if b.item.source_kind is JiraFixture {
    b.item
  } else if b_fresher {
    b.item
  } else {
    a.item
  }
  let secondary = if primary == a.item { b.item } else { a.item }
  let merged_item : @app.WorkItem = {
    id: primary.id,
    title: if primary.title.is_empty() {
      secondary.title
    } else {
      primary.title
    },
    summary: if primary.summary.is_empty() {
      secondary.summary
    } else {
      primary.summary
    },
    kind: primary.kind,
    status: primary.status,
    source_kind: primary.source_kind,
    external_id: primary.external_id,
    url: first_some(primary.url, secondary.url),
    assignee: first_some(primary.assignee, secondary.assignee),
    activity: first_some(primary.activity, secondary.activity),
    revision: first_some(primary.revision, secondary.revision),
    updated_at: pick_fresher_timestamp(primary.updated_at, secondary.updated_at),
    read_only: primary.read_only && secondary.read_only,
    github_node: first_some(primary.github_node, secondary.github_node),
    linked_sources: merge_source_links(
      primary.linked_sources,
      secondary.linked_sources,
    ),
    product_path: first_some(primary.product_path, secondary.product_path),
    capability_path: first_some(
      primary.capability_path,
      secondary.capability_path,
    ),
    component_path: first_some(primary.component_path, secondary.component_path),
    linked_documents: merge_string_arrays(
      primary.linked_documents,
      secondary.linked_documents,
    ),
    policy: match primary.policy {
      Some(_) => primary.policy
      None => secondary.policy
    },
  }
  {
    item: merged_item,
    external_links: merge_string_arrays(a.external_links, b.external_links),
  }
}

///|
/// Pure fold combining raw results from all registered `WorkSource` adapters
/// into a deterministic `WorkspaceWorkReport`:
/// - Resolves `WorkActorSummary` (authenticated login > `[work] actor` > read-only).
/// - Filters items to the known actor, or read-only visible items when actor is unknown.
/// - Performs same-source deduplication on `(source_kind, external_id)`.
/// - Performs cross-source deduplication ONLY on explicit `external_links` +
///   matching non-empty `activity` + matching non-empty `revision`.
/// - Evaluates configured `[policy.baseline]` and `[[policy.activities]]` rules
///   against each item's `activity` when `policy_rules` is provided.
/// - Preserves per-source `Available` / `Unavailable` / `NotConfigured` status
///   so one source's outage never hides another source's items.
pub fn fold_workspace_work(
  workspace_id : @app.WorkspaceId,
  config : WorkspaceWorkConfig,
  results : ReadOnlyArray[(@app.WorkSourceKind, String, WorkSourceFetchResult)],
  policy_rules~ : ReadOnlyArray[@product.PolicyRule] = [],
) -> @app.WorkspaceWorkReport {
  let configured = config.has_configured_sources()
  let auth_sources : Array[@app.WorkSourceKind] = []
  let mut auth_login : String? = None
  for entry in results {
    let (kind, _, res) = entry
    let found_login : String? = match res {
      Fetched(actor_login~, ..) => actor_login
      Unavailable(actor_login~, ..) => actor_login
      NotConfigured => None
    }
    if found_login is Some(login) {
      if auth_login is None {
        auth_login = Some(login)
      }
      if !auth_sources.contains(kind) {
        auth_sources.push(kind)
      }
    }
  }
  let actor : @app.WorkActorSummary = match auth_login {
    Some(login) =>
      Authenticated(login~, sources=ReadOnlyArray::from_array(auth_sources))
    None =>
      match config.actor {
        Some(configured_actor) => ConfiguredActor(actor=configured_actor)
        None =>
          if !configured {
            NotRequired
          } else {
            ReadOnly(
              reason="No authenticated actor login or `[work] actor` is configured; showing read-only visible items only.",
            )
          }
      }
  }
  let known_actor_lower : String? = match actor {
    Authenticated(login~, ..) => Some(login.trim().to_owned().to_lower())
    ConfiguredActor(actor=a) => Some(a.trim().to_owned().to_lower())
    ReadOnly(..) | NotRequired => None
  }

  let source_reports : Array[@app.WorkSourceReport] = []
  let filtered_entries : Array[MergedEntry] = []
  for entry in results {
    let (kind, label, res) = entry
    match res {
      NotConfigured =>
        source_reports.push({ kind, label, status: NotConfigured, })
      Unavailable(reason~, ..) =>
        source_reports.push({ kind, label, status: Unavailable(reason~), })
      Fetched(items~, ..) => {
        let mut kept_count = 0
        for raw in items {
          let (keep, read_only) : (Bool, Bool) = match known_actor_lower {
            Some(actor_lower) => (actor_matches(raw, actor_lower), false)
            None => (raw.assigned_to_actor || raw.unassigned_visible, true)
          }
          if !keep {
            continue
          }
          kept_count += 1
          let work_item : @app.WorkItem = {
            id: raw.id,
            title: raw.title,
            summary: raw.summary,
            kind: raw.kind,
            status: raw.status,
            source_kind: raw.source_kind,
            external_id: raw.external_id,
            url: raw.url,
            assignee: raw.assignee,
            activity: raw.activity,
            revision: raw.revision,
            updated_at: raw.updated_at,
            read_only,
            github_node: raw.github_node,
            linked_sources: [
              {
                source_kind: raw.source_kind,
                external_id: raw.external_id,
                url: raw.url,
              },
            ],
            product_path: raw.product_path,
            capability_path: raw.capability_path,
            component_path: raw.component_path,
            linked_documents: raw.linked_documents,
            policy: None,
          }
          filtered_entries.push({
            item: work_item,
            external_links: raw.external_links,
          })
        }
        source_reports.push({
          kind,
          label,
          status: Available(item_count=kept_count),
        })
      }
    }
  }

  // Same-source + cross-source deduplication fold.
  let merged : Array[MergedEntry] = []
  for candidate in filtered_entries {
    let mut merged_into = false
    for i in 0..<merged.length() {
      let existing = merged[i]
      let same_src = existing.item.source_kind == candidate.item.source_kind &&
        existing.item.external_id == candidate.item.external_id
      if same_src || can_cross_source_merge(existing, candidate) {
        merged[i] = combine_entries(existing, candidate)
        merged_into = true
        break
      }
    }
    if !merged_into {
      merged.push(candidate)
    }
  }

  let final_items : Array[@app.WorkItem] = merged.map(m => {
    let item = m.item
    if policy_rules.is_empty() {
      item
    } else {
      let eval = @product.evaluate_policy(policy_rules, {
        suite: None,
        product: item.product_path,
        component: item.component_path,
        capability: item.capability_path,
        source_paths: [],
        activity: item.activity,
        classifications: [],
      })
      { ..item, policy: Some(policy_summary_of_evaluation(eval)), }
    }
  })
  final_items.sort_by(@app.WorkItem::compare)
  {
    workspace: workspace_id,
    configured,
    actor,
    sources: ReadOnlyArray::from_array(source_reports),
    items: ReadOnlyArray::from_array(final_items),
    problems: config.problems,
  }
}

///|
/// Default registered personal work sources (`GhWorkSource` and
/// `JiraFixtureWorkSource`).
pub fn default_work_sources() -> ReadOnlyArray[&WorkSource] {
  [GhWorkSource(), JiraFixtureWorkSource()]
}

///|
/// Pure `Inquiry` reading `[work]` and `[policy]` from layered
/// `mission-control.toml` / `mission-control.local.toml`, querying all
/// `sources`, and folding the deterministic `WorkspaceWorkReport`.
pub fn inspect_workspace_work(
  workspace_id : @app.WorkspaceId,
  workspace_root : FolderPath,
  sources~ : ReadOnlyArray[&WorkSource] = default_work_sources(),
) -> Inquiry[@app.WorkspaceWorkReport] {
  read_workspace_layered_config_files(workspace_root).then(files => {
    let config = parse_workspace_work_config(files[:])
    let policy_config = parse_workspace_policy_config(files[:])
    let policy_rules = policy_config.all_rules()
    let ctx : WorkQueryContext = { config, }
    fn step(
      idx : Int32,
      acc : Array[(@app.WorkSourceKind, String, WorkSourceFetchResult)],
    ) -> Inquiry[@app.WorkspaceWorkReport] {
      if idx >= sources.length() {
        return Done(
          fold_workspace_work(
            workspace_id,
            config,
            ReadOnlyArray::from_array(acc),
            policy_rules~,
          ),
        )
      }
      let src = sources[idx]
      src
      .fetch_work(workspace_root, ctx)
      .then(res => {
        acc.push((src.source_kind(), src.source_label(), res))
        step(idx + 1, acc)
      })
    }
    step(0, [])
  })
}

///|
pub extend WorkValueError with Eq::{not_equal, equal}

///|
pub extend WorkValueError with @debug.Debug::{to_repr}

///|
pub extend WorkExternalId with Eq::{not_equal, equal}

///|
pub extend WorkExternalId with @debug.Debug::{to_repr}

///|
pub extend WorkActorName with Eq::{not_equal, equal}

///|
pub extend WorkActorName with @debug.Debug::{to_repr}

///|
pub extend WorkQueryContext with Eq::{not_equal, equal}

///|
pub extend WorkQueryContext with @debug.Debug::{to_repr}

///|
pub extend RawWorkItem with Eq::{not_equal, equal}

///|
pub extend RawWorkItem with @debug.Debug::{to_repr}

///|
pub extend WorkSourceFetchResult with Eq::{not_equal, equal}

///|
pub extend WorkSourceFetchResult with @debug.Debug::{to_repr}
