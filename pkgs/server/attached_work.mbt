///|
/// Use the same walk as the totals. A mapping and a ledger link can name the
/// same work item. The platform has its most recent title and state.
fn collect_attachments(
  work : @workflow_ledger.ContributingWork,
  tracked : Map[String, @app.WorkView],
  outside : Map[String, @app.AttachedWork],
  rows : Array[@app.AttachedWork],
) -> Unit {
  for entity in work.work_items {
    if outside.get(entity.work_key()) is Some(item) {
      rows.push(item)
      continue
    }
    guard entity is WorkItem(work_item_id~, ..) else { continue }
    let key = work_item_id.as_str()
    let known = tracked.get(key)
    let status : @app.AttachedStatus = match known {
      Some({ source: Issue(issue), .. }) =>
        match issue.state {
          "OPEN" | "open" => Open
          "CLOSED" | "closed" => Closed
          _ => Unknown
        }
      _ => Unknown
    }
    rows.push({
      reference: key,
      title: known.map(item => item.source.title()).unwrap_or(key),
      source: if known is Some(_) {
        "Tracked work"
      } else {
        "Ledger"
      },
      url: known.map(item => item.source.url()),
      status,
      pull_request: false,
    })
  }
  for index, entity in work.pull_requests {
    let key = entity.work_key()
    let status : @app.AttachedStatus = match work.pull_states[index] {
      Some(Merged) => Merged
      Some(ClosedUnmerged) => Closed
      Some(Open) => Open
      None => Unknown
    }
    if outside.get(key) is Some(pr) {
      rows.push(if status is Merged { { ..pr, status: Merged, } } else { pr })
      continue
    }
    guard entity is PullRequest(repository~, number~, ..) else { continue }
    let reference = "\{repository.as_str()}#\{number.to_int()}"
    let url = pull_request_url(@workflow_ledger.entity_to_wire(entity)) catch {
      _ => None
    }
    rows.push({
      reference,
      title: reference,
      source: "Ledger",
      url,
      status,
      pull_request: true,
    })
  }
}
