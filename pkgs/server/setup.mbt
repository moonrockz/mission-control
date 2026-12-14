///|
async fn read_setup(path : String) -> @app.SetupData raise Refusal {
  let text = @fs.read_file(path).text() catch {
    @os_error.OSError(_) as err if err.is_ENOENT() =>
      return @app.SetupData::empty()
    err => raise Refusal("Cannot read setup.json. " + reason_of(err))
  }
  let data : @app.SetupData = @json.from_json(@json.parse(text)) catch {
    _ =>
      raise Refusal(
        "Cannot read setup.json. Restore the instance file before saving setup.",
      )
  }
  guard data.version == 1 || data.version == 2 else {
    raise Refusal("Unsupported setup.json version. Update Mission Control.")
  }
  @core.parse_setup(data) catch {
    _ =>
      raise Refusal(
        "Cannot read setup.json. Restore the instance file before saving setup.",
      )
  }
}

///|
async fn App::guided_setup(
  self : App,
  request : @app.SetupRequest,
) -> @app.SetupReport raise Refusal {
  let path = self.folder.file("setup.json")
  let prior = read_setup(path)
  let verified = match request.action {
    VerifyGitHub | LinkNew(_) | ConfirmExisting(_) => Some(self.verify_github())
    _ => None
  }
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
    _ if @core.last_opened(projects) is Some(p) => Some(p.id)
    _ if prior.current is Some(pid) && projects.iter().any(p => p.id == pid) =>
      prior.current
    _ => None
  }
  let project = projects.iter().find_first(p => Some(p.id) == id)
  if request.project is Some(pid) && added is None {
    ignore(self.entry_of(pid))
  }
  let catalog : Array[@app.SetupProduct] = []
  let overviews : Array[@app.ProductOverview] = []
  let mut notice = None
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
      match
        (self.list_products(target) catch {
          Refusal(reason) => @app.WorkspaceProducts::Unavailable(reason)
        }) {
        Available(report) =>
          for item in report.products {
            if item.kind is Product {
              overviews.push({
                source: {
                  target,
                  bundle: item.bundle_label,
                  document: item.document_path,
                },
                description: item.description,
                owner: item.owner,
                components: item.components.map(c => c.title),
              })
              catalog.push({
                name: item.title,
                source: Some({
                  target,
                  bundle: item.bundle_label,
                  document: item.document_path,
                }),
              })
            }
          }
        Unavailable(reason) => notice = Some(reason)
      }
    }
  }
  let mut creation = None
  let action = match request.action {
    PreviewCreation({ draft, component, })
    | CreateReviewed({ draft, component, .. }) => {
      guard project is Some(p) &&
        selected is Some(ws) &&
        request.workspace == Some(ws.id) &&
        request.project == Some(p.id) else {
        raise Refusal("Choose a checkout before creating a product.")
      }
      let target : @app.WorkspaceRef = { project: p.id, workspace: ws.id, }
      match request.action {
        CreateReviewed(review) => {
          let link = self.create_reviewed_product(target, review)
          catalog.push(link.product)
          @app.SetupAction::Product(link)
        }
        _ => {
          creation = Some(self.review_product(target, draft, component))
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
  if action is Product(link) {
    if link.product.source is None &&
      !prior.products.iter().any(l => l.product == link.product) {
      raise Refusal("Create the product in Studio first.")
    }
    guard link.project == project.map(p => p.id) else {
      raise Refusal("The repository changed. Reopen setup.")
    }
    if link.product.source is Some(_) &&
      !catalog.contains(link.product) &&
      !prior.products.iter().any(l => l.product == link.product) {
      raise Refusal("The product changed. Refresh the catalog.")
    }
  }
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let before = read_setup(path)
  let current = @core.refresh_catalog(before, catalog)
  let updated = try {
    match (action, verified) {
      (LinkNew(_) | ConfirmExisting(_), Some(identity)) =>
        @core.link_personal_identity(current, action, identity)
      _ => @core.apply_setup(current, action)
    }
  } catch {
    err => raise Refusal(err.message())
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
  if data != current {
    write_private(path, ToJson::to_json(data).stringify()) catch {
      err => raise Refusal("Cannot save setup.json. " + reason_of(err))
    }
  }
  {
    data,
    verified,
    creation,
    first_use: self.fresh_instance &&
    projects.is_empty() &&
    !(@fs.exists(path) catch { _ => true }),
    discovery: found.join(" · "),
    workspace: selected,
    project,
    overviews: ReadOnlyArray::from_array(overviews),
    catalog: ReadOnlyArray::from_array(catalog),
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
) -> @app.ReviewedCreation raise Refusal {
  guard draft.kind is Product &&
    draft.charter is None &&
    draft.requirements.is_empty() &&
    draft.suite is None &&
    draft.member_products.is_empty() &&
    draft.parent_product is None else {
    raise Refusal("Open Studio for linked documents or suites.")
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
  { target, draft, preview, index_text, component, document, }
}

///|
async fn App::review_product(
  self : App,
  target : @app.WorkspaceRef,
  draft : @app.CreateProductDraft,
  component : String?,
) -> @app.ReviewedCreation raise Refusal {
  let (preview, index_text) = self
    .analysis_executor()
    .preview_product_draft({
      workspace: target,
      mode: Create(draft),
      precondition: None,
    })
  setup_creation(target, draft, component, preview, index_text)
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
      guard report.products
        .iter()
        .find_first(p => {
          p.kind is Product &&
          p.bundle_label == bundle &&
          p.document_path == document
        })
        is Some(product) else {
        raise Refusal(
          "The files were saved. Refresh the catalog and link the product.",
        )
      }
      {
        ..pending,
        product: {
          name: product.title,
          source: Some({ target, bundle, document, }),
        },
      }
    }
    Refused(message~, ..) => raise Refusal(message)
    _ => raise Refusal("Refresh the catalog before continuing.")
  }
}
