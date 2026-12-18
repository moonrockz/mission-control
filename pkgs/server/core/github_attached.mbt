///|
/// One page has up to 100 issues and 100 pull requests with their titles.
pub let counterpart_page_bytes : Int32 = 524288

///|
/// Keep the identity even when a platform gives no display fields.
fn describe_item(
  item : CounterpartItem,
  repository : @app.WireRepositorySlug,
  json : Json,
  pull : Bool,
  merged : Bool,
) -> CounterpartItem {
  guard json is { "title": String(title), "number": Number(n, ..), .. } &&
    github_label(title) &&
    n >= 1.0 &&
    n <= 1.0e9 &&
    n.floor() == n else {
    return item
  }
  let number = n.to_int()
  let path = if pull { "pull" } else { "issues" }
  let status : @app.AttachedStatus = if merged {
    Merged
  } else {
    match json {
      { "state": String("OPEN"), .. } => Open
      { "state": String("CLOSED"), .. } => Closed
      _ => Unknown
    }
  }
  Described(item, {
    title,
    reference: "\{repository.to_string()}#\{number}",
    source: "GitHub milestone",
    url: Some("https://github.com/\{repository.to_string()}/\{path}/\{number}"),
    status,
    pull_request: pull,
  })
}
