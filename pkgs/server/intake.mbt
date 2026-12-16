///|
#derive(ToJson, FromJson)
priv struct Tracked {
  schema : Int32
  target : @app.WorkspaceRef
  id : @app.WorkItemRef
  source : @app.WorkSource
  observed_at : @app.UnixMillis
  promotion : Reservation[@app.WorkSource]?
  delivery : Publication?
}

///|
fn Tracked::view(self : Tracked) -> @app.WorkView {
  {
    id: Some(self.id),
    source: self.source,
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
  let prefix = if action_id(id) {
    action_prefix(target)
  } else if discussion_id(id) {
    @core.DiscussionKey::prefix(target)
  } else {
    @core.IssueKey::prefix(target)
  }
  prefix + intake_hash(id.to_string()) + ".json"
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
  let kind = @fs.kind(path, follow_symlink=false) catch {
    error if is_missing(error) => return None
    error => raise error
  }
  guard kind is Regular else { fail("invalid work record") }
  let record = decode_tracked(
    @json.parse(
      @utf8.decode(@fs.read_file(path).binary()),
      reject_duplicate_keys=true,
    ),
  )
  guard record.target == target &&
    tracked_name(target, record.id) == name &&
    source_id(target, record.source) == record.id else {
    fail("wrong work record")
  }
  if record.promotion is Some(p) {
    guard p.input.item == record.id &&
      source_id(target, p.observation) == record.id &&
      p.discovery.source_ref.to_string() == p.observation.url() &&
      p.view.digest ==
      approval_digest(target, p.input, p.uri, p.discovery, p.draft, p.view.path) &&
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
      check_list_error(d.input.checks) is None &&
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
    encode_tracked(record).stringify(),
  )
}

///|
async fn[T] App::with_intake_lock(
  self : App,
  target : @app.WorkspaceRef,
  body : async () -> T noraise,
) -> Result[T, String] noraise {
  let key = self.folder.file(
    "intake-" + intake_hash(target.project.to_string()),
  )
  with_canonical_workspace_locks(
    self.agents.workspace_apply_locks,
    self.folder.base().locks(),
    [][:],
    index_path=Some(key),
    timeout_ms=intent_sync_lock_timeout_ms,
    body,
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
) -> @app.WorkReply noraise {
  let name = tracked_name(target, id)
  let result = self.with_intake_lock(target, async fn() -> @app.WorkReply noraise {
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
  })
  match result {
    Ok(reply) => reply
    Err(reason) => Refused(reason)
  }
}

///|
async fn App::inspect_source(
  self : App,
  ws : ResolvedWorkspace,
  url : String,
) -> Result[@app.WorkSource, String] noraise {
  if @core.DiscussionLocator::parse(url) is Some(locator) {
    return match
      answer(
        self.work_sources.discussion_source.discussion(ws.root, locator),
        self.machine,
      ) {
      Ok(d) => Ok(Discussion(d))
      Err(NotInstalled) =>
        Err("GitHub CLI is unavailable. Use work list for saved work.")
      Err(NoLogin) =>
        Err("Sign in to github.com before inspecting a Discussion.")
      Err(Failed(_)) =>
        Err(
          "Cannot read this GitHub Discussion. Check access and the Discussion URL.",
        )
    }
  }
  guard @core.IssueLocator::parse(url) is Some(locator) else {
    return Err("Use a github.com issue, Discussion or Actions run URL.")
  }
  match
    answer(self.work_sources.issue_source.issue(ws.root, locator), self.machine) {
    Ok(issue) => Ok(Issue(issue))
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
async fn App::query_work(
  self : App,
  req : @app.QueryIntake,
  issues_only~ : Bool = false,
  actions~ : Bool = false,
) -> @app.WorkReply noraise {
  let target = req.target
  if self.is_demo(target.project) {
    let view = try {
      ignore(self.orbit_workspace(target))
      orbit_view(target)
    } catch {
      Refusal(reason) => return Refused(reason)
    }
    return match req.query {
      List => Items([view])
      Show(id) if Some(id) == view.id => Items([view])
      _ => Refused(orbit_offline)
    }
  }
  let ws = match self.resolve_sync_workspace(target) {
    Ok(w) => w
    Err(reason) => return Refused(reason)
  }
  if self.authorize_sync_workspace(ws, Read) is Denied(reason~, ..) {
    return Refused(reason)
  }
  match req.query {
    Show(id) if !actions && action_id(id) =>
      Refused("Upgrade the client to read GitHub Actions.")
    Preview(input) if !actions && action_id(input.item) =>
      Refused("Upgrade the client to promote GitHub Actions.")
    Inspect(url) if actions && @core.ActionLocator::parse(url) is Some(locator) =>
      self.select_attempt(ws, locator, None)
    Inspect(url) =>
      match self.inspect_source(ws, url) {
        Err(reason) => Refused(reason)
        Ok(source) =>
          Items([
            {
              id: None,
              source,
              observed_at: (self.now)(),
              promotion: None,
              delivery: None,
            },
          ])
      }
    List | Show(_) =>
      try {
        self.check_work_store()
        let issues = @core.IssueKey::prefix(target)
        let discussions = @core.DiscussionKey::prefix(target)
        let failures = action_prefix(target)
        let names = match req.query {
          Show(id) => [tracked_name(target, id)]
          _ =>
            @fs.readdir(self.folder.path(), sort=false).filter(name => {
              (
                name.has_prefix(issues) ||
                (actions && name.has_prefix(failures)) ||
                (!issues_only && name.has_prefix(discussions))
              ) &&
              name.has_suffix(".json")
            })
        }
        names.sort_by((a, b) => a.lexical_compare(b))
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
async fn App::change_work(
  self : App,
  req : @app.ChangeIntake,
  actions~ : Bool = false,
) -> @app.WorkReply noraise {
  if self.is_demo(req.target.project) {
    return Refused(orbit_offline)
  }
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
    Promote(input, _) if !actions && action_id(input.item) =>
      Refused("Upgrade the client to promote GitHub Actions.")
    Materialize(input) if !actions && action_id(input.item) =>
      Refused("Upgrade the client to publish GitHub Actions work.")
    Track(url, expected) if actions &&
      @core.ActionLocator::parse(url) is Some(locator) =>
      self.select_attempt(ws, locator, Some(expected))
    Track(url, expected) => {
      let source = match self.inspect_source(ws, url) {
        Err(reason) => return Refused(reason)
        Ok(issue) => issue
      }
      if source.node_id() != Some(expected) {
        return Refused("Source identity changed. Inspect it again.")
      }
      let id = source_id(target, source) catch {
        _ => return Refused("Invalid work identity.")
      }
      let observed_at = (self.now)()
      self.update_work(target, id, fn(current) {
        match current {
          None =>
            Ok({
              schema: match source {
                Issue(_) => 1
                Discussion(_) => 2
                Actions(_) => return Err("Use a failed attempt.")
              },
              target,
              id,
              source,
              observed_at,
              promotion: None,
              delivery: None,
            })
          Some(old) if old.id == id && old.source.node_id() == Some(expected) =>
            Ok({ ..old, source, observed_at, })
          Some(_) => Err("Work item identity mismatch.")
        }
      })
    }
    Promote(input, digest) => self.promote_work(ws, input, Some(digest))
    Materialize(input) => self.publish_work(ws, input)
  }
}
