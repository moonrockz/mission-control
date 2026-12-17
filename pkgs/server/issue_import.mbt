///|
/// A linked import has the same reservation as a KB-first promotion. Only the
/// initial Draft and its approval digest differ. Keep them frozen on reconcile.
fn issue_draft_reservation(
  ws : ResolvedWorkspace,
  record : Tracked,
  slug : String,
  fields : @app.IssueImport,
) -> Reservation[@app.WorkSource] raise Refusal {
  let input : @app.PromoteItem = {
    item: record.id,
    bundle: fields.bundle,
    slug,
    // The shared title comes from the selected change. Only the public URL
    // of the private issue snapshot belongs in the product document.
    title: Some(
      @app.WireDiscoveryTitle(slug.replace_all(old="-", new=" ")) catch {
        _ => raise Refusal("Choose a shorter change name for the Draft.")
      },
    ),
    producer: @app.WireProducerRef(fields.producer) catch {
      _ => raise Refusal("Enter a producer reference without spaces.")
    },
    rationale: @app.WireRationale(@intent.normalize_lf(fields.purpose)) catch {
      _ => raise Refusal("Enter a Purpose of 1 to 1024 characters.")
    },
  }
  let source = record.promotion.map(p => p.observation).unwrap_or(record.source)
  guard source is Issue(issue) &&
    @core.IssueLocator::parse(issue.url) is Some(_) else {
    raise Refusal("Inspect the GitHub issue again.")
  }
  match
    draft_plan(
      ws,
      { ..record, source, },
      input,
      scope=fields.scope.trim().to_owned(),
    ) {
    Ok(plan) => plan
    Err(reason) => raise Refusal(reason)
  }
}

///|
/// Change only the reviewed sections and status. Preserve comments, extensions,
/// other sections and the original public source. Refuse a structural edit that
/// would make replacement ambiguous.
fn revised_issue_draft(
  doc : @intent.ProductIntentDoc,
  fields : @app.IssueImport,
  source : String,
) -> String raise Refusal {
  let text = @intent.strip_intent_sync_frontmatter(doc.raw_text())
  guard doc.status() is (Ready | Draft) &&
    @core.issue_section(text, "Source") == "<\{source}>" else {
    raise Refusal("Check the status and source of the linked Product Intent.")
  }
  let draft = if doc.status() is Ready {
    text.replace(old="\nstatus: Ready\n", new="\nstatus: Draft\n")
  } else {
    text
  }
  @core.revise_issue_sections(draft, purpose=fields.purpose, scope=fields.scope)
}

///|
/// The index can outlive a missing file. A copied document can also carry
/// a link that the index does not know. Check both directions in both places.
async fn App::check_issue_import_links(
  self : App,
  ws : ResolvedWorkspace,
  link : @intent.SyncLink,
  current : @intent.SyncLink?,
) -> Unit raise Refusal {
  let index = self.read_sync_link_index() catch {
    err => raise Refusal(err.message())
  }
  let keys = ws.lookup_workspace_keys()
  let check = fn(in_workspace : Bool, other : @intent.SyncLink) raise Refusal {
    let same_origin = keys.contains(other.target_workspace()) &&
      other.framework() == link.framework() &&
      other.origin_path() == link.origin_path()
    let same_product = in_workspace &&
      (
        other.product_path() == link.product_path() ||
        (
          other.product_urn() == link.product_urn() &&
          other.intent_id() == link.intent_id()
        )
      )
    if same_product || same_origin {
      guard in_workspace &&
        current == Some(other) &&
        same_origin &&
        other.portable_uri() == link.portable_uri() else {
        raise Refusal(
          "The proposal or Product Intent already has a different link. Inspect it again.",
        )
      }
    }
  }
  for entry in index.entries() {
    check(keys.contains(entry.product_workspace()), entry.link())
  }
  for doc in scan_product_documents(ws.root, ownership=true) {
    if doc.link is Some(other) {
      if doc.path != other.product_path() &&
        keys.contains(other.target_workspace()) &&
        other.origin_path() == link.origin_path() {
        raise Refusal(
          "A copied Product Intent points to this change. Check the original link.",
        )
      }
      check(true, other)
    }
  }
}

///|
/// Called under the workspace and sync index locks. The caller verifies the
/// private proposal link and binds the edit and both inputs to its preview.
async fn App::issue_import(
  self : App,
  ws : ResolvedWorkspace,
  record : Tracked,
  row : @app.IssuePlanRow,
  edit : @app.IssueEdit,
  apply : Bool,
) -> String raise Refusal {
  guard record.target == ws.ws_ref &&
    row.work.id == Some(record.id) &&
    record.source is Issue(_) &&
    row.slug is Some(slug) &&
    row.proposal is Some(proposal) else {
    raise Refusal("Link an active proposal to this issue first.")
  }
  ignore(issue_slug(slug))
  let (fields, plan) = match edit {
    Import(fields) =>
      (fields, issue_draft_reservation(ws, record, slug, fields))
    Reconcile(fields) => {
      guard record.promotion is Some(saved) &&
        saved.view.complete &&
        saved.input.slug == slug else {
        raise Refusal("Open the linked Product Intent before reconciling.")
      }
      (fields, saved)
    }
    _ => raise Refusal("Choose Import or Reconcile.")
  }
  guard !fields.purpose.trim().is_empty() && !fields.scope.trim().is_empty() else {
    raise Refusal("Enter both Purpose and Scope.")
  }
  let (_, loaded, _) = self.load_products_under_lock(
    ws.ws_ref.workspace,
    ws.root,
  )
  guard loaded.writable_bundles.contains(plan.input.bundle) else {
    raise Refusal("Choose a writable local product bundle.")
  }
  let (key, origin, uri) = (
    @intent.WorkspaceKey(ws.sync_workspace_key()),
    @intent.DocumentPath("openspec/changes/" + slug),
    @intent.PortableIntentUri(plan.uri),
  ) catch {
    _ => raise Refusal("Check the workspace and Product Intent identity.")
  }
  let path = uri.path()
  guard path.as_str() == plan.view.path &&
    uri.intent_id().as_str() == slug &&
    !path.as_str().has_prefix(origin.as_str() + "/") else {
    raise Refusal("Check the reserved Product Intent path and identity.")
  }
  let framework = @intent.AdapterId::openspec()
  let (files, digests) = match
    read_framework_artifact_snapshot(ws.root, framework, origin) {
    Ok(snapshot) => snapshot
    Err(reason) => raise Refusal(reason)
  }
  guard files
    .iter()
    .any(pair => {
      pair.0.as_str() == origin.as_str() + "/proposal.md" && pair.1 == proposal
    }) else {
    raise Refusal("The proposal changed. Inspect it again.")
  }
  for back_link in @intent.extract_portable_intent_uris(proposal) {
    guard back_link == uri else {
      raise Refusal("The proposal names another Product Intent.")
    }
  }
  let existing = match read_contained_markdown(ws.root, path.as_str()) {
    Ok(file) => file
    Err(reason) => raise Refusal(reason)
  }
  let current = existing.bind(file => {
    @intent.parse_intent_sync_frontmatter(path, file.1)
  })
  let base = match edit {
    Reconcile(_) => {
      guard existing is Some((_, text, _)) &&
        row.product == Some(text) &&
        current is Some(old) &&
        old.portable_uri() == uri &&
        ws.lookup_workspace_keys().contains(old.target_workspace()) &&
        old.framework() == framework &&
        old.origin_path() == origin else {
        raise Refusal("The Product Intent link changed. Inspect it again.")
      }
      let doc = @intent.parse_product_intent_document(
        path~,
        raw_text=text,
        default_product_urn=uri.product_urn(),
      ) catch {
        _ => raise Refusal("Cannot read the linked Product Intent.")
      }
      guard doc.intent_id() == uri.intent_id() &&
        doc.product_urn() == uri.product_urn() else {
        raise Refusal("The Product Intent changed. Compare it again.")
      }
      revised_issue_draft(doc, fields, plan.observation.url())
    }
    _ => plan.draft
  }
  let link = @intent.SyncLink(
    product_urn=uri.product_urn(),
    intent_id=uri.intent_id(),
    product_path=path,
    framework~,
    target_workspace=current.map(old => old.target_workspace()).unwrap_or(key),
    origin_path=origin,
    product_fingerprint=@intent.SemanticFingerprint::of_product_document(base),
    framework_fingerprint=@intent.SemanticFingerprint::of_framework_files(
      files[:],
    ),
  )
  let draft = @intent.upsert_intent_sync_frontmatter(base, link)
  let parsed = @intent.parse_product_intent_document(
    path~,
    raw_text=draft,
    default_product_urn=uri.product_urn(),
  ) catch {
    _ => raise Refusal("Cannot read the proposed Draft.")
  }
  guard parsed.status() is Draft &&
    parsed.existing_link() == Some(link) &&
    parsed.purpose() == @intent.normalize_lf(fields.purpose).trim().to_owned() &&
    parsed.scope() == @intent.normalize_lf(fields.scope).trim().to_owned() else {
    raise Refusal(
      "Check Purpose and Scope for extra headings or changed sections.",
    )
  }
  let discovery = self.show_ledger_discovery({
    project: record.target.project,
    discovery_id: plan.view.discovery,
  })
  match (record.promotion, discovery) {
    (None, NotFound(..)) => ()
    (None, _) => raise Refusal("Discovery unavailable or already in use.")
    (Some(saved), NotFound(..)) if !saved.view.complete => ()
    (Some(_), _) =>
      if check_reserved_discovery(plan.discovery, discovery) is Err(reason) {
        raise Refusal(reason)
      }
  }
  let reservation = if edit is Import(_) {
    let digest = approval_digest(
      ws.ws_ref,
      plan.input,
      plan.uri,
      plan.discovery,
      draft,
      plan.view.path,
    )
    if record.promotion is Some(saved) {
      guard saved.view.digest == digest &&
        saved.draft == draft &&
        (!saved.view.complete || existing is Some(_)) else {
        raise Refusal("The saved promotion differs. Open the current Draft.")
      }
    }
    if existing is Some((_, text, _)) &&
      (record.promotion is None || text != draft) {
      raise Refusal("The Draft destination is occupied. Inspect it again.")
    }
    { ..plan, draft, view: { ..plan.view, digest, }, }
  } else {
    plan
  }
  self.check_issue_import_links(ws, link, current)
  if !apply {
    return draft
  }
  if record.promotion is None &&
    self.reserve_promotion(record, reservation) is Refused(reason) {
    raise Refusal(reason)
  }
  if edit is Import(_) && self.ensure_discovery(plan.discovery) is Err(reason) {
    raise Refusal(reason)
  }
  self.publish_issue_draft(ws, link, draft, existing, digests[:])
  write_private(self.issue_scope_path(ws, link), issue_scope_digest(files[:])) catch {
    _ =>
      raise Refusal(
        "The Draft was written. Retry the same review to record task progress.",
      )
  }
  if edit is Import(_) &&
    !record.promotion.map(p => p.view.complete).unwrap_or(false) &&
    self.complete_promotion(record, reservation.view) is Refused(reason) {
    raise Refusal(reason)
  }
  draft
}

///|
/// Framework files are read dependencies only. On recovery the matching
/// product may already exist and only the local index needs a write.
async fn App::publish_issue_draft(
  self : App,
  ws : ResolvedWorkspace,
  link : @intent.SyncLink,
  draft : String,
  existing : (@intent.DocumentPath, String, @intent.ExactByteDigest)?,
  digests : ArrayView[(@intent.DocumentPath, @intent.ExactByteDigest)],
) -> Unit raise Refusal {
  let path = link.product_path()
  let tokens = [
    @intent.ExpectedFileToken(
      workspace_role=ProductWorkspace,
      path~,
      expected_digest=existing.map(file => file.2),
    ),
  ]
  for pair in digests {
    tokens.push(
      @intent.ExpectedFileToken(
        workspace_role=FrameworkWorkspace,
        path=pair.0,
        expected_digest=Some(pair.1),
      ),
    )
  }
  let writes = if existing is Some((_, text, _)) && text == draft {
    []
  } else {
    [
      @intent.PlannedFileWrite(
        workspace_role=ProductWorkspace,
        path~,
        kind=if existing is None { CreateFile } else { UpdateFile },
        content=draft,
      ),
    ]
  }
  match
    self.publish_sync_batch(
      link.target_workspace(),
      ws.root,
      ws.root,
      writes[:],
      tokens[:],
      link,
      "Inspect the linked proposal and retry the Draft preview.",
    ) {
    Published(_) =>
      self.invalidate_workspace_product_caches(ws.ws_ref.workspace, ws.root)
    PublishFailed(reason~)
    | PublishPathEscapes(reason~, ..)
    | PublishTargetExists(reason~, ..)
    | PublishStaleInput(reason~, ..) => raise Refusal(reason)
    PublishPartialFailure(report) =>
      raise Refusal(report.reason + " " + report.recovery_action)
  }
  guard read_contained_markdown(ws.root, path.as_str())
    is Ok(Some((_, written, _))) &&
    written == draft else {
    raise Refusal("The Draft changed during import. Inspect it again.")
  }
}
