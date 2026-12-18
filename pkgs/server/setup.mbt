///|
/// The private file. Version 4 has the same parts as version 3. Its Account can
/// have no Individual, and a Project can link a Component or a Suite directly.
/// A version 3 reader misreads both. The public setup contract does not depend
/// on this file.
///
/// The server reads versions 1 to 4 and writes version 4 at a save, never at a
/// read. An older server refuses version 4 and does not change the file.
#derive(ToJson, FromJson)
priv struct SetupFile {
  version : Int32
  account_id : String
  setup : @app.SetupData
  github_history : Array[GitHubLinkEvent]
  github_store : Array[GitHubStoreFile]?
}

///|
priv struct StoredSetup {
  /// The Account of the owner, after the first saved change.
  account_id : @app.AccountId?
  data : @app.SetupData
  history : ReadOnlyArray[GitHubLinkEvent]
  entries : ReadOnlyArray[GitHubEntry]
}

///|
fn StoredSetup::empty() -> StoredSetup {
  { account_id: None, data: @app.SetupData::empty(), history: [], entries: [], }
}

///|
/// Check before any migration. A reader that ignores an unknown relationship
/// cannot safely replace this file. Missing optional fields remain compatible.
/// A value that the next save would write differently is damage also.
fn check_setup_fields(raw : Json, encoded : Json) -> Unit raise Refusal {
  match (raw, encoded) {
    (Object(input), Object(known)) =>
      for key, value in input {
        guard known.get(key) is Some(field) else {
          raise Refusal(
            "Unsupported setup.json fields. Update Mission Control before saving.",
          )
        }
        check_setup_fields(value, field)
      }
    (Array(input), Array(known)) =>
      for i, value in input {
        guard known.get(i) is Some(field) else {
          raise Refusal("Unsupported records in setup.json.")
        }
        check_setup_fields(value, field)
      }
    _ =>
      if raw != encoded {
        raise Refusal("Unsupported values in setup.json.")
      }
  }
}

///|
fn decode_setup(text : String) -> StoredSetup raise {
  let json = @json.parse(text, reject_duplicate_keys=true)
  if json is { "version": 3 | 4, .. } {
    let stored : SetupFile = @json.from_json(json)
    check_setup_fields(json, ToJson::to_json(stored))
    guard stored.setup.version == 2 else {
      raise Refusal("Unsupported nested setup version.")
    }
    let account = @app.AccountId(stored.account_id)
    let data = if stored.version == 3 {
      parse_older_setup(stored.setup)
    } else {
      @core.parse_setup(stored.setup)
    }
    check_github_history(account, data, stored.github_history)
    return {
      account_id: Some(account),
      data,
      history: ReadOnlyArray::from_array(stored.github_history),
      entries: parse_github_entries(
        stored.github_store.unwrap_or([]),
        stored.github_history,
      ),
    }
  }
  let data : @app.SetupData = @json.from_json(json)
  check_setup_fields(json, ToJson::to_json(data))
  guard data.version == 1 || data.version == 2 else {
    raise Refusal("Unsupported setup.json version. Update Mission Control.")
  }
  { ..StoredSetup::empty(), data: parse_older_setup(data), }
}

///|
/// The setup of a version before 4. Each Account there has an Individual.
fn parse_older_setup(data : @app.SetupData) -> @app.SetupData raise {
  guard !(data.account is Some({ person: None, .. })) else {
    raise Refusal("Invalid personal entry in setup.json.")
  }
  @core.parse_setup(data)
}

///|
async fn read_stored_setup(path : String) -> StoredSetup raise Refusal {
  let text = @fs.read_file(path).text() catch {
    @os_error.OSError(_) as err if err.is_ENOENT() =>
      return StoredSetup::empty()
    err => raise Refusal("Cannot read setup.json. " + reason_of(err))
  }
  decode_setup(text) catch {
    Refusal(_) as err => raise err
    _ =>
      raise Refusal(
        "Cannot read setup.json. Restore the instance file before saving setup.",
      )
  }
}

///|
/// A new Account ID. `first_owner` keeps it for the first saved change.
fn App::new_account_id(self : App) -> @app.AccountId raise Refusal {
  guard (self.random)(32) is Some(bytes) && bytes.length() == 32 else {
    raise Refusal("Cannot generate an Account ID. No setup changes were saved.")
  }
  @app.AccountId(@runs.sha256_hex(bytes)) catch {
    _ => raise Refusal("Cannot create an Account ID.")
  }
}

///|
async fn App::public_setup(
  self : App,
  request : @app.SetupRequest,
) -> @app.SetupReport raise Refusal {
  match request.action {
    VerifyGitHub
    | LinkNew(_)
    | ConfirmExisting(_)
    | LinkAccount(_)
    | Unlink(_) =>
      raise Refusal(
        "Reopen Account with an updated client to review GitHub identities.",
      )
    _ => self.guided_setup(request)
  }
}

///|
async fn App::guided_setup(
  self : App,
  request : @app.SetupRequest,
  fresh_catalog~ : Bool = false,
) -> @app.SetupReport raise Refusal {
  if request.action is (Product(_) | CreateReviewed(_)) {
    raise Refusal("Reopen setup and review the Project links before saving.")
  }
  if request.action is Register(path) {
    let root = self.states.find_folder(path)
    guard !self.demo_area.contains(root) else {
      raise Refusal(
        "Use the demo on Today. Its setup stays separate from your account.",
      )
    }
  }
  let selected_project = self.setup_project(request.project)
  if selected_project is Some(project) &&
    project.demo &&
    !(request.action is Register(_)) {
    guard request.action is Status else { raise Refusal(orbit_offline) }
    return self.orbit_directory(project, request.workspace)
  }
  let path = self.folder.file("setup.json")
  let snapshot = read_stored_setup(path)
  let prior = snapshot.data
  let verified = match request.action {
    VerifyGitHub | LinkNew(_) | ConfirmExisting(_) | LinkAccount(_) =>
      Some(self.verify_github())
    _ => None
  }
  let review = snapshot.github_review(request.action, verified)
  let added = match request.action {
    Register(path) =>
      Some(self.add_project({ path, title: None, caption: None, }))
    _ => None
  }
  if added is Some({ project: p, target: WorkspaceRoot(ws), .. }) {
    ignore(self.open_workspace({ project: p.id, workspace: ws, }))
  }
  let projects = self.list_projects()
  let id = match (added, request.project) {
    (Some(result), _) => Some(result.project.id)
    (None, Some(id)) => Some(id)
    _ if selected_project is Some(p) => Some(p.id)
    _ if prior.current is Some(pid) &&
      projects.iter().any(p => p.id == pid && !p.demo) => prior.current
    _ => None
  }
  let project = projects.iter().find_first(p => Some(p.id) == id)
  if request.project is Some(pid) && added is None {
    ignore(self.entry_of(pid))
  }
  let mut selected_target : @app.WorkspaceRef? = None
  let mut selected = None
  let mut repo_setup : @app.RepoFactoryStatus? = None
  let mut factory_preview : @app.RepoFactoryPreview? = None
  let found : Array[String] = []
  if project is Some(p) {
    let workspace = match self.list_workspaces(p.id) {
      Populated(set) => {
        let requested = match added {
          Some({ target: WorkspaceRoot(ws), .. }) => Some(ws)
          Some(_) => None
          None => request.workspace
        }
        match requested {
          Some(ws) => set.get(ws)
          None => Some(set.default_workspace())
        }
      }
      _ => None
    }
    selected = workspace
    if workspace is Some(ws) {
      let workspace = ws.id
      let target : @app.WorkspaceRef = { project: p.id, workspace, }
      selected_target = Some(target)
      if self.resolve_sync_workspace(target) is Ok(access) &&
        self.authorize_sync_workspace(access, Read) is Allowed {
        match ws.position {
          OnLine(line~, ..) | Unborn(line~) =>
            found.push("Git checkout on " + line.to_string())
          Detached(_) => found.push("Git checkout at a detached revision")
          Unversioned => found.push("Local folder")
        }
        let root = Some(self.resolve_workspace_root(target)) catch { _ => None }
        if root is Some(folder) {
          for
            name in [
              "README.md", "mission-control.toml", "mission-control.local.toml",
            ] {
            if (@fs.exists(folder.child(name).to_string()) catch { _ => false }) {
              found.push(name)
            }
          }
        }
        repo_setup = self.inspect_workspace_factory(target)
      } else {
        selected = None
      }
    }
  }
  // Confirm against one fresh projection after acquiring the Config DB lock.
  let inspected = if request.action is ConfirmLinks(_) {
    None
  } else {
    Some(self.association_sources(prior, selected_target, fresh_catalog))
  }
  let mut notice = inspected.bind(s => s.notice)
  let mut creation = None
  let action = match request.action {
    PreviewCreation({ draft, component, })
    | CreateFiles({ draft, component, .. }) => {
      guard inspected is Some(sources) &&
        project is Some(p) &&
        selected is Some(ws) &&
        request.workspace == Some(ws.id) &&
        request.project == Some(p.id) else {
        raise Refusal("Choose a checkout before creating a product.")
      }
      let target : @app.WorkspaceRef = { project: p.id, workspace: ws.id, }
      let associations = sources.catalog
      guard associations.writable else {
        raise Refusal(
          "You need write permission in this checkout to create files.",
        )
      }
      @core.check_creation_refs(associations, target, draft) catch {
        err => raise Refusal(err.message())
      }
      match request.action {
        CreateFiles(review) => {
          guard review.catalog == associations else {
            raise Refusal("The catalog changed. Review the files again.")
          }
          let link = self.create_reviewed_product(target, review)
          let saved = self.guided_setup({ ..request, action: Status, }) catch {
            Refusal(_) =>
              raise Refusal(
                "Saved files for " +
                link.product.label() +
                ". Refresh the catalog and link the document.",
              )
          }
          return {
            ..saved,
            creation: Some(review),
            notice: Some(
              "Saved files for " +
              link.product.label() +
              ". Review and save the Project links separately.",
            ),
          }
        }
        _ => {
          creation = Some(
            self.review_product(target, draft, component, associations),
          )
          @app.SetupAction::Status
        }
      }
    }
    PreviewFactorySetup(selection) => {
      guard project is Some(p) &&
        selected is Some(ws) &&
        request.workspace == Some(ws.id) &&
        request.project == Some(p.id) else {
        raise Refusal(
          "Choose a checkout before setting up skills and factory tooling.",
        )
      }
      let target : @app.WorkspaceRef = { project: p.id, workspace: ws.id, }
      factory_preview = Some(self.preview_workspace_factory(target, selection))
      @app.SetupAction::Status
    }
    ApplyFactorySetup(apply) => {
      guard project is Some(p) &&
        selected is Some(ws) &&
        request.workspace == Some(ws.id) &&
        request.project == Some(p.id) else {
        raise Refusal(
          "Choose a checkout before applying skills and factory tooling.",
        )
      }
      let target : @app.WorkspaceRef = { project: p.id, workspace: ws.id, }
      let (status, init_notice) = self.apply_workspace_factory(target, apply)
      repo_setup = Some(status)
      if init_notice is Some(msg) {
        notice = Some(msg)
      }
      @app.SetupAction::ApplyFactorySetup(apply)
    }
    Record({ relation: Some(MemberOf(team) | PartOf(team)), .. }) if !prior.has_party(
        team,
      ) => raise Refusal("Create the group first.")
    _ => request.action
  }
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let stored = read_stored_setup(path)
  guard stored.data.products == prior.products || !(action is ConfirmLinks(_)) else {
    raise Refusal("The links changed. Review the links again.")
  }
  let sources = if inspected is Some(sources) &&
    stored.data.products == prior.products {
    sources
  } else {
    let current = self.association_sources(
      stored.data,
      selected_target,
      fresh_catalog,
    )
    notice = current.notice
    current
  }
  let current = @core.refresh_catalog(
    stored.data,
    sources.catalog.nodes.iter().map(n => n.item).to_array(),
  )
  let updated = if action is ConfirmLinks(links) {
    self.confirm_links(request, links, current, sources)
  } else {
    try {
      match review {
        Some(review) => {
          let evidence : @core.GitHubLinkEvidence = match verified {
            Some(identity) => Verified(GitHubCli, identity)
            None => Disconnect
          }
          review.confirm(
            current,
            stored.account_id,
            stored.revision(review.subject()),
            evidence,
          )
        }
        _ => @core.apply_visible_setup(current, action, sources.hidden)
      }
    } catch {
      err => raise Refusal(err.message())
    }
  }
  let data = match added {
    Some(result) =>
      {
        ..updated,
        current: Some(result.project.id),
        skipped: updated.skipped.filter(s => s.step != "repository"),
      }
    None => updated
  }
  let data = if data != current { { ..data, version: 2, } } else { data }
  if data != current || review is Some(_) {
    // Older setup clients cannot review a storage change or report cleanup.
    if review is Some(change) &&
      stored.entries.iter().any(e => e.subject == change.subject()) {
      raise Refusal("Reopen Account to change this GitHub link.")
    }
    ignore(self.save_setup(stored, data, review))
  }
  {
    data: @core.visible_setup(data, sources.hidden),
    associations: sources.catalog,
    verified,
    creation,
    first_use: self.fresh_instance &&
    projects.is_empty() &&
    !(@fs.exists(path) catch { _ => true }),
    discovery: found.join(" · "),
    workspace: selected,
    project,
    overviews: sources.overviews,
    catalog: sources.catalog.nodes
    .filter(n => {
      n.item.source.map(s => s.target) == selected_target &&
      n.item.source is Some(_)
    })
    .map(n => n.item),
    repo_setup,
    factory_preview,
    notice,
  }
}

///|
async fn App::verify_github(self : App) -> @app.GitHubIdentity raise Refusal {
  if self.host_env.env_vars.iter().any(pair => github_override(pair.0)) {
    raise Refusal(
      "Use a personal GitHub CLI login. Restart without automation credentials or debug output.",
    )
  }
  let cwd = @core.FolderPath(self.folder.path(), self.host_env.platform) catch {
    _ => raise Refusal("Cannot open the instance folder.")
  }
  let call = @core.ToolCall(
    program=@core.ToolName::gh(),
    args=github_user_args,
    cwd~,
  )
  guard self.machine.run(call) is Exited(code=0, stdout~, ..) else {
    raise Refusal(
      "Could not verify GitHub. Sign in with gh on this computer and restart the server without automation credentials.",
    )
  }
  @core.github_user(stdout) catch {
    _ => raise Refusal("Could not verify the active GitHub user.")
  }
}

///|
/// Review the product, its optional first component and the planned index.
fn setup_creation(
  target : @app.WorkspaceRef,
  draft : @app.CreateProductDraft,
  component : String?,
  preview : @app.ProductDraftPreview,
  index_text : String?,
  catalog : @app.AssociationCatalog,
) -> @app.ReviewedCreation raise Refusal {
  guard (component is None || draft.kind is Product) &&
    draft.charter is None &&
    draft.requirements.is_empty() &&
    draft.suite is None else {
    raise Refusal("Open Studio to edit additional documents.")
  }
  if preview is Unavailable(reason) {
    raise Refusal(reason)
  }
  let document = if component is Some(raw) &&
    preview is Available(target_bundle~, target_path~, ..) {
    let (name, path) = @core.setup_component(raw) catch {
      err => raise Refusal(err.message())
    }
    let child = {
      ..@app.setup_product_draft(name, None, target_bundle, path, None),
      kind: Component,
      bootstrap_bundle: false,
      parent_product: Some({
        title: draft.title,
        bundle_label: target_bundle,
        document_path: target_path,
      }),
    }
    let spec = match @core.create_draft_to_spec(target_bundle, path, child) {
      Ok(value) => value
      Err(message) => raise Refusal(message)
    }
    let markdown = @product.new_product_document_text(spec) catch {
      _ => raise Refusal("Review the component name and placement.")
    }
    Some(@app.ComponentDocument::{ path, markdown, })
  } else {
    None
  }
  { target, draft, preview, index_text, component, document, catalog, }
}

///|
async fn App::review_product(
  self : App,
  target : @app.WorkspaceRef,
  draft : @app.CreateProductDraft,
  component : String?,
  catalog : @app.AssociationCatalog,
) -> @app.ReviewedCreation raise Refusal {
  let (preview, index_text) = self
    .analysis_executor()
    .preview_product_draft({
      workspace: target,
      mode: Create(draft),
      precondition: None,
    })
  setup_creation(target, draft, component, preview, index_text, catalog)
}

///|
async fn App::create_reviewed_product(
  self : App,
  target : @app.WorkspaceRef,
  review : @app.ReviewedCreation,
) -> @app.ProductLink raise Refusal {
  let draft = review.draft
  guard review.target == target else {
    raise Refusal("The checkout changed. Review the product again.")
  }
  let expected = setup_creation(
    target,
    draft,
    review.component,
    review.preview,
    review.index_text,
    review.catalog,
  )
  guard expected == review else {
    raise Refusal("Review the generated files again.")
  }
  let pending : @app.ProductLink = {
    product: { name: draft.title, source: None, },
    project: Some(target.project),
    component: review.component,
  }
  ignore(@core.apply_setup(@app.SetupData::empty(), Product(pending))) catch {
    err => raise Refusal(err.message())
  }
  match
    self.save_reviewed_resource(
      { workspace: target, mode: Create(draft), },
      Some(review),
    ) {
    Applied(
      selected_bundle=Some(bundle),
      selected_path=Some(document),
      report~,
      ..
    ) => {
      let source : @app.CatalogSource = { target, bundle, document, }
      guard @core.studio_associations(target, report).nodes
        .iter()
        .find_first(n => n.item.source == Some(source) && n.kind == draft.kind)
        is Some(node) else {
        raise Refusal(
          "Saved " +
          bundle +
          document +
          ". Refresh the catalog and link the document.",
        )
      }
      { ..pending, product: node.item, }
    }
    Refused(message~, ..) => raise Refusal(message)
    _ => raise Refusal("Refresh the catalog before continuing.")
  }
}

///|
/// All callers hold the configuration lock from the latest read through
/// this replacement. A link and its audit event always commit together.
async fn App::save_setup(
  self : App,
  stored : StoredSetup,
  data : @app.SetupData,
  review : @core.GitHubReview?,
  remember? : GitHubStoreMethod,
) -> StoredSetup raise Refusal {
  let id = match stored.account_id {
    Some(id) => id
    None => self.first_owner()
  }
  let history = stored.history.iter().to_array()
  let entries = stored.entries.iter().to_array()
  if review is Some(change) {
    let subject = change.subject()
    history.push(link_event(id, subject, stored.data, data, (self.now)()))
    for i, entry in entries {
      if entry.subject == subject {
        entries[i] = { ..entry, phase: Retired, }
      }
    }
    if remember is Some(origin) {
      entries.push(self.new_github_entry(subject, history.length(), origin))
    }
  }
  let next : StoredSetup = {
    account_id: Some(id),
    data,
    history: ReadOnlyArray::from_array(history),
    entries: ReadOnlyArray::from_array(entries),
  }
  self.write_stored_setup(next)
  next
}

///|
/// Keep the exact older file beside the new one. The version 4 file replaces
/// `setup.json`, and an earlier release cannot open it.
async fn App::keep_older_setup(self : App, path : String) -> Unit raise Refusal {
  if !(@fs.exists(path) catch { _ => true }) {
    return
  }
  let text = @fs.read_file(path).text() catch {
    err => raise Refusal("Cannot read setup.json. " + reason_of(err))
  }
  let json = @json.parse(text) catch {
    _ => raise Refusal("Cannot read setup.json.")
  }
  if json is { "version": 4, .. } {
    return
  }
  (self.replace_setup)(self.folder.file("setup.before-version-4.json"), text) catch {
    _ => raise Refusal("Cannot save setup.json. Check the instance folder.")
  }
}

///|
/// The caller holds the configuration lock.
async fn App::write_stored_setup(
  self : App,
  stored : StoredSetup,
) -> Unit raise Refusal {
  guard stored.account_id is Some(id) else {
    raise Refusal("Missing Account ID.")
  }
  let path = self.folder.file("setup.json")
  let file : SetupFile = {
    version: 4,
    account_id: id.to_string(),
    setup: { ..stored.data, version: 2, },
    github_history: stored.history.iter().to_array(),
    github_store: Some(stored.entries.iter().map(e => e.file()).to_array()),
  }
  self.keep_older_setup(path)
  (self.replace_setup)(path, ToJson::to_json(file).stringify()) catch {
    _ => {
      self.sessions.doubt()
      raise Refusal("Cannot save setup.json. Check the instance folder.")
    }
  }
  self.sessions.saved(id)
}
