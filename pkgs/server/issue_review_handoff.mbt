///|
/// Use the same live bundle and workflow gate as record_ledger_handoff. A
/// supplied review reference cannot override a failed active gate.
async fn App::issue_ready_evidence(
  self : App,
  ws : ResolvedWorkspace,
  doc : @intent.ProductIntentDoc,
  wf : @core.WorkspaceWorkflow,
  evidence : @workflow_ledger.EvidenceRef,
) -> ReadOnlyArray[@workflow_ledger.EvidenceRef] {
  if !wf.notes.is_empty() ||
    wf.unloaded_policy_file is Some(_) ||
    !wf.file_problems.is_empty() ||
    !wf.effective.problems.is_empty() {
    raise Refusal("Fix the workspace workflow before checking the Ready gate.")
  }
  let links = self.workflow_ledger.load_links_state(ws.ws_ref.project)
  if links.references_disputed_fact(evidence) is Some(_) {
    raise Refusal(
      "A disputed or retracted fact cannot authorize an intent handoff.",
    )
  }
  if @core.has_active_ready_exit_gate(wf) {
    let bundle = load_contained_okf_bundle(ws.root, doc.path())
    let items = self.inspect_live_intent_items_for_gate(ws)
    match
      @core.evaluate_ready_exit_gate_for_bundle(
        wf,
        bundle,
        doc.path().as_str(),
        doc.product_urn(),
        doc.intent_id(),
        items[:],
        observed=@okf.Instant::of_millis((self.now)().to_int64()),
      ) {
      GateUnsatisfied(reason~, ..) => raise Refusal(reason)
      GateSatisfied => {
        let gate = @workflow_ledger.EvidenceRef(
          "gate:\{wf.effective.name.to_string()}:refine->deliver:ready:satisfied",
        )
        if gate != evidence {
          return [gate, evidence]
        }
      }
      GateNotActive => ()
    }
  }
  [evidence]
}

///|
async fn App::bind_issue_handoff(
  self : App,
  ws : ResolvedWorkspace,
  record : Tracked,
  src : IssueReviewSource,
  state : @workflow_ledger.WorkflowLedgerState,
  discovery : @workflow_ledger.DiscoveryId,
  r : @workflow_ledger.RevisionRecord,
  input : @app.IssueHandoff,
  apply : Bool,
  approved : String?,
) -> String {
  let producer = @workflow_ledger.ProducerRef(input.producer)
  let evidence = @workflow_ledger.EvidenceRef(input.evidence)
  if check_list_error(input.checks) is Some(reason) {
    raise Refusal(reason)
  }
  let slug = src.slug.as_string()
  // No capability is generated when binding an existing OpenSpec change.
  let publication : @app.PublishItem = {
    item: record.id,
    revision: @app.WireRevisionNumber(input.revision),
    slug,
    capability: "",
    checks: input.checks.copy(),
  }
  if record.delivery is Some(d) && d.input != publication {
    raise Refusal("This issue already has a different delivery reservation.")
  }
  let contract = match self.read_workflow_files_strict_for(ws.ws_ref) {
    Ok(files) => files
    Err(reason) => raise Refusal(reason)
  }
  let wf = @core.WorkspaceWorkflow::of_files(contract)
  let refs = self.issue_ready_evidence(ws, src.doc, wf, evidence)
  let workflow = @app.WireWorkflowName(wf.effective.name.to_string())
  let workflow_digest = @runs.workflow_digest(wf.effective)
  let gate = @workflow_ledger.GateName::ready()
  // The approval also binds the check list if the private save is interrupted.
  // The ledger topology digest alone omits artifact and waiver requirements.
  let binding = intake_hash(
    ToJson::to_json((publication, contract.digest())).stringify(),
  )
  let rationale = @workflow_ledger.Rationale(
    "Bind the reviewed proposal for delivery (SHA-256 \{binding}).",
  )
  let revision = r.revision()
  let recorded_at = (self.now)()
  let events : ReadOnlyArray[@workflow_ledger.WorkflowLedgerEvent] = match
    r.handoff() {
    Some(h) => {
      guard h.workspace() == Some(ws.ws_ref) &&
        h.revision() == revision &&
        h.intent_uri() == src.link.portable_uri() &&
        h.source_digest() == r.source_digest() &&
        h.workflow() == workflow &&
        h.workflow_digest() == workflow_digest &&
        h.gate() == gate &&
        h.producer() == producer &&
        h.evidence_refs() == refs &&
        h.rationale() == rationale else {
        raise Refusal(
          "The recorded intent handoff differs. Check the revision, workflow, evidence and required checks.",
        )
      }
      []
    }
    None => {
      if record.delivery is Some(_) {
        raise Refusal("The saved delivery has no matching intent handoff.")
      }
      if !apply {
        []
      } else {
        issue_review_events(
          state,
          RecordIntentHandoff(
            workspace=Some(ws.ws_ref),
            fact_id=self.workflow_ledger.next_fact_id("handoff"),
            revision~,
            intent_uri=src.link.portable_uri(),
            expected_source_digest=Some(r.source_digest()),
            live_digests=src.digests,
            current_status=domain_status_from_intent(src.doc.status()),
            workflow~,
            workflow_digest~,
            gate_check=Satisfied(gate~, evidence_refs=refs),
            producer~,
            rationale~,
            recorded_at~,
          ),
        )
      }
    }
  }
  let preview = "Bind Ready revision \{revision} of \{src.doc.path().as_str()} to \{slug} without changing the proposal.\nProducer \{producer}\nReview evidence \{evidence}\nWorkflow \{workflow.to_string()} (\{workflow_digest.to_string()})\nGate approval \{binding}\nRequired checks \{input.checks.join(", ")}"
  if !apply {
    return preview
  }
  guard approved == Some(preview) else {
    raise Refusal(
      "The workflow or handoff changed. Review the current evidence again.",
    )
  }
  // Project the approved event before appending it so an occupied stream
  // cannot leave a new handoff behind.
  let mut projected = state
  for event in events {
    projected = projected.apply_checked(
      @workflow_ledger.StoredLedgerEvent(
        sequence=projected.last_sequence() + 1L,
        recorded_at~,
        event~,
      ),
    )
  }
  guard @workflow_ledger.state_to_wire_detail(
      projected,
      verified_at=recorded_at,
    )
    is Some(detail) &&
    detail.revisions.get(detail.revisions.length() - 1)
    is Some({ handoff: Some(handoff), .. }) else {
    raise Refusal("Cannot verify the intent handoff.")
  }
  let outputs : Map[String, String] = Map([
    (src.doc.path().as_str(), intake_hash(src.doc.raw_text())),
    (src.proposal.as_str(), src.proposal_hash),
  ])
  let delivery : Publication = {
    input: publication,
    handoff,
    published: true,
    link: Some(@core.sync_link_to_wire(src.link)),
    outputs,
  }
  let stream = delivery.view().stream
  if record.delivery is Some(saved) {
    guard saved.handoff == handoff &&
      saved.link == delivery.link &&
      saved.outputs == outputs else {
      raise Refusal(
        "The linked files or handoff changed. Check the existing delivery.",
      )
    }
    if saved.published {
      return "Revision \{revision} is already bound to \{slug} on \{stream}."
    }
  }
  if !factory_stream_free(ws.root, stream) {
    raise Refusal("The factory stream is occupied or unavailable.")
  }
  self.commit_issue_review(
    ws,
    record,
    src,
    state,
    discovery,
    events,
    Some(delivery),
    expected_workflow=contract,
  )
  "Bound revision \{revision} to \{slug} on \{stream}. Required checks are pending."
}

///|
/// Take the private lock last. Recheck both files after gate evaluation.
/// A lost save can replay the same binding from the immutable handoff.
async fn App::commit_issue_review(
  self : App,
  ws : ResolvedWorkspace,
  record : Tracked,
  src : IssueReviewSource,
  state : @workflow_ledger.WorkflowLedgerState,
  discovery : @workflow_ledger.DiscoveryId,
  events : ReadOnlyArray[@workflow_ledger.WorkflowLedgerEvent],
  delivery : Publication?,
  expected_workflow? : @core.WorkflowFiles,
) -> Unit raise Refusal {
  let target = ws.ws_ref
  let saved = self.with_intake_lock(target, async fn() -> String? noraise {
    try {
      guard self.lookup_work(target, record.id) is Ok(latest) &&
        encode_tracked(latest) == encode_tracked(record) &&
        self.issue_links(target).get(record.id.to_string()) is Some(link) &&
        link.pending is None &&
        link.slug == src.slug.as_string() &&
        self.authorize_sync_workspace(ws, Read) is Allowed &&
        self.authorize_sync_workspace(ws, Write) is Allowed &&
        read_contained_markdown(ws.root, src.doc.path().as_str())
        is Ok(Some((_, product, _))) &&
        product == src.doc.raw_text() &&
        read_contained_markdown(ws.root, src.proposal.as_str())
        is Ok(Some((_, text, _))) &&
        intake_hash(text) == src.proposal_hash else {
        return Some(
          "The issue, access or linked files changed. Inspect them again.",
        )
      }
      if expected_workflow is Some(files) &&
        self.read_workflow_files_strict_for(target) != Ok(files) {
        return Some(
          "The workflow changed. Review the current Ready gate again.",
        )
      }
      if !events.is_empty() {
        ignore(
          self.workflow_ledger.store.val.append(
            target.project,
            discovery,
            expected_version_of(state.last_sequence()),
            events,
          ),
        )
      }
      if delivery is Some(d) {
        guard self.selected_handoff(latest, d.input) is Ok(h) && h == d.handoff else {
          return Some(
            "Cannot confirm the recorded intent handoff. Check the Discovery.",
          )
        }
        self.save_work({ ..latest, delivery, })
      }
      None
    } catch {
      _ =>
        Some(
          "Cannot save the review. Inspect the Discovery and retry the same request.",
        )
    }
  })
  match saved {
    Err(reason) | Ok(Some(reason)) => raise Refusal(reason)
    Ok(None) => ()
  }
}
