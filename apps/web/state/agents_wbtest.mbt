// Unit tests for AI Agent Sessions state, watermark reconciliation,
// `effective_allowed_mutations` filtering, idempotent `client_request_id`
// reconnect recovery, contextual target rules, and Rules cache invalidation.

///|
fn sample_provider(
  id~ : String,
  name~ : String,
  availability~ : @app.AgentProviderAvailabilityDto = Available(version="1.2.3"),
  declared_mutations~ : Array[@app.AgentMutationPolicyDto] = [
    ReadOnly,
    WorkspaceWrite,
    IsolatedWorktree,
  ],
  effective_mutations~ : Array[@app.AgentMutationPolicyDto] = [ReadOnly],
  is_default~ : Bool = false,
  is_preferred~ : Bool = false,
) -> @app.AgentProviderStatus {
  {
    id,
    display_name: name,
    availability,
    declared_capabilities: {
      allowed_mutations: declared_mutations,
      stream_granularity: TokenDeltas,
      can_resume: true,
      structured_output: true,
    },
    effective_allowed_mutations: effective_mutations,
    is_default,
    is_preferred,
  }
}

///|
fn sample_summary(
  session_id~ : String,
  workspace_id~ : String,
  action_id~ : String = "general",
  status~ : @app.AgentSessionStatusDto = Ready,
  last_committed_sequence~ : Int64 = 1L,
  turn_count~ : Int32 = 1,
) -> @app.AgentSessionSummaryDto {
  {
    session_id,
    provider_id: "claude",
    status,
    mutation_policy: ReadOnly,
    action_id,
    workspace_id,
    turn_count,
    active_turn_id: None,
    external_handle: None,
    total_usage: @app.AgentUsageDto::zero(),
    last_committed_sequence,
  }
}

///|
fn sample_proposal(
  proposal_id~ : String,
  turn_id~ : String,
  target_path~ : String = "openspec/specs/sample/spec.md",
  admission~ : @app.ProposalAdmissionStateDto = Eligible,
) -> @app.AgentProposalDto {
  {
    proposal_id,
    turn_id,
    target_path,
    base_fingerprint: Some("sha256:base"),
    content_digest: "sha256:next",
    summary: "Fix EARS requirement",
    proposed_content: "# Spec\n\nWHEN triggered, the system SHALL respond.\n",
    admission,
  }
}

///|
fn sample_report(
  status~ : @app.AgentVerificationStatusDto = Passed,
  with_score~ : Bool = true,
) -> @app.AgentVerificationReportDto {
  {
    status,
    checks: [
      {
        id: "ears-check",
        domain: Ears,
        status,
        message: "All requirements follow EARS form.",
        path: Some("openspec/specs/sample/spec.md"),
      },
    ],
    score_delta: if with_score {
      Some({
        before: "80",
        after: "95",
        delta: "15",
        resolved_findings: 1,
        new_findings: 0,
      })
    } else {
      None
    },
  }
}

///|
fn agent_test_model() -> (Model, @app.ProjectId, @app.WorkspaceId) raise {
  let pid = id(1)
  let ws_id = @app.WorkspaceId("urn:mc:ws:research-00000001")
  let ws_name = @app.WorkspaceName("main")
  let ws : @app.Workspace = {
    id: ws_id,
    name: ws_name,
    path: "/code/research",
    backend: @app.BackendId::git(),
    position: Unversioned,
    folder: Present,
    opened: None,
  }
  let set = @app.WorkspaceSet([ws], default_id=ws_id)
  let m0 = Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let (m1, _) = step(m0, ConnectionChanged(Connected))
  let (m2, _) = step(m1, ProjectsListed([project(1, "/code/research")]))
  let (m3, _) = step(m2, HashChanged(WorkspaceRoute(pid, ws_id)))
  let (m4, _) = step(m3, WorkspacesListed(pid, Populated(set)))
  (m4, pid, ws_id)
}

///|
fn server_calls_of(effects : ReadOnlyArray[Effect]) -> Array[ServerCall] {
  let out : Array[ServerCall] = []
  for eff in effects {
    if eff is Call(c) {
      out.push(c)
    }
  }
  out
}

///|
test "composer filters policies strictly by effective_allowed_mutations and resets on provider switch" {
  let (m0, _, _) = agent_test_model()
  let claude = sample_provider(
    id="claude",
    name="Claude",
    declared_mutations=[ReadOnly, WorkspaceWrite],
    effective_mutations=[ReadOnly, WorkspaceWrite],
    is_preferred=true,
  )
  // Codex declares IsolatedWorktree, but trusted server config caps effective_allowed_mutations to [ReadOnly].
  let codex_capped = sample_provider(
    id="codex",
    name="Codex",
    declared_mutations=[ReadOnly, WorkspaceWrite, IsolatedWorktree],
    effective_mutations=[ReadOnly],
  )
  let (m1, _) = step(m0, ActionChosen(EnlistAgent))
  let (m2, _) = step(m1, AgentProvidersLoaded([claude, codex_capped]))
  assert_eq(m2.agents.composer.provider_id, Some("claude"))
  assert_eq(m2.agents.effective_policies_for(Some("claude")), [
    ReadOnly,
    WorkspaceWrite,
  ])
  assert_eq(m2.agents.effective_policies_for(Some("codex")), [ReadOnly])
  // Select WorkspaceWrite on Claude, then switch to capped Codex -> resets to ReadOnly!
  let (m3, _) = step(m2, AgentComposerPolicySelected(WorkspaceWrite))
  assert_eq(m3.agents.composer.mutation_policy, WorkspaceWrite)
  let (m4, _) = step(m3, AgentComposerProviderSelected("codex"))
  assert_eq(m4.agents.composer.mutation_policy, ReadOnly)
  // Attempting to select WorkspaceWrite on capped Codex is refused and stays ReadOnly.
  let (m5, _) = step(m4, AgentComposerPolicySelected(WorkspaceWrite))
  assert_eq(m5.agents.composer.mutation_policy, ReadOnly)
  assert_true(m5.agents.composer.validation_error is Some(_))
}

///|
test "watermark reconciliation deduplicates buffered events, handles gaps, and discards stale replies" {
  let (m0, _, ws_id) = agent_test_model()
  let (m1, _) = step(m0, ActionChosen(OpenAgentSessions))
  let (m2, e_sel) = step(m1, AgentSessionSelected("sess-1"))
  let calls = server_calls_of(e_sel)
  assert_eq(calls.length(), 1)
  let gen1 = match calls[0] {
    ReadAgentSession("sess-1", g, _) => g
    _ => panic()
  }
  // Live events arrive while read_agent_session is still in flight (seq 2 already in snapshot, seq 3 & 4 newer).
  let (m3, _) = step(
    m2,
    AgentSessionEventReceived({
      session_id: "sess-1",
      sequence: 2L,
      turn_id: Some("t1"),
      payload: TextDelta(turn_id="t1", text="Hel"),
    }),
  )
  let (m4, _) = step(
    m3,
    AgentSessionEventReceived({
      session_id: "sess-1",
      sequence: 4L,
      turn_id: Some("t1"),
      payload: TextDelta(turn_id="t1", text=" world"),
    }),
  )
  let (m5, _) = step(
    m4,
    AgentSessionEventReceived({
      session_id: "sess-1",
      sequence: 3L,
      turn_id: Some("t1"),
      payload: TextDelta(turn_id="t1", text="lo"),
    }),
  )
  let detail : @app.AgentSessionDetailDto = {
    summary: sample_summary(
      session_id="sess-1",
      workspace_id=ws_id.to_string(),
      status=Running,
      last_committed_sequence=2L,
    ),
    turns: [
      {
        turn_id: "t1",
        prompt: "Hi",
        status: Active,
        streamed_text: "Hel",
        reasoning_text: "",
        answer: "",
        structured_output: None,
        tool_activities: [],
        usage: None,
        proposals: [],
        verification: None,
      },
    ],
    last_committed_sequence: 2L,
    events: [],
  }
  // An obsolete generation reply is ignored.
  let (m6, _) = step(m5, AgentSessionRead("sess-1", gen1 + 99, detail))
  assert_true(m6.agents.record_of("sess-1").unwrap().sync is Syncing(..))
  // Matching generation reconciles snapshot + strictly newer buffered events in ascending order!
  let (m7, _) = step(m6, AgentSessionRead("sess-1", gen1, detail))
  let rec = m7.agents.record_of("sess-1").unwrap()
  assert_eq(rec.turns[0].streamed_text, "Hello world")
  assert_eq(
    rec.sync,
    Synced(
      read_generation=gen1,
      applied_sequence=4L,
      gap_refetch_attempted=false,
    ),
  )
  // Sequence gap (seq 6 while applied_sequence == 4) triggers one bounded catch-up read.
  let (_, e_gap) = step(
    m7,
    AgentSessionEventReceived({
      session_id: "sess-1",
      sequence: 6L,
      turn_id: Some("t1"),
      payload: TextDelta(turn_id="t1", text="!"),
    }),
  )
  let gap_calls = server_calls_of(e_gap)
  assert_eq(gap_calls.length(), 1)
  assert_true(gap_calls[0] is ReadAgentSession("sess-1", _, _))
}

///|
test "late VerificationAttached routes strictly to owning turn A after turn B starts" {
  let (m0, _, ws_id) = agent_test_model()
  let (m1, _) = step(m0, ActionChosen(OpenAgentSessions))
  let (m2, e_sel) = step(m1, AgentSessionSelected("sess-late"))
  let gen = match
    server_calls_of(e_sel)
    .iter()
    .find_first(c => c is ReadAgentSession(_, _, _)) {
    Some(ReadAgentSession(_, g, _)) => g
    _ => panic()
  }
  let detail : @app.AgentSessionDetailDto = {
    summary: sample_summary(
      session_id="sess-late",
      workspace_id=ws_id.to_string(),
      status=Ready,
      last_committed_sequence=5L,
      turn_count=1,
    ),
    turns: [
      {
        turn_id: "turn-A",
        prompt: "Fix spec",
        status: Completed,
        streamed_text: "Done A",
        reasoning_text: "",
        answer: "Done A",
        structured_output: None,
        tool_activities: [],
        usage: None,
        proposals: [
          sample_proposal(
            proposal_id="prop-A",
            turn_id="turn-A",
            admission=PendingVerification,
          ),
        ],
        verification: None,
      },
    ],
    last_committed_sequence: 5L,
    events: [],
  }
  let (m3, _) = step(m2, AgentSessionRead("sess-late", gen, detail))
  // Turn B starts at seq 6.
  let (m4, _) = step(
    m3,
    AgentSessionEventReceived({
      session_id: "sess-late",
      sequence: 6L,
      turn_id: Some("turn-B"),
      payload: TurnSubmitted(turn_id="turn-B", prompt="Another question"),
    }),
  )
  // Late VerificationAttached for turn-A / prop-A arrives at seq 7!
  let report = sample_report(status=Passed, with_score=true)
  let (m5, _) = step(
    m4,
    AgentSessionEventReceived({
      session_id: "sess-late",
      sequence: 7L,
      turn_id: Some("turn-A"),
      payload: VerificationAttached(
        turn_id="turn-A",
        proposal_id=Some("prop-A"),
        report~,
        admission=Some(Eligible),
      ),
    }),
  )
  let rec = m5.agents.record_of("sess-late").unwrap()
  assert_eq(rec.turns.length(), 2)
  assert_eq(rec.turns[0].turn_id, "turn-A")
  assert_eq(rec.turns[0].verification, Some(report))
  assert_eq(rec.turns[0].proposals[0].admission, Eligible)
  // Turn B is untouched!
  assert_eq(rec.turns[1].turn_id, "turn-B")
  assert_eq(rec.turns[1].verification, None)
}

///|
test "dropped start_agent_session enters PendingReconciliation and retries safely with same client_request_id" {
  let (m0, _, _) = agent_test_model()
  let claude = sample_provider(
    id="claude",
    name="Claude",
    effective_mutations=[ReadOnly],
    is_default=true,
  )
  let (m1, _) = step(m0, ActionChosen(EnlistAgent))
  let (m2, _) = step(m1, AgentProvidersLoaded([claude]))
  let (m3, _) = step(m2, AgentComposerPromptTyped("Audit EARS requirements"))
  let (m4, e_start) = step(m3, AgentStartSubmitted)
  let first_calls = server_calls_of(e_start)
  assert_eq(first_calls.length(), 1)
  let req_id1 = match first_calls[0] {
    StartAgentSession(rid, req) => {
      assert_eq(req.client_request_id, Some(rid))
      rid
    }
    _ => panic()
  }
  // Duplicate submit while Submitting emits nothing.
  let (m5, e_dup) = step(m4, AgentStartSubmitted)
  assert_eq(server_calls_of(e_dup).length(), 0)
  // Transport drops before reply arrives -> PendingReconciliation.
  let (m6, _) = step(m5, ConnectionChanged(Reconnecting))
  assert_true(
    m6.agents.submit is PendingReconciliation(client_request_id=rid, ..) &&
    rid == req_id1,
  )
  // Reconnect triggers list_agent_sessions reconciliation.
  let (m7, e_reconn) = step(m6, ConnectionChanged(Connected))
  assert_true(
    server_calls_of(e_reconn).iter().any(c => c is ListAgentSessions(_)),
  )
  // Server reports no new session committed -> transitions to ReconciledMissing.
  let (m8, _) = step(m7, AgentSessionsLoaded([]))
  assert_true(
    m8.agents.submit is ReconciledMissing(client_request_id=rid, ..) &&
    rid == req_id1,
  )
  // Safe retry reuses the EXACT SAME client_request_id!
  let (_, e_retry) = step(m8, AgentRetrySubmit)
  let retry_calls = server_calls_of(e_retry)
  assert_eq(retry_calls.length(), 1)
  match retry_calls[0] {
    StartAgentSession(rid2, req2) => {
      assert_eq(rid2, req_id1)
      assert_eq(req2.client_request_id, Some(req_id1))
    }
    _ => panic()
  }
}

///|
test "OpenAgentSessions is idempotent while ToggleAgentDrawer toggles and Escape restores focus" {
  let (m0, _, _) = agent_test_model()
  // Chrome toolbar button toggles open and records toggle button as focus return target.
  let (m1, _) = step(m0, ActionChosen(ToggleAgentDrawer))
  assert_true(m1.agents.open)
  assert_eq(m1.agents.return_focus_id, Some(agent_drawer_toggle_id))
  // Command Palette OpenAgentSessions when ALREADY OPEN keeps it open & focuses heading!
  let (m2, e_open) = step(m1, ActionChosen(OpenAgentSessions))
  assert_true(m2.agents.open)
  assert_true(e_open.contains(Focus(AgentDrawerHeading)))
  // Escape shortcut resolves to AgentDrawerClosed and restores focus to toggle button.
  assert_true(m2.shortcut_msg(DismissOverlay) is Some(AgentDrawerClosed))
  let (m3, e_close) = step(m2, AgentDrawerClosed)
  assert_false(m3.agents.open)
  assert_true(e_close.contains(FocusElementId(agent_drawer_toggle_id)))
}

///|
test "ApplyAgentProposalReply::Applied invalidates all cached Rules scopes for that workspace" {
  let (m0, _, ws_id) = agent_test_model()
  let bundle_src = @app.SourceId("urn:mc:src:kb-1")
  let empty_plan : @app.WorkspaceRulePlan = {
    scope: PolicyRoot,
    bundles: [],
    policies: [],
    rules: [],
    gates: { digest: "", gates: [], },
    problems: [],
    completeness: Complete,
  }
  let bundle_plan : @app.WorkspaceRulePlan = {
    ..empty_plan,
    scope: Bundle(source=bundle_src),
  }
  // Open Knowledge -> Rules so both PolicyRoot and a Bundle scope get cached.
  let (m1, e_root) = step(m0, ActionChosen(SetKnowledgeView(Rules)))
  let root_gen = match
    server_calls_of(e_root).iter().find_first(c => c is ReadRulePlan(_, _, _)) {
    Some(ReadRulePlan(_, PolicyRoot, g)) => g
    _ => panic()
  }
  let (m2, _) = step(
    m1,
    RulePlanRead(ws_id, PolicyRoot, root_gen, Plan(empty_plan)),
  )
  let (m3, e_bundle) = step(m2, RulesScopeChosen(Bundle(source=bundle_src)))
  let bundle_gen = match
    server_calls_of(e_bundle).iter().find_first(c => c is ReadRulePlan(_, _, _)) {
    Some(ReadRulePlan(_, Bundle(..), g)) => g
    _ => panic()
  }
  let (m4, _) = step(
    m3,
    RulePlanRead(
      ws_id,
      Bundle(source=bundle_src),
      bundle_gen,
      Plan(bundle_plan),
    ),
  )
  assert_true(m4.rule_plan_load(ws_id, PolicyRoot) is Some(RulePlanReady(_)))
  assert_true(
    m4.rule_plan_load(ws_id, Bundle(source=bundle_src))
    is Some(RulePlanReady(_)),
  )
  // ApplyAgentProposalReply::Applied invalidates EVERY cached scope for ws_id and
  // immediately re-fetches the currently open Bundle scope with a newer generation!
  let (m5, e_apply) = step(
    m4,
    AgentProposalApplied(
      Applied(
        session_id="sess-1",
        turn_id="t1",
        proposal_id="p1",
        target_path="rules/pack.yaml",
        applied_fingerprint="sha256:new",
      ),
    ),
  )
  assert_true(
    server_calls_of(e_apply)
    .iter()
    .any(c => {
      match c {
        ReadRulePlan(ws_ref, Bundle(source=s), g) =>
          ws_ref.workspace == ws_id && s == bundle_src && g > bundle_gen
        _ => false
      }
    }),
  )
  // PolicyRoot cache was cleared too -> switching back to PolicyRoot triggers a fresh ReadRulePlan!
  assert_eq(m5.rule_plan_load(ws_id, PolicyRoot), None)
  let (_, e_root2) = step(m5, RulesScopeChosen(PolicyRoot))
  assert_true(
    server_calls_of(e_root2)
    .iter()
    .any(c => {
      match c {
        ReadRulePlan(ws_ref, PolicyRoot, g) =>
          ws_ref.workspace == ws_id && g > root_gen
        _ => false
      }
    }),
  )
}
