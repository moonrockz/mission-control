///|
/// Match Markdown destinations, not prose, images or code. Never follow a link.
fn setup_readme_products(
  text : String,
  catalog : ReadOnlyArray[@app.SetupProduct],
) -> ReadOnlyArray[Int32] {
  let doc = @okf.Document(
    @okf.BundlePath("README.md"),
    @okf.StorePath("README.md"),
    text,
  ) catch {
    _ => return []
  }
  let paths : Map[String, Bool] = Map([])
  for link in doc.links() {
    if link.kind is Relative {
      let raw = link.path_part()
      paths[raw.strip_prefix("./").map(p => p.to_owned()).unwrap_or(raw)] = true
    }
  }
  let matches = []
  for i, product in catalog {
    if product.source is Some(source) &&
      paths.contains(source.bundle + source.document) {
      matches.push(i)
    }
  }
  ReadOnlyArray::from_array(matches)
}

///|
/// Anchor the open in the workspace directory. The filesystem API exposes
/// no no-follow option on Directory.open, so compare the open handle with
/// the unlinked path before reading and discard any concurrent change.
async fn setup_readme_bytes(root : @core.FolderPath) -> Bytes? {
  let folder = @fs.opendir(root.to_string())
  defer folder.close()
  let path = root.child("README.md")
  let name = path.to_string()
  guard @fs.kind(name, follow_symlink=false) is Regular &&
    real_path(path).same_folder(path) else {
    return None
  }
  let changed = @fs.ctime(name, follow_symlink=false)
  let modified = @fs.mtime(name, follow_symlink=false)
  let file = folder.open("README.md", mode=ReadOnly)
  defer file.close()
  guard file.kind() is Regular &&
    file.size() <= 65536L &&
    file.ctime() == changed &&
    file.mtime() == modified &&
    @fs.kind(name, follow_symlink=false) is Regular &&
    real_path(path).same_folder(path) else {
    return None
  }
  guard read_handle_limited(file, 65536L) is ReadBytes(bytes) &&
    file.ctime() == changed &&
    file.mtime() == modified &&
    @fs.ctime(name, follow_symlink=false) == changed &&
    @fs.mtime(name, follow_symlink=false) == modified &&
    @fs.kind(name, follow_symlink=false) is Regular &&
    real_path(path).same_folder(path) else {
    return None
  }
  Some(bytes)
}

///|
/// An unreadable, linked, non-UTF-8 or over-budget file proves no link.
async fn App::setup_readme(
  self : App,
  root : @core.FolderPath,
  catalog : ReadOnlyArray[@app.SetupProduct],
) -> (ReadOnlyArray[Int32], String?) noraise {
  guard !catalog.is_empty() &&
    self.machine.real_path(root) is Resolved(physical) else {
    return ([], None)
  }
  guard (@async.with_timeout(1000, () => setup_readme_bytes(physical)) catch {
      _ => None
    })
    is Some(bytes) else {
    return ([], None)
  }
  let text = @utf8.decode(bytes) catch { _ => return ([], None) }
  (setup_readme_products(text, catalog), Some(@runs.sha256_hex(bytes)))
}

///|
let setup_changed = "Setup changed. Check the sources again."

///|
/// The setup report projects only the fields used by the editor. Include
/// each document revision and access level in the private consent digest.
async fn App::setup_product_revisions(
  self : App,
  target : @app.WorkspaceRef,
  catalog : ReadOnlyArray[@app.SetupProduct],
) -> Json raise Refusal {
  if catalog.is_empty() {
    return Json::array([])
  }
  guard self.analysis_executor().list_products(target, FreshSnapshot)
    is Available(products) else {
    raise Refusal(setup_changed)
  }
  let revisions = []
  for item in products.products {
    guard item.kind is Product else { continue }
    guard catalog.get(revisions.length()) is Some({ source: Some(source), .. }) &&
      source.bundle == item.bundle_label &&
      source.document == item.document_path else {
      raise Refusal(setup_changed)
    }
    revisions.push(ToJson::to_json((item.document_fingerprint, item.access)))
  }
  guard revisions.length() == catalog.length() else {
    raise Refusal(setup_changed)
  }
  Json::array(revisions)
}

///|
/// Read the saved method without probing a provider. A private storage
/// failure must leave the local setup report available for manual editing.
async fn App::setup_preferences(self : App) -> @app.ClaudePreferences noraise {
  self.claude_preferences(ReadPreferences) catch {
    Refusal(_) =>
      {
        usage: None,
        account_default: None,
        override_method: None,
        account_profile_id: None,
        assist_profile_id: None,
        guided: false,
        host: self.assist_host_label(),
        available: false,
        notice: "Check Claude Code settings on this host or continue manually.",
        revision: "",
      }
  }
}

///|
/// A stamp binds the order and values behind all selectable IDs to the
/// current report. No client value can supply a file or a directory record.
async fn App::setup_snapshot(
  self : App,
  request : @app.SetupAssistRequest,
) -> @app.SetupAssistOffer raise Refusal {
  let offers = self.agents.setup_offers
  let stamp = match request.action {
    Inspect => {
      guard (self.random)(16) is Some(bytes) else {
        raise Refusal("Cannot start setup assistance.")
      }
      @runs.sha256_hex(bytes)
    }
    Suggest({ stamp, .. }) | Recheck(stamp) => {
      guard stamp.length() == 64 && offers.contains(stamp) else {
        raise Refusal(setup_changed)
      }
      stamp
    }
    CancelSetupAssist(_) => raise Refusal(setup_changed)
  }
  let (offer, digest) = self.read_setup_offer(request, stamp) catch {
    Refusal(_) => {
      offers.remove(stamp)
      raise Refusal(setup_changed)
    }
  }
  if request.action is Inspect {
    if offers.length() >= 128 && offers.keys().next() is Some(oldest) {
      offers.remove(oldest)
    }
    offers[stamp] = digest
  } else if offers.get(stamp) != Some(digest) &&
    offers.get(stamp) != Some("sent:" + digest) {
    offers.remove(stamp)
    raise Refusal(setup_changed)
  }
  offer
}

///|
async fn App::setup_workspace(
  self : App,
  target : @app.WorkspaceRef,
) -> ResolvedWorkspace raise Refusal {
  guard self.resolve_sync_workspace(target) is Ok(ws) &&
    self.authorize_sync_workspace(ws, Read) is Allowed else {
    raise Refusal(setup_changed)
  }
  ws
}

///|
async fn App::read_setup_offer(
  self : App,
  request : @app.SetupAssistRequest,
  stamp : String,
) -> (@app.SetupAssistOffer, String) raise Refusal {
  // An explicit checkout must be readable before the catalog is opened.
  // With no checkout specified, setup resolves the current one locally.
  let requested = match (request.project, request.workspace) {
    (Some(project), Some(workspace)) =>
      Some(self.setup_workspace({ project, workspace, }))
    _ => None
  }
  let report = self.guided_setup(
    { project: request.project, workspace: request.workspace, action: Status, },
    fresh_catalog=true,
  )
  if (request.project is Some(id) && report.project.map(p => p.id) != Some(id)) ||
    (
      request.workspace is Some(ws) &&
      report.workspace.map(w => w.id) != Some(ws)
    ) {
    raise Refusal(setup_changed)
  }
  let workspace = match (requested, report.project, report.workspace) {
    (Some(ws), _, _) => Some(ws)
    (None, Some(p), Some(w)) =>
      Some(self.setup_workspace({ project: p.id, workspace: w.id, }))
    _ => None
  }
  let ((readme, readme_revision), products) = match workspace {
    Some(ws) =>
      (
        self.setup_readme(ws.root, report.catalog),
        self.setup_product_revisions(ws.ws_ref, report.catalog),
      )
    None => (([], None), Json::array([]))
  }
  let config = load_agents_config_from_disk(None, self.host_env)
  let preference = self.setup_preferences()
  let permitted = restricted_config(
    config,
    existing=preference.usage is Some(ExistingConnection),
  )
  let provider = config.trusted.provider("claude")
  if workspace is Some(ws) &&
    self.authorize_sync_workspace(ws, Read) is Denied(..) {
    raise Refusal(setup_changed)
  }
  let writable = workspace.map(ws => {
    self.authorize_sync_workspace(ws, Write) is Allowed
  })
  let notice = if !preference.available || preference.usage is None {
    Some(preference.notice)
  } else if !permitted {
    Some(AssistUnavailable::UntrustedConfig.notice())
  } else {
    None
  }
  let binding : Json = {
    "sources": ToJson::to_json((report, readme, readme_revision, products)),
    "preference": ToJson::to_json(
      (
        preference.revision,
        preference.usage,
        preference.host,
        preference.guided,
        preference.available,
      ),
    ),
    "permission": ToJson::to_json(
      (
        permitted,
        writable,
        provider.command,
        provider.model,
        provider.env_passthrough,
        config.trusted.max_mutation_policy,
        provider.max_mutation_policy,
        config.trusted.effective_mcp_mode("claude"),
      ),
    ),
  }
  let offer : @app.SetupAssistOffer = {
    report,
    readme,
    stamp,
    usage: preference.usage,
    guided: preference.guided,
    host: preference.host,
    providers: if notice is None && !preference.guided {
      ["claude"]
    } else {
      []
    },
    picks: [],
    notice,
  }
  (offer, @runs.sha256_hex(@utf8.encode(binding.stringify())))
}

///|
/// A partial answer may retain valid references. Never echo provider text,
/// unknown keys, arbitrary values or diagnostics to a setup client.
fn reviewed_setup_picks(
  outcome : Json,
  candidates : Array[@app.SetupAssistCandidate],
) -> (ReadOnlyArray[String], String?) raise Refusal {
  guard outcome is Object(fields) &&
    fields.length() == 1 &&
    fields.get("picks") is Some(Array(items)) &&
    items.length() <= 256 else {
    raise Refusal("No usable answer. Try again or continue manually.")
  }
  let accepted = []
  for item in items {
    if item is String(id) &&
      candidates.iter().any(c => c.id == id) &&
      !accepted.contains(id) {
      accepted.push(id)
    }
  }
  let notice = if accepted.length() < items.length() {
    Some("Some suggestions did not match the selected sources.")
  } else if accepted.is_empty() {
    Some(
      "No suggestions for these sources. Try another source or continue manually.",
    )
  } else {
    None
  }
  (ReadOnlyArray::from_array(accepted), notice)
}

///|
/// Inspect and check freshness locally. Only Suggest may submit a turn.
async fn App::setup_assist(
  self : App,
  request : @app.SetupAssistRequest,
) -> @app.SetupAssistOffer raise Refusal {
  if self.setup_project(request.project) is Some({ demo: true, .. }) {
    raise Refusal(orbit_offline)
  }
  match request.action {
    Inspect | Recheck(_) => self.setup_snapshot(request)
    CancelSetupAssist(stamp) => {
      guard stamp.length() == 64 else { raise Refusal(setup_changed) }
      self.agents.setup_offers.remove(stamp)
      if self.agents.active_turns.get("setup:" + stamp) is Some(turn) {
        turn.request_cancel()
      }
      // Acknowledging cancellation must never wait on another catalog read
      // or return any of the user's setup data.
      {
        stamp,
        host: "Unknown",
        usage: None,
        guided: false,
        report: {
          first_use: false,
          verified: None,
          creation: None,
          discovery: "",
          workspace: None,
          data: @app.SetupData::empty(),
          project: None,
          overviews: [],
          catalog: [],
          repo_setup: None,
          factory_preview: None,
          notice: None,
        },
        readme: [],
        providers: [],
        picks: [],
        notice: Some("Request cancelled."),
      }
    }
    Suggest(selection) => {
      guard !self.agents.shutting_down &&
        self.agents.setup_offers.contains(selection.stamp) else {
        raise Refusal(setup_changed)
      }
      let id = "setup:" + selection.stamp
      guard !self.agents.active_turns.contains(id) else {
        raise Refusal("Wait for the previous request or cancel it.")
      }
      let active = ActiveAgentTurn::new()
      self.agents.active_turns[id] = active
      defer {
        active.mark_finished()
        self.agents.active_turns.remove(id)
      }
      self.setup_provider(self.setup_snapshot(request), request, active)
    }
  }
}

///|
/// Only the local program can use this route. Browser requests go through
/// the authenticated hub. The hub bounds the body and rejects query strings.
async fn Site::setup_assist_post(
  self : Site,
  request : Request,
  read : async () -> Result[Bytes, Reply],
  command~ : String = @app.setup_assist.name(),
) -> Reply {
  guard self.login.is_program(request) && !self.stop.requested else {
    return Reply(Forbidden)
  }
  let bytes = match read() {
    Ok(body) => body
    Err(reply) => return reply
  }
  let text = @utf8.decode(bytes) catch { _ => return Reply(BadInput) }
  if @app.json_text_exceeds_depth(text, 8) {
    return Reply(TooLarge)
  }
  let json = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => return Reply(BadInput)
  }
  try self.call(Program, command, json) catch {
    Refusal(reason) => Reply::error(Refused, reason)
    _ => Reply(BadInput)
  } noraise {
    result => Reply::json(Success, result)
  }
}
