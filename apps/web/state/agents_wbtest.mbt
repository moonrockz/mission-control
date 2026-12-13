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
    models: [],
    default_efforts: [],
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
    target_label: None,
    provenance: None,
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
test "late Sessions refresh keeps newer live rows first and preserves other server ordering" {
  let (base, _, ws) = agent_test_model()
  let a = sample_summary(session_id="a", workspace_id=ws.to_string())
  let b = { ..a, session_id: "b", last_committed_sequence: 50L, }
  let c = { ..a, session_id: "c", last_committed_sequence: 8L, }
  let d = { ..a, session_id: "d", }
  let (loaded, _) = step(base, AgentSessionsLoaded([b, a, c, d]))
  let (refresh, _) = step(loaded, AgentRefreshRequested)
  assert_true(refresh.agents.sessions_loading)
  let (first, _) = step(
    refresh,
    AgentSessionEventReceived({
      session_id: "c",
      sequence: 9L,
      turn_id: Some("t1"),
      payload: TextDelta(turn_id="t1", text="first"),
    }),
  )
  let (live, _) = step(
    first,
    AgentSessionEventReceived({
      session_id: "a",
      sequence: 2L,
      turn_id: Some("t1"),
      payload: TextDelta(turn_id="t1", text="last"),
    }),
  )
  let fresh_a = { ..a, last_committed_sequence: 2L, }
  let fresh_c = { ..c, last_committed_sequence: 9L, }
  let fresh_d = { ..d, last_committed_sequence: 3L, }
  assert_eq(live.agents.sessions, [fresh_a, fresh_c, b, d])
  let (merged, _) = step(live, AgentSessionsLoaded([fresh_d, b, a, c]))
  assert_eq(merged.agents.sessions, [fresh_a, fresh_c, fresh_d, b])
  assert_false(merged.agents.sessions_loading)
  // Once the server has caught up, its global ordering wins again.
  let (caught_up, _) = step(
    merged,
    AgentSessionsLoaded([fresh_d, fresh_a, fresh_c, b]),
  )
  assert_eq(caught_up.agents.sessions, [fresh_d, fresh_a, fresh_c, b])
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
test "dropped start_agent_session replays exact frozen request on reconnect and supports safe manual retry" {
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
  let (req_id1, req1) = match first_calls[0] {
    StartAgentSession(rid, req) => {
      assert_eq(req.client_request_id, Some(rid))
      (rid, req)
    }
    _ => panic()
  }
  // Duplicate submit while Submitting emits nothing; edits are locked while pending.
  let (m5, e_dup) = step(m4, AgentStartSubmitted)
  assert_eq(server_calls_of(e_dup).length(), 0)
  let (m5b, _) = step(m5, AgentComposerPromptTyped("Tampered prompt"))
  assert_eq(m5b.agents.composer.prompt, "Audit EARS requirements")
  // Transport drops before reply arrives -> PendingReconciliation(StartOp).
  let (m6, _) = step(m5b, ConnectionChanged(Reconnecting))
  assert_true(
    m6.agents.submit is PendingReconciliation(op=StartOp(request~)) &&
    request == req1,
  )
  // Reconnect automatically replays the EXACT frozen request with the SAME client_request_id!
  let (m7, e_reconn) = step(m6, ConnectionChanged(Connected))
  assert_true(
    server_calls_of(e_reconn)
    .iter()
    .any(c => c is StartAgentSession(rid, req) && rid == req_id1 && req == req1),
  )
  // If that replay hits a transport timeout while still Connected -> ReconciledMissing (never SubmitIdle!).
  let (m8, _) = step(
    m7,
    AgentStartFailed(req_id1, Transport("request timed out")),
  )
  assert_true(
    m8.agents.submit is ReconciledMissing(op=StartOp(request~), ..) &&
    request == req1,
  )
  // Safe manual retry reuses the EXACT SAME frozen request & client_request_id!
  let (m9, e_retry) = step(m8, AgentRetrySubmit)
  let retry_calls = server_calls_of(e_retry)
  assert_eq(retry_calls.length(), 1)
  match retry_calls[0] {
    StartAgentSession(rid2, req2) => {
      assert_eq(rid2, req_id1)
      assert_eq(req2, req1)
    }
    _ => panic()
  }
  // Remote server refusal clears back to SubmitIdle with the server's error message.
  let (m10, _) = step(
    m9,
    AgentStartFailed(req_id1, RemoteRefusal("Policy rejected")),
  )
  assert_eq(m10.agents.submit, SubmitIdle)
  assert_eq(m10.agents.composer.validation_error, Some("Policy rejected"))
}

///|
test "distinct page-load client_nonce values yield distinct client_request_id values" {
  let (_, id_a) = AgentsState::initial(client_nonce="tab-aaa").allocate_client_request_id()
  let (_, id_b) = AgentsState::initial(client_nonce="tab-bbb").allocate_client_request_id()
  assert_not_eq(id_a, id_b)
  assert_true(id_a.contains("tab-aaa"))
  assert_true(id_b.contains("tab-bbb"))
}

///|
test "background session gap catch-up does not hijack drawer or cancel selected session read" {
  let (m0, _, ws_id) = agent_test_model()
  let (m1, _) = step(m0, ActionChosen(OpenAgentSessions))
  // Load and sync session A first.
  let (m2, e_a) = step(m1, AgentSessionSelected("sess-A"))
  let gen_a = match
    server_calls_of(e_a)
    .iter()
    .find_first(c => c is ReadAgentSession("sess-A", _, _)) {
    Some(ReadAgentSession(_, g, _)) => g
    _ => panic()
  }
  let detail_a : @app.AgentSessionDetailDto = {
    summary: sample_summary(
      session_id="sess-A",
      workspace_id=ws_id.to_string(),
      status=Running,
      last_committed_sequence=2L,
    ),
    turns: [],
    last_committed_sequence: 2L,
    events: [],
  }
  let (m3, _) = step(m2, AgentSessionRead("sess-A", gen_a, detail_a))
  // Now select session B; its read is in flight!
  let (m4, e_b) = step(m3, AgentSessionSelected("sess-B"))
  let gen_b = match
    server_calls_of(e_b)
    .iter()
    .find_first(c => c is ReadAgentSession("sess-B", _, _)) {
    Some(ReadAgentSession(_, g, _)) => g
    _ => panic()
  }
  assert_eq(m4.agents.selected_session_id, Some("sess-B"))
  assert_eq(m4.agents.view, SessionTranscriptView("sess-B"))
  // Background session A receives a gapped live event (seq 5 > 2 + 1).
  let (m5, e_gap) = step(
    m4,
    AgentSessionEventReceived({
      session_id: "sess-A",
      sequence: 5L,
      turn_id: Some("t1"),
      payload: TextDelta(turn_id="t1", text="gap"),
    }),
  )
  // Drawer MUST remain on session B, and background catch-up read for A is emitted!
  assert_eq(m5.agents.selected_session_id, Some("sess-B"))
  assert_eq(m5.agents.view, SessionTranscriptView("sess-B"))
  let gen_a_gap = match
    server_calls_of(e_gap)
    .iter()
    .find_first(c => c is ReadAgentSession("sess-A", _, _)) {
    Some(ReadAgentSession(_, g, _)) => g
    _ => panic()
  }
  // Session B's in-flight read completes cleanly AND background session A's catch-up read completes cleanly!
  let detail_b : @app.AgentSessionDetailDto = {
    summary: sample_summary(
      session_id="sess-B",
      workspace_id=ws_id.to_string(),
      status=Ready,
      last_committed_sequence=1L,
    ),
    turns: [],
    last_committed_sequence: 1L,
    events: [],
  }
  let (m6, _) = step(m5, AgentSessionRead("sess-B", gen_b, detail_b))
  assert_true(m6.agents.record_of("sess-B").unwrap().sync is Synced(..))
  let (m7, _) = step(
    m6,
    AgentSessionRead("sess-A", gen_a_gap, {
      ..detail_a,
      last_committed_sequence: 4L,
    }),
  )
  assert_eq(
    m7.agents.record_of("sess-A").unwrap().sync,
    Synced(
      read_generation=gen_a_gap,
      applied_sequence=5L,
      gap_refetch_attempted=true,
    ),
  )
  // Drawer STILL stays on session B!
  assert_eq(m7.agents.selected_session_id, Some("sess-B"))
}

///|
test "buffered gap during snapshot replay triggers one bounded catch-up read" {
  let (st0, gen1) = AgentsState::initial().begin_session_read("sess-buf")
  // Live event seq 5 arrives while snapshot at seq 2 is still in flight (missing seq 3 & 4).
  let (st1, _) = st0.receive_live_event({
    session_id: "sess-buf",
    sequence: 5L,
    turn_id: Some("t1"),
    payload: TextDelta(turn_id="t1", text="end"),
  })
  let snap1 : @app.AgentSessionDetailDto = {
    summary: sample_summary(
      session_id="sess-buf",
      workspace_id="urn:mc:ws:w-1",
      status=Running,
      last_committed_sequence=2L,
    ),
    turns: [],
    last_committed_sequence: 2L,
    events: [],
  }
  let (st2, catchup1) = st1.receive_session_detail("sess-buf", gen1, snap1)
  assert_true(catchup1 is Some(("sess-buf", _)))
  let gen2 = catchup1.unwrap().1
  // Even if the bounded retry snapshot still has a gap, it will NOT loop a second time!
  let (st3, catchup2) = st2.receive_session_detail("sess-buf", gen2, snap1)
  assert_eq(catchup2, None)
  assert_eq(
    st3.record_of("sess-buf").unwrap().sync,
    Synced(
      read_generation=gen2,
      applied_sequence=5L,
      gap_refetch_attempted=true,
    ),
  )
}

///|
test "contextual enlist action restores focus to invoking trigger_id on Escape" {
  let (m0, _, ws_id) = agent_test_model()
  let (m1, _) = step(
    m0,
    ActionChosen(
      EnlistDocument(
        workspace_id=ws_id.to_string(),
        path="openspec/specs/sample/spec.md",
        label="Sample Spec",
        trigger_id=Some("mc-enlist-review-doc"),
      ),
    ),
  )
  assert_true(m1.agents.open)
  assert_eq(m1.agents.return_focus_id, Some("mc-enlist-review-doc"))
  let (m2, e_close) = step(m1, AgentDrawerClosed)
  assert_false(m2.agents.open)
  assert_true(e_close.contains(FocusElementId("mc-enlist-review-doc")))
}

///|
test "editable_rule_pack_path rejects display-name fallback and mounted bundle layers" {
  let mount_src = @app.SourceId("urn:mc:src:mount-1")
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-1")
  let kb_with_mount : @app.WorkspaceKnowledge = {
    workspace: ws_id,
    bundles: [
      {
        source: {
          id: mount_src,
          name: @app.SourceName("shared-mount"),
          kind: Folder,
          container: Mount(mount_src),
          location: Root,
          path: "/external/shared",
          access: ReadOnly,
          status: Available,
          found_by: [],
        },
        title: "Shared Mount",
        description: "",
        document_count: 0,
      },
    ],
    documents: [],
    problems: [],
  }
  let mounted_pack : @app.WirePolicy = {
    key: "bundle:shared-mount:pack",
    name: "Shared Pack",
    kind: RulePack,
    layer: BundleLayer(label="shared-mount"),
    declared_rule_count: 1,
    change_count: None,
    files: Some(["rules/shared.yaml"]),
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [mount_src],
    file: None,
  }
  assert_eq(editable_rule_pack_path(mounted_pack, kb=Some(kb_with_mount)), None)
  let no_files_pack : @app.WirePolicy = {
    ..mounted_pack,
    layer: PolicyRoot,
    files: None,
    in_bundle_plans: [],
  }
  assert_eq(editable_rule_pack_path(no_files_pack), None)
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

///|
test "contextual composer drafts stay bound to their original workspace across workspace switches" {
  let pid = id(1)
  let ws_a_id = @app.WorkspaceId("urn:mc:ws:research-00000001")
  let ws_b_id = @app.WorkspaceId("urn:mc:ws:research-00000002")
  let ws_a : @app.Workspace = {
    id: ws_a_id,
    name: @app.WorkspaceName("main"),
    path: "/code/research",
    backend: @app.BackendId::git(),
    position: Unversioned,
    folder: Present,
    opened: None,
  }
  let ws_b : @app.Workspace = {
    id: ws_b_id,
    name: @app.WorkspaceName("feature"),
    path: "/code/research-feature",
    backend: @app.BackendId::git(),
    position: Unversioned,
    folder: Present,
    opened: None,
  }
  let set = @app.WorkspaceSet([ws_a, ws_b], default_id=ws_a_id)
  let proj = project(1, "/code/research")
  let m0 = Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let (m1, _) = step(m0, ConnectionChanged(Connected))
  let (m2, _) = step(m1, ProjectsListed([proj]))
  let (m3, _) = step(m2, HashChanged(WorkspaceRoute(pid, ws_a_id)))
  let (m4, _) = step(m3, WorkspacesListed(pid, Populated(set)))
  let claude = sample_provider(id="claude", name="Claude", is_preferred=true)
  let (m5, _) = step(m4, AgentProvidersLoaded([claude]))
  // Open contextual EnlistDocument composer in workspace A.
  let (m6, _) = step(
    m5,
    ActionChosen(
      EnlistDocument(
        workspace_id=ws_a_id.to_string(),
        path="docs/ws-a-only.md",
        label="Workspace A Doc",
        trigger_id=None,
      ),
    ),
  )
  assert_eq(m6.agents.composer.action, AuthorDocument)
  assert_eq(m6.agents.composer.workspace_id, Some(ws_a_id.to_string()))
  // Switch to workspace B -> contextual composer draft is cleared automatically.
  let (m7, _) = step(m6, ActionChosen(OpenWorkspace(proj, ws_b)))
  assert_eq(m7.active_workspace_id(), Some(ws_b_id))
  assert_eq(m7.agents.composer.action, General)
  assert_eq(m7.agents.composer.target, None)
  assert_eq(m7.agents.composer.workspace_id, None)
  let (draft, _) = step(m6, AgentComposerPromptTyped("Draft for A"))
  let (sending, _) = step(draft, AgentStartSubmitted)
  guard sending.agents.submit is Submitting(op~) else { fail("expected start") }
  let (away, _) = step(sending, ActionChosen(OpenWorkspace(proj, ws_b)))
  assert_eq(away.agents.submit, SubmitIdle)
  assert_eq(away.agents.composer.prompt, "")
  let (late, _) = step(
    away,
    AgentStartSucceeded(op.client_request_id(), {
      session_id: "a",
      turn_id: "one",
      start_sequence: 1L,
    }),
  )
  assert_eq(late.agents, away.agents)
  let (back, calls) = step(late, ActionChosen(OpenWorkspace(proj, ws_a)))
  assert_true(
    calls
    .iter()
    .any(e => {
      e is Call(StartAgentSession(req, _)) && req == op.client_request_id()
    }),
  )
  let (obsolete, _) = step(
    back,
    AgentCatalogReply(m6.agents.generation, AgentProvidersFailed("obsolete")),
  )
  assert_eq(obsolete.agents, back.agents)
  // Defense-in-depth: even if a composer draft still carries workspace A's target
  // while workspace B is active, submit_agent_start refuses and resets it.
  let poisoned : Model = {
    ..m7,
    agents: {
      ..m7.agents,
      composer: {
        ..m7.agents.composer,
        workspace_id: Some(ws_a_id.to_string()),
        action: AuthorDocument,
        target: Some(
          DocumentPath(
            workspace_id=ws_a_id.to_string(),
            path="docs/ws-a-only.md",
          ),
        ),
        prompt: "Edit A doc",
      },
    },
  }
  let (m8, effs) = step(poisoned, AgentStartSubmitted)
  assert_eq(server_calls_of(effs).length(), 0)
  assert_eq(m8.agents.composer.target, None)
  assert_true(m8.agents.composer.validation_error is Some(_))
}

///|
test "mounted and read-only dictionary graphs disable EnlistDictionary and fall back to General" {
  let (m0, _, ws_id) = agent_test_model()
  let dict : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [
      {
        id: "urn:mc:dict:local",
        name: "Local Dictionary",
        origin: Local,
        access: ReadWrite,
        origin_path: ".mission-control/dictionary",
        concept_count: 1,
      },
      {
        id: "urn:mc:dict:mount:shared",
        name: "Shared Mount",
        origin: Mount,
        access: ReadWrite,
        origin_path: "/external/shared-dict",
        concept_count: 2,
      },
      {
        id: "urn:mc:bundle:team",
        name: "Team Bundle",
        origin: Bundle,
        access: ReadOnly,
        origin_path: "bundles/team",
        concept_count: 3,
      },
    ],
    concepts: [],
    findings: [],
    ambiguities: [],
    problems: [],
  }
  let (m1, _) = step(m0, DictionaryListed(ws_id, dict))
  let (m2, _) = step(m1, ActionChosen(SetPerspective(Knowledge)))
  let (m3, _) = step(m2, ActionChosen(SetKnowledgeView(Dictionary)))
  // Local writable dictionary graph -> EnlistDictionary enabled and contextual target is AuthorDataDictionary.
  let (m_local, _) = step(m3, LiveDictGraphSelected(Some("urn:mc:dict:local")))
  assert_true(
    Action::EnlistDictionary(
      workspace_id=ws_id.to_string(),
      graph_id=Some("urn:mc:dict:local"),
      label="Local Dictionary",
      trigger_id=None,
    ).enabled(m_local),
  )
  let (act_local, _, _) = m_local.active_contextual_enlist_target()
  assert_eq(act_local, AuthorDataDictionary)
  // Mounted dictionary graph -> EnlistDictionary disabled, palette falls back to General!
  let (m_mount, _) = step(
    m3,
    LiveDictGraphSelected(Some("urn:mc:dict:mount:shared")),
  )
  assert_false(
    Action::EnlistDictionary(
      workspace_id=ws_id.to_string(),
      graph_id=Some("urn:mc:dict:mount:shared"),
      label="Shared Mount",
      trigger_id=None,
    ).enabled(m_mount),
  )
  let (act_mount, _, _) = m_mount.active_contextual_enlist_target()
  assert_eq(act_mount, General)
  // Read-only bundle graph -> EnlistDictionary disabled, palette falls back to General!
  let (m_bundle, _) = step(
    m3,
    LiveDictGraphSelected(Some("urn:mc:bundle:team")),
  )
  assert_false(
    Action::EnlistDictionary(
      workspace_id=ws_id.to_string(),
      graph_id=Some("urn:mc:bundle:team"),
      label="Team Bundle",
      trigger_id=None,
    ).enabled(m_bundle),
  )
  let (act_bundle, _, _) = m_bundle.active_contextual_enlist_target()
  assert_eq(act_bundle, General)
}

///|
test "AlreadyApplied scopes updates strictly to the in-flight session and turn" {
  let ws_str = "urn:mc:ws:research-00000001"
  let prop_same_id = sample_proposal(
    proposal_id="prop-turn-1",
    turn_id="turn-1",
    admission=Eligible,
  )
  let turn1 : @app.AgentTurnViewDto = {
    turn_id: "turn-1",
    prompt: "Fix spec",
    status: Completed,
    answer: "Done",
    streamed_text: "",
    reasoning_text: "",
    structured_output: None,
    tool_activities: [],
    proposals: [prop_same_id],
    verification: None,
    usage: None,
  }
  let rec1 : AgentSessionRecord = {
    summary: sample_summary(session_id="sess-1", workspace_id=ws_str),
    turns: [turn1],
    sync: Synced(
      read_generation=1,
      applied_sequence=2L,
      gap_refetch_attempted=false,
    ),
    expanded_tools: [],
    metadata_watermark: 2L,
  }
  let rec2 : AgentSessionRecord = {
    summary: sample_summary(session_id="sess-2", workspace_id=ws_str),
    turns: [turn1],
    sync: Synced(
      read_generation=1,
      applied_sequence=2L,
      gap_refetch_attempted=false,
    ),
    expanded_tools: [],
    metadata_watermark: 2L,
  }
  let s0 : AgentsState = {
    ..AgentsState::initial(),
    selected_session_id: Some("sess-1"),
    records: [("sess-1", rec1), ("sess-2", rec2)],
    apply_status: ApplyInFlight(
      session_id="sess-1",
      turn_id="turn-1",
      proposal_id="prop-turn-1",
    ),
  }
  let s1 = s0.receive_apply_reply(
    AlreadyApplied(
      proposal_id="prop-turn-1",
      target_path="openspec/specs/sample/spec.md",
    ),
  )
  // sess-1's proposal becomes Applied, while sess-2's distinct proposal with the
  // same `prop-turn-1` id remains Eligible!
  assert_eq(
    s1.record_of("sess-1").unwrap().turns[0].proposals[0].admission,
    Applied,
  )
  assert_eq(
    s1.record_of("sess-2").unwrap().turns[0].proposals[0].admission,
    Eligible,
  )
}

///|
test "RulePackTargetPath parses and normalizes workspace-relative yaml/yml/rego and rejects unsafe or non-rule paths" {
  assert_eq(
    (try! RulePackTargetPath("rules/my-pack.yaml")).as_str(),
    "rules/my-pack.yaml",
  )
  assert_eq(
    (try! RulePackTargetPath("./rules/docs-rubric.yaml")).as_str(),
    "rules/docs-rubric.yaml",
  )
  assert_eq(
    (try! RulePackTargetPath("././rules/docs-rubric.YAML")).as_str(),
    "rules/docs-rubric.YAML",
  )
  assert_eq(
    (try! RulePackTargetPath("  rules\\team-policy.rego  ")).as_str(),
    "rules/team-policy.rego",
  )
  assert_eq(
    (try! RulePackTargetPath("kb/billing/checks.yml")).as_str(),
    "kb/billing/checks.yml",
  )
  // Non-BMP Unicode characters must never panic on UTF-16 slicing.
  assert_eq(
    (try! RulePackTargetPath("rules/🚀.yaml")).as_str(),
    "rules/🚀.yaml",
  )
  assert_eq(
    (try! RulePackTargetPath("rules/a🚀/check.yaml")).as_str(),
    "rules/a🚀/check.yaml",
  )
  fn parse_err(raw : String) -> RulePackTargetPathError? {
    try {
      ignore(RulePackTargetPath(raw))
      None
    } catch {
      err => Some(err)
    }
  }
  assert_eq(parse_err("rules/🚀./check.yaml"), Some(InvalidOrReservedSegment))
  assert_eq(parse_err(""), Some(EmptyPath))
  assert_eq(parse_err("   "), Some(EmptyPath))
  assert_eq(parse_err("./"), Some(EmptyPath))
  assert_eq(parse_err("/etc/rules.yaml"), Some(AbsoluteOrDrivePath))
  assert_eq(parse_err("C:/rules/pack.yaml"), Some(AbsoluteOrDrivePath))
  assert_eq(parse_err("rules/../escape.rego"), Some(TraversalSegment))
  assert_eq(parse_err("./../escape.yaml"), Some(TraversalSegment))
  assert_eq(parse_err("rules/./dot.yaml"), Some(TraversalSegment))
  assert_eq(parse_err(".git/rules.yaml"), Some(GitControlPath))
  assert_eq(parse_err("git~1/rules.yaml"), Some(GitControlPath))
  assert_eq(parse_err(".git~1/rules.yaml"), Some(GitControlPath))
  assert_eq(parse_err("rules/.yaml"), Some(UnsupportedExtension))
  assert_eq(parse_err("rules/readme.md"), Some(UnsupportedExtension))
  assert_eq(parse_err("rules//empty.yaml"), Some(EmptySegment))
  assert_eq(parse_err("rules/CON.yaml"), Some(InvalidOrReservedSegment))
}

///|
test "selecting AuthorRegoRule binds canonical new rule pack when none exist, syncs choice on typing, and guards missing targets" {
  let (m0, _, ws_id) = agent_test_model()
  let ws_str = ws_id.to_string()
  let claude = sample_provider(id="claude", name="Claude", is_preferred=true)
  let (m1, _) = step(m0, AgentProvidersLoaded([claude]))
  let (m2, _) = step(m1, ActionChosen(EnlistAgent))
  // Workspace has zero rule packs yet -> selecting AuthorRegoRule defaults to
  // canonical `rules/custom-rules.yaml`, binds RulePackTarget, and requests PolicyRoot plan.
  let (m3, effs3) = step(m2, AgentComposerActionSelected(AuthorRegoRule))
  assert_eq(m3.agents.composer.action, AuthorRegoRule)
  assert_eq(m3.agents.composer.rule_target_choice, NewYamlRulePack)
  assert_eq(m3.agents.composer.rule_target_input, canonical_yaml_rule_pack_path)
  assert_eq(
    m3.agents.composer.target,
    Some(
      RulePackTarget(
        workspace_id=ws_str,
        pack_path=canonical_yaml_rule_pack_path,
      ),
    ),
  )
  assert_true(
    server_calls_of(effs3).iter().any(c => c is ReadRulePlan(_, PolicyRoot, _)),
  )
  // Typing a custom path while on NewYamlRulePack switches choice to CustomRulePackPath
  // so re-selecting NewYamlRulePack resets back to canonical_yaml_rule_pack_path.
  let (m3_typed, _) = step(
    m3,
    AgentComposerRuleTargetPathTyped("rules/team-policy.rego"),
  )
  assert_eq(m3_typed.agents.composer.rule_target_choice, CustomRulePackPath)
  let (m3_reset, _) = step(
    m3_typed,
    AgentComposerRuleTargetChoiceSelected(NewYamlRulePack),
  )
  assert_eq(m3_reset.agents.composer.rule_target_choice, NewYamlRulePack)
  assert_eq(
    m3_reset.agents.composer.rule_target_input,
    canonical_yaml_rule_pack_path,
  )
  // Switching to NewRegoPolicy updates the path & bound RulePackTarget.
  let (m4, _) = step(
    m3_reset,
    AgentComposerRuleTargetChoiceSelected(NewRegoPolicy),
  )
  assert_eq(m4.agents.composer.rule_target_input, canonical_rego_policy_path)
  assert_eq(
    m4.agents.composer.target,
    Some(
      RulePackTarget(workspace_id=ws_str, pack_path=canonical_rego_policy_path),
    ),
  )
  // Switching to CustomRulePackPath clears path -> client-side guard blocks submission with zero RPCs!
  let (m5, _) = step(
    m4,
    AgentComposerRuleTargetChoiceSelected(CustomRulePackPath),
  )
  // Re-clicking AuthorRegoRule preserves in-progress custom input rather than wiping it.
  let (m5_same, effs5_same) = step(
    m5,
    AgentComposerActionSelected(AuthorRegoRule),
  )
  assert_eq(m5_same.agents.composer.rule_target_choice, CustomRulePackPath)
  assert_eq(m5_same.agents.composer.rule_target_input, "")
  assert_eq(effs5_same.length(), 0)
  let (m6, _) = step(m5_same, AgentComposerPromptTyped("Author a Scala rule"))
  assert_eq(m6.agents.composer.target, None)
  assert_true(m6.composer_target_validation_error() is Some(_))
  let (m7, effs7) = step(m6, AgentStartSubmitted)
  assert_eq(server_calls_of(effs7).length(), 0)
  assert_true(m7.agents.composer.validation_error is Some(_))
  // Typing a valid relative path re-enables submission with RulePackTarget (never WorkspaceTarget).
  let (m8, _) = step(
    m7,
    AgentComposerRuleTargetPathTyped("./rules/scala-style.yaml"),
  )
  assert_eq(m8.composer_target_validation_error(), None)
  let (_, effs9) = step(m8, AgentStartSubmitted)
  let started = server_calls_of(effs9)
    .iter()
    .find_first(c => c is StartAgentSession(_, _))
  match started {
    Some(StartAgentSession(_, req)) => {
      assert_eq(req.action, Some("author-rego-rule"))
      assert_eq(
        req.target,
        Some(
          RulePackTarget(
            workspace_id=ws_str,
            pack_path="rules/scala-style.yaml",
          ),
        ),
      )
    }
    _ => panic()
  }
  // Switching to AuthorDocument without a document target also refuses client-side (zero WorkspaceTarget RPC).
  let (m_doc, _) = step(m2, AgentComposerActionSelected(AuthorDocument))
  let (m_doc2, _) = step(m_doc, AgentComposerPromptTyped("Edit doc"))
  let (m_doc3, effs_doc) = step(m_doc2, AgentStartSubmitted)
  assert_eq(server_calls_of(effs_doc).length(), 0)
  assert_true(m_doc3.agents.composer.validation_error is Some(_))
}

///|
test "NewRulePackWithAgent opens composer in AuthorRegoRule mode and normalizes ./rules/... existing packs" {
  let (m0, _, ws_id) = agent_test_model()
  let ws_str = ws_id.to_string()
  let editable_pack : @app.WirePolicy = {
    key: "root:./rules/docs-rubric.yaml",
    name: "./rules/docs-rubric.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: Some(["./rules/docs-rubric.yaml"]),
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  let builtin_policy : @app.WirePolicy = {
    key: "root:okf-v0.3",
    name: "okf-v0.3",
    kind: BuiltInRuleSet,
    layer: PolicyRoot,
    declared_rule_count: 2,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: None,
  }
  let plan : @app.WorkspaceRulePlan = {
    scope: PolicyRoot,
    bundles: [],
    policies: [builtin_policy, editable_pack],
    rules: [],
    gates: { digest: "", gates: [], },
    problems: [],
    completeness: Complete,
  }
  let (m1, _) = step(m0, RulePlanRead(ws_id, PolicyRoot, 0, Plan(plan)))
  // Only editable workspace packs are returned (built-in excluded), with `./` normalized!
  let opts = m1.editable_rule_pack_options()
  assert_eq(opts.length(), 1)
  assert_eq(opts[0].path.as_str(), "rules/docs-rubric.yaml")
  assert_eq(
    editable_rule_pack_path(editable_pack),
    Some("rules/docs-rubric.yaml"),
  )
  // EnlistRulePack with `./rules/docs-rubric.yaml` normalizes cleanly and passes validation.
  let (m_enlist, _) = step(
    m1,
    ActionChosen(
      EnlistRulePack(
        workspace_id=ws_str,
        pack_path="./rules/docs-rubric.yaml",
        label="./rules/docs-rubric.yaml",
        trigger_id=None,
      ),
    ),
  )
  assert_eq(m_enlist.composer_target_validation_error(), None)
  assert_eq(
    m_enlist.agents.composer.target,
    Some(
      RulePackTarget(workspace_id=ws_str, pack_path="rules/docs-rubric.yaml"),
    ),
  )
  // Switching to AuthorRegoRule in composer defaults to the first existing editable pack.
  let (m2, _) = step(m1, ActionChosen(EnlistAgent))
  let (m3, _) = step(m2, AgentComposerActionSelected(AuthorRegoRule))
  assert_eq(
    m3.agents.composer.rule_target_choice,
    ExistingRulePack(try! RulePackTargetPath("rules/docs-rubric.yaml")),
  )
  assert_eq(
    m3.agents.composer.target,
    Some(
      RulePackTarget(workspace_id=ws_str, pack_path="rules/docs-rubric.yaml"),
    ),
  )
  // Clicking NewRulePackWithAgent opens composer directly in NewYamlRulePack mode.
  let (m4, _) = step(
    m1,
    ActionChosen(
      NewRulePackWithAgent(
        workspace_id=ws_str,
        trigger_id=Some(rules_new_pack_button_id),
      ),
    ),
  )
  assert_true(m4.agents.open)
  assert_eq(m4.agents.composer.action, AuthorRegoRule)
  assert_eq(m4.agents.composer.rule_target_choice, NewYamlRulePack)
  assert_eq(m4.agents.composer.rule_target_input, canonical_yaml_rule_pack_path)
  assert_eq(
    m4.agents.composer.target,
    Some(
      RulePackTarget(
        workspace_id=ws_str,
        pack_path=canonical_yaml_rule_pack_path,
      ),
    ),
  )
}

///|
test "editable_rule_pack_path and editable_rule_pack_options resolve nested bundle paths without collapsing identically named packs" {
  let (m0, _, ws_id) = agent_test_model()
  let ws_str = ws_id.to_string()
  let guide_src = @app.SourceId("urn:mc:src:kb-guide")
  let billing_src = @app.SourceId("urn:mc:src:kb-billing")
  let root_bundle_src = @app.SourceId("urn:mc:src:kb-root")
  let readonly_src = @app.SourceId("urn:mc:src:kb-readonly")
  let unknown_src = @app.SourceId("urn:mc:src:kb-unknown")
  let ok_file : @app.WirePolicyFile = Read(
    check=Passed,
    tests=NoTests,
    digest="fnv1a64:11223344",
  )
  let root_checks : @app.WirePolicy = {
    key: "root:pack:rules/checks.yaml",
    name: "rules/checks.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: [],
    file: Some(ok_file),
  }
  let guide_checks : @app.WirePolicy = {
    key: "bundle:guide:pack:rules/checks.yaml",
    name: "./rules/checks.yaml",
    kind: RulePack,
    layer: BundleLayer(label="guide"),
    declared_rule_count: 2,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [guide_src],
    file: Some(ok_file),
  }
  let billing_checks : @app.WirePolicy = {
    key: "bundle:billing:pack:rules/checks.yaml",
    name: "rules/checks.yaml",
    kind: RulePack,
    layer: BundleLayer(label="guide"),
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [billing_src],
    file: Some(ok_file),
  }
  let root_bundle_rego : @app.WirePolicy = {
    key: "bundle:root:rego:rules/root-guard.rego",
    name: "rules/root-guard.rego",
    kind: RegoPolicy,
    layer: BundleLayer(label="root"),
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [root_bundle_src],
    file: Some(ok_file),
  }
  let readonly_checks : @app.WirePolicy = {
    key: "bundle:readonly:pack:rules/checks.yaml",
    name: "rules/checks.yaml",
    kind: RulePack,
    layer: BundleLayer(label="readonly-bundle"),
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [readonly_src],
    file: Some(ok_file),
  }
  let unresolved_bundle_pack : @app.WirePolicy = {
    key: "bundle:unknown:pack:rules/checks.yaml",
    name: "rules/checks.yaml",
    kind: RulePack,
    layer: BundleLayer(label="missing"),
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: false,
    replaces_scoring: [],
    in_root_plan: false,
    in_bundle_plans: [unknown_src],
    file: Some(ok_file),
  }
  let plan : @app.WorkspaceRulePlan = {
    scope: PolicyRoot,
    bundles: [
      {
        source: guide_src,
        location: "kb/guide",
        label: "guide",
        has_layer: true,
      },
      {
        source: billing_src,
        location: "kb/billing",
        label: "guide",
        has_layer: true,
      },
      {
        source: root_bundle_src,
        location: ".",
        label: "root",
        has_layer: true,
      },
      {
        source: readonly_src,
        location: "kb/readonly",
        label: "readonly-bundle",
        has_layer: true,
      },
    ],
    policies: [
      root_checks, guide_checks, billing_checks, root_bundle_rego, readonly_checks,
      unresolved_bundle_pack,
    ],
    rules: [],
    gates: { digest: "", gates: [], },
    problems: [],
    completeness: Complete,
  }
  let kb : @app.WorkspaceKnowledge = {
    workspace: ws_id,
    bundles: [
      {
        source: {
          id: guide_src,
          name: @app.SourceName("guide"),
          kind: Folder,
          container: Workspace,
          location: Subpath(try! @app.TreePath("kb/guide")),
          path: "kb/guide",
          access: ReadWrite,
          status: Available,
          found_by: [],
        },
        title: "Guide",
        description: "",
        document_count: 1,
      },
      {
        source: {
          id: readonly_src,
          name: @app.SourceName("readonly-bundle"),
          kind: Folder,
          container: Workspace,
          location: Subpath(try! @app.TreePath("kb/readonly")),
          path: "kb/readonly",
          access: ReadOnly,
          status: Available,
          found_by: [],
        },
        title: "Readonly Bundle",
        description: "",
        document_count: 1,
      },
    ],
    documents: [],
    problems: [],
  }
  // Direct helper checks: resolves via `plan.bundles` even when `kb` is `None`.
  assert_eq(
    editable_rule_pack_path(guide_checks, plan=Some(plan)),
    Some("kb/guide/rules/checks.yaml"),
  )
  // Also resolves via `kb.bundles` when `plan` is `None`.
  assert_eq(
    editable_rule_pack_path(guide_checks, kb=Some(kb)),
    Some("kb/guide/rules/checks.yaml"),
  )
  // Two bundles with the same label ("guide") resolve distinctly via SourceId!
  assert_eq(
    editable_rule_pack_path(billing_checks, plan=Some(plan), kb=Some(kb)),
    Some("kb/billing/rules/checks.yaml"),
  )
  // Root bundle (`location: "."`) does not prepend a dot or slash.
  assert_eq(
    editable_rule_pack_path(root_bundle_rego, plan=Some(plan)),
    Some("rules/root-guard.rego"),
  )
  // Read-only bundle in `kb` is excluded even when listed in `plan.bundles`.
  assert_eq(
    editable_rule_pack_path(readonly_checks, plan=Some(plan), kb=Some(kb)),
    None,
  )
  // BundleLayer policy with unknown bundle returns `None` rather than root path.
  assert_eq(
    editable_rule_pack_path(
      unresolved_bundle_pack,
      plan=Some(plan),
      kb=Some(kb),
    ),
    None,
  )
  assert_eq(editable_rule_pack_path(guide_checks), None)

  // Model picker options resolve all writable packs distinctly and preserve order.
  let (m1, _) = step(m0, KnowledgeListed(ws_id, kb))
  let (m2, _) = step(m1, RulePlanRead(ws_id, PolicyRoot, 0, Plan(plan)))
  let paths = m2
    .editable_rule_pack_options()
    .iter()
    .map(opt => opt.path.as_str())
    .collect()
  assert_eq(paths, [
    "rules/checks.yaml", "kb/guide/rules/checks.yaml", "kb/billing/rules/checks.yaml",
    "rules/root-guard.rego",
  ])

  // Selecting the nested bundle pack in the composer binds workspace-relative path.
  let (m3, _) = step(m2, ActionChosen(EnlistAgent))
  let (m4, _) = step(m3, AgentComposerActionSelected(AuthorRegoRule))
  let (m5, _) = step(
    m4,
    AgentComposerRuleTargetChoiceSelected(
      ExistingRulePack(try! RulePackTargetPath("kb/guide/rules/checks.yaml")),
    ),
  )
  assert_eq(
    m5.agents.composer.target,
    Some(
      RulePackTarget(
        workspace_id=ws_str,
        pack_path="kb/guide/rules/checks.yaml",
      ),
    ),
  )

  // Contextual enlist on the selected nested bundle rule pack also targets `kb/guide/rules/checks.yaml`.
  let (m6, _) = step(m2, ActionChosen(SetPerspective(Knowledge)))
  let (m7, _) = step(m6, ActionChosen(SetKnowledgeView(Rules)))
  let (m8, _) = step(
    m7,
    RulesPolicyChosen(
      Policy(try! PolicyKey("bundle:guide:pack:rules/checks.yaml")),
    ),
  )
  let (ctx_act, ctx_target, _) = m8.active_contextual_enlist_target()
  assert_eq(ctx_act, AuthorRegoRule)
  assert_eq(
    ctx_target,
    Some(
      RulePackTarget(
        workspace_id=ws_str,
        pack_path="kb/guide/rules/checks.yaml",
      ),
    ),
  )
}

///|
test "AgentTurnRetryRequested resubmits Failed or Interrupted turn prompt and enforces session/connection guards" {
  let (m0, _, ws_id) = agent_test_model()
  let ws_str = ws_id.to_string()
  let (m1, _) = step(m0, ActionChosen(OpenAgentSessions))
  let (m2, e_sel) = step(m1, AgentSessionSelected("sess-retry"))
  let gen = match
    e_sel.iter().find_first(e => e is Call(ReadAgentSession(_, _, _))) {
    Some(Call(ReadAgentSession(_, g, _))) => g
    _ => panic()
  }
  let make_turn = (
    turn_id : String,
    prompt : String,
    status : @app.AgentProjectedTurnStatusDto,
  ) => {
    let t : @app.AgentTurnViewDto = {
      turn_id,
      prompt,
      status,
      streamed_text: "",
      reasoning_text: "",
      answer: "",
      structured_output: None,
      tool_activities: [],
      usage: None,
      proposals: [],
      verification: None,
    }
    t
  }
  let detail : @app.AgentSessionDetailDto = {
    summary: {
      session_id: "sess-retry",
      provider_id: "claude",
      status: Failed,
      mutation_policy: ReadOnly,
      action_id: "general",
      workspace_id: ws_str,
      turn_count: 4,
      target_label: None,
      provenance: None,
      active_turn_id: None,
      external_handle: None,
      total_usage: @app.AgentUsageDto::zero(),
      last_committed_sequence: 5L,
    },
    turns: [
      make_turn("t-ok", "Done prompt", Completed),
      make_turn(
        "t-fail",
        "  Explain the failing check  ",
        Failed(reason="Not logged in"),
      ),
      make_turn(
        "t-int",
        "Resume analysis",
        Interrupted(reason="Server restarted"),
      ),
      make_turn("t-blank", "   \n  ", Failed(reason="Empty prompt")),
    ],
    last_committed_sequence: 5L,
    events: [],
  }
  let (m3, _) = step(m2, AgentSessionRead("sess-retry", gen, detail))
  // Draft something unrelated in follow-up textarea; retry must preserve it on success!
  let (m_draft, _) = step(m3, AgentFollowUpPromptTyped("Unrelated draft"))

  // 1. Retrying a Completed turn or blank-prompt Failed turn is ignored.
  let (_, e_completed) = step(
    m_draft,
    AgentTurnRetryRequested(session_id="sess-retry", turn_id="t-ok"),
  )
  assert_true(e_completed.is_empty())
  let (_, e_blank) = step(
    m_draft,
    AgentTurnRetryRequested(session_id="sess-retry", turn_id="t-blank"),
  )
  assert_true(e_blank.is_empty())

  // 2. Retrying a Failed turn dispatches SendAgentTurn with trimmed turn.prompt.
  let (m_submitting, e_retry) = step(
    m_draft,
    AgentTurnRetryRequested(session_id="sess-retry", turn_id="t-fail"),
  )
  let req_id = match e_retry {
    [Call(SendAgentTurn(cid, req))] => {
      assert_eq(req.session_id, "sess-retry")
      assert_eq(req.prompt, "Explain the failing check")
      assert_eq(req.client_request_id, Some(cid))
      cid
    }
    _ => fail("expected SendAgentTurn effect for Failed turn retry")
  }
  assert_true(m_submitting.agents.submit is Submitting(..))

  // 3. While submit_locked, a second retry click is ignored.
  let (_, e_locked) = step(
    m_submitting,
    AgentTurnRetryRequested(session_id="sess-retry", turn_id="t-int"),
  )
  assert_true(e_locked.is_empty())

  // 4. Succeeding clears submit lock and preserves unrelated follow_up_prompt draft.
  let (m_after_ok, _) = step(
    m_submitting,
    AgentTurnSucceeded(req_id, {
      session_id: "sess-retry",
      turn_id: "t-retry-1",
      start_sequence: 6L,
    }),
  )
  assert_eq(m_after_ok.agents.submit, SubmitIdle)
  assert_eq(m_after_ok.agents.follow_up_prompt, "Unrelated draft")

  // 5. Retrying an Interrupted turn also dispatches SendAgentTurn with its prompt.
  let (_, e_int) = step(
    m_after_ok,
    AgentTurnRetryRequested(session_id="sess-retry", turn_id="t-int"),
  )
  assert_true(
    match e_int {
      [Call(SendAgentTurn(_, req))] => req.prompt == "Resume analysis"
      _ => false
    },
  )

  // 6. Disconnected model refuses retry.
  let (m_offline, _) = step(m3, ConnectionChanged(Reconnecting))
  let (_, e_offline) = step(
    m_offline,
    AgentTurnRetryRequested(session_id="sess-retry", turn_id="t-fail"),
  )
  assert_true(e_offline.is_empty())

  // 7. Running session refuses retry.
  let running_detail : @app.AgentSessionDetailDto = {
    ..detail,
    summary: { ..detail.summary, status: Running, },
  }
  let (m_running, _) = step(
    m2,
    AgentSessionRead("sess-retry", gen, running_detail),
  )
  let (_, e_running) = step(
    m_running,
    AgentTurnRetryRequested(session_id="sess-retry", turn_id="t-fail"),
  )
  assert_true(e_running.is_empty())

  // 8. Normal AgentTurnSubmitted -> AgentTurnSucceeded clears follow_up_prompt.
  let (m_submit_fu, e_fu) = step(m_draft, AgentTurnSubmitted("sess-retry"))
  let fu_req_id = match e_fu {
    [Call(SendAgentTurn(cid, req))] => {
      assert_eq(req.prompt, "Unrelated draft")
      cid
    }
    _ => fail("expected SendAgentTurn for follow-up submission")
  }
  let (m_fu_done, _) = step(
    m_submit_fu,
    AgentTurnSucceeded(fu_req_id, {
      session_id: "sess-retry",
      turn_id: "t-fu-1",
      start_sequence: 7L,
    }),
  )
  assert_eq(m_fu_done.agents.follow_up_prompt, "")

  // 9. Retry reconnect reconciliation preserves frozen client_request_id across drop/reconnect,
  //    and a late AgentTurnSucceeded after ReconciledMissing + Discard preserves a new draft.
  let (m_r1, e_r1) = step(
    m_draft,
    AgentTurnRetryRequested(session_id="sess-retry", turn_id="t-fail"),
  )
  let r1_id = match e_r1 {
    [Call(SendAgentTurn(cid, _))] => cid
    _ => fail("expected SendAgentTurn for retry")
  }
  let (m_drop, _) = step(m_r1, ConnectionChanged(Reconnecting))
  assert_true(m_drop.agents.submit is PendingReconciliation(..))
  let (m_reconn, e_reconn) = step(m_drop, ConnectionChanged(Connected))
  assert_true(
    e_reconn
    .iter()
    .any(eff => {
      match eff {
        Call(SendAgentTurn(cid, req)) =>
          cid == r1_id && req.prompt == "Explain the failing check"
        _ => false
      }
    }),
  )
  let (m_missing, _) = step(
    m_reconn,
    AgentTurnFailed(r1_id, Transport("timeout")),
  )
  assert_true(m_missing.agents.submit is ReconciledMissing(..))
  let (m_discarded, _) = step(m_missing, AgentSubmitDiscardRequested)
  let (m_new_draft, _) = step(
    m_discarded,
    AgentFollowUpPromptTyped("Fresh follow-up after discard"),
  )
  let (m_late_ok, _) = step(
    m_new_draft,
    AgentTurnSucceeded(r1_id, {
      session_id: "sess-retry",
      turn_id: "t-late-1",
      start_sequence: 8L,
    }),
  )
  assert_eq(m_late_ok.agents.follow_up_prompt, "Fresh follow-up after discard")
}

///|
test "Agents uses the same draft, fixed follow-up provider and local archive across selection changes" {
  let (base, _, ws) = agent_test_model()
  let (drawer, _) = step(base, ActionChosen(EnlistAgent))
  let provider = {
    ..sample_provider(id="claude", name="Claude Code"),
    models: [{ id: "sonnet", efforts: [Low, High], }],
  }
  let (loaded, _) = step(drawer, AgentProvidersLoaded([provider]))
  let (model, _) = step(loaded, AgentModelChosen("sonnet", false))
  let (high, _) = step(model, AgentEffortChosen(Some(High)))
  let (draft, _) = step(high, AgentComposerPromptTyped("Keep this draft"))
  let (full, effects) = step(draft, ActionChosen(SelectStripItem(Agents)))
  assert_false(full.agents.open)
  assert_eq(full.agents.composer, draft.agents.composer)
  assert_true(
    effects
    .iter()
    .any(e => {
      e is Call(ListAgentSessions(_, req)) &&
      req.workspace_id == Some(ws.to_string())
    }),
  )
  let (custom, _) = step(full, AgentComposerModelTyped("other"))
  assert_eq(custom.agents.composer.effort, None)
  let row = sample_summary(session_id="s1", workspace_id=ws.to_string())
  let (list, _) = step(
    custom,
    AgentSessionsLoaded([row, { ..row, session_id: "s2", }]),
  )
  let (first, _) = step(list, AgentSessionSelected("s1"))
  let (text, _) = step(first, AgentFollowUpPromptTyped("For session one"))
  let (second, _) = step(text, AgentSessionSelected("s2"))
  assert_eq(second.agents.follow_up_prompt, "")
  let (back, _) = step(second, AgentSessionSelected("s1"))
  assert_eq(back.agents.follow_up_prompt, "For session one")
  let (archived, _) = step(back, AgentArchiveChanged("s1", true))
  assert_true(archived.agents.archived(row))
  assert_false(archived.agents.archived({ ..row, status: Running, }))
  assert_true(
    archived.agents.archived({ ..row, session_id: "permanent", status: Closed, }),
  )
  assert_true(step(archived, AgentTurnSubmitted("s1")).1.is_empty())
  let (restored, _) = step(archived, AgentArchiveChanged("s1", false))
  let (selected, _) = step(restored, AgentModelChosen("sonnet", false))
  let (configured, _) = step(selected, AgentEffortChosen(Some(Low)))
  let (sent, calls) = step(configured, AgentTurnSubmitted("s1"))
  guard calls[:] is [Call(SendAgentTurn(_, req))] else {
    fail("expected one follow-up")
  }
  assert_eq(req.model, Some("sonnet"))
  assert_eq(req.effort, Some(Low))
  assert_eq(req.prompt, "For session one")
  assert_eq(sent.agents.composer.prompt, "Keep this draft")
  let (offline, _) = step(sent, ConnectionChanged(Reconnecting))
  let (online, replay) = step(offline, ConnectionChanged(Connected))
  assert_true(replay.contains(calls[0]))
  assert_true(replay.iter().any(e => e is Call(ListAgentSessions(_, _))))
  let (away, _) = step(online, AgentSessionSelected("s2"))
  let (updated, _) = step(
    away,
    AgentTurnSucceeded(req.client_request_id.unwrap(), {
      session_id: "s1",
      turn_id: "turn-2",
      start_sequence: 3L,
    }),
  )
  assert_eq(updated.agents.selected_session_id, Some("s2"))
  assert_eq(updated.agents.follow_up("s1").prompt, "")
}

///|
test "F5: live ProvenanceRecorded, background gap catch-up, and equal-watermark merge keep list and transcript in sync" {
  let (m0, _, ws_id) = agent_test_model()
  let prov_a : @app.AgentSessionProvenanceDto = {
    model_id: Some("claude-sonnet-4-6"),
    context_preparation: FreshContext(proof_ref="host:fresh:s-sync"),
    supervisor: None,
  }
  let prov_b : @app.AgentSessionProvenanceDto = {
    model_id: Some("claude-opus-4-6"),
    context_preparation: InheritedContext(parent_session=Some("s-sync")),
    supervisor: None,
  }
  let row_other = sample_summary(
    session_id="s-other",
    workspace_id=ws_id.to_string(),
    status=Ready,
    last_committed_sequence=10L,
  )
  let row_sync = {
    ..sample_summary(
      session_id="s-sync",
      workspace_id=ws_id.to_string(),
      status=Ready,
      last_committed_sequence=2L,
    ),
    provenance: Some(prov_a),
  }
  let m1 = step(m0, AgentSessionsLoaded([row_other, row_sync])).0

  // 1. Live ProvenanceRecorded on background session updates list row immediately to model B.
  let (m2, fx2) = step(
    m1,
    AgentSessionEventReceived({
      session_id: "s-sync",
      sequence: 3L,
      turn_id: None,
      payload: ProvenanceRecorded(provenance=prov_b),
    }),
  )
  assert_eq(server_calls_of(fx2).length(), 0)
  let updated_row = m2.agents.sessions
    .iter()
    .find_first(s => s.session_id == "s-sync")
    .unwrap()
  assert_eq(updated_row.provenance, Some(prov_b))

  // 2. Background sequence gap (seq 3 -> 5) triggers bounded catch-up read without hijacking view.
  let (m3, fx3) = step(
    m2,
    AgentSessionEventReceived({
      session_id: "s-sync",
      sequence: 5L,
      turn_id: Some("t2"),
      payload: TurnSubmitted(turn_id="t2", prompt="follow-up"),
    }),
  )
  assert_true(
    server_calls_of(fx3).iter().any(c => c is ReadAgentSession("s-sync", _, _)),
  )
  assert_eq(m3.agents.selected_session_id, None)

  // 3. Equal-watermark detail read merges provenance & target_label in place without reordering activity.
  let m_eq0 = step(
      m0,
      AgentSessionsLoaded([
        row_other,
        {
          ..row_sync,
          provenance: Some(prov_a),
          target_label: None,
          last_committed_sequence: 5L,
        },
      ]),
    ).0
  let (m_sel, sel_fx) = step(m_eq0, AgentSessionSelected("s-sync"))
  let gen = match server_calls_of(sel_fx)[0] {
    ReadAgentSession("s-sync", g, _) => g
    _ => panic()
  }
  let auth_detail : @app.AgentSessionDetailDto = {
    summary: {
      ..row_sync,
      target_label: Some("Edit Product: alpha"),
      provenance: Some(prov_b),
      last_committed_sequence: 5L,
    },
    turns: [],
    last_committed_sequence: 5L,
    events: [],
  }
  let (m_eq1, _) = step(m_sel, AgentSessionRead("s-sync", gen, auth_detail))
  // Order stays [s-other, s-sync] (no activity reorder), while BOTH list row and record have model B!
  assert_eq(m_eq1.agents.sessions[0].session_id, "s-other")
  assert_eq(m_eq1.agents.sessions[1].session_id, "s-sync")
  assert_eq(m_eq1.agents.sessions[1].provenance, Some(prov_b))
  assert_eq(m_eq1.agents.sessions[1].target_label, Some("Edit Product: alpha"))
  assert_eq(
    m_eq1.agents.record_of("s-sync").unwrap().summary.provenance,
    Some(prov_b),
  )

  // 4. Strictly older snapshot NEVER overwrites newer model B.
  let m_stale = step(
      m_eq1,
      AgentSessionsLoaded([
        row_other,
        { ..row_sync, provenance: Some(prov_a), last_committed_sequence: 4L, },
      ]),
    ).0
  let kept = m_stale.agents.sessions
    .iter()
    .find_first(s => s.session_id == "s-sync")
    .unwrap()
  assert_eq(kept.provenance, Some(prov_b))

  // 5. List reply arriving ahead of delayed live TurnSubmitted MUST NOT double-count
  // turns (`turn_count` stays 2, not 3), and an older live ProvenanceRecorded MUST NOT
  // regress newer list metadata (P1 #1).
  let row_t1 : @app.AgentSessionSummaryDto = {
    ..row_sync,
    session_id: "s-delayed",
    turn_count: 1,
    provenance: Some(prov_a),
    last_committed_sequence: 3L,
  }
  let detail_t1 : @app.AgentSessionDetailDto = {
    summary: row_t1,
    turns: [
      {
        turn_id: "t1",
        prompt: "first",
        status: Completed,
        streamed_text: "ok",
        reasoning_text: "",
        answer: "ok",
        structured_output: None,
        tool_activities: [],
        usage: None,
        proposals: [],
        verification: None,
      },
    ],
    last_committed_sequence: 3L,
    events: [],
  }
  let md0 = step(m0, AgentSessionsLoaded([row_t1])).0
  let (md1, sel_d_fx) = step(md0, AgentSessionSelected("s-delayed"))
  let gen_d = match server_calls_of(sel_d_fx)[0] {
    ReadAgentSession("s-delayed", g, _) => g
    _ => panic()
  }
  let md2 = step(md1, AgentSessionRead("s-delayed", gen_d, detail_t1)).0
  // Newer list reply arrives at seq 5 (turn 2, model B) BEFORE delayed live events seq 4 & 5.
  let row_t2 : @app.AgentSessionSummaryDto = {
    ..row_t1,
    turn_count: 2,
    provenance: Some(prov_b),
    last_committed_sequence: 5L,
  }
  let md3 = step(md2, AgentSessionsLoaded([row_t2])).0
  assert_eq(
    md3.agents.record_of("s-delayed").unwrap().summary.provenance,
    Some(prov_b),
  )
  // Delayed seq 4 (TurnSubmitted t2) arrives -> turns = 2, turn_count = 2 (NOT 3!).
  let md4 = step(
      md3,
      AgentSessionEventReceived({
        session_id: "s-delayed",
        sequence: 4L,
        turn_id: Some("t2"),
        payload: TurnSubmitted(turn_id="t2", prompt="second"),
      }),
    ).0
  let rec_d4 = md4.agents.record_of("s-delayed").unwrap()
  assert_eq(rec_d4.turns.length(), 2)
  assert_eq(rec_d4.summary.turn_count, 2)
  assert_eq(rec_d4.summary.provenance, Some(prov_b))
  // Delayed seq 5 carrying an older provenance would be at seq 5 (>= watermark 5),
  // whereas an earlier seq 4 ProvenanceRecorded MUST NOT regress model B to model A.
  let md_old_prov = step(
      md3,
      AgentSessionEventReceived({
        session_id: "s-delayed",
        sequence: 4L,
        turn_id: None,
        payload: ProvenanceRecorded(provenance=prov_a),
      }),
    ).0
  assert_eq(
    md_old_prov.agents.record_of("s-delayed").unwrap().summary.provenance,
    Some(prov_b),
  )

  // 6. Both arrival orders for detail vs newer list reply keep list and transcript in sync (P1 #2).
  // Order A: begin_session_read -> newer list arrives (seq 6, model B) -> older matching-gen detail arrives (seq 3, model A).
  let mo0 = step(m0, AgentSessionsLoaded([row_t1])).0
  let (mo1, sel_o_fx) = step(mo0, AgentSessionSelected("s-delayed"))
  let gen_o = match server_calls_of(sel_o_fx)[0] {
    ReadAgentSession("s-delayed", g, _) => g
    _ => panic()
  }
  let row_seq6_b : @app.AgentSessionSummaryDto = {
    ..row_t1,
    turn_count: 2,
    provenance: Some(prov_b),
    target_label: Some("Edit Product: alpha"),
    last_committed_sequence: 6L,
  }
  let mo2 = step(mo1, AgentSessionsLoaded([row_seq6_b])).0
  let mo3 = step(mo2, AgentSessionRead("s-delayed", gen_o, detail_t1)).0
  assert_eq(
    mo3.agents.record_of("s-delayed").unwrap().summary.provenance,
    Some(prov_b),
  )
  assert_eq(
    mo3.agents.record_of("s-delayed").unwrap().summary.target_label,
    Some("Edit Product: alpha"),
  )
  assert_eq(mo3.agents.sessions[0].provenance, Some(prov_b))

  // Order B: begin_session_read -> older list arrives (seq 3, model A) -> newer matching-gen detail arrives (seq 6, model B).
  let mb0 = step(m0, AgentSessionsLoaded([row_t1])).0
  let (mb1, sel_b_fx) = step(mb0, AgentSessionSelected("s-delayed"))
  let gen_b = match server_calls_of(sel_b_fx)[0] {
    ReadAgentSession("s-delayed", g, _) => g
    _ => panic()
  }
  let detail_seq6_b : @app.AgentSessionDetailDto = {
    ..detail_t1,
    summary: row_seq6_b,
    last_committed_sequence: 6L,
  }
  let mb2 = step(mb1, AgentSessionRead("s-delayed", gen_b, detail_seq6_b)).0
  assert_eq(
    mb2.agents.record_of("s-delayed").unwrap().summary.provenance,
    Some(prov_b),
  )
  assert_eq(mb2.agents.sessions[0].provenance, Some(prov_b))

  // 7. Regression: failed background catch-up read still flushes buffered events
  // and keeps the sessions list live for subsequent status, turn-count, and
  // provenance updates without spamming retries.
  let prov_c : @app.AgentSessionProvenanceDto = {
    model_id: Some("gpt-5.4"),
    context_preparation: UnknownContext,
    supervisor: None,
  }
  let bg_row : @app.AgentSessionSummaryDto = {
    ..row_sync,
    session_id: "s-bg-fail",
    status: Ready,
    turn_count: 1,
    provenance: Some(prov_a),
    last_committed_sequence: 3L,
  }
  let m_bg0 = step(m0, AgentSessionsLoaded([bg_row])).0
  // Sequence gap (3 -> 5) updates list and starts one background catch-up read.
  let (m_bg1, fx_bg1) = step(
    m_bg0,
    AgentSessionEventReceived({
      session_id: "s-bg-fail",
      sequence: 5L,
      turn_id: Some("t2"),
      payload: TurnSubmitted(turn_id="t2", prompt="follow-up"),
    }),
  )
  let bg_gen = match server_calls_of(fx_bg1)[0] {
    ReadAgentSession("s-bg-fail", g, _) => g
    _ => panic()
  }
  // Event arriving while catch-up is in flight gets buffered...
  let (m_bg2, fx_bg2) = step(
    m_bg1,
    AgentSessionEventReceived({
      session_id: "s-bg-fail",
      sequence: 6L,
      turn_id: None,
      payload: ProvenanceRecorded(provenance=prov_b),
    }),
  )
  assert_eq(server_calls_of(fx_bg2).length(), 0)
  // ...and flushed to the list when the background catch-up read fails!
  let (m_bg3, _) = step(
    m_bg2,
    AgentSessionReadFailed("s-bg-fail", bg_gen, "transient timeout"),
  )
  let row_after_fail = m_bg3.agents.sessions
    .iter()
    .find_first(s => s.session_id == "s-bg-fail")
    .unwrap()
  assert_eq(row_after_fail.status, Running)
  assert_eq(row_after_fail.turn_count, 2)
  assert_eq(row_after_fail.provenance, Some(prov_b))
  assert_eq(row_after_fail.last_committed_sequence, 6L)

  // Subsequent live events after LoadFailed keep updating status, turn count, and provenance!
  let (m_bg4, fx_bg4) = step(
    m_bg3,
    AgentSessionEventReceived({
      session_id: "s-bg-fail",
      sequence: 7L,
      turn_id: Some("t2"),
      payload: TurnCompleted(
        turn_id="t2",
        answer="done",
        structured_output=None,
        usage=None,
      ),
    }),
  )
  assert_eq(server_calls_of(fx_bg4).length(), 0)
  let (m_bg5, fx_bg5) = step(
    m_bg4,
    AgentSessionEventReceived({
      session_id: "s-bg-fail",
      sequence: 8L,
      turn_id: Some("t3"),
      payload: TurnSubmitted(turn_id="t3", prompt="third"),
    }),
  )
  assert_eq(server_calls_of(fx_bg5).length(), 0)
  let (m_bg6, fx_bg6) = step(
    m_bg5,
    AgentSessionEventReceived({
      session_id: "s-bg-fail",
      sequence: 9L,
      turn_id: None,
      payload: ProvenanceRecorded(provenance=prov_c),
    }),
  )
  assert_eq(server_calls_of(fx_bg6).length(), 0)
  let row_final = m_bg6.agents.sessions
    .iter()
    .find_first(s => s.session_id == "s-bg-fail")
    .unwrap()
  assert_eq(row_final.status, Running)
  assert_eq(row_final.turn_count, 3)
  assert_eq(row_final.provenance, Some(prov_c))
  assert_eq(row_final.last_committed_sequence, 9L)
}
