///|
test "mockup workspace blocks advancing when gates are open and advances once resolved" {
  let ws = MockupWorkspace::seed()
  let mask = ws.selected().unwrap()
  assert_eq(mask.id, ChgMask)
  assert_eq(mask.stage, Implement)
  assert_eq(mask.grade(), B)
  let before = ws.evaluate_gates(mask)
  assert_false(before.all_passed())
  assert_eq(before.open_count(), 3)

  // Advancing or approving while blocked does not change stage or decision.
  assert_eq(ws.advance_item(ChgMask).selected().unwrap().stage, Implement)
  let blocked_approve = ws.approve_selected_review()
  assert_eq(blocked_approve.review_decision(), Pending)
  assert_eq(blocked_approve.selected().unwrap().stage, Implement)

  // Resolving gates clears blockers and allows advancing to VerifyGate.
  let resolved = ws.resolve_open_gates(ChgMask)
  assert_eq(resolved.selected().unwrap().grade(), A)
  assert_true(
    resolved.evaluate_gates(resolved.selected().unwrap()).all_passed(),
  )
  let approved = resolved.approve_selected_review()
  assert_eq(approved.selected().unwrap().stage, VerifyGate)
  assert_eq(approved.review_decision(), Approved(VerifyGate))

  // Rework sends it back to Implement and records the actual stage.
  let sent_back = approved.request_changes_selected_review()
  assert_eq(sent_back.selected().unwrap().stage, Implement)
  assert_eq(sent_back.review_decision(), ChangesRequested(Implement))
}

///|
test "normalizing deprecated CC# updates scorecard and switches active concept to PAN" {
  let ws = MockupWorkspace::seed()
  assert_eq(ws.active_concept(), DeprecatedCc)
  let next = ws.normalize_deprecated_term()
  assert_eq(next.active_concept(), Pan)
  assert_true(next.selected().unwrap().warnings.is_zero())
  assert_eq(next.selected().unwrap().score.value(), 94)
  assert_true(next.evaluate_gates(next.selected().unwrap()).all_passed())
}

///|
test "presets, rollup score, doc read toggle, and workflow studio editing behave deterministically" {
  let ws = MockupWorkspace::seed()
  assert_eq(ws.stages().length(), 5)
  assert_eq(ws.rollup_score().value(), 86)
  assert_eq(ws.rollup_grade(), B)
  assert_false(ws.studio_source().contains("SecurityGate"))
  assert_true(ws.config_yaml().contains("openspec-sdlc-v1"))

  // Scenario `Lightweight preset in the demonstration data`: the preset has
  // the stages of the built-in pack `lightweight-rfc-v1`, with `verify`.
  let light = ws.with_preset(LightweightRfcV1)
  assert_eq(light.stages().map(stage => stage.id.label()).iter().collect(), [
    "Explore", "Propose", "Implement", "Verify Gate", "Archived",
  ])
  assert_true(light.config_yaml().contains("lightweight-rfc-v1"))
  // The stage `security` is in the demonstration data only when its gate is on.
  assert_true(
    light
    .toggle_security_gate()
    .stages()
    .iter()
    .any(stage => stage.id == SecurityGate),
  )

  // Regulated BPMN enables SecurityGate (6 stages) and switches diagram to BPMN.
  let reg = ws.with_preset(RegulatedBpmnV1)
  assert_eq(reg.stages().length(), 6)
  assert_eq(reg.studio_diagram(), BpmnFlow)
  // Requesting changes on Implement when SecurityGate exists sends back to SecurityGate.
  let sent_reg = reg.request_changes_selected_review()
  assert_eq(sent_reg.selected().unwrap().stage, SecurityGate)
  assert_eq(sent_reg.review_decision(), ChangesRequested(SecurityGate))

  let with_gate = ws.toggle_security_gate()
  assert_eq(with_gate.stages().length(), 6)
  assert_eq(with_gate.studio_stage(), SecurityGate)
  assert_true(with_gate.studio_source().contains("SecurityGate"))

  let bpmn_ws = with_gate.with_studio_format(BpmnXml)
  assert_true(bpmn_ws.studio_source().contains("exclusiveGateway"))

  // Policy floor prevents lowering min_scorecard below 85.
  assert_eq(
    with_gate.with_min_scorecard(Score::clamped(75)).min_scorecard().value(),
    85,
  )
  assert_eq(
    with_gate.with_min_scorecard(Score::clamped(90)).min_scorecard().value(),
    90,
  )

  // Toggling doc read state updates only the targeted document.
  let read_toggled = ws.toggle_doc_read(Spec)
  assert_true(read_toggled.doc(Spec).unwrap().read)
  assert_false(ws.doc(Spec).unwrap().read)

  // Distinct per-document content exists for every reading packet document.
  let item = ws.selected().unwrap()
  assert_not_eq(
    doc_content(Proposal, item).summary,
    doc_content(Spec, item).summary,
  )
}

///|
test "review decisions are scoped per workflow item" {
  let ws = MockupWorkspace::seed()
    .resolve_open_gates(ChgMask)
    .approve_selected_review()
  assert_eq(ws.review_decision(), Approved(VerifyGate))

  // Switching to Int3ds does not inherit ChgMask's approval decision.
  let other = ws.select_item(Int3ds)
  assert_eq(other.review_decision(), Pending)
  assert_eq(other.select_item(ChgMask).review_decision(), Approved(VerifyGate))
}

///|
test "workflow studio parses valid diagram edits into stages and rejects invalid drafts" {
  let ws = MockupWorkspace::seed()
  assert_eq(ws.stages().length(), 5)
  assert_eq(ws.studio_error(), None)

  // Adding SecurityGate and removing VerifyGate in Mermaid updates effective stages.
  let edited = ws.with_studio_source(
    "stateDiagram-v2\n  Explore --> Propose\n  Propose --> SecurityGate\n  SecurityGate --> Implement\n  Implement --> Archived",
  )
  assert_eq(edited.studio_error(), None)
  assert_true(edited.has_security_gate())
  assert_eq(edited.stages().length(), 5)
  assert_true(edited.stages().iter().any(s => s.id == SecurityGate))
  assert_false(edited.stages().iter().any(s => s.id == VerifyGate))

  // Invalid source keeps the draft visible and reports a parse error without breaking stages.
  let invalid = edited.with_studio_source("not a valid diagram")
  assert_true(invalid.studio_error() is Some(_))
  assert_eq(invalid.studio_source(), "not a valid diagram")
  assert_eq(invalid.stages().length(), 5)

  // BPMN XML parsing also reflects stage edits and errors.
  let bpmn_ok = ws
    .with_studio_format(BpmnXml)
    .with_studio_source(
      "<process id=\"custom\"><startEvent id=\"Explore\"/><userTask id=\"Propose\"/><exclusiveGateway id=\"SecurityGate\"/><userTask id=\"Implement\"/><exclusiveGateway id=\"VerifyGate\"/><endEvent id=\"Archived\"/></process>",
    )
  assert_eq(bpmn_ok.studio_error(), None)
  assert_eq(bpmn_ok.stages().length(), 6)
  let bpmn_bad = bpmn_ok.with_studio_source("<broken/>")
  assert_true(bpmn_bad.studio_error() is Some(_))

  // Broken Mermaid transition lines are rejected even when all stage names appear.
  let bad_edge = ws.with_studio_source(
    "stateDiagram-v2\n  Explore --> Propose\n  Propose BROKEN Implement\n  Implement --> Archived",
  )
  assert_true(bad_edge.studio_error() is Some(_))

  // Switching formats and back preserves per-format drafts without discarding edits.
  let custom_mermaid = "stateDiagram-v2\n  [*] --> Explore\n  Explore --> Propose\n  Propose --> SecurityGate\n  SecurityGate --> Implement\n  Implement --> Archived"
  let roundtrip = ws
    .with_studio_source(custom_mermaid)
    .with_studio_format(ArtifactYaml)
    .with_studio_format(Mermaid)
  assert_eq(roundtrip.studio_source(), custom_mermaid)
  assert_eq(roundtrip.studio_error(), None)
}

///|
test "resolving open gates materializes missing required Propose artifacts for Explore items" {
  let ws = MockupWorkspace::seed().select_item(IntBmad).advance_item(IntBmad)
  let proposed = ws.item(IntBmad).unwrap()
  assert_eq(proposed.stage, Propose)
  assert_false(ws.evaluate_gates(proposed).all_passed())

  let resolved = ws.resolve_open_gates(IntBmad)
  let ready_item = resolved.item(IntBmad).unwrap()
  assert_true(resolved.evaluate_gates(ready_item).all_passed())
  assert_true(
    ready_item.artifacts.iter().any(a => a.kind == SpecMd && a.status == Clean),
  )
  assert_true(
    ready_item.artifacts.iter().any(a => a.kind == TasksMd && a.status == Clean),
  )
  let implemented = resolved.advance_item(IntBmad)
  assert_eq(implemented.item(IntBmad).unwrap().stage, Implement)
  // Resolving gates in Implement completes non-zero tasks so IntBmad advances to VerifyGate.
  let ready_verify = implemented.resolve_open_gates(IntBmad)
  assert_true(
    ready_verify
    .evaluate_gates(ready_verify.item(IntBmad).unwrap())
    .all_passed(),
  )
  assert_eq(
    ready_verify.advance_item(IntBmad).item(IntBmad).unwrap().stage,
    VerifyGate,
  )
}

///|
test "workspace summary reflects active item, in-flight items, and live warning resolution" {
  let ws = MockupWorkspace::seed()
  let initial = ws.summary()
  assert_eq(initial.active_item_title, "mask-card-numbers-in-logs")
  assert_eq(initial.in_flight, 4)
  assert_eq(initial.open_warnings, 2)
  assert_eq(initial.mounted_sources, 2)

  // Selecting another item updates the active context immediately.
  let switched = ws.select_item(ChgRefund)
  assert_eq(switched.summary().active_item_title, "idempotent-refund-posting")

  // Normalizing the deprecated CC# term clears open warnings in the summary.
  let clean = ws.normalize_deprecated_term()
  assert_eq(clean.summary().open_warnings, 0)
}

///|
test "data dictionary supports local concepts, RDF serialization, and live Prose Term Audit" {
  let ws = MockupWorkspace::seed()
  assert_eq(ws.all_concepts().length(), 6)

  let pan = ws.concept(Pan).unwrap()
  let ttl = pan.to_turtle(id => ws.concept(id))
  assert_true(ttl.contains("@prefix skos:"))
  assert_true(ttl.contains("skos:prefLabel \"Credit Card Number (PAN)\"@en"))
  assert_true(
    ttl.contains("skos:broader <https://org.example/dict#PaymentMethod>"),
  )
  let jsonld = pan.to_json_ld(id => ws.concept(id))
  assert_true(jsonld.contains("\"@type\": \"skos:Concept\""))
  assert_true(
    jsonld.contains("\"skos:prefLabel\": \"Credit Card Number (PAN)\""),
  )
  assert_true(jsonld.contains("\"Primary Account Number\""))
  assert_true(
    jsonld.contains(
      "\"skos:broader\": [\"https://org.example/dict#PaymentMethod\"]",
    ),
  )
  assert_true(
    jsonld.contains(
      "\"skos:narrower\": [\"https://org.example/dict#MaskedPan\"]",
    ),
  )

  // Built-in concept_card returns None for workspace-local IDs.
  let local_one = try! LocalConceptId(1)
  assert_eq(concept_card(LocalConcept(local_one)), None)

  // Authoring a local concept appends it to the local graph and focuses it.
  let added = ws.add_local_concept(
    try! ConceptLabel("Merchant Account"),
    try! ConceptDefinition("Settlement account for card captures."),
  )
  assert_eq(added.all_concepts().length(), 7)
  assert_eq(added.active_concept(), LocalConcept(local_one))
  let created = added.concept(LocalConcept(local_one)).unwrap()
  assert_eq(created.label.as_str(), "Merchant Account")
  assert_eq(created.access(), LocalWritable)
  assert_true(created.iri.as_str().contains("merchant-account"))

  // Resolving AuditDeprecatedCc clears warnings across the workspace without changing selected_item.
  let on_refund = ws.select_item(ChgRefund)
  assert_eq(on_refund.term_audits()[0].status, OpenAudit)
  let audited = on_refund
    .resolve_term_audit(AuditDeprecatedCc)
    .resolve_term_audit(AuditUnlinkedMaskedPan)
  assert_eq(audited.selected_item(), ChgRefund)
  assert_eq(audited.term_audits()[0].status, ResolvedAudit)
  assert_eq(audited.term_audits()[1].status, ResolvedAudit)
  assert_eq(audited.summary().open_warnings, 0)
  assert_eq(kb_documents().length(), 4)
}

///|
test "review reading packets and read flags are scoped per workflow item and modes share clauses" {
  let ws = MockupWorkspace::seed()
  let mask_spec_file = ws.doc(Spec).unwrap().file
  assert_true(mask_spec_file.contains("mask-card-numbers-in-logs"))
  assert_false(ws.doc(Spec).unwrap().read)

  // Toggling read on ChgMask does not alter ChgRefund's packet or paths.
  let mask_read = ws.toggle_doc_read(Spec)
  assert_true(mask_read.doc(Spec).unwrap().read)
  let refund = mask_read.select_item(ChgRefund)
  let refund_spec = refund.doc(Spec).unwrap()
  assert_true(refund_spec.file.contains("idempotent-refund-posting"))
  let refund_adr = refund.doc(Adr).unwrap()
  assert_false(refund_adr.read)
  assert_false(
    refund.toggle_doc_read(Adr).select_item(ChgMask).doc(Adr).unwrap().read,
  )

  // Structured, Preview, and Source share the exact same LOG-014 requirement text.
  let mask_item = ws.item(ChgMask).unwrap()
  let content = doc_content(Spec, mask_item)
  let log014 = content.clauses[0]
  assert_eq(log014.id, "LOG-014")
  assert_true(log014.plain_text().contains("last four digits"))
  assert_true(
    spans_plain_text(content.preview_paragraphs[0]).contains(
      log014.plain_text(),
    ),
  )
  assert_true(content.source_lines.contains(log014.plain_text()))
  assert_true(
    content.preview_paragraphs[0]
    .iter()
    .any(span => span is Term(Pan, "Credit Card Number", deprecated=false)),
  )
}

///|
test "mockup data names each EARS document Requirements specification" {
  let ws = MockupWorkspace::seed()
  assert_eq(DocKind::RequirementsSpecDoc.label(), "Requirements specification")
  let mut ears_docs = 0
  let mut neutral_titles = 0
  for pair in ws.docs_by_item {
    for doc in pair.1 {
      // No document of the mockup data has the OpenSpec name in its title.
      assert_false(doc.title.contains("Spec Delta"))
      if doc.kind == RequirementsSpecDoc {
        ears_docs += 1
        if doc.title.has_prefix("Requirements specification: ") {
          neutral_titles += 1
        }
      }
    }
  }
  assert_true(ears_docs > 0)
  assert_true(neutral_titles > 0)
}
