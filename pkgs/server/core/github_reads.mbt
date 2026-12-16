///|
fn github_fields(list : @app.GitHubList) -> (String, String) {
  match list {
    Issues => ("hasIssuesEnabled", "issues")
    Discussions => ("hasDiscussionsEnabled", "discussions")
    PullRequests => ("hasPullRequestsEnabled", "pullRequests")
  }
}

///|
/// Only static fields enter the document. Never follow a renamed repository.
pub fn github_query(
  repo : @app.WireRepositorySlug,
  list : @app.GitHubList,
) -> Json {
  let (flag, field) = github_fields(list)
  let path = repo.to_string().split("/").to_array()
  let query = "query($owner:String!,$name:String!){repository(owner:$owner,name:$name,followRenames:false){nameWithOwner visibility \{flag} \{field}(first:1){nodes{id}}}}"
  {
    "query": Json::string(query),
    "variables": {
      "owner": Json::string(path[0].to_owned()),
      "name": Json::string(path[1].to_owned()),
    },
  }
}

///|
/// Treat malformed, partial and null replies as failures, even with HTTP 200.
pub fn github_list_outcome(
  repo : @app.WireRepositorySlug,
  list : @app.GitHubList,
  status : Int32,
  text : String,
) -> @app.GitHubReadOutcome {
  match status {
    401 | 403 | 404 => return Unconfirmed
    200 => ()
    _ => return Unavailable
  }
  guard !@app.json_text_exceeds_depth(text, 16) else { return Unavailable }
  let json = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => return Unavailable
  }
  if json is { "errors": Array(errors), .. } &&
    errors
    .iter()
    .any(e => {
      e is { "type": "RATE_LIMITED" | "INTERNAL" | "SERVICE_UNAVAILABLE", .. }
    }) {
    return Unavailable
  }
  guard json is { "data": { "repository": Object(fields), .. }, .. } &&
    fields.get("nameWithOwner") is Some(String(name)) &&
    name.to_lower() == repo.to_string().to_lower() else {
    return Unconfirmed
  }
  let (flag, field) = github_fields(list)
  if fields.get(flag) is Some(False) {
    return Disabled
  }
  guard !(json is { "errors": _, .. }) &&
    fields.get(flag) is Some(True) &&
    fields.get(field) is Some({ "nodes": Array(nodes), .. }) &&
    (
      nodes.is_empty() ||
      (nodes is [{ "id": String(id), .. }] && !id.is_empty())
    ) else {
    return Unconfirmed
  }
  match fields.get("visibility") {
    Some(String("PUBLIC")) => PublicRead
    Some(String("PRIVATE" | "INTERNAL")) => Readable
    _ => Unconfirmed
  }
}
