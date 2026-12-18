// The change of the field `maps_to` of a milestone document
// (`map-github-milestones`, design AUT-1). The preview and the save use the same
// pure edit, and the save writes only the document that the person saw.

///|
/// The milestone document of one request, with the rights of this workspace.
priv struct MappingTarget {
  root : @core.FolderPath
  document : @app.PlanningDocument
  /// The addresses to add, in the standard form of their platform.
  add : ReadOnlyArray[@planning.MappedAddress]
  remove : ReadOnlyArray[@planning.MappedAddress]
  /// The addresses that the plan has now.
  mapped : ReadOnlyArray[@planning.MappedAddress]
  /// Why this workspace does not permit a change.
  denied : String?
}

///|
/// The addresses of a request. An address of a known platform gets its standard
/// form.
fn mapping_addresses(
  sources : @core.CounterpartSources,
  texts : ReadOnlyArray[String],
) -> Result[ReadOnlyArray[@planning.MappedAddress], String] {
  let out : Array[@planning.MappedAddress] = []
  for text in texts {
    guard @planning.MappedAddress::parse(text) is Some(address) else {
      return Err(
        "`\{text}` is not an address. Write the complete address from the browser, such as `https://github.com/acme/billing/milestone/7`.",
      )
    }
    out.push(
      match sources.of(address) {
        Some((_, standard)) => standard.mapped()
        None => address
      },
    )
  }
  Ok(ReadOnlyArray::from_array(out))
}

///|
async fn App::mapping_target(
  self : App,
  request : @app.MilestoneMappingRequest,
) -> Result[MappingTarget, String] noraise {
  let project = request.workspace.project
  if self.ensure_project_registered(project) is Err(reason) {
    return Err(reason)
  }
  if self.is_demo(project) {
    return Err(demo_counterpart_reason)
  }
  let sources = self.work_sources.counterparts
  let add = match mapping_addresses(sources, request.add) {
    Ok(addresses) => addresses
    Err(reason) => return Err(reason)
  }
  let remove = match mapping_addresses(sources, request.remove) {
    Ok(addresses) => addresses
    Err(reason) => return Err(reason)
  }
  let workspace = match self.resolve_sync_workspace(request.workspace) {
    Ok(workspace) => workspace
    Err(reason) => return Err(reason)
  }
  let documents = self
    .analysis_executor()
    .list_planning_documents(request.workspace) catch {
      Refusal(reason) => return Err(reason)
    }
  guard documents.milestones
    .iter()
    .find_first(item => {
      !item.archived && item.document.name == request.milestone
    })
    is Some(milestone) else {
    return Err("The plan has no active milestone `\{request.milestone}`.")
  }
  Ok({
    root: workspace.root,
    document: milestone.document,
    add,
    remove,
    mapped: milestone.maps_to,
    denied: match self.authorize_sync_workspace(workspace, Write) {
      Denied(reason~, ..) => Some(reason)
      Allowed => None
    },
  })
}

///|
/// The entries of a document that the change adds and removes. Two forms of one
/// address are one counterpart.
fn MappingTarget::entries(
  self : MappingTarget,
  sources : @core.CounterpartSources,
  present : ReadOnlyArray[@planning.MappedAddress],
) -> (
  ReadOnlyArray[@planning.MappedAddress],
  ReadOnlyArray[@planning.MappedAddress],
) {
  let has = (
    list : ReadOnlyArray[@planning.MappedAddress],
    address : @planning.MappedAddress,
  ) => {
    let key = sources.key(address)
    list.iter().any(other => sources.key(other) == key)
  }
  let add : Array[@planning.MappedAddress] = []
  for address in self.add {
    if !has(present, address) && !has(ReadOnlyArray::from_array(add), address) {
      add.push(address)
    }
  }
  (
    ReadOnlyArray::from_array(add),
    ReadOnlyArray::from_array(
      present
      .iter()
      .filter(address => has(self.remove, address) && !has(self.add, address))
      .collect(),
    ),
  )
}

///|
/// The lines that a person can add to a document that Mission Control cannot
/// change.
fn MappingTarget::lines(
  self : MappingTarget,
  sources : @core.CounterpartSources,
) -> ReadOnlyArray[String] {
  let (add, remove) = self.entries(sources, self.mapped)
  let all = [
    ..self.mapped.iter().filter(address => !remove.contains(address)).collect(),
    ..add,
  ]
  let edit = @planning.edit_mapping(
    "---\ntype: Milestone\n---\n",
    add=ReadOnlyArray::from_array(all),
  ) catch {
    _ => return []
  }
  edit.after
}

///|
/// The file of the document, or the reason why Mission Control cannot change it.
async fn App::mapping_file(
  self : App,
  workspace : @app.WorkspaceRef,
  target : MappingTarget,
) -> Result[@core.AuthoringRelPath, String] noraise {
  if target.denied is Some(reason) {
    return Err(reason)
  }
  let (_, loaded, _) = self.load_products_under_lock(
    workspace.workspace,
    target.root,
  )
  let label = target.document.bundle_label
  if require_local_writable_bundle(loaded, label) is Err(_) {
    return Err("The document is in a source that is read-only here.")
  }
  match @core.normalize_product_bundle_doc_path(target.document.document_path) {
    Ok(path) => @core.join_bundle_and_doc_rel(label, path)
    Err(reason) => Err(reason)
  }
}

///|
/// The text of the document with its fingerprint.
async fn mapping_text(
  root : @core.FolderPath,
  file : @core.AuthoringRelPath,
) -> Result[(String, String), String] noraise {
  match read_confined_utf8_with_fingerprint(root, file, None) {
    Ok((text, fingerprint, _, _)) => Ok((text, fingerprint))
    Err(Refused(message~, ..) | FingerprintConflict(message~, ..)) =>
      Err(message)
    Err(_) => Err("Mission Control cannot read the document.")
  }
}

///|
/// The edit of one text of the document.
fn MappingTarget::edit(
  self : MappingTarget,
  sources : @core.CounterpartSources,
  text : String,
) -> Result[@planning.MappingEdit, String] {
  try {
    let (add, remove) = self.entries(sources, @planning.mapped_in(text))
    Ok(@planning.edit_mapping(text, add~, remove~))
  } catch {
    err => Err(err.message())
  }
}

///|
/// The result of the check of one address, from the facts in memory.
fn App::checked_counterpart(
  self : App,
  address : @planning.MappedAddress,
) -> @app.CheckedCounterpart {
  match self.work_sources.counterparts.of(address) {
    None =>
      {
        address: address.to_string(),
        platform: None,
        check: NotChecked(
          "Mission Control cannot read this address, so it cannot count its work.",
        ),
      }
    Some((source, standard)) =>
      {
        address: address.to_string(),
        platform: Some(source.label()),
        check: match self.counterparts.reading(standard.to_string()) {
          Read({ problem: None, title, state, .. }) => Found(title~, state~)
          Read({ problem: Some(reason), .. }) | NotRead(reason) =>
            NotChecked(reason)
          NotReadYet | NoReader => NotChecked("Nobody checked this address.")
        },
      }
  }
}

///|
/// The reply for one text of the document.
fn App::mapping_reply(
  self : App,
  target : MappingTarget,
  file : @core.AuthoringRelPath,
  text : String,
  fingerprint : String,
) -> @app.MilestoneMapping {
  let sources = self.work_sources.counterparts
  match target.edit(sources, text) {
    Err(reason) => Refused(reason)
    Ok(edit) if !edit.is_changed() => Unchanged
    Ok(edit) => {
      let present = @planning.mapped_in(text) catch { _ => [] }
      let (add, _) = target.entries(sources, present)
      Ready({
        file: file.as_str(),
        fingerprint,
        before: edit.before,
        after: edit.after,
        added: add.map(address => self.checked_counterpart(address)),
      })
    }
  }
}

///|
/// RPC `preview_milestone_mapping`: the exact change, and a check of each new
/// address on its platform. The function writes nothing.
async fn App::preview_milestone_mapping(
  self : App,
  request : @app.MilestoneMappingRequest,
) -> @app.MilestoneMapping noraise {
  let target = match self.mapping_target(request) {
    Ok(target) => target
    Err(reason) => return Refused(reason)
  }
  let sources = self.work_sources.counterparts
  let file = match self.mapping_file(request.workspace, target) {
    Ok(file) => file
    Err(reason) => return ReadOnly(reason~, lines=target.lines(sources))
  }
  let (new_addresses, _) = target.entries(sources, target.mapped)
  self.read_counterparts(target.root, new_addresses, which=Old)
  match mapping_text(target.root, file) {
    Ok((text, fingerprint)) =>
      self.mapping_reply(target, file, text, fingerprint)
    Err(reason) => Refused(reason)
  }
}

///|
/// Writes the change when the document has the expected fingerprint. The caller
/// has the lock of the workspace.
async fn App::write_milestone_mapping(
  self : App,
  workspace : @app.WorkspaceRef,
  target : MappingTarget,
  expected_fingerprint : String,
) -> @app.MilestoneMappingSaved noraise {
  let sources = self.work_sources.counterparts
  let file = match self.mapping_file(workspace, target) {
    Ok(file) => file
    Err(reason) =>
      return NotSaved(ReadOnly(reason~, lines=target.lines(sources)))
  }
  let (text, fingerprint) = match mapping_text(target.root, file) {
    Ok(found) => found
    Err(reason) => return NotSaved(Refused(reason))
  }
  if fingerprint != expected_fingerprint {
    return NotSaved(self.mapping_reply(target, file, text, fingerprint))
  }
  let edit = match target.edit(sources, text) {
    Ok(edit) => edit
    Err(reason) => return NotSaved(Refused(reason))
  }
  if !edit.is_changed() {
    return NotSaved(Unchanged)
  }
  // The write compares the bytes one more time before it replaces the file.
  match
    write_existing_product_file_atomic(
      target.root,
      file,
      @utf8.encode(edit.text),
      expected=@utf8.encode(text),
    ) {
    Ok(_) => {
      self.invalidate_workspace_product_caches(workspace.workspace, target.root)
      Saved(file.as_str())
    }
    Err((_, reason)) => NotSaved(Refused(reason))
  }
}

///|
/// RPC `save_milestone_mapping`: writes the change of a preview when the document
/// is still the one of the preview.
async fn App::save_milestone_mapping(
  self : App,
  request : @app.SaveMilestoneMappingRequest,
) -> @app.MilestoneMappingSaved noraise {
  let target = match self.mapping_target(request.change) {
    Ok(target) => target
    Err(reason) => return NotSaved(Refused(reason))
  }
  let locked = with_workspace_apply_lock(self.agents, target.root, () => {
    self.write_milestone_mapping(
      request.change.workspace,
      target,
      request.expected_fingerprint,
    )
  }) catch {
    Refusal(reason) => return NotSaved(Refused(reason))
  }
  match locked {
    Ok(reply) => reply
    Err(reason) => NotSaved(Refused(reason))
  }
}

///|
/// RPC `list_counterpart_choices`: the open counterparts that each platform
/// offers for the project, or for the place in the request.
async fn App::list_counterpart_choices(
  self : App,
  request : @app.ListCounterpartChoicesRequest,
) -> @app.CounterpartChoices noraise {
  let project = request.workspace.project
  if self.ensure_project_registered(project) is Err(reason) {
    return Unavailable(reason)
  }
  if self.is_demo(project) {
    return Unavailable(demo_counterpart_reason)
  }
  let root = self.resolve_workspace_root(request.workspace) catch {
    Refusal(reason) => return Unavailable(reason)
  }
  let platforms : Array[@app.CounterpartPlatform] = []
  for source in self.work_sources.counterparts.all() {
    platforms.push({
      platform: source.label(),
      offer: match answer(source.choices(root, request.from), self.machine) {
        Ok({ place, choices, more, }) => Offered(place~, choices~, more~)
        Err({ reason, }) => NotOffered(reason)
      },
    })
  }
  Platforms(ReadOnlyArray::from_array(platforms))
}
