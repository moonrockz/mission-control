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
) -> ReadOnlyArray[Int32] noraise {
  guard !catalog.is_empty() &&
    self.machine.real_path(root) is Resolved(physical) else {
    return []
  }
  guard (@async.with_timeout(1000, () => setup_readme_bytes(physical)) catch {
      _ => None
    })
    is Some(bytes) else {
    return []
  }
  let text = @utf8.decode(bytes) catch { _ => return [] }
  setup_readme_products(text, catalog)
}

///|
let setup_changed = "Setup changed. Check the sources again."

///|
/// A stamp binds the order and values behind all selectable IDs to the
/// current report. No client value can supply a file or a directory record.
async fn App::setup_snapshot(
  self : App,
  request : @app.SetupAssistRequest,
) -> @app.SetupAssistOffer raise Refusal {
  let report = self.guided_setup(
    { project: request.project, workspace: request.workspace, action: Status, },
    fresh_catalog=true,
  ) catch {
    _ => raise Refusal(setup_changed)
  }
  if (request.project is Some(id) && report.project.map(p => p.id) != Some(id)) ||
    (
      request.workspace is Some(ws) &&
      report.workspace.map(w => w.id) != Some(ws)
    ) {
    raise Refusal(setup_changed)
  }
  let readme : ReadOnlyArray[Int32] = match (report.project, report.workspace) {
    (Some(p), Some(w)) => {
      let root = self.resolve_workspace_root({ project: p.id, workspace: w.id, }) catch {
        _ => raise Refusal(setup_changed)
      }
      self.setup_readme(root, report.catalog)
    }
    _ => []
  }
  let digest = @runs.sha256_hex(
    @utf8.encode(ToJson::to_json((report, readme)).stringify()),
  )
  let offers = self.agents.setup_offers
  let stamp = match request.action {
    Inspect => {
      guard (self.random)(16) is Some(bytes) else {
        raise Refusal("Cannot start setup assistance.")
      }
      let id = @runs.sha256_hex(bytes)
      if offers.length() >= 128 && offers.keys().next() is Some(oldest) {
        offers.remove(oldest)
      }
      offers[id] = digest
      id
    }
    Suggest({ stamp, .. }) | Recheck(stamp) => {
      guard offers.get(stamp) == Some(digest) else {
        raise Refusal(setup_changed)
      }
      stamp
    }
    CancelSetupAssist(_) => raise Refusal(setup_changed)
  }
  { report, readme, stamp, providers: [], picks: [], notice: None, }
}

///|
/// A partial answer may retain valid references. Never echo provider text,
/// unknown keys, arbitrary values or diagnostics to a setup client.
fn reviewed_setup_picks(
  outcome : @agents_core.TurnOutcome,
  candidates : Array[@app.SetupAssistCandidate],
) -> (ReadOnlyArray[String], String?) raise Refusal {
  guard outcome.status() is Completed &&
    outcome.structured_output() is Some(Object(fields)) &&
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
  let active = ActiveAgentTurn::new()
  match request.action {
    Recheck(_) => self.setup_snapshot(request)
    Inspect =>
      self.setup_provider(self.setup_snapshot(request), request, active)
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
      self.agents.active_turns[id] = active
      defer {
        active.mark_finished()
        self.agents.active_turns.remove(id)
      }
      let result = self.setup_provider(
        self.setup_snapshot(request),
        request,
        active,
      )
      ignore(self.setup_snapshot(request))
      result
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
  try self.call(@app.setup_assist.name(), json) catch {
    Refusal(reason) => Reply::error(Refused, reason)
    _ => Reply(BadInput)
  } noraise {
    result => Reply::json(Success, result)
  }
}
