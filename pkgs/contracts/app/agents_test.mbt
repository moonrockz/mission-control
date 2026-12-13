///|
test "agent DTOs round-trip with constructor-wrapper union encoding and no kind/type discriminators" {
  let provider : @app.AgentProviderStatus = {
    id: "claude",
    display_name: "Claude Code",
    availability: Available(version="2.1.339"),
    declared_capabilities: {
      stream_granularity: TokenDeltas,
      can_resume: true,
      structured_output: true,
      allowed_mutations: [ReadOnly, WorkspaceWrite],
    },
    effective_allowed_mutations: [ReadOnly],
    is_default: true,
    models: [{ id: "claude-sonnet-4-6", efforts: [Low, Medium, High], }],
    default_efforts: [Low],
    is_preferred: false,
  }
  let p_json = provider.to_json()
  let p_decoded : @app.AgentProviderStatus = @json.from_json(p_json)
  assert_eq(p_decoded, provider)
  // Verify constructor-wrapper encoding (no "kind" or "type" discriminator)
  let p_str = p_json.stringify()
  assert_true(p_str.contains("\"Available\":{\"version\":\"2.1.339\"}"))
  assert_false(p_str.contains("\"kind\""))
  assert_false(p_str.contains("\"type\""))

  let summary : @app.AgentSessionSummaryDto = {
    session_id: "sess-1",
    provider_id: "claude",
    status: Ready,
    mutation_policy: ReadOnly,
    action_id: "general",
    workspace_id: "ws-1",
    turn_count: 1,
    target_label: Some("decisions.yaml"),
    provenance: Some({
      model_id: Some("claude-sonnet-4-6"),
      context_preparation: FreshContext(proof_ref="host:fresh:sess-1"),
      supervisor: None,
    }),
    active_turn_id: None,
    external_handle: Some("ext-1"),
    total_usage: {
      input_tokens: 120L,
      cached_input_tokens: 40L,
      output_tokens: 30L,
      cost_usd: Some(@numerics.Decimal("0.0125")),
      note: Some(BaselineReset),
    },
    last_committed_sequence: 6L,
  }
  let detail : @app.AgentSessionDetailDto = {
    summary,
    turns: [
      {
        turn_id: "turn-1",
        prompt: "Review docs",
        status: Completed,
        streamed_text: "All good",
        reasoning_text: "",
        answer: "All good",
        structured_output: Some({ "ok": true }),
        tool_activities: [
          { name: "Read", status: Completed, detail: "README.md", },
        ],
        usage: Some(summary.total_usage),
        proposals: [],
        verification: None,
      },
    ],
    last_committed_sequence: 6L,
    events: [
      {
        session_id: "sess-1",
        sequence: 1L,
        turn_id: None,
        payload: SessionStarted(
          provider_id="claude",
          mutation_policy=ReadOnly,
          action_id="general",
          workspace_id="ws-1",
        ),
      },
      {
        session_id: "sess-1",
        sequence: 2L,
        turn_id: Some("turn-1"),
        payload: TextDelta(turn_id="turn-1", text="Hello\n世界"),
      },
    ],
  }
  let d_decoded : @app.AgentSessionDetailDto = @json.from_json(detail.to_json())
  assert_eq(d_decoded, detail)
  // CLI v0.1.0 keeps the historical shape even when the RPC has suggestions.
  let p_line = @app.encode_agent_cli_record(AgentProviderRecord(provider))
  let s_line = @app.encode_agent_cli_record(AgentSessionRecord(summary))
  assert_false(p_line.contains("models"))
  assert_false(p_line.contains("default_efforts"))
  assert_false(s_line.contains("target_label"))
  assert_false(s_line.contains("provenance"))
  assert_eq(
    @app.decode_agent_cli_record(p_line),
    AgentProviderRecord({ ..provider, models: [], default_efforts: [], }),
  )
  assert_eq(
    @app.decode_agent_cli_record(s_line),
    AgentSessionRecord({ ..summary, target_label: None, provenance: None, }),
  )
}

///|
test "independent literal v0.1.0 agent CLI JSONL fixtures decode identically and detect truncation" {
  // Literal JSONL fixtures (independent of encoder): non-ASCII, embedded newline,
  // unknown future record type, and cancellation result.
  let lit_event = "{\"v\":\"0.1.0\",\"record\":\"agent.event\",\"session_id\":\"s-lit\",\"sequence\":\"2\",\"turn_id\":\"t-1\",\"event\":{\"TextDelta\":{\"turn_id\":\"t-1\",\"text\":\"Héllo\\n世界 🚀\"}}}"
  let lit_unknown = "{\"v\":\"0.1.0\",\"record\":\"agent.future.metric\",\"metric\":42}"
  let lit_cancel = "{\"v\":\"0.1.0\",\"record\":\"agent.turn.result\",\"session_id\":\"s-lit\",\"turn_id\":\"t-1\",\"status\":\"Cancelled\",\"usage\":{\"input_tokens\":\"10\",\"cached_input_tokens\":\"0\",\"output_tokens\":\"2\",\"cost_usd\":null,\"note\":null}}"
  let records = @app.decode_agent_cli_turn_stream([
    lit_event, lit_unknown, lit_cancel,
  ])
  assert_eq(records.length(), 3)
  assert_eq(
    records[0],
    @app.AgentEventRecord({
      session_id: "s-lit",
      sequence: 2L,
      turn_id: Some("t-1"),
      payload: TextDelta(turn_id="t-1", text="Héllo\n世界 🚀"),
    }),
  )
  assert_true(
    records[1] is @app.UnknownAgentRecord(record_type="agent.future.metric", ..),
  )
  assert_eq(
    records[2],
    @app.AgentTurnResultRecord(
      session_id="s-lit",
      turn_id="t-1",
      status=Cancelled,
      usage=Some({
        input_tokens: 10L,
        cached_input_tokens: 0L,
        output_tokens: 2L,
        cost_usd: None,
        note: None,
      }),
    ),
  )
  assert_eq(@app.AgentTurnTerminalStatusDto::Completed.exit_code(), 0)
  assert_eq(
    @app.AgentTurnTerminalStatusDto::Failed(reason="err").exit_code(),
    1,
  )
  assert_eq(
    @app.AgentTurnTerminalStatusDto::Interrupted(reason="crash").exit_code(),
    1,
  )
  assert_eq(@app.AgentTurnTerminalStatusDto::Cancelled.exit_code(), 130)

  // Truncated stream without agent.turn.result MUST fail with IncompleteAgentStream
  let truncated = try {
    let _ = @app.decode_agent_cli_turn_stream([lit_event])
    false
  } catch {
    @app.IncompleteAgentStream(records_seen=1) => true
    _ => false
  }
  assert_true(truncated)

  // Round-trip encoded record preserves single-line JSONL invariant with embedded newlines
  let encoded = @app.encode_agent_cli_record(records[0])
  assert_false(encoded.contains("\n"))
  assert_eq(@app.decode_agent_cli_record(encoded), records[0])
}

///|
test "Wave A StartAgentSessionRequest decodes without action/target and authoring DTOs round-trip losslessly" {
  // Backward compatibility: Wave A StartAgentSessionRequest without action/target
  let wave_a_json = @json.parse(
    "{\"provider_id\":\"claude\",\"workspace_id\":\"urn:mc:ws:1\",\"prompt\":\"Inspect\",\"mutation_policy\":\"ReadOnly\",\"model\":null,\"client_request_id\":\"req-1\"}",
  )
  let decoded_start : @app.StartAgentSessionRequest = @json.from_json(
    wave_a_json,
  )
  assert_eq(decoded_start.view_context, None)
  assert_eq(@json.from_json(decoded_start.to_json()), decoded_start)
  assert_eq(decoded_start.effort, None)
  let follow : @app.SendAgentTurnRequest = @json.from_json({
    "session_id": "s",
    "prompt": "Review",
  })
  assert_eq(follow.model, None)
  assert_eq(follow.effort, None)
  let invalid = try {
    let _ : @app.SendAgentTurnRequest = @json.from_json({
      "session_id": "s",
      "prompt": "Review",
      "effort": "turbo",
    })
    false
  } catch {
    _ => true
  }
  assert_true(invalid)
  assert_eq(decoded_start.action, None)
  assert_eq(decoded_start.target, None)
  assert_eq(decoded_start.workspace_id, "urn:mc:ws:1")

  // Authoring FindingRef target + VerificationAttached with exact decimal ScoreDelta
  let finding_target = @app.AgentActionTargetDto::FindingRef(
    workspace_id="urn:mc:ws:1",
    document_path="docs/spec.md",
    document_fingerprint="fnv:abc:120",
    rule_id="ears-missing-when",
    part_id_or_ordinal="part-1",
    occurrence_index=1,
  )
  let start_with_target : @app.StartAgentSessionRequest = {
    view_context: Some("Review\n\"quoted\""),
    provider_id: Some("claude"),
    workspace_id: "urn:mc:ws:1",
    prompt: "Resolve EARS finding",
    mutation_policy: Some(ReadOnly),
    model: None,
    effort: None,
    client_request_id: Some("req-auth-1"),
    action: Some("resolve-findings"),
    target: Some(finding_target),
  }
  assert_eq(@json.from_json(start_with_target.to_json()), start_with_target)

  let report : @app.AgentVerificationReportDto = {
    status: Passed,
    checks: [
      {
        id: "ears.syntax",
        domain: Ears,
        status: Passed,
        message: "All requirements valid EARS",
        path: Some("docs/spec.md"),
      },
    ],
    score_delta: Some({
      before: "92.5",
      after: "93.75",
      delta: "1.25",
      resolved_findings: 1,
      new_findings: 0,
    }),
  }
  let ev_ver = @app.AgentSessionEventPayload::VerificationAttached(
    turn_id="turn-1",
    proposal_id=Some("prop-1"),
    report~,
    admission=Some(Eligible),
  )
  let ev_applied = @app.AgentSessionEventPayload::ProposalApplied(
    turn_id="turn-1",
    proposal_id="prop-1",
    applied_fingerprint="fnv:def:140",
  )
  assert_eq(@json.from_json(ev_ver.to_json()), ev_ver)
  assert_eq(@json.from_json(ev_applied.to_json()), ev_applied)
  assert_false(ev_ver.to_json().stringify().contains("\"kind\""))
  assert_false(ev_ver.to_json().stringify().contains("\"type\""))

  // Every ApplyAgentProposalReply variant round-trips with constructor-wrapper encoding
  let replies : Array[@app.ApplyAgentProposalReply] = [
    Applied(
      session_id="s-1",
      turn_id="turn-1",
      proposal_id="prop-1",
      target_path="docs/spec.md",
      applied_fingerprint="fnv:def:140",
    ),
    StaleConflict(
      target_path="docs/spec.md",
      expected_fingerprint=Some("fnv:abc:120"),
      current_fingerprint=Some("fnv:xyz:121"),
      reason="Target file changed on disk",
    ),
    BlockedByVerification(proposal_id="prop-1", reason="Rego suite failed"),
    AlreadyApplied(proposal_id="prop-1", target_path="docs/spec.md"),
    NotFound(reason="Proposal not found"),
    OutOfScope(target_path="README.md", reason="Outside bound rule-pack scope"),
    ApplyFailed(reason="Disk full while staging file"),
  ]
  for r in replies {
    let encoded_r = r.to_json()
    assert_false(encoded_r.stringify().contains("\"kind\""))
    assert_false(encoded_r.stringify().contains("\"type\""))
    let decoded_r : @app.ApplyAgentProposalReply = @json.from_json(encoded_r)
    assert_eq(decoded_r, r)
  }
}

///|
test "agent action target kinds use their exact constructor names" {
  let kinds : Array[(@app.AgentActionTargetKindDto, String)] = [
    (WorkspaceKind, "WorkspaceKind"),
    (DocumentPathKind, "DocumentPathKind"),
    (ResourceIdKind, "ResourceIdKind"),
    (PartRangeKind, "PartRangeKind"),
    (FindingRefKind, "FindingRefKind"),
    (DictionaryTargetKind, "DictionaryTargetKind"),
    (RulePackTargetKind, "RulePackTargetKind"),
  ]
  for pair in kinds {
    let (kind, name) = pair
    assert_eq(kind.to_json(), Json::string(name))
    let decoded : @app.AgentActionTargetKindDto = @json.from_json(
      Json::string(name),
    )
    assert_eq(decoded, kind)
  }
  // The names without the suffix are refused.
  let refused : @app.AgentActionTargetKindDto? = Some(
    @json.from_json(Json::string("Workspace")),
  ) catch {
    _ => None
  }
  assert_true(refused is None)
}

///|
test "AgentSessionProvenanceDto and ProvenanceRecorded round-trip strictly and reject malformed context unions" {
  let cases : Array[@app.AgentSessionProvenanceDto] = [
    {
      model_id: Some("claude-sonnet-4-6"),
      context_preparation: FreshContext(proof_ref="host:fresh:sess-1"),
      supervisor: Some("sam"),
    },
    {
      model_id: Some("gpt-5.4"),
      context_preparation: InheritedContext(parent_session=Some("sess-0")),
      supervisor: None,
    },
    {
      model_id: None,
      context_preparation: InheritedContext(parent_session=None),
      supervisor: None,
    },
    { model_id: None, context_preparation: UnknownContext, supervisor: None, },
  ]
  for prov in cases {
    let j = prov.to_json()
    let s = j.stringify()
    assert_false(s.contains("\"kind\""))
    assert_false(s.contains("\"type\""))
    assert_false(s.contains("reasoning"))
    assert_false(s.contains("restricted_evidence_refs"))
    let back : @app.AgentSessionProvenanceDto = @json.from_json(j)
    assert_eq(back, prov)

    let ev : @app.AgentSessionEventPayload = ProvenanceRecorded(provenance=prov)
    let ej = ev.to_json()
    assert_false(ej.stringify().contains("\"kind\""))
    let ev_back : @app.AgentSessionEventPayload = @json.from_json(ej)
    assert_eq(ev_back, ev)
  }

  // Independent legacy summary payload omitting `provenance` decodes with `None`.
  let legacy_json : Json = @json.parse(
    "{\"session_id\":\"s-old\",\"provider_id\":\"claude\",\"status\":\"Ready\",\"mutation_policy\":\"ReadOnly\",\"action_id\":\"general\",\"workspace_id\":\"ws-1\",\"turn_count\":1,\"active_turn_id\":null,\"external_handle\":null,\"total_usage\":{\"input_tokens\":\"0\",\"cached_input_tokens\":\"0\",\"output_tokens\":\"0\",\"cost_usd\":null,\"note\":null},\"last_committed_sequence\":\"2\"}",
  )
  let legacy_summary : @app.AgentSessionSummaryDto = @json.from_json(
    legacy_json,
  )
  assert_eq(legacy_summary.provenance, None)
  assert_eq(legacy_summary.target_label, None)

  // Negative wire tests (F4): ambiguous multi-key object, unknown variant, blank/control proof_ref.
  let bad_contexts : Array[Json] = [
    {
      "FreshContext": { "proof_ref": "host:fresh:1" },
      "InheritedContext": { "parent_session": Json::null() },
    },
    { "UnknownVariant": {} },
    { "FreshContext": { "proof_ref": "" } },
    { "FreshContext": { "proof_ref": "  host:fresh:1 " } },
    { "FreshContext": { "proof_ref": "host:fresh\n1" } },
    { "InheritedContext": { "parent_session": "   " } },
    Json::string("FreshContext"),
  ]
  for bad in bad_contexts {
    let decoded : @app.AgentContextPreparationDto? = Some(@json.from_json(bad)) catch {
      _ => None
    }
    assert_true(decoded is None)
  }
}
