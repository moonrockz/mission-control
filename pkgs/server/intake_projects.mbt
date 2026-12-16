///|
/// Separate from the issue schema so older servers can still refresh the issue.
#derive(ToJson, FromJson)
priv struct SavedProject {
  schema : Int32
  target : @app.WorkspaceRef
  work_id : @app.WorkItemRef
  issue_id : String
  project : @app.ProjectObservation
  observed_at : @app.UnixMillis
  previous : String?
  accepted : String
}

///|
fn SavedProject::view(self : SavedProject) -> @app.WorkProject {
  {
    work_id: self.work_id,
    issue_id: self.issue_id,
    project: self.project,
    observed_at: self.observed_at,
    confirmation: None,
    replaces: None,
  }
}

///|
fn link_prefix(target : @app.WorkspaceRef, id : @app.WorkItemRef) -> String {
  "project-links-" +
  intake_hash(target.to_json().stringify()) +
  "-" +
  intake_hash(id.to_string()) +
  "-"
}

///|
fn SavedProject::filename(self : SavedProject) -> String {
  link_prefix(self.target, self.work_id) +
  intake_hash(self.project.project_id) +
  ".json"
}

///|
/// Only a tracked issue can be used to read or save Project membership.
priv struct ProjectIssue {
  target : @app.WorkspaceRef
  id : @app.WorkItemRef
  issue_id : String
}

///|
async fn App::saved_projects(
  self : App,
  tracked : ProjectIssue,
  scope : @core.ProjectScope,
) -> Map[String, SavedProject] {
  let saved : Map[String, SavedProject] = Map([])
  let items : Map[String, Bool] = Map([])
  let prefix = link_prefix(tracked.target, tracked.id)
  self.check_work_store()
  for name in @fs.readdir(self.folder.path(), sort=false) {
    if !name.has_prefix(prefix) || !name.has_suffix(".json") {
      continue
    }
    let path = self.folder.file(name)
    guard @fs.kind(path, follow_symlink=false) is Regular &&
      @fs.file_size(path) <= 65536L else {
      fail("invalid project file")
    }
    let raw = @fs.read_file(path).binary()
    guard raw.length() <= 65536 else { fail("project file too large") }
    let json = @json.parse(@utf8.decode(raw), reject_duplicate_keys=true)
    let link : SavedProject = @json.from_json(json)
    let row = link.project
    @core.check_project_observation(row)
    guard link.schema == 1 &&
      link.target == tracked.target &&
      link.work_id == tracked.id &&
      link.issue_id == tracked.issue_id &&
      link.filename() == name &&
      !saved.contains(row.project_id) &&
      !items.contains(row.item_id) &&
      link.previous.map(@app.is_project_reference).unwrap_or(true) &&
      link.observed_at.to_int64() >= 0L &&
      link.accepted == scope.reference(row, link.previous) &&
      json == ToJson::to_json(link) else {
      fail("invalid project record")
    }
    items[row.item_id] = true
    saved[row.project_id] = link
  }
  saved
}

///|
async fn App::project_issue(
  self : App,
  target : @app.WorkspaceRef,
  item : @app.WorkItemRef,
  write~ : Bool,
) -> Result[(ResolvedWorkspace, ProjectIssue), String] noraise {
  if self.is_demo(target.project) {
    return Err(orbit_offline)
  }
  let ws = match self.resolve_sync_workspace(target) {
    Ok(ws) => ws
    Err(reason) => return Err(reason)
  }
  if self.authorize_sync_workspace(ws, Read) is Denied(reason~, ..) {
    return Err(reason)
  }
  if write && self.authorize_sync_workspace(ws, Write) is Denied(reason~, ..) {
    return Err(reason)
  }
  try {
    self.check_work_store()
    guard self.read_work(target, tracked_name(target, item)) is Some(tracked) &&
      tracked.id == item &&
      tracked.source is Issue(issue) else {
      return Err("Choose a tracked GitHub issue in this workspace.")
    }
    Ok((ws, { target, id: item, issue_id: issue.node_id, }))
  } catch {
    _ => Err("Cannot read the tracked issue. Check the instance folder.")
  }
}

///|
async fn App::visible_projects(
  self : App,
  ws : ResolvedWorkspace,
  tracked : ProjectIssue,
) -> Result[ReadOnlyArray[@app.ProjectObservation], String] noraise {
  let lookup = @core.ProjectLookup(tracked.issue_id) catch {
    _ => return Err("Invalid issue ID.")
  }
  match
    answer(
      self.work_sources.project_item_source.project_items(ws.root, lookup),
      self.machine,
    ) {
    Ok(rows) => Ok(rows)
    Err(NotInstalled) =>
      Err(
        "GitHub CLI is unavailable. Use work project list for saved observations.",
      )
    Err(NoLogin) => Err("Sign in to github.com and inspect the projects again.")
    Err(Failed(_)) =>
      Err(
        "Cannot read a complete list of GitHub Projects. Check access and inspect again. The limit is 20 active items and 32 KiB.",
      )
  }
}

///|
async fn App::query_work_projects(
  self : App,
  req : @app.QueryWorkProjects,
) -> @app.WorkProjectsReply noraise {
  let (ws, tracked) = match
    self.project_issue(req.target, req.item, write=false) {
    Ok(pair) => pair
    Err(reason) => return Refused(reason)
  }
  let issue_id = tracked.issue_id
  try {
    let scope = @core.ProjectScope(self.folder, req.target, issue_id)
    let saved = self.saved_projects(tracked, scope)
    if !req.inspect {
      let links = saved.values().map(entry => entry.view()).to_array()
      links.sort_by((a, b) => {
        a.project.project_id.lexical_compare(b.project.project_id)
      })
      return Projects(ReadOnlyArray::from_array(links))
    }
    let rows = match self.visible_projects(ws, tracked) {
      Ok(rows) => rows
      Err(reason) => return Refused(reason)
    }
    let observed_at = (self.now)()
    let previews : Array[@app.WorkProject] = []
    for project in rows {
      let prior = saved.get(project.project_id)
      let replaces = match prior {
        Some(link) if link.project.item_id != project.item_id =>
          Some(link.project.item_id)
        _ => None
      }
      previews.push({
        work_id: req.item,
        issue_id,
        project,
        observed_at,
        replaces,
        confirmation: Some(scope.reference(project, prior.map(p => p.accepted))),
      })
    }
    Projects(ReadOnlyArray::from_array(previews))
  } catch {
    _ =>
      Refused("Cannot read saved GitHub Projects. Check the instance folder.")
  }
}

///|
/// Fetch before locking. Under the lock, load the issue and prior links again.
async fn App::link_work_project(
  self : App,
  req : @app.LinkWorkProject,
) -> @app.WorkProjectsReply noraise {
  let stale : @app.WorkProjectsReply = Refused(
    "Project selection changed. Inspect the issue's projects again.",
  )
  guard @app.is_project_reference(req.expected) else { return stale }
  let (ws, tracked) = match
    self.project_issue(req.target, req.item, write=true) {
    Ok(pair) => pair
    Err(reason) => return Refused(reason)
  }
  let rows = match self.visible_projects(ws, tracked) {
    Ok(rows) => rows
    Err(reason) => return Refused(reason)
  }
  let observed_at = (self.now)()
  let result = self.with_intake_lock(req.target, async fn() -> @app.WorkProjectsReply noraise {
    let (current_ws, current) = match
      self.project_issue(req.target, req.item, write=true) {
      Ok(pair) => pair
      Err(reason) => return Refused(reason)
    }
    let issue_id = current.issue_id
    guard current_ws.root.same_folder(ws.root) && issue_id == tracked.issue_id else {
      return stale
    }
    try {
      let scope = @core.ProjectScope(self.folder, req.target, issue_id)
      let saved = self.saved_projects(current, scope)
      let mut selected : SavedProject? = None
      for project in rows {
        let prior = saved.get(project.project_id)
        match
          scope.decide(
            project,
            prior.map(p => (p.project, p.accepted)),
            req.expected,
          ) {
          Stale => continue
          Retry => {
            guard prior is Some(original) else { return stale }
            return Projects([original.view()])
          }
          Save => {
            guard selected is None else { return stale }
            selected = Some({
              schema: 1,
              target: req.target,
              work_id: req.item,
              issue_id,
              project,
              observed_at,
              previous: prior.map(p => p.accepted),
              accepted: req.expected,
            })
          }
        }
      }
      guard selected is Some(link) else { return stale }
      if saved
        .values()
        .any(p => {
          p.project.project_id != link.project.project_id &&
          p.project.item_id == link.project.item_id
        }) {
        return Refused(
          "This project item already belongs to a different saved project.",
        )
      }
      self.check_work_store()
      write_private(
        self.folder.file(link.filename()),
        ToJson::to_json(link).stringify(),
      )
      Projects([link.view()])
    } catch {
      _ =>
        Refused("Cannot read or save project links. Check the instance folder.")
    }
  })
  match result {
    Ok(reply) => reply
    Err(reason) => Refused(reason)
  }
}
