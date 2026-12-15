///|
/// Scope of a confirmation. Never mix observations from different installations.
pub struct ProjectScope {
  priv instance : String
  priv target : @app.WorkspaceRef
  priv work : @app.WorkItemRef
  priv issue : String
}

///|
/// Derive the work identity from the same source as issue tracking.
pub fn ProjectScope::ProjectScope(
  folder : InstanceFolder,
  target : @app.WorkspaceRef,
  issue : String,
) -> ProjectScope raise {
  {
    instance: @runs.sha256_hex(@utf8.encode(folder.path())),
    target,
    work: IssueKey(target, issue).work_item(),
    issue,
  }
}

///|
/// Chain a selection to the last save on that board only. Time is not an input.
pub fn ProjectScope::reference(
  self : ProjectScope,
  row : @app.ProjectObservation,
  previous : String?,
) -> String {
  let fields : Json = [
    "work.project/1",
    ToJson::to_json(self.instance),
    ToJson::to_json(self.target),
    ToJson::to_json(self.work),
    ToJson::to_json(self.issue),
    ToJson::to_json(row.project_id),
    ToJson::to_json(row.url),
    ToJson::to_json(row.title),
    ToJson::to_json(row.item_id),
    ToJson::to_json(row.status),
    ToJson::to_json(previous),
  ]
  @runs.sha256_hex(@utf8.encode(fields.stringify()))
}

///|
/// Decide a fresh selection, retry or refusal without reading the clock.
pub(all) enum ProjectDecision {
  Save
  Retry
  Stale
}

///|
/// A retry must still identify the exact observation that was saved.
pub fn ProjectScope::decide(
  self : ProjectScope,
  row : @app.ProjectObservation,
  prior : (@app.ProjectObservation, String)?,
  expected : String,
) -> ProjectDecision {
  if prior is Some((old, accepted)) && accepted == expected {
    return if old == row { Retry } else { Stale }
  }
  if self.reference(row, prior.map(entry => entry.1)) == expected {
    Save
  } else {
    Stale
  }
}
