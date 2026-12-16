///|
#derive(ToJson, FromJson)
priv struct Publication {
  input : @app.PublishItem
  handoff : @app.WireIntentHandoff
  published : Bool
  link : @app.WireSyncLink?
  outputs : Map[String, String]
}

///|
fn Publication::view(self : Publication) -> @app.DeliveryView {
  let revision = self.input.revision.to_int()
  let stream = "work-" +
    intake_hash(self.input.item.to_string() + self.handoff.fact_id.to_string())[:32].to_owned() +
    "-r\{revision}"
  let checks = self.input.checks.map(name => @app.CheckResult::{
    name,
    result: "unknown",
    revision: None,
    evidence: None,
  })
  {
    revision,
    stream,
    checks,
    slug: self.input.slug,
    published: self.published,
    outcome: if self.published {
      "published"
    } else {
      "pending"
    },
    verification: "unknown",
    merge: None,
  }
}

///|
async fn App::selected_handoff(
  self : App,
  record : Tracked,
  input : @app.PublishItem,
) -> Result[@app.WireIntentHandoff, String] noraise {
  guard record.promotion is Some(p) && p.view.complete else {
    return Err("Promote a reviewed Draft first.")
  }
  guard self.show_ledger_discovery({
      project: record.target.project,
      discovery_id: p.view.discovery,
    })
    is Ready(detail~) &&
    detail.lifecycle is Active else {
    return Err("Discovery unavailable or inactive.")
  }
  guard detail.revisions.get(detail.revisions.length() - 1) is Some(r) &&
    r.revision == input.revision else {
    return Err("Select the current discovery revision.")
  }
  guard r.status is Ready &&
    r.handoff is Some(h) &&
    h.revision == r.revision &&
    h.gate.to_string() == "ready" else {
    return Err("A Ready revision and its verified handoff are required.")
  }
  guard h.workspace == Some(record.target) &&
    h.intent_uri.to_string() == p.uri &&
    r.source_ref.to_string() == p.view.path &&
    r.intent_uri == Some(h.intent_uri) &&
    r.source_digest == h.source_digest else {
    return Err("Handoff does not identify the promoted document.")
  }
  Ok(h)
}

///|
async fn App::publish_work(
  self : App,
  ws : ResolvedWorkspace,
  input : @app.PublishItem,
) -> @app.WorkReply noraise {
  let item = match self.lookup_work(ws.ws_ref, input.item) {
    Ok(r) => r
    Err(reason) => return Refused(reason)
  }
  if self.has_issue_reservation(ws.ws_ref, input.item) {
    return Refused(
      "Open the linked issue plan to continue without creating a second copy.",
    )
  }
  guard item.promotion is Some(p) && p.view.complete else {
    return Refused("Promote a reviewed Draft first.")
  }
  let mut record = item
  if item.delivery is Some(existing) && existing.link is Some(_) {
    if existing.input != input {
      return Refused("A different publication is reserved for this item.")
    }
  } else {
    if check_list_error(input.checks) is Some(reason) {
      return Refused(reason)
    }
    ignore(
      @core.validate_sync_slug(input.slug, ws.root.platform()) catch {
        err => return Refused(err.message())
      },
    )
    ignore(
      @factory.ChangeId(input.slug) catch {
        _ => return Refused("Invalid factory change name.")
      },
    )
    let handoff = match self.selected_handoff(item, input) {
      Ok(h) => h
      Err(reason) => return Refused(reason)
    }
    let pending : Publication = {
      input,
      handoff,
      published: false,
      link: None,
      outputs: Map([]),
    }
    // Release the private lock before waiting on the canonical workspace.
    if self.update_work(item.target, item.id, fn(current) {
        guard current is Some(latest) &&
          !latest.delivery.iter().any(d => d.link is Some(_)) else {
          return Err("Work changed. Retry publication.")
        }
        Ok({ ..latest, delivery: Some(pending), })
      })
      is Refused(reason) {
      return Refused(reason)
    }
    record = { ..item, delivery: Some(pending), }
  }
  let reply = self.materialize_with_work(
    {
      workspace: ws.ws_ref,
      product_intent: p.view.path,
      framework: @app.AdapterId::openspec(),
      slug: input.slug,
      target_workspace: None,
      capability: Some(input.capability),
      date: None,
      dry_run: false,
    },
    Some(record),
  )
  match reply {
    Materialized(..) =>
      self.query_work(
        { target: ws.ws_ref, query: Show(item.id), },
        actions=true,
      )
    Failed(reason~)
    | NotReady(reason~)
    | AlreadyLinked(reason~, ..)
    | TargetAlreadyExists(reason~, ..)
    | StaleInput(reason~, ..)
    | UnauthorizedWorkspace(reason~, ..)
    | PeerWorkspaceUnavailable(reason~, ..)
    | PathEscapesWorkspace(reason~, ..) => Refused(reason)
    _ =>
      Refused(
        "Publication incomplete. Check the product and OpenSpec files before retrying.",
      )
  }
}

///|
/// Run with workspace, intent index and discovery locks held. Compare the
/// exact bytes used by the planner as well as the live ledger digest.
async fn App::reserve_outputs(
  self : App,
  ws : ResolvedWorkspace,
  item : Tracked,
  link : @intent.SyncLink,
  writes : ArrayView[@intent.PlannedFileWrite],
  planned_digest : @intent.ExactByteDigest,
  wf : @core.WorkspaceWorkflow,
) -> Result[Unit, String] noraise {
  guard item.delivery is Some(pending) else {
    return Err("No publication reservation.")
  }
  let h = match self.selected_handoff(item, pending.input) {
    Ok(h) => h
    Err(reason) => return Err(reason)
  }
  if h != pending.handoff ||
    link.portable_uri().as_str() != h.intent_uri.to_string() {
    return Err("Ready handoff changed.")
  }
  guard read_contained_markdown_digests(ws.root, link.product_path().as_str())
    is Ok(Some((_, _, digest, live))) &&
    digest == planned_digest else {
    return Err("Intent changed while planning.")
  }
  let expected = domain_source_digest(h.source_digest) catch {
    _ => return Err("Invalid source digest.")
  }
  if live.for_algorithm(expected.algorithm()) != expected {
    return Err("Intent changed since the handoff.")
  }
  if !wf.notes.is_empty() ||
    wf.unloaded_policy_file is Some(_) ||
    !wf.file_problems.is_empty() ||
    !wf.effective.problems.is_empty() ||
    @runs.workflow_digest(wf.effective) != h.workflow_digest ||
    wf.effective.name.to_string() != h.workflow.to_string() {
    return Err("Workflow changed since the handoff.")
  }
  let index = self.read_sync_link_index() catch {
    _ => return Err("Link index unavailable.")
  }
  if index.find_by_framework_origin(
      target_workspace=link.target_workspace(),
      framework=link.framework(),
      origin_path=link.origin_path(),
    )
    is Some(_) {
    return Err("Another product intent owns this OpenSpec change.")
  }
  if !factory_stream_free(ws.root, pending.view().stream) {
    return Err("Factory stream occupied or inaccessible.")
  }
  let outputs : Map[String, String] = Map([])
  for w in writes {
    if w.workspace_role() is FrameworkWorkspace &&
      !(read_contained_markdown(ws.root, w.path().as_str()) is Ok(None)) {
      return Err("Change destination occupied or unreadable.")
    }
    outputs[w.path().as_str()] = intake_hash(w.content())
  }
  let wire = @core.sync_link_to_wire(link)
  match
    self.update_work(item.target, item.id, fn(current) {
      guard current is Some(r) &&
        r.delivery is Some(d) &&
        d.handoff == h &&
        d.input == pending.input &&
        !d.published else {
        return Err("Publication reservation changed.")
      }
      if d.link is Some(saved) && (saved != wire || d.outputs != outputs) {
        return Err("Publication plan changed. Files preserved.")
      }
      Ok({ ..r, delivery: Some({ ..d, link: Some(wire), outputs, }), })
    }) {
    Refused(reason) => Err(reason)
    Items(_) => Ok(())
  }
}

///|
async fn App::finish_publication(
  self : App,
  item : Tracked,
) -> @app.WorkReply noraise {
  self.update_work(item.target, item.id, fn(current) {
    guard current is Some(r) &&
      r.delivery is Some(d) &&
      d.link is Some(_) &&
      item.delivery is Some(original) &&
      d.input == original.input &&
      d.handoff == original.handoff else {
      return Err("Check the published files and retry the same request.")
    }
    Ok({ ..r, delivery: Some({ ..d, published: true, }), })
  })
}

///|
/// Publication itself updates product metadata. Check the post-write bytes
/// before consulting the Ready gate, which refers to the pre-write bytes.
async fn App::recover_publication(
  self : App,
  ws : ResolvedWorkspace,
  item : Tracked,
) -> @app.MaterializeIntentReply? noraise {
  guard self.lookup_work(ws.ws_ref, item.id) is Ok(latest) &&
    latest.delivery is Some(d) &&
    item.delivery is Some(original) &&
    d.input == original.input &&
    d.handoff == original.handoff else {
    return Some(Failed(reason="Publication reservation changed."))
  }
  guard d.link is Some(link) else { return None }
  let index = self.read_sync_link_index() catch {
    _ => return Some(Failed(reason="Link index unavailable."))
  }
  let key = @intent.WorkspaceKey(ws.sync_workspace_key()) catch {
    _ => return Some(Failed(reason="Invalid workspace."))
  }
  let path = @intent.DocumentPath(link.product_path) catch {
    _ => return Some(Failed(reason="Invalid linked document."))
  }
  let entry = index.find_by_product_path(product_workspace=key, path)
  if entry is Some(saved) && @core.sync_link_to_wire(saved.link()) != link {
    return Some(Failed(reason="Conflicting publication link. Files preserved."))
  }
  guard read_contained_markdown(ws.root, link.product_path)
    is Ok(Some((_, source, digest))) else {
    return Some(Failed(reason="Product file unavailable."))
  }
  let doc = @intent.parse_product_intent_document(
    path~,
    raw_text=source,
    default_product_urn=default_product_urn_for(ws),
    exact_digest=digest,
  ) catch {
    _ => return Some(Failed(reason="Invalid product file."))
  }
  if entry is None && !d.published && doc.existing_link() is None {
    return None
  }
  guard doc.existing_link() is Some(saved) &&
    @core.sync_link_to_wire(saved) == link &&
    !d.outputs.is_empty() else {
    return Some(Failed(reason="Conflicting product metadata. Files preserved."))
  }
  for name, hash in d.outputs {
    guard read_contained_markdown(ws.root, name) is Ok(Some((_, text, _))) &&
      intake_hash(text) == hash else {
      return Some(
        Failed(reason="Publication conflict at " + name + ". Files preserved."),
      )
    }
  }
  if entry is None {
    if index.find_by_portable_identity(
        product_workspace=key,
        product_urn=saved.product_urn(),
        intent_id=saved.intent_id(),
      )
      is Some(_) ||
      index.find_by_framework_origin(
        target_workspace=key,
        framework=saved.framework(),
        origin_path=saved.origin_path(),
      )
      is Some(_) {
      return Some(Failed(reason="Another link owns this change."))
    }
    if self.write_sync_link_index(index.upsert(product_workspace=key, saved))
      is Err(reason) {
      return Some(Failed(reason~))
    }
  }
  if !d.published && self.finish_publication(latest) is Refused(reason) {
    return Some(Failed(reason~))
  }
  Some(Materialized(link~, written_files=[]))
}

///|
async fn factory_stream_free(
  root : @core.FolderPath,
  stream : String,
) -> Bool noraise {
  guard verify_sync_workspace_target(root, ".dev/factory/changes/" + stream)
    is Ok((_, path, _)) else {
    return false
  }
  try {
    ignore(@fs.kind(path, follow_symlink=false))
    false
  } catch {
    @os_error.OSError(_) as err => err.is_ENOENT()
    _ => false
  }
}

///|
/// A saved check must correspond to one distinct factory requirement.
fn check_list_error(names : Array[String]) -> String? {
  if names.is_empty() {
    return Some("At least one required check is needed.")
  }
  let seen : Map[String, Bool] = Map([])
  for name in names {
    ignore(
      @factory.CheckName(name) catch {
        _ => return Some("Invalid check name.")
      },
    )
    if seen.contains(name) {
      return Some("Duplicate required check.")
    }
    seen[name] = true
  }
  None
}
