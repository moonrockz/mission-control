///|
/// Version 3 of the private file. The server reads it and writes version 4.
#derive(FromJson)
priv struct SetupFile {
  account_id : String
  setup : @app.SetupData
  github_history : Array[GitHubLinkEvent]
  github_store : Array[GitHubStoreFile]?
}

///|
priv struct IndividualRecord {
  version : @accounts.IndividualVersion
  party : @app.Party
}

///|
/// The account records, the permanent references into the directory, and whose
/// private facts the rest of `StoredSetup` holds.
priv struct InstanceState {
  instance : @accounts.Instance
  individuals : ReadOnlyArray[IndividualRecord]
  account : @app.AccountId
  /// The checked private facts of the other Accounts. Only a save and the check
  /// of a password read them, so an operation of one Account cannot show them.
  others : ReadOnlyArray[ProfileFile]
}

///|
/// The Individual that the Account confirmed.
fn InstanceState::person(self : InstanceState) -> @app.Party? {
  guard self.instance.account(self.account) is Some({ individual: Some(v), .. }) else {
    return None
  }
  self.individuals
  .iter()
  .find_first(i => i.version.id == v.id)
  .map(i => i.party)
}

///|
/// True when a link operation of the Account can name this person. On a shared
/// instance only an invitation connects an Account to a person, so a link can
/// name no other one. The owner of a personal instance chooses freely.
fn InstanceState::can_link(self : InstanceState, party : @app.Party) -> Bool {
  !(self.instance.access() is Shared(_)) || self.person() == Some(party)
}

///|
/// What the file says about the owner. An older file has no account records.
priv enum StoredOwner {
  Unassigned
  Assigned(@app.AccountId)
  Recorded(InstanceState)
}

///|
/// The setup as one Account sees it. The directory in `data` is for all.
priv struct StoredSetup {
  owner : StoredOwner
  data : @app.SetupData
  history : ReadOnlyArray[GitHubLinkEvent]
  entries : ReadOnlyArray[GitHubEntry]
  /// One verifier for each local login of the Account.
  passwords : Map[@accounts.LocalLogin, @passwords.PasswordVerifier]
}

///|
fn StoredSetup::empty() -> StoredSetup {
  {
    owner: Unassigned,
    data: @app.SetupData::empty(),
    history: [],
    entries: [],
    passwords: Map([]),
  }
}

///|
/// The Account whose facts these are, after the first saved change.
fn StoredSetup::account_id(self : StoredSetup) -> @app.AccountId? {
  match self.owner {
    Unassigned => None
    Assigned(id) => Some(id)
    Recorded(state) => Some(state.account)
  }
}

///|
fn decode_setup(text : String) -> StoredSetup raise {
  let json = @json.parse(text, reject_duplicate_keys=true)
  if json is { "version": 4, .. } {
    return SetupEnvelope::read(json).open()
  }
  if json is { "version": 3, .. } {
    let stored : SetupFile = @json.from_json(json)
    guard stored.setup.version == 2 else {
      raise Refusal("Unsupported nested setup version.")
    }
    let account = @app.AccountId(stored.account_id)
    let data = parse_older_setup(stored.setup)
    check_github_history(account, data, stored.github_history)
    return {
      ..StoredSetup::empty(),
      owner: Assigned(account),
      data,
      history: ReadOnlyArray::from_array(stored.github_history),
      entries: parse_github_entries(
        stored.github_store.unwrap_or([]),
        stored.github_history,
      ),
    }
  }
  let data : @app.SetupData = @json.from_json(json)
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
/// Give a setup of an older version its account records, without a change of the
/// file. The Account ID of version 3 stays, and older files get their one owner
/// here. Each link becomes a method that cannot sign in.
///
/// The instance ID comes from the private, random Account ID. A review of an
/// older file therefore still agrees when the confirmation upgrades it again.
fn App::upgrade_setup(
  self : App,
  stored : StoredSetup,
) -> StoredSetup raise Refusal {
  let owner = match stored.owner {
    Recorded(_) => return stored
    Assigned(id) => id
    Unassigned => self.first_owner()
  }
  let state : InstanceState = {
    instance: personal_instance(owner),
    individuals: [],
    account: owner,
    others: [],
  }
  let state = match stored.data.person() {
    Some(person) => self.confirm_person(state, person)
    None => state
  }
  let instance = import_links(state.instance, stored, (self.now)()) catch {
    _ =>
      raise Refusal("Cannot upgrade setup.json. No setup changes were saved.")
  }
  { ..stored, owner: Recorded({ ..state, instance, }), }
}

///|
/// The instance of one owner without a link or a change.
fn personal_instance(
  owner : @app.AccountId,
) -> @accounts.Instance raise Refusal {
  let id = @accounts.InstanceId(
    @runs.sha256_hex(@utf8.encode("instance/" + owner.to_string())),
  ) catch {
    err => raise Refusal(reason_of(err))
  }
  @accounts.Instance::personal(id, owner)
}

///|
/// Repeat the link history, so that each subject starts at the position that
/// its changes gave. A link from before the history counts as one change.
fn import_links(
  start : @accounts.Instance,
  stored : StoredSetup,
  now : @app.UnixMillis,
) -> @accounts.Instance raise {
  let owner = start.owner()
  let mut instance = start
  fn linked(instance : @accounts.Instance, key : @accounts.MethodKey) -> Bool {
    instance.account(owner) is Some(account) &&
    account.methods.iter().any(m => m.key == key)
  }

  for event in stored.history {
    let key : @accounts.MethodKey = GitHub(@app.GitHubUserId(event.subject))
    let linked = linked(instance, key)
    if !linked {
      instance = change_method(instance, key, Link, now)
      if event.action == "link" {
        continue
      }
    }
    let change : @accounts.MethodChange = if event.action == "disconnect" {
      Remove
    } else {
      Replace
    }
    instance = change_method(instance, key, change, now)
  }
  if stored.data.account is Some(account) {
    for identity in account.identities {
      let key : @accounts.MethodKey = GitHub(@app.GitHubUserId(identity.id))
      if !linked(instance, key) {
        instance = change_method(instance, key, Link, now)
      }
    }
  }
  // These changes are older than the records. The profile keeps their history
  // with the correct times.
  @accounts.Instance::restore({ ..instance.records(), history: [], })
}

///|
/// One change of an Account, by default of the owner.
fn change_method(
  instance : @accounts.Instance,
  key : @accounts.MethodKey,
  change : @accounts.MethodChange,
  now : @app.UnixMillis,
  account~ : @app.AccountId = instance.owner(),
) -> @accounts.Instance raise @accounts.ChangeError {
  let review = instance.review_method(account, key, change, now~)
  instance.commit_method(review, caller=account, now~)
}

///|
/// The permanent reference of a directory record. The first Account or
/// invitation that names the record makes it.
fn App::individual_of(
  self : App,
  state : InstanceState,
  party : @app.Party,
) -> (IndividualRecord, ReadOnlyArray[IndividualRecord]) raise Refusal {
  if state.individuals.iter().find_first(i => i.party == party) is Some(found) {
    return (found, state.individuals)
  }
  let id = @accounts.IndividualId(self.new_private_id()) catch {
    err => raise Refusal(reason_of(err))
  }
  let made : IndividualRecord = {
    version: { id, revision: @accounts.IndividualRevision(1UL), },
    party,
  }
  (made, ReadOnlyArray::from_array([..state.individuals, made]))
}

///|
/// Bind the owner to the current version of their directory record.
fn App::confirm_person(
  self : App,
  state : InstanceState,
  party : @app.Party,
) -> InstanceState raise Refusal {
  guard state.can_link(party) else {
    raise Refusal("Link only to your own Individual.")
  }
  // The invitation made this connection, and a link does not change it.
  if state.instance.access() is Shared(_) {
    return state
  }
  let (record, individuals) = self.individual_of(state, party)
  let instance = state.instance.confirm_individual(record.version) catch {
    _ => raise Refusal("Link only to your own Individual.")
  }
  { ..state, instance, individuals, }
}

///|
/// Carry one saved change into the account records. A changed relationship
/// advances the version of its Individual, so an older review of that person
/// is stale.
fn App::record_change(
  self : App,
  state : InstanceState,
  before : @app.SetupData,
  after : @app.SetupData,
  review : @core.GitHubReview?,
) -> InstanceState raise Refusal {
  let individuals = state.individuals.map(i => {
    if @core.same_party_links(before, after, i.party) {
      i
    } else {
      let revision = @accounts.IndividualRevision(
        i.version.revision.to_uint64() + 1UL,
      )
      { ..i, version: { ..i.version, revision, }, }
    }
  })
  let state = { ..state, individuals, }
  guard review is Some(review) else { return state }
  let subject = review.subject()
  let change : @accounts.MethodChange = match
    (has_github_link(before, subject), has_github_link(after, subject)) {
    (false, true) => Link
    (true, true) => Replace
    (_, false) => Remove
  }
  let state = if !(change is Remove) && after.person() is Some(person) {
    self.confirm_person(state, person)
  } else {
    state
  }
  let instance = change_method(
    state.instance,
    GitHub(subject),
    change,
    (self.now)(),
    account=state.account,
  ) catch {
    LastMethod =>
      raise Refusal(
        "Add a different way to sign in before you remove this one.",
      )
    _ => raise Refusal("The GitHub link changed. Review it again.")
  }
  { ..state, instance, }
}

///|
/// A permanent random identifier of 64 hexadecimal digits.
fn App::new_private_id(self : App) -> String raise Refusal {
  guard (self.random)(32) is Some(bytes) && bytes.length() == 32 else {
    raise Refusal("Cannot generate an identifier. No setup changes were saved.")
  }
  @runs.sha256_hex(bytes)
}

///|
/// Generate an Account ID only for the first durable write under the setup lock.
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
      let read : AnalysisRead = if fresh_catalog {
        FreshSnapshot
      } else {
        Normal
      }
      let products = self.analysis_executor().list_products(target, read) catch {
          Refusal(reason) => @app.WorkspaceProducts::Unavailable(reason)
        }
      match products {
        Available(report) => {
          if fresh_catalog &&
            (
              !report.problems.is_empty() ||
              !report.archived_products.is_empty() ||
              !report.trashed_items.is_empty()
            ) {
            notice = Some("Check the Studio catalog before creating a product.")
          }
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
                github_repositories: @app.github_catalog_repositories(
                  item.repositories,
                ),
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
  let stored = read_stored_setup(path)
  let current = @core.refresh_catalog(stored.data, catalog)
  let updated = try {
    match review {
      Some(review) => {
        let evidence : @core.GitHubLinkEvidence = match verified {
          Some(identity) => Verified(GitHubCli, identity)
          None => Disconnect
        }
        review.confirm(
          current,
          stored.account_id(),
          stored.revision(review.subject()),
          evidence,
        )
      }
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
  if data != current || review is Some(_) {
    // Older setup clients cannot review a storage change or report cleanup.
    if review is Some(change) &&
      stored.entries.iter().any(e => e.subject == change.subject()) {
      raise Refusal("Reopen Account to change this GitHub link.")
    }
    ignore(self.save_setup(stored, data, review))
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
  let stored = self.upgrade_setup(stored)
  guard stored.owner is Recorded(state) else {
    raise Refusal("Missing Account ID.")
  }
  let id = state.account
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
    ..stored,
    owner: Recorded(self.record_change(state, stored.data, data, review)),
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
  let stored = self.upgrade_setup(stored)
  guard stored.owner is Recorded(state) else {
    raise Refusal("Missing Account ID.")
  }
  let path = self.folder.file("setup.json")
  let file = SetupEnvelope::of(state, stored)
  self.keep_older_setup(path)
  (self.replace_setup)(path, ToJson::to_json(file).stringify()) catch {
    _ => {
      self.sessions.doubt()
      raise Refusal("Cannot save setup.json. Check the instance folder.")
    }
  }
  self.sessions.saved(state.instance)
  self.settle_sessions(state.instance)
}
