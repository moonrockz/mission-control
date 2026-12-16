///|
/// The two files and the private record must still describe one linked issue.
priv struct IssueReviewSource {
  doc : @intent.ProductIntentDoc
  digests : @workflow_ledger.LiveSourceDigests
  link : @intent.SyncLink
  slug : @factory.ChangeId
  proposal : @intent.DocumentPath
  proposal_hash : String
}

///|
/// A reviewer may change the status in Knowledge. Only that one line can
/// differ from the synchronized Draft. The ledger still hashes all bytes.
fn issue_review_fingerprint(
  doc : @intent.ProductIntentDoc,
  link : @intent.SyncLink,
) -> Bool {
  if doc.semantic_fingerprint() == link.product_fingerprint() {
    return true
  }
  guard doc.status() is Ready else { return false }
  let original = @intent.normalize_lf(doc.raw_text()).replace(
    old="\nstatus: Ready\n",
    new="\nstatus: Draft\n",
  )
  @intent.SemanticFingerprint::of_product_document(original) ==
  link.product_fingerprint()
}

///|
async fn App::issue_review_source(
  self : App,
  ws : ResolvedWorkspace,
  p : Reservation[@app.WorkSource],
  row : @app.IssuePlanRow,
) -> IssueReviewSource raise Refusal {
  guard row.slug is Some(name) &&
    name == p.input.slug &&
    !row.drift &&
    row.proposal is Some(preview) else {
    raise Refusal("Inspect and reconcile the linked proposal before review.")
  }
  let slug = @factory.ChangeId(issue_slug(name)) catch {
    _ => raise Refusal("Invalid factory change name.")
  }
  let origin = "openspec/changes/" + name
  guard read_contained_markdown(ws.root, origin + "/proposal.md")
    is Ok(Some((proposal, text, _))) &&
    text == preview else {
    raise Refusal("The proposal changed or is unavailable. Inspect it again.")
  }
  guard read_contained_markdown_digests(ws.root, p.view.path)
    is Ok(Some((path, raw_text, exact_digest, digests))) &&
    row.product == Some(raw_text) else {
    raise Refusal("Cannot read the linked Product Intent. Inspect it again.")
  }
  let doc = @intent.parse_product_intent_document(
    path~,
    raw_text~,
    exact_digest~,
    default_product_urn=default_product_urn_for(ws),
  ) catch {
    err => raise Refusal(err.message())
  }
  let keys = ws.lookup_workspace_keys()
  guard doc.existing_link() is Some(link) &&
    link.framework() == @intent.AdapterId::openspec() &&
    keys.contains(link.target_workspace()) &&
    link.origin_path().as_str() == origin &&
    link.product_path() == path &&
    link.intent_id() == doc.intent_id() &&
    link.product_urn() == doc.product_urn() &&
    link.portable_uri().as_str() == p.uri &&
    doc.status() is (Draft | Ready) &&
    row.ready == (doc.status() is Ready) &&
    row.purpose == doc.purpose() &&
    row.scope == doc.scope() &&
    issue_review_fingerprint(doc, link) &&
    @intent.normalize_lf(raw_text).contains(
      "\n## Source\n\n<\{p.observation.url()}>",
    ) else {
    raise Refusal(
      "The linked intent or its contents changed. Inspect it again.",
    )
  }
  guard read_framework_artifact_snapshot(
      ws.root,
      link.framework(),
      link.origin_path(),
    )
    is Ok((files, _)) &&
    self.issue_scope_matches(ws, link, files[:]) &&
    @intent.extract_portable_intent_uris(text)
    .iter()
    .all(uri => uri == link.portable_uri()) else {
    raise Refusal(
      "The OpenSpec change differs from the linked intent. Compare it again.",
    )
  }
  self.check_issue_import_links(ws, link, Some(link))
  let index = self.read_sync_link_index() catch {
    _ => raise Refusal("The intent link index is unavailable.")
  }
  guard keys
    .iter()
    .any(key => {
      let entry = @core.IndexedSyncLink(product_workspace=key, link~)
      index.find_by_product_path(product_workspace=key, path) == Some(entry)
    }) else {
    raise Refusal(
      "The proposal and Product Intent links disagree. Inspect them again.",
    )
  }
  { doc, digests, link, slug, proposal, proposal_hash: intake_hash(text), }
}

///|
/// Keep the workspace, index and Discovery stable until the private binding is
/// durable. Ledger RPCs take these same locks, so use their decider in place.
async fn App::issue_review(
  self : App,
  ws : ResolvedWorkspace,
  record : Tracked,
  row : @app.IssuePlanRow,
  edit : @app.IssueEdit,
  apply : Bool,
  approved~ : String? = None,
) -> String raise Refusal {
  guard record.target == ws.ws_ref &&
    record.source is Issue(_) &&
    row.work.id == Some(record.id) &&
    record.promotion is Some(p) &&
    p.view.complete &&
    row.work.promotion is Some(view) &&
    view.discovery == p.view.discovery &&
    view.path == p.view.path else {
    raise Refusal("Import a linked Draft for this issue first.")
  }
  let project = ws.ws_ref.project
  let mut result : Result[String, String] = Err("Cannot lock the Discovery.")
  let locked = self.with_intent_sync_locks([ws.root], async fn() -> Unit noraise {
    self.workflow_ledger.store.val.with_project_lock(project, () => {
      result = Ok(
        self.issue_review_locked(
          ws,
          record,
          p,
          row,
          view.current_revision,
          edit,
          apply,
          approved,
        ),
      ) catch {
        Refusal(reason) => Err(reason)
        @workflow_ledger.WorkflowLedgerError::InvalidProducerRef(..) =>
          Err("Enter a valid producer reference.")
        @workflow_ledger.WorkflowLedgerError::InvalidEvidenceRef(..) =>
          Err("Enter a valid review evidence reference.")
        _ => Err("Cannot record the review. Inspect the Discovery and retry.")
      }
    }) catch {
      err => result = Err(err.message())
    }
  })
  if locked is Err(reason) {
    raise Refusal(reason)
  }
  match result {
    Ok(message) => message
    Err(reason) => raise Refusal(reason)
  }
}

///|
async fn App::issue_review_locked(
  self : App,
  ws : ResolvedWorkspace,
  record : Tracked,
  p : Reservation[@app.WorkSource],
  row : @app.IssuePlanRow,
  revision : Int32?,
  edit : @app.IssueEdit,
  apply : Bool,
  approved : String?,
) -> String {
  let project = ws.ws_ref.project
  let latest_work = self.issue_record(ws, record.id)
  guard latest_work.promotion is Some(saved) &&
    saved.view == p.view &&
    latest_work.source == record.source else {
    raise Refusal("The issue or the linked intent changed. Inspect it again.")
  }
  let discovery = domain_discovery_id(p.view.discovery)
  let state = self.workflow_ledger.load_state(project, discovery)
  guard state.lifecycle() is Active &&
    state.project() == Some(project) &&
    state.discovery_id() == Some(discovery) &&
    state.source_ref() == Some(domain_source_ref(p.discovery.source_ref)) &&
    state.title() == Some(domain_title(p.discovery.title)) &&
    state.producer() == Some(domain_producer(p.discovery.producer)) &&
    state.rationale() == Some(domain_rationale(p.discovery.rationale)) else {
    raise Refusal("The original Discovery is unavailable, inactive or changed.")
  }
  let src = self.issue_review_source(ws, p, row)
  let current = state.current_revision()
  let status = domain_status_from_intent(src.doc.status())
  let path = @workflow_ledger.SourceRef(src.doc.path().as_str())
  let uri = src.link.portable_uri()
  let rationale = @workflow_ledger.Rationale(
    "Review the linked proposal (SHA-256 \{src.proposal_hash}) and Product Intent (\{src.digests.for_algorithm(Sha256)}).",
  )
  let same = current is Some(r) &&
    r.intent_uri() == Some(uri) &&
    r.source_ref() == path &&
    r.status() == status &&
    r.source_digest() ==
    src.digests.for_algorithm(r.source_digest().algorithm()) &&
    r.rationale() == rationale
  let latest = current.map(r => r.revision().to_int())
  match edit {
    MarkReady(raw) => {
      let producer = @workflow_ledger.ProducerRef(raw)
      guard same &&
        latest == revision &&
        status is Draft &&
        current is Some(r) &&
        r.handoff() is None else {
        raise Refusal(
          "Record and review this exact Draft before marking it Ready.",
        )
      }
      let (_, loaded, _) = self.load_products_under_lock(
        ws.ws_ref.workspace,
        ws.root,
      )
      guard loaded.writable_bundles.contains(p.input.bundle) &&
        verify_sync_workspace_target(ws.root, p.view.path) is Ok((rel, _, _)) else {
        raise Refusal("Check write access to this Product Intent.")
      }
      let before = src.doc.raw_text()
      let after = before.replace(
        old="\nstatus: Draft\n",
        new="\nstatus: Ready\n",
      )
      guard before != after && before.split("\nstatus: Draft\n").count() == 2 else {
        raise Refusal("Check the Draft status in Knowledge.")
      }
      if !apply {
        return "Mark \{path} Ready after review by \{producer}.\n\{after}\nRecord the Ready revision separately before handoff."
      }
      if write_existing_product_file_atomic(
          ws.root,
          rel,
          @utf8.encode(after),
          expected=@utf8.encode(before),
        )
        is Err((_, reason)) {
        raise Refusal(reason)
      }
      self.invalidate_workspace_product_caches(ws.ws_ref.workspace, ws.root)
      "Marked Ready. Record and review the new revision."
    }
    Review(raw) => {
      let producer = @workflow_ledger.ProducerRef(raw)
      if same && current is Some(r) && r.producer() == producer {
        return "Revision \{r.revision()} is already recorded for review."
      }
      guard latest == revision else {
        raise Refusal("The Discovery revision changed. Inspect it again.")
      }
      let next = match current {
        Some(r) => r.revision().next()
        None => @workflow_ledger.RevisionNumber::first()
      }
      if !apply {
        return "Record \{src.doc.status().as_str()} revision \{next} of \{path} for review by \{producer}.\nPurpose\n\{src.doc.purpose()}\nScope\n\{src.doc.scope()}\nThis does not approve delivery."
      }
      let command : @workflow_ledger.WorkflowLedgerCommand = RecordRevision(
        fact_id=self.workflow_ledger.next_fact_id("rev"),
        intent_uri=Some(uri),
        source_ref=path,
        source_digest=src.digests.for_algorithm(Fnv1a64),
        status~,
        producer~,
        rationale~,
        recorded_at=(self.now)(),
      )
      self.commit_issue_review(
        ws,
        record,
        src,
        state,
        discovery,
        issue_review_events(state, command),
        None,
      )
      "Recorded revision \{next} for review. Delivery still requires a verified Ready intent handoff."
    }
    Handoff(input) => {
      guard status is Ready else {
        raise Refusal(
          "The Product Intent is still Draft. Review it and record a Ready revision first.",
        )
      }
      guard same &&
        latest == revision &&
        latest == Some(input.revision) &&
        current is Some(r) else {
        raise Refusal(
          "Record the current Ready revision and review the proposal again.",
        )
      }
      self.bind_issue_handoff(
        ws, latest_work, src, state, discovery, r, input, apply, approved,
      )
    }
    _ => raise Refusal("Choose review or intent handoff.")
  }
}

///|
fn issue_review_events(
  state : @workflow_ledger.WorkflowLedgerState,
  command : @workflow_ledger.WorkflowLedgerCommand,
) -> ReadOnlyArray[@workflow_ledger.WorkflowLedgerEvent] raise Refusal {
  match @workflow_ledger.decide(state, command) {
    Ok(events) => events
    Err(reason) => raise Refusal(reason.message())
  }
}
