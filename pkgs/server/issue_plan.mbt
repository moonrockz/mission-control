///|
/// Keep planning links outside both the shared proposal and the legacy
/// work record. A reservation survives a lost response or a partial create.
#derive(ToJson, FromJson)
priv struct IssueConnection {
  target : @app.WorkspaceRef
  item : @app.WorkItemRef
  slug : String
  receipt : String?
  pending : String?
}

///|
fn issue_prefix(target : @app.WorkspaceRef) -> String {
  "issue-plan-" + intake_hash(target.to_json().stringify()) + "-"
}

///|
fn IssueConnection::filename(self : IssueConnection) -> String {
  issue_prefix(self.target) + intake_hash(self.item.to_string()) + ".json"
}

///|
fn issue_slug(raw : String) -> String raise Refusal {
  guard raw != "archive" && raw.length() <= 100 else {
    raise Refusal("Choose an active OpenSpec change.")
  }
  ignore(
    @intent.IntentKey(raw) catch {
      _ => raise Refusal("Use a lowercase hyphenated change name.")
    },
  )
  @core.validate_sync_slug(raw, Windows) catch {
    _ => raise Refusal("Choose a portable change name.")
  }
}

///|
async fn App::issue_links(
  self : App,
  target : @app.WorkspaceRef,
) -> Map[String, IssueConnection] raise Refusal {
  let out = Map([])
  let slugs = Map([])
  try {
    self.check_work_store()
    for name in @fs.readdir(self.folder.path(), sort=false) {
      if !name.has_prefix(issue_prefix(target)) || !name.has_suffix(".json") {
        continue
      }
      let path = self.folder.file(name)
      guard @fs.kind(path, follow_symlink=false) is Regular &&
        @fs.file_size(path) < 16384L else {
        fail("invalid link")
      }
      let data = @json.parse(
        @utf8.decode(@fs.read_file(path).binary()),
        reject_duplicate_keys=true,
      )
      let link : IssueConnection = @json.from_json(data)
      guard link.target == target &&
        link.filename() == name &&
        issue_slug(link.slug) == link.slug &&
        !slugs.contains(link.slug) &&
        data == ToJson::to_json(link) else {
        fail("ambiguous link")
      }
      slugs[link.slug] = true
      out[link.item.to_string()] = link
    }
    out
  } catch {
    _ =>
      raise Refusal(
        "Check private issue links for conflicts or unreadable files.",
      )
  }
}

///|
/// The server resolves the current account. A request cannot select someone
/// else's private follow records.
async fn App::issue_follow(
  self : App,
  target : @app.WorkspaceRef,
  item : @app.WorkItemRef,
  change : Bool?,
) -> Bool raise Refusal {
  let account = read_stored_setup(self.folder.file("setup.json")).account_id
  guard account is Some(id) else {
    if change is Some(_) {
      raise Refusal("Finish account setup before following an issue.")
    }
    return false
  }
  let key = intake_hash(
    Json::array([
      target.to_json(),
      Json::string(item.to_string()),
      Json::string(id.to_string()),
    ]).stringify(),
  )
  let path = self.folder.file("following-" + key + ".json")
  try {
    self.check_work_store()
    if change is Some(value) {
      write_private(path, Json::boolean(value).stringify())
      return value
    }
    let kind = @fs.kind(path, follow_symlink=false) catch {
      err if is_missing(err) => return false
      err => raise err
    }
    guard kind is Regular && @fs.file_size(path) <= 5L else {
      fail("invalid follow")
    }
    @json.from_json(@json.parse(@utf8.decode(@fs.read_file(path).binary())))
  } catch {
    _ => raise Refusal("Check the private Following record.")
  }
}

///|
fn issue_empty_row(view : @app.WorkView) -> @app.IssuePlanRow {
  {
    pending: false,
    reviewed: false,
    comparison: "",
    work: view,
    followed: false,
    slug: None,
    proposal: None,
    purpose: "",
    scope: "",
    product: None,
    drift: false,
    tasks_done: 0,
    tasks_total: 0,
    pull_request: None,
    ready: false,
    handed_off: false,
    notice: None,
  }
}

///|
fn issue_plan_reply(
  rows : Array[@app.IssuePlanRow],
  host : String,
) -> @app.IssuePlanReply {
  {
    guided: false,
    usage: None,
    host,
    rows: ReadOnlyArray::from_array(rows),
    candidates: [],
    bundles: [],
    preview: None,
    stamp: "",
    sources: [],
    suggestions: [],
    notice: None,
  }
}

///|
async fn App::issue_record(
  self : App,
  ws : ResolvedWorkspace,
  id : @app.WorkItemRef,
) -> Tracked raise Refusal {
  guard self.lookup_work(ws.ws_ref, id) is Ok(record) &&
    record.source is Issue(_) else {
    raise Refusal("Choose a tracked issue in this workspace.")
  }
  record
}

///|
async fn issue_documents(
  root : @core.FolderPath,
  input : @app.IssuePlanRow,
) -> @app.IssuePlanRow raise Refusal {
  let mut row = input
  if row.slug is Some(name) {
    let origin = "openspec/changes/" + issue_slug(name)
    if read_contained_markdown(root, origin + "/proposal.md")
      is Ok(Some((_, text, _))) {
      row = {
        ..row,
        proposal: Some(text),
        purpose: @core.issue_section(text, "Why"),
        scope: @core.issue_section(text, "What Changes"),
      }
    } else {
      row = {
        ..row,
        notice: Some(
          "Proposal unavailable. Check access or restore the change.",
        ),
        drift: true,
      }
    }
    if read_contained_markdown(root, origin + "/tasks.md")
      is Ok(Some((_, text, _))) {
      let mut done = 0
      let mut total = 0
      for line in text.split("\n") {
        let t = line.trim().to_owned().to_lower()
        if t.has_prefix("- [x] ") {
          done += 1
          total += 1
        } else if t.has_prefix("- [ ] ") {
          total += 1
        }
      }
      row = { ..row, tasks_done: done, tasks_total: total, }
    }
  }
  row
}

///|
async fn App::issue_row(
  self : App,
  ws : ResolvedWorkspace,
  record : Tracked,
  connection : IssueConnection?,
) -> @app.IssuePlanRow raise Refusal {
  let work = self.work_detail(record, ws)
  let followed = self.issue_follow(ws.ws_ref, record.id, None)
  let slug = match connection {
    Some(link) => Some(link.slug)
    None => work.delivery.map(d => d.slug)
  }
  let mut row = { ..issue_empty_row(work), followed, slug, }
  if connection is Some({ pending: Some(_), .. }) {
    return {
      ..row,
      pending: true,
      notice: Some("Proposal creation was interrupted. Retry the same preview."),
    }
  }
  row = issue_documents(ws.root, row)
  if work.delivery is Some(d) && d.merge is Some(commit) {
    let state = read_factory_stream(ws.root, d.stream) catch {
      _ => @factory.ChangeState::Unopened
    }
    if state is Closed(_, Merged(commit=rev, pr_url~)) &&
      rev.as_string() == commit &&
      pr_url is Some(url) &&
      url.has_prefix("https://github.com/") {
      row = { ..row, pull_request: pr_url, }
    }
  }
  if record.promotion is Some(p) && p.view.complete {
    guard read_contained_markdown(ws.root, p.view.path)
      is Ok(Some((path, product, digest))) else {
      return {
        ..row,
        drift: true,
        notice: Some(
          "Product Intent unavailable. Check the bundle and refresh.",
        ),
      }
    }
    let doc = @intent.parse_product_intent_document(
      path~,
      raw_text=product,
      default_product_urn=default_product_urn_for(ws),
      exact_digest=digest,
    ) catch {
      _ =>
        return {
          ..row,
          drift: true,
          notice: Some("Check the linked Product Intent."),
        }
    }
    let mut drift = row.drift
    if connection is Some(link) {
      drift = true
      if @intent.parse_intent_sync_frontmatter(path, product) is Some(sync) &&
        sync.origin_path().as_str() == "openspec/changes/" + link.slug &&
        sync.framework() == @intent.AdapterId::openspec() &&
        sync.portable_uri().as_str() == p.uri &&
        read_framework_artifact_snapshot(
          ws.root,
          sync.framework(),
          sync.origin_path(),
        )
        is Ok((files, _)) {
        drift = !self.issue_scope_matches(ws, sync, files[:]) ||
          !issue_review_fingerprint(doc, sync)
      }
    }
    row = {
      ..row,
      product: Some(product),
      drift,
      purpose: doc.purpose(),
      scope: doc.scope(),
      ready: doc.status() is Ready,
    }
    if self.show_ledger_discovery({
        project: record.target.project,
        discovery_id: p.view.discovery,
      })
      is Ready(detail~) &&
      detail.lifecycle is Active &&
      detail.revisions.get(detail.revisions.length() - 1) is Some(r) &&
      r.source_ref.to_string() == p.view.path &&
      r.intent_uri.map(uri => uri.to_string()) == Some(p.uri) &&
      read_contained_markdown_digests(ws.root, p.view.path)
      is Ok(Some((_, current, _, live))) &&
      current == product &&
      (domain_source_digest(r.source_digest) catch { _ => return row })
      is expected &&
      live.for_algorithm(expected.algorithm()) == expected {
      let exact = row.proposal is Some(text) &&
        r.rationale.to_string() ==
        "Review the linked proposal (SHA-256 \{intake_hash(text)}) and Product Intent (\{live.for_algorithm(Sha256)})."
      let reviewed = exact && !drift
      row = {
        ..row,
        reviewed,
        handed_off: reviewed &&
        r.handoff is Some(_) &&
        record.delivery is Some(_),
      }
    }
  }
  {
    ..row,
    comparison: intake_hash(
      ToJson::to_json((record.target, record.id, row.proposal, row.product)).stringify(),
    ),
  }
}

///|
async fn App::issue_workspace(
  self : App,
  target : @app.WorkspaceRef,
  write : Bool,
) -> ResolvedWorkspace raise Refusal {
  let ws = match self.resolve_sync_workspace(target) {
    Ok(ws) => ws
    Err(reason) => raise Refusal(reason)
  }
  if self.authorize_sync_workspace(ws, Read) is Denied(reason~, ..) {
    raise Refusal(reason)
  }
  if write && self.authorize_sync_workspace(ws, Write) is Denied(reason~, ..) {
    raise Refusal(reason)
  }
  ws
}

///|
async fn App::issue_current(
  self : App,
  ws : ResolvedWorkspace,
  id : @app.WorkItemRef,
) -> @app.IssuePlanRow raise Refusal {
  self.issue_row(
    ws,
    self.issue_record(ws, id),
    self.issue_links(ws.ws_ref).get(id.to_string()),
  )
}

///|
async fn App::issue_open(
  self : App,
  ws : ResolvedWorkspace,
  id : @app.WorkItemRef,
) -> @app.IssuePlanReply raise Refusal {
  let row = self.issue_current(ws, id)
  let (_, loaded, _) = self.load_products_under_lock(
    ws.ws_ref.workspace,
    ws.root,
  )
  let candidates = []
  let path = ws.root.child("openspec").child("changes")
  try {
    if @fs.kind(path.to_string(), follow_symlink=false) is Directory &&
      real_path(path).same_folder(path) {
      for name in @fs.readdir(path.to_string(), sort=true) {
        guard (issue_slug(name) catch { _ => continue }) == name else {
          continue
        }
        if read_contained_markdown(
            ws.root,
            "openspec/changes/" + name + "/proposal.md",
          )
          is Ok(Some(_)) {
          candidates.push(name)
        }
      }
    }
  } catch {
    _ => ()
  }
  {
    ..issue_plan_reply([row], self.assist_host_label()),
    candidates: ReadOnlyArray::from_array(candidates),
    bundles: loaded.writable_bundles,
  }
}

///|
async fn App::issue_plan(
  self : App,
  req : @app.IssuePlanRequest,
) -> @app.IssuePlanReply raise Refusal {
  let target = req.target
  if self.is_demo(target.project) {
    return self.orbit_plan(req)
  }
  let host = self.assist_host_label()
  if req.action is Cancel(stamp) {
    let key = "issue:" + stamp
    self.agents.setup_offers.remove(key)
    if self.agents.active_turns.get(key) is Some(turn) {
      turn.request_cancel()
    }
    return issue_plan_reply([], host)
  }
  // An observed refusal retires the request even if access is later restored.
  if req.action is (Suggest(id, context, stamp) | Recheck(id, context, stamp)) {
    return self.issue_assist(req, id, context) catch {
      Refusal(reason) => {
        self.agents.setup_offers.remove("issue:" + stamp)
        raise Refusal(reason)
      }
    }
  }
  let ws = self.issue_workspace(
    target,
    req.action is (Track(_, _) | Preview(_, _) | Confirm(_, _, _)),
  )
  match req.action {
    Inspect(url) | Track(url, _) => {
      guard @core.IssueLocator::parse(url) is Some(_) else {
        raise Refusal("Enter a GitHub issue URL.")
      }
      let result = match req.action {
        Track(_, node) =>
          self.change_work({ target, change: Track(url, node), })
        _ => self.query_work({ target, query: Inspect(url), }, issues_only=true)
      }
      match result {
        Items([view]) =>
          match view.id {
            None => issue_plan_reply([issue_empty_row(view)], host)
            Some(id) => self.issue_open(ws, id)
          }
        Refused(reason) => raise Refusal(reason)
        _ => raise Refusal("Inspect the issue again.")
      }
    }
    List => {
      let rows = []
      let links = self.issue_links(target)
      match self.query_work({ target, query: List, }, issues_only=true) {
        Refused(reason) => raise Refusal(reason)
        Items(items) =>
          for item in items {
            if item.id is Some(id) {
              rows.push(
                self.issue_row(
                  ws,
                  self.issue_record(ws, id),
                  links.get(id.to_string()),
                ),
              )
            }
          }
      }
      issue_plan_reply(rows, host)
    }
    Open(id) => self.issue_open(ws, id)
    Follow(id, value) => {
      ignore(self.issue_record(ws, id))
      ignore(self.issue_follow(target, id, Some(value)))
      self.issue_open(ws, id)
    }
    Preview(id, edit) | Confirm(id, edit, _) => {
      let stamp = match req.action {
        Confirm(_, _, token) => Some(token)
        _ => None
      }
      let (preview, digest) = self.issue_edit(ws, id, edit, stamp)
      let result = self.issue_open(ws, id)
      if stamp is Some(_) {
        { ..result, notice: Some(preview), }
      } else {
        { ..result, preview: Some(preview), stamp: digest, }
      }
    }
    Sources(id, context) | Suggest(id, context, _) | Recheck(id, context, _) =>
      self.issue_assist(req, id, context)
    Cancel(_) => raise Refusal("Request cancelled.")
  }
}

///|
/// KB-first work need only check its own identity. A malformed link on
/// another work item must not prevent independent promotion or publication.
async fn App::has_issue_reservation(
  self : App,
  target : @app.WorkspaceRef,
  item : @app.WorkItemRef,
) -> Bool noraise {
  let link : IssueConnection = {
    target,
    item,
    slug: "",
    receipt: None,
    pending: None,
  }
  try {
    self.check_work_store()
    ignore(@fs.kind(self.folder.file(link.filename()), follow_symlink=false))
    true
  } catch {
    err => !is_missing(err)
  }
}
