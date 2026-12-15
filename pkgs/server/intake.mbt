///|
#derive(ToJson, FromJson)
priv struct Tracked {
  schema : Int32
  target : @app.WorkspaceRef
  id : @app.WorkItemRef
  issue : @app.IssueSnapshot
  observed_at : @app.UnixMillis
  promotion : Reservation?
  delivery : Publication?
}

///|
fn Tracked::view(self : Tracked) -> @app.IntakeView {
  {
    id: Some(self.id),
    issue: self.issue,
    observed_at: self.observed_at,
    promotion: self.promotion.map(p => p.view),
    delivery: match self.delivery {
      Some(d) if d.published => Some(d.view())
      _ => None
    },
  }
}

///|
fn intake_hash(value : String) -> String {
  @runs.sha256_hex(@utf8.encode(value))
}

///|
fn tracked_name(target : @app.WorkspaceRef, id : @app.WorkItemRef) -> String {
  @core.IssueKey::prefix(target) + intake_hash(id.to_string()) + ".json"
}

///|
async fn App::check_work_store(self : App) -> Unit {
  ignore(
    verify_folder_outside_git_with(
      @core.FolderPath(self.folder.path(), self.folder.platform()),
      self.registered_roots.val,
      os_containment_probe(),
    ),
  )
}

///|
async fn App::read_work(
  self : App,
  target : @app.WorkspaceRef,
  name : String,
) -> Tracked? {
  let path = self.folder.file(name)
  if !@fs.exists(path) {
    return None
  }
  guard @fs.kind(path, follow_symlink=false) is Regular else {
    fail("invalid work record")
  }
  let record : Tracked = @json.from_json(
    @json.parse(@utf8.decode(@fs.read_file(path).binary())),
  )
  guard record.schema == 1 &&
    record.target == target &&
    tracked_name(target, record.id) == name &&
    @core.IssueKey(target, record.issue.node_id).work_item() == record.id else {
    fail("wrong work record")
  }
  if record.promotion is Some(p) {
    guard p.input.item == record.id &&
      p.observation.node_id == record.issue.node_id &&
      p.discovery.project == target.project &&
      p.view.discovery == p.discovery.discovery_id &&
      @core.join_bundle_and_doc_rel(p.input.bundle, p.input.slug + ".md")
      is Ok(rel) &&
      rel.as_str() == p.view.path &&
      p.view.preview is None else {
      fail("invalid promotion")
    }
  }
  if record.delivery is Some(d) {
    guard record.promotion is Some(p) &&
      p.view.complete &&
      d.input.item == record.id &&
      d.handoff.workspace == Some(target) &&
      d.handoff.intent_uri.to_string() == p.uri &&
      d.handoff.revision == d.input.revision &&
      !d.input.checks.is_empty() &&
      (!d.published || d.link is Some(_)) else {
      fail("invalid publication")
    }
    if d.link is Some(link) &&
      (
        link.product_path != p.view.path ||
        link.portable_uri != p.uri ||
        link.origin_path != "openspec/changes/" + d.input.slug ||
        !d.outputs.contains(p.view.path)
      ) {
      fail("invalid delivery link")
    }
  }
  Some(record)
}

///|
async fn App::save_work(self : App, record : Tracked) -> Unit {
  self.check_work_store()
  write_private(
    self.folder.file(tracked_name(record.target, record.id)),
    ToJson::to_json(record).stringify(),
  )
}

///|
/// Serialize private record updates only. Never wait for a workspace or
/// discovery lock from inside this callback.
async fn App::update_work(
  self : App,
  target : @app.WorkspaceRef,
  id : @app.WorkItemRef,
  update : (Tracked?) -> Result[Tracked, String],
) -> @app.IntakeReply noraise {
  let name = tracked_name(target, id)
  let key = self.folder.file(
    "intake-" + intake_hash(target.project.to_string()),
  )
  let result = with_canonical_workspace_locks(
    self.agents.workspace_apply_locks,
    self.folder.base().locks(),
    [][:],
    index_path=Some(key),
    timeout_ms=intent_sync_lock_timeout_ms,
    async fn() -> @app.IntakeReply noraise {
      try {
        self.check_work_store()
        let current = self.read_work(target, name)
        match update(current) {
          Err(reason) => Refused(reason)
          Ok(next) => {
            self.save_work(next)
            Items([next.view()])
          }
        }
      } catch {
        _ =>
          Refused(
            "Cannot read or save private work records. Check the instance folder.",
          )
      }
    },
  )
  match result {
    Ok(reply) => reply
    Err(reason) => Refused(reason)
  }
}

///|
async fn App::inspect_issue(
  self : App,
  ws : ResolvedWorkspace,
  url : String,
) -> Result[@app.IssueSnapshot, String] noraise {
  guard @core.IssueLocator::parse(url) is Some(locator) else {
    return Err("Use https://github.com/OWNER/REPO/issues/NUMBER")
  }
  match answer(self.issue_source.issue(ws.root, locator), self.machine) {
    Ok(issue) => Ok(issue)
    Err(PullRequest) =>
      Err("This URL identifies a pull request. Choose a GitHub issue.")
    Err(Unavailable(NotInstalled)) =>
      Err("GitHub CLI is unavailable. Use work list for saved issues.")
    Err(Unavailable(NoLogin)) =>
      Err("Sign in to github.com before inspecting an issue.")
    Err(Unavailable(Failed(_))) =>
      Err("Cannot read this GitHub issue. Check access and the issue URL.")
  }
}

///|
async fn App::query_intake(
  self : App,
  req : @app.QueryIntake,
) -> @app.IntakeReply noraise {
  let target = req.target
  let ws = match self.resolve_sync_workspace(target) {
    Ok(w) => w
    Err(reason) => return Refused(reason)
  }
  if self.authorize_sync_workspace(ws, Read) is Denied(reason~, ..) {
    return Refused(reason)
  }
  match req.query {
    Inspect(url) =>
      match self.inspect_issue(ws, url) {
        Err(reason) => Refused(reason)
        Ok(issue) =>
          Items([
            {
              id: None,
              issue,
              observed_at: (self.now)(),
              promotion: None,
              delivery: None,
            },
          ])
      }
    List | Show(_) =>
      try {
        self.check_work_store()
        let names = match req.query {
          Show(id) => [tracked_name(target, id)]
          _ =>
            @fs.readdir(self.folder.path(), sort=true).filter(name => {
              name.has_prefix(@core.IssueKey::prefix(target)) &&
              name.has_suffix(".json")
            })
        }
        let items = []
        for name in names {
          guard self.read_work(target, name) is Some(record) else {
            return Refused("Unknown work item in this workspace.")
          }
          if req.query is Show(id) && record.id != id {
            return Refused("Work item identity mismatch.")
          }
          items.push(
            if req.query is List {
              record.view()
            } else {
              self.work_detail(record, ws)
            },
          )
        }
        Items(items)
      } catch {
        _ => Refused("Cannot read private work records.")
      }
    Preview(input) => self.promote_work(ws, input, None)
  }
}

///|
async fn App::change_intake(
  self : App,
  req : @app.ChangeIntake,
) -> @app.IntakeReply noraise {
  let target = req.target
  let ws = match self.resolve_sync_workspace(target) {
    Ok(w) => w
    Err(reason) => return Refused(reason)
  }
  if self.authorize_sync_workspace(ws, Read) is Denied(reason~, ..) {
    return Refused(reason)
  }
  if self.authorize_sync_workspace(ws, Write) is Denied(reason~, ..) {
    return Refused(reason)
  }
  match req.change {
    Track(url, expected) => {
      let issue = match self.inspect_issue(ws, url) {
        Err(reason) => return Refused(reason)
        Ok(issue) => issue
      }
      if issue.node_id != expected {
        return Refused("Issue identity changed. Inspect it again.")
      }
      let id = @core.IssueKey(target, expected).work_item() catch {
        _ => return Refused("Invalid work identity.")
      }
      let observed_at = (self.now)()
      self.update_work(target, id, fn(current) {
        match current {
          None =>
            Ok({
              schema: 1,
              target,
              id,
              issue,
              observed_at,
              promotion: None,
              delivery: None,
            })
          Some(old) if old.id == id && old.issue.node_id == expected =>
            Ok({ ..old, issue, observed_at, })
          Some(_) => Err("Work item identity mismatch.")
        }
      })
    }
    Promote(input, digest) => self.promote_work(ws, input, Some(digest))
    Materialize(input) => self.publish_work(ws, input)
  }
}
