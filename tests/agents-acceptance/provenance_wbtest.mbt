// Acceptance tests for Campaign #184 Wave 6 Task 2.1 (`GOV-1`):
// - Fresh context proof recorded via `agent.provenance.recorded` without leaking
//   `ReasoningChunkRecorded` private reasoning text
// - Inherited context vs unknown provenance (including legacy streams without
//   `ProvenanceRecorded`)
// - Author conflicts across distinct sessions
// - End-to-end codec round-trip and independence evaluation

///|
fn fold_session_to_transcript(
  events : Array[@agents_core.SessionEvent],
) -> @agents_core.SessionTranscriptView {
  let view = @agents_core.session_transcript_view()
  let mut acc = view.initial()
  for i, ev in events {
    let seq = @agents_core.SessionSequence((i + 1).to_int64()) catch {
      _ => abort("valid seq")
    }
    acc = view.evolve(
      acc,
      @agents_core.SequencedSessionEvent(sequence=seq, event=ev),
    )
  }
  acc
}

///|
fn evidence_to_reviews_agent(
  ev : @agents_core.AgentReviewEvidence,
) -> @reviews.AgentEvidence {
  let ctx : @reviews.ContextPreparationKind = match ev.context_preparation() {
    FreshContext(proof_ref~) =>
      FreshContext(
        proof_ref=@reviews.ProofRef(proof_ref.as_string()) catch {
          _ => abort("proof")
        },
      )
    InheritedContext(parent_session~) =>
      InheritedContext(parent_session=parent_session.map(s => s.as_string()))
    UnknownContext => UnknownContext
  }
  let revisions : Array[@reviews.ArtifactRevision] = []
  for r in ev.authored_revisions() {
    revisions.push(@reviews.ArtifactRevision(r) catch { _ => abort("rev") })
  }
  {
    session_id: ev.session_id().as_string(),
    provider_id: ev.provider_id().as_string(),
    model_id: ev.model().map(m => m.id().as_string()),
    model_family: ev.model().bind(m => m.family().map(f => f.as_string())),
    context_preparation: ctx,
    supervisor: ev
    .supervisor()
    .map(s => @reviews.ActorId(s) catch { _ => abort("sup") }),
    authored_revisions: ReadOnlyArray::from_array(revisions),
    restricted_evidence_refs: ev.restricted_evidence_refs(),
  }
}

///|
test "GOV-1: AgentReviewEvidence captures session/model/context/supervisor and excludes all private reasoning" {
  let codec = @agents_core.session_event_codec()
  let sid = @agents_core.SessionId("sess-fresh-1")
  let pid = @agents_core.ProviderId("codex")
  let tid = @agents_core.TurnId("turn-1")
  let ws_id = "urn:mc:ws:prov-12345678"
  let model = @agents_core.ModelDescriptor(
    provider=pid,
    family=@agents_core.ModelFamily("gpt"),
    version=@agents_core.ModelVersion("6.3"),
    id=@agents_core.ModelName("gpt-6.3-astra"),
  )
  let proof = @agents_core.ContextProofRef("sandbox-isolation-42")
  let prov = @agents_core.SessionProvenance(
    session_id=sid,
    provider_id=pid,
    model~,
    context_preparation=FreshContext(proof_ref=proof),
    supervisor="sam",
    authored_revisions=[],
    restricted_evidence_refs=["audit:session/sess-fresh-1"],
  )
  let secret_reasoning = "TOP_SECRET_PRIVATE_CHAIN_OF_THOUGHT_DO_NOT_LEAK"
  let raw_events : Array[@agents_core.SessionEvent] = [
    SessionStarted(
      session_id=sid,
      provider_id=pid,
      mutation_policy=ReadOnly,
      action_id=@agents_core.ActionId::general(),
      target=Workspace(workspace_id=ws_id),
      target_label=None,
      client_request_id=None,
      start_request_digest=None,
    ),
    ProvenanceRecorded(provenance=prov),
    TurnSubmitted(
      turn_id=tid,
      prompt=@agents_core.PromptText("Review PR 182"),
      owner=@agents_core.TurnOwner(instance_id="inst-1", run_nonce="nonce-1"),
      client_request_id=None,
    ),
    ReasoningChunkRecorded(turn_id=tid, text=secret_reasoning),
    TurnCompleted(
      turn_id=tid,
      answer="Looks good.",
      structured_output=None,
      usage=None,
      cumulative_baseline=None,
    ),
  ]

  // Round-trip every event through session_event_codec (including `agent.provenance.recorded`).
  let decoded : Array[@agents_core.SessionEvent] = []
  for ev in raw_events {
    let encoded = codec.encode(ev)
    if ev is ProvenanceRecorded(..) {
      assert_eq(encoded.event_type().as_string(), "agent.provenance.recorded")
    }
    let back = codec.decode(encoded.event_type(), encoded.payload())
    assert_eq(back, ev)
    decoded.push(back)
  }

  let transcript = fold_session_to_transcript(decoded)
  guard transcript.review_evidence_packet() is Some(packet) else {
    fail("expected AgentReviewEvidence packet")
  }
  assert_eq(packet.session_id(), sid)
  assert_eq(packet.provider_id(), pid)
  assert_eq(packet.model(), Some(model))
  assert_eq(packet.context_preparation(), FreshContext(proof_ref=proof))
  assert_eq(packet.supervisor(), Some("sam"))
  assert_eq(packet.restricted_evidence_refs(), ["audit:session/sess-fresh-1"])
  assert_eq(packet.settled_turn_count(), 1)

  // Private reasoning MUST NOT appear anywhere in serialized AgentReviewEvidence!
  let packet_json = packet.to_json().stringify()
  assert_false(packet_json.contains(secret_reasoning))
  assert_false(packet_json.contains("reasoning"))

  // Independent review evaluation passes Tier 2 with separate model family, provider, and supervisor.
  let authorship : @reviews.AuthorshipEvidence = VerifiedAuthor(
    actor=@reviews.ActorId("claude-author"),
    revision=@reviews.ArtifactRevision("r2"),
    model_family=Some("claude"),
    provider_id=Some("claude"),
    supervisor=Some(@reviews.ActorId("ada")),
  )
  let eval = @reviews.evaluate_independence(
    IndependentReview,
    [SeparateModelFamily, SeparateProvider, SeparateSupervisor],
    authorship,
    @reviews.ActorId("codex-reviewer"),
    AiAgent,
    @reviews.ActorId("codex-reviewer"),
    Responsible,
    Approve,
    @reviews.ArtifactRevision("r2"),
    Some(evidence_to_reviews_agent(packet)),
  )
  assert_eq(eval.status, Verified)
}

///|
test "GOV-1: inherited context fails Tier 2, legacy/unknown provenance stays Unverified, and author conflict fails across sessions" {
  let ws_id = "urn:mc:ws:prov-22345678"
  let codex_pid = @agents_core.ProviderId("codex")
  let authorship : @reviews.AuthorshipEvidence = VerifiedAuthor(
    actor=@reviews.ActorId("claude-author"),
    revision=@reviews.ArtifactRevision("r2"),
    model_family=Some("claude"),
    provider_id=Some("claude"),
    supervisor=Some(@reviews.ActorId("ada")),
  )

  // 1. Inherited context -> Failed at Tier 2.
  let inherited_sid = @agents_core.SessionId("sess-inherited-1")
  let parent_sid = @agents_core.SessionId("sess-parent-0")
  let inherited_transcript = fold_session_to_transcript([
    SessionStarted(
      session_id=inherited_sid,
      provider_id=codex_pid,
      mutation_policy=ReadOnly,
      action_id=@agents_core.ActionId::general(),
      target=Workspace(workspace_id=ws_id),
      target_label=None,
      client_request_id=None,
      start_request_digest=None,
    ),
    ProvenanceRecorded(
      provenance=@agents_core.SessionProvenance(
        session_id=inherited_sid,
        provider_id=codex_pid,
        context_preparation=InheritedContext(parent_session=Some(parent_sid)),
      ),
    ),
  ])
  guard inherited_transcript.review_evidence_packet() is Some(inherited_ev) else {
    fail("expected inherited packet")
  }
  let inherited_eval = @reviews.evaluate_independence(
    IndependentReview,
    [],
    authorship,
    @reviews.ActorId("codex-reviewer"),
    AiAgent,
    @reviews.ActorId("codex-reviewer"),
    Responsible,
    Approve,
    @reviews.ArtifactRevision("r2"),
    Some(evidence_to_reviews_agent(inherited_ev)),
  )
  assert_eq(inherited_eval.status, Failed)

  // 2. Legacy stream with NO ProvenanceRecorded event -> UnknownContext -> Unverified at Tier 2.
  let legacy_sid = @agents_core.SessionId("sess-legacy-1")
  let legacy_transcript = fold_session_to_transcript([
    SessionStarted(
      session_id=legacy_sid,
      provider_id=codex_pid,
      mutation_policy=ReadOnly,
      action_id=@agents_core.ActionId::general(),
      target=Workspace(workspace_id=ws_id),
      target_label=None,
      client_request_id=None,
      start_request_digest=None,
    ),
  ])
  guard legacy_transcript.review_evidence_packet() is Some(legacy_ev) else {
    fail("expected legacy packet")
  }
  assert_eq(legacy_ev.context_preparation(), UnknownContext)
  let legacy_eval = @reviews.evaluate_independence(
    IndependentReview,
    [],
    authorship,
    @reviews.ActorId("codex-reviewer"),
    AiAgent,
    @reviews.ActorId("codex-reviewer"),
    Responsible,
    Approve,
    @reviews.ArtifactRevision("r2"),
    Some(evidence_to_reviews_agent(legacy_ev)),
  )
  assert_eq(legacy_eval.status, Unverified)

  // 3. Author conflict across a brand-new session with FreshContext proof STILL fails!
  let self_sid = @agents_core.SessionId("sess-new-but-authored")
  let self_transcript = fold_session_to_transcript([
    SessionStarted(
      session_id=self_sid,
      provider_id=codex_pid,
      mutation_policy=ReadOnly,
      action_id=@agents_core.ActionId::general(),
      target=Workspace(workspace_id=ws_id),
      target_label=None,
      client_request_id=None,
      start_request_digest=None,
    ),
    ProvenanceRecorded(
      provenance=@agents_core.SessionProvenance(
        session_id=self_sid,
        provider_id=codex_pid,
        context_preparation=FreshContext(
          proof_ref=@agents_core.ContextProofRef("fresh-proof-99"),
        ),
        authored_revisions=["r2"],
      ),
    ),
  ])
  guard self_transcript.review_evidence_packet() is Some(self_ev) else {
    fail("expected self packet")
  }
  let self_eval = @reviews.evaluate_independence(
    IndependentReview,
    [],
    authorship,
    @reviews.ActorId("other-handle"),
    AiAgent,
    @reviews.ActorId("other-handle"),
    Responsible,
    Approve,
    @reviews.ArtifactRevision("r2"),
    Some(evidence_to_reviews_agent(self_ev)),
  )
  assert_eq(self_eval.status, Failed)
}

///|
test "GOV-1: RecordProvenance rejects mismatched session_id, provider_id, and model provider" {
  let sid = @agents_core.SessionId("sess-owner-1")
  let other_sid = @agents_core.SessionId("sess-other-2")
  let claude_pid = @agents_core.ProviderId("claude")
  let codex_pid = @agents_core.ProviderId("codex")
  let decider = @agents_core.agent_session_decider()
  let mut state = decider.initial()
  let started = decider.decide(
    StartSession(
      session_id=sid,
      provider_id=claude_pid,
      capabilities=@agents_core.CapabilitySet(
        stream_granularity=TokenDeltas,
        can_resume=true,
        structured_output=true,
        allowed_mutations=[ReadOnly],
        transport=LocalCli,
      ),
      policy_ceiling=ReadOnly,
      mutation_policy=ReadOnly,
      action_id=@agents_core.ActionId::general(),
      target=Workspace(workspace_id="urn:mc:ws:prov-mismatch"),
      target_label=None,
      client_request_id=None,
      start_request_digest=None,
    ),
    state,
  )
  guard started is Ok(evts) else { fail("expected StartSession Ok") }
  for e in evts {
    state = decider.evolve(state, e)
  }

  // 1. Mismatched session_id
  let bad_sid = decider.decide(
    RecordProvenance(
      provenance=@agents_core.SessionProvenance(
        session_id=other_sid,
        provider_id=claude_pid,
        context_preparation=UnknownContext,
      ),
    ),
    state,
  )
  assert_true(
    bad_sid is Err(ProvenanceSessionMismatch(expected=e, actual=a)) &&
    e == sid &&
    a == other_sid,
  )

  // 2. Mismatched provider_id
  let bad_pid = decider.decide(
    RecordProvenance(
      provenance=@agents_core.SessionProvenance(
        session_id=sid,
        provider_id=codex_pid,
        context_preparation=UnknownContext,
      ),
    ),
    state,
  )
  assert_true(
    bad_pid is Err(ProvenanceProviderMismatch(expected=e, actual=a)) &&
    e == claude_pid &&
    a == codex_pid,
  )

  // 3. Mismatched model.provider()
  let bad_model = decider.decide(
    RecordProvenance(
      provenance=@agents_core.SessionProvenance(
        session_id=sid,
        provider_id=claude_pid,
        model=@agents_core.ModelDescriptor::from_raw(
          provider=codex_pid,
          id=@agents_core.ModelName("gpt-6"),
        ),
        context_preparation=UnknownContext,
      ),
    ),
    state,
  )
  assert_true(
    bad_model is Err(ProvenanceProviderMismatch(expected=e, actual=a)) &&
    e == claude_pid &&
    a == codex_pid,
  )
}
