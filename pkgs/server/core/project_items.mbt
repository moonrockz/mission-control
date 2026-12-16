///|
/// A validated GitHub issue node ID for a bounded project lookup.
pub struct ProjectLookup {
  priv issue : String
}

///|
/// Use the same ID rules for issue tracking and project reads.
pub fn ProjectLookup::ProjectLookup(
  issue : String,
) -> ProjectLookup raise GhOutputError {
  check_github_node(issue)
  { issue, }
}

///|
let projects_query =
  #|query WorkProjects($issue: ID!) {
  #|  node(id: $issue) {
  #|    __typename
  #|    ... on Issue {
  #|      id
  #|      projectItems(first: 20, includeArchived: false) {
  #|        pageInfo { hasNextPage }
  #|        nodes {
  #|          id isArchived
  #|          content { __typename ... on Issue { id } }
  #|          project { id url title }
  #|          status: fieldValueByName(name: "Status") {
  #|            __typename
  #|            ... on ProjectV2ItemFieldSingleSelectValue { name }
  #|          }
  #|        }
  #|      }
  #|    }
  #|  }
  #|}

///|
/// Keep both the query and the node ID literal.
pub fn ProjectLookup::args(self : ProjectLookup) -> Array[String] {
  [
    "api",
    "--hostname",
    "github.com",
    "--method",
    "POST",
    "graphql",
    "-f",
    "query=" + projects_query,
    "-f",
    "issue=" + self.issue,
  ]
}

///|
/// Admit only the exact projection for a valid issue ID.
pub fn is_project_read(args : ReadOnlyArray[String]) -> Bool {
  guard args.length() == 10 && args[9].has_prefix("issue=") else {
    return false
  }
  let lookup = ProjectLookup(args[9][6:].to_owned()) catch { _ => return false }
  args == ReadOnlyArray::from_array(lookup.args())
}

///|
fn project_url(text : String) -> Bool {
  guard text.length() <= 256 &&
    text.split("/").map(s => s.to_owned()).to_array()
    is ["https:", "", "github.com", "orgs" | "users", owner, "projects", digits] &&
    valid_repo_part(owner) &&
    !digits.has_prefix("0") &&
    digits.length() <= 10 else {
    return false
  }
  let n = @string.parse_int(digits) catch { _ => return false }
  n > 0 && n.to_string() == digits
}

///|
fn github_label(text : String) -> Bool {
  text.length() <= 4096 &&
  text.iter().any(c => !c.is_whitespace()) &&
  !text
  .iter()
  .any(c => {
    c.to_int() < 32 ||
    (c.to_int() >= 127 && c.to_int() <= 159) ||
    c.to_int() == 8232 ||
    c.to_int() == 8233
  })
}

///|
/// Check display fields from GitHub, the local store or a server reply.
pub fn check_project_observation(
  row : @app.ProjectObservation,
) -> Unit raise GhOutputError {
  check_github_node(row.project_id)
  check_github_node(row.item_id)
  guard project_url(row.url) && github_label(row.title) else {
    raise GhOutputError("Invalid project title or URL.")
  }
  if row.status is Some(name) && !github_label(name) {
    raise GhOutputError("Invalid project Status.")
  }
}

///|
fn project_status(value : Json?) -> String? raise GhOutputError {
  match value {
    Some(Null) => None
    Some(
      { "__typename": "ProjectV2ItemFieldSingleSelectValue", "name": Null, .. },
    ) => None
    Some(
      {
        "__typename": "ProjectV2ItemFieldSingleSelectValue",
        "name": String(name),
        ..
      },
    ) => Some(name)
    Some({ "__typename": String(kind), .. }) if kind
      is ("ProjectV2ItemFieldDateValue"
      | "ProjectV2ItemFieldIterationValue"
      | "ProjectV2ItemFieldLabelValue"
      | "ProjectV2ItemFieldMilestoneValue"
      | "ProjectV2ItemFieldMultiSelectValue"
      | "ProjectV2ItemFieldNumberValue"
      | "ProjectV2ItemFieldPullRequestValue"
      | "ProjectV2ItemFieldRepositoryValue"
      | "ProjectV2ItemFieldReviewerValue"
      | "ProjectV2ItemFieldTextValue"
      | "ProjectV2ItemFieldUserValue"
      | "ProjectV2ItemIssueFieldValue") => None
    _ => raise GhOutputError("Invalid project field.")
  }
}

///|
/// Reject a partial connection or a mismatched row before offering any choices.
pub fn ProjectLookup::decode(
  self : ProjectLookup,
  text : String,
) -> ReadOnlyArray[@app.ProjectObservation] raise GhOutputError {
  guard text.length() <= 32768 &&
    (Some(@json.parse(text, reject_duplicate_keys=true)) catch { _ => None })
    is Some(Object(root)) &&
    root.get("errors") is (None | Some(Array([]))) &&
    root.get("data")
    is Some(
      {
        "node": {
          "__typename": "Issue",
          "id": String(id),
          "projectItems": {
            "pageInfo": { "hasNextPage": False, .. },
            "nodes": Array(nodes),
            ..
          },
          ..
        },
        ..
      },
    ) &&
    id == self.issue &&
    nodes.length() <= 20 else {
    raise GhOutputError("Expected a complete issue project list.")
  }
  let rows : Array[@app.ProjectObservation] = []
  for node in nodes {
    guard node is Object(fields) &&
      node
      is {
        "id": String(item_id),
        "isArchived": False,
        "content": { "__typename": "Issue", "id": String(issue), .. },
        "project": {
          "id": String(project_id),
          "url": String(url),
          "title": String(title),
          ..
        },
        ..
      } &&
      issue == self.issue &&
      !rows.iter().any(r => r.project_id == project_id || r.item_id == item_id) else {
      raise GhOutputError("Invalid or repeated project item.")
    }
    let row : @app.ProjectObservation = {
      project_id,
      item_id,
      url,
      title,
      status: project_status(fields.get("status")),
    }
    check_project_observation(row)
    rows.push(row)
  }
  rows.sort_by((a, b) => a.project_id.lexical_compare(b.project_id))
  ReadOnlyArray::from_array(rows)
}

///|
/// Read one issue's visible unarchived project items.
pub(open) trait ProjectItemSource {
  fn project_items(Self, FolderPath, ProjectLookup) -> Inquiry[
    Result[ReadOnlyArray[@app.ProjectObservation], GitHubFailure],
  ]
}

///|
pub impl ProjectItemSource for GhCliSource with fn project_items(
  _,
  folder,
  lookup,
) {
  gh_call(folder, lookup.args(), text => lookup.decode(text))
}
