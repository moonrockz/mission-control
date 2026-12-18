// Table-driven view tests for Layer-4 `apps/web/agents` views (`UI-1`):
// - `WorkspaceWrite` verification report with no proposal & no score delta.
// - `ReadOnly` `Eligible` proposal with `ScoreDelta` -> shows `Apply proposal`.
// - Non-eligible admissions (`Applied`, `BlockedByVerification`, `Stale`, `PendingVerification`) -> read-only badges, zero `Apply proposal`.
// - Typed `StaleConflict` notice -> non-fatal notice + rebase button.
// - Composer policy options strictly filtered by `effective_allowed_mutations`.

///|
fn agents_view_model() -> (@state.Model, @app.WorkspaceId) raise {
  let pid = @app.ProjectId("urn:mc:proj:p-00000001")
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let proj : @app.Project = {
    id: pid,
    title: @app.ProjectTitle("Demo"),
    caption: None,
    name: "demo",
    demo: false,
    registration: None,
    parent: Some("/work"),
    path: "/work/demo",
    backend: @app.BackendId::git(),
    folder: Present,
    added: @app.UnixMillis(1L),
    opened: None,
  }
  let ws : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main"),
    path: "/work/demo",
    backend: @app.BackendId::git(),
    position: Unversioned,
    folder: Present,
    opened: None,
  }
  let ws_set = @app.WorkspaceSet([ws], default_id=ws_id)
  let mut m = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in [
      @state.Msg::ConnectionChanged(Connected),
      ProjectsListed([proj]),
      HashChanged(WorkspaceRoute(pid, ws_id)),
      WorkspacesListed(pid, Populated(ws_set)),
    ] {
    m = @state.step(m, msg).0
  }
  (m, ws_id)
}

///|
fn dummy_emit() -> @cmd.Emit[@state.Msg] {
  @cmd.Emit(_ => @cmd.none)
}

///|
test "verification_and_proposal_card renders WorkspaceWrite report without proposal or score delta" {
  let (model, _) = agents_view_model()
  let turn : @app.AgentTurnViewDto = {
    turn_id: "t-direct",
    prompt: "Add SKOS concept",
    status: Completed,
    streamed_text: "Updated local.ttl directly.",
    reasoning_text: "",
    answer: "Updated local.ttl directly.",
    structured_output: None,
    tool_activities: [],
    usage: None,
    proposals: [],
    verification: Some({
      status: Passed,
      checks: [
        {
          id: "rdf-parse",
          domain: Rdf,
          status: Passed,
          message: "Turtle graph parsed cleanly.",
          path: Some(".mission-control/dictionary/local.ttl"),
        },
      ],
      score_delta: None,
    }),
  }
  let html = @agents.verification_and_proposal_card(
    "sess-direct",
    turn,
    model,
    dummy_emit(),
  ).render_to_string()
  assert_true(html.contains("Verification"))
  assert_true(html.contains("Passed"))
  assert_true(html.contains("RDF/SKOS"))
  assert_true(html.contains("Turtle graph parsed cleanly."))
  // Zero Apply proposal button and zero score delta!
  assert_false(html.contains("Apply proposal"))
  assert_false(html.contains("data-score-delta"))
}

///|
test "verification_and_proposal_card gates Apply proposal strictly on Eligible admission" {
  let (model, _) = agents_view_model()
  let cases : Array[(@app.ProposalAdmissionStateDto, Bool, String)] = [
    (Eligible, true, "Eligible to apply"),
    (PendingVerification, false, "Pending verification"),
    (
      BlockedByVerification(reason="EARS check failed"),
      false,
      "Blocked: EARS check failed",
    ),
    (Applying, false, "Applying"),
    (Applied, false, "Applied"),
    (Stale, false, "Stale"),
    (Superseded, false, "Superseded"),
  ]
  for pair in cases {
    let (adm, expect_apply, expected_badge) = pair
    let turn : @app.AgentTurnViewDto = {
      turn_id: "t-1",
      prompt: "Fix spec",
      status: Completed,
      streamed_text: "",
      reasoning_text: "",
      answer: "Proposed update",
      structured_output: None,
      tool_activities: [],
      usage: None,
      proposals: [
        {
          proposal_id: "p-1",
          turn_id: "t-1",
          target_path: "openspec/specs/sample/spec.md",
          base_fingerprint: Some("sha256:base"),
          content_digest: "sha256:next",
          summary: "Update requirement",
          proposed_content: "WHEN x, the system SHALL y.",
          admission: adm,
        },
      ],
      verification: Some({
        status: Passed,
        checks: [],
        score_delta: Some({
          before: "92.5",
          after: "93.75",
          delta: "1.25",
          resolved_findings: 1,
          new_findings: 0,
        }),
      }),
    }
    let html = @agents.verification_and_proposal_card(
      "sess-1",
      turn,
      model,
      dummy_emit(),
    ).render_to_string()
    assert_true(html.contains(expected_badge))
    assert_true(html.contains("92.5"))
    assert_true(html.contains("93.75"))
    assert_eq(html.contains("Apply proposal"), expect_apply)
  }
}

///|
test "composer disables WorkspaceWrite and IsolatedWorktree when provider effective_allowed_mutations is capped to ReadOnly" {
  let (m0, _) = agents_view_model()
  let capped_provider : @app.AgentProviderStatus = {
    id: "claude",
    display_name: "Claude",
    availability: Available(version="2.0.0"),
    declared_capabilities: {
      allowed_mutations: [ReadOnly, WorkspaceWrite, IsolatedWorktree],
      stream_granularity: TokenDeltas,
      can_resume: true,
      structured_output: true,
    },
    effective_allowed_mutations: [ReadOnly],
    is_default: true,
    models: [],
    default_efforts: [],
    is_preferred: true,
  }
  let (m1, _) = @state.step(m0, ActionChosen(EnlistAgent))
  let (m2, _) = @state.step(m1, AgentProvidersLoaded([capped_provider]))
  let html = @agents.drawer(m2, dummy_emit()).render_to_string()
  assert_true(html.contains("data-mutation-policy=\"Read-only\""))
  assert_true(html.contains("data-mutation-policy=\"Workspace write\""))
  assert_true(html.contains("data-mutation-policy=\"Isolated worktree\""))
  assert_true(html.contains("Disabled by effective server policy ceiling"))
  assert_true(html.contains("aria-disabled=\"true\""))
}

///|
test "narrow viewport drawer renders as a modal dialog with aria-modal" {
  let (m0, _) = agents_view_model()
  let (m1, _) = @state.step(m0, WindowResized(Small))
  let (m2, _) = @state.step(m1, ActionChosen(OpenAgentSessions))
  let html = @agents.drawer(m2, dummy_emit()).render_to_string()
  assert_true(html.contains("role=\"dialog\""))
  assert_true(html.contains("aria-modal=\"true\""))
}

///|
test "transcript renders non-fatal StaleConflict notice with rebase button" {
  let (m0, ws_id) = agents_view_model()
  let (m1, _) = @state.step(m0, ActionChosen(OpenAgentSessions))
  let (m2, e_sel) = @state.step(m1, AgentSessionSelected("sess-stale"))
  let gen = match
    e_sel.iter().find_first(e => e is Call(ReadAgentSession(_, _, _))) {
    Some(Call(ReadAgentSession(_, g, _))) => g
    _ => panic()
  }
  let detail : @app.AgentSessionDetailDto = {
    summary: {
      session_id: "sess-stale",
      provider_id: "claude",
      status: Ready,
      mutation_policy: ReadOnly,
      action_id: "author-document",
      workspace_id: ws_id.to_string(),
      turn_count: 1,
      target_label: None,
      provenance: None,
      active_turn_id: None,
      external_handle: None,
      total_usage: @app.AgentUsageDto::zero(),
      last_committed_sequence: 2L,
    },
    turns: [],
    last_committed_sequence: 2L,
    events: [],
  }
  let (m3, _) = @state.step(m2, AgentSessionRead("sess-stale", gen, detail))
  let (m4, _) = @state.step(
    m3,
    AgentProposalApplied(
      StaleConflict(
        target_path="openspec/specs/sample/spec.md",
        expected_fingerprint=Some("sha256:old"),
        current_fingerprint=Some("sha256:disk"),
        reason="File modified externally",
      ),
    ),
  )
  let html = @agents.drawer(m4, dummy_emit()).render_to_string()
  assert_true(html.contains("data-apply-reply=\"stale-conflict\""))
  assert_true(html.contains("Rebase draft on latest file"))
}

///|
test "composer renders grouped RulePackTarget picker with canonical new-file presets and inline path validation" {
  let (m0, ws_id) = agents_view_model()
  let ready_provider : @app.AgentProviderStatus = {
    id: "claude",
    display_name: "Claude",
    availability: Available(version="2.0.0"),
    declared_capabilities: {
      allowed_mutations: [ReadOnly, WorkspaceWrite],
      stream_granularity: TokenDeltas,
      can_resume: true,
      structured_output: true,
    },
    effective_allowed_mutations: [ReadOnly, WorkspaceWrite],
    is_default: true,
    models: [],
    default_efforts: [],
    is_preferred: true,
  }
  let (m1, _) = @state.step(m0, AgentProvidersLoaded([ready_provider]))
  let (m2, _) = @state.step(
    m1,
    ActionChosen(
      NewRulePackWithAgent(
        workspace_id=ws_id.to_string(),
        trigger_id=Some(@state.rules_new_pack_button_id),
      ),
    ),
  )
  let collapsed = @agents.drawer(m2, dummy_emit()).render_to_string()
  assert_true(collapsed.contains("id=\"agent-edit-target\""))
  let (editing, _) = @state.step(m2, AgentEditTarget(true))
  let html = @agents.drawer(editing, dummy_emit()).render_to_string()
  assert_true(html.contains("id=\"mc-agent-rule-target-select\""))
  assert_true(html.contains("Create new rule file"))
  assert_true(html.contains("rules/custom-rules.yaml"))
  assert_true(html.contains("rules/custom-policy.rego"))
  assert_true(html.contains("id=\"mc-agent-rule-target-path\""))
  // Custom path empty -> renders inline prompt and disables Start session.
  let (m3, _) = @state.step(
    m2,
    AgentComposerRuleTargetChoiceSelected(CustomRulePackPath),
  )
  let (m4, _) = @state.step(m3, AgentComposerPromptTyped("Author a rule"))
  let custom_html = @agents.drawer(m4, dummy_emit()).render_to_string()
  assert_true(custom_html.contains("mc-agent-field-error"))
  assert_true(custom_html.contains("Enter a workspace-relative"))
}

///|
test "transcript renders Retry on Failed/Interrupted turns, deduplicates identical error text, and respects enabled gates" {
  let (m0, ws_id) = agents_view_model()
  let (m1, _) = @state.step(m0, ActionChosen(OpenAgentSessions))
  let (m2, e_sel) = @state.step(m1, AgentSessionSelected("sess-err"))
  let gen = match
    e_sel.iter().find_first(e => e is Call(ReadAgentSession(_, _, _))) {
    Some(Call(ReadAgentSession(_, g, _))) => g
    _ => panic()
  }
  let err_msg = "Not logged in · Please run /login"
  let detail : @app.AgentSessionDetailDto = {
    summary: {
      session_id: "sess-err",
      provider_id: "claude",
      status: Failed,
      mutation_policy: ReadOnly,
      action_id: "general",
      workspace_id: ws_id.to_string(),
      turn_count: 5,
      target_label: None,
      provenance: None,
      active_turn_id: None,
      external_handle: None,
      total_usage: @app.AgentUsageDto::zero(),
      last_committed_sequence: 5L,
    },
    turns: [
      {
        turn_id: "t-done",
        prompt: "Initial check",
        status: Completed,
        streamed_text: "",
        reasoning_text: "",
        answer: "---\n\n### Results\n\n**All checks passed.**\n\n```js\nlet n = 1\n```\n\n| A | B |\n| --- | --- |\n| 1 | 2 |\n\n```mermaid\ngraph TD\nA-->B\n```",
        structured_output: None,
        tool_activities: [],
        usage: None,
        proposals: [],
        verification: None,
      },
      {
        turn_id: "t-dup",
        prompt: "Audit docs",
        status: Failed(reason=err_msg),
        streamed_text: "",
        reasoning_text: "",
        answer: "  \{err_msg}\n",
        structured_output: None,
        tool_activities: [],
        usage: None,
        proposals: [],
        verification: None,
      },
      {
        turn_id: "t-partial",
        prompt: "Draft rule",
        status: Failed(reason="Process exited with status 1"),
        streamed_text: "",
        reasoning_text: "",
        answer: "Partial output before crash",
        structured_output: None,
        tool_activities: [],
        usage: None,
        proposals: [],
        verification: None,
      },
      {
        turn_id: "t-int",
        prompt: "Check bundle",
        status: Interrupted(reason="Server restarted"),
        streamed_text: "Server restarted",
        reasoning_text: "",
        answer: "",
        structured_output: None,
        tool_activities: [],
        usage: None,
        proposals: [],
        verification: None,
      },
      {
        turn_id: "t-blank",
        prompt: "   ",
        status: Failed(reason="Blank prompt error"),
        streamed_text: "",
        reasoning_text: "",
        answer: "",
        structured_output: None,
        tool_activities: [],
        usage: None,
        proposals: [],
        verification: None,
      },
    ],
    last_committed_sequence: 4L,
    events: [],
  }
  fn count_occurrences(haystack : String, needle : String) -> Int32 {
    let mut count = 0
    let mut rest = haystack[:]
    while rest.find(needle) is Some(idx) {
      count += 1
      rest = rest[idx + needle.length():]
    }
    count
  }
  fn retry_button_tag(rendered : String, turn_id : String) -> String {
    let marker = "data-agent-retry-turn=\"\{turn_id}\""
    guard rendered.find(marker) is Some(pos) else { return "" }
    // Walk back to the opening '<' of the <button ...> tag and forward to '>'.
    let before = rendered[:pos]
    let mut open = 0
    let mut scan = before
    while scan.find("<button") is Some(idx) {
      open += idx
      scan = scan[idx + 1:]
      open += 1
    }
    let start = if open > 0 { open - 1 } else { 0 }
    let after = rendered[pos:]
    let end = match after.find(">") {
      Some(rel) => pos + rel + 1
      None => rendered.length()
    }
    rendered[start:end].to_owned()
  }
  let (m3, _) = @state.step(m2, AgentSessionRead("sess-err", gen, detail))
  let html = @agents.drawer(m3, dummy_emit()).render_to_string()
  for
    rendered in [
      html,
      @agents.workspace_view(m3, dummy_emit()).render_to_string(),
    ] {
    for
      marker in [
        "mc-md-hr", "mc-md-h", "mc-code-viewer", "mc-md-table", "mc-diagram-card",
        "Shift+Enter",
      ] {
      assert_true(rendered.contains(marker), msg=marker)
    }
  }
  // Completed turn has its answer and NO Retry button.
  assert_true(html.contains("data-turn-answer=\"t-done\""))
  assert_false(html.contains("data-agent-retry-turn=\"t-done\""))
  // Failed turn with identical answer & reason suppresses duplicate answer div and renders text ONCE.
  assert_false(html.contains("data-turn-answer=\"t-dup\""))
  assert_eq(count_occurrences(html, err_msg), 1)
  assert_true(html.contains("data-agent-retry-turn=\"t-dup\""))
  // Failed turn with distinct partial answer renders BOTH answer and error alert + Retry.
  assert_true(html.contains("data-turn-answer=\"t-partial\""))
  assert_true(html.contains("Partial output before crash"))
  assert_true(html.contains("Process exited with status 1"))
  assert_true(html.contains("data-agent-retry-turn=\"t-partial\""))
  // Interrupted turn with identical streamed_text & reason suppresses duplicate answer div and renders text ONCE.
  assert_false(html.contains("data-turn-answer=\"t-int\""))
  assert_eq(count_occurrences(html, "Server restarted"), 1)
  assert_true(html.contains("data-agent-retry-turn=\"t-int\""))
  // Connected + Failed session + SubmitIdle -> non-blank Retry buttons are enabled; blank prompt is disabled.
  let dup_btn = retry_button_tag(html, "t-dup")
  assert_false(dup_btn.is_empty())
  assert_false(dup_btn.contains("aria-disabled=\"true\""))
  assert_false(
    retry_button_tag(html, "t-int").contains("aria-disabled=\"true\""),
  )
  assert_true(
    retry_button_tag(html, "t-blank").contains("aria-disabled=\"true\""),
  )

  // While submitting (submit_locked), Retry buttons are disabled.
  let (m_submitting, _) = @state.step(
    m3,
    AgentTurnRetryRequested(session_id="sess-err", turn_id="t-dup"),
  )
  let locked_html = @agents.drawer(m_submitting, dummy_emit()).render_to_string()
  assert_true(
    retry_button_tag(locked_html, "t-dup").contains("aria-disabled=\"true\""),
  )

  // While disconnected/reconnecting, Retry buttons are disabled.
  let (m_offline, _) = @state.step(m3, ConnectionChanged(Reconnecting))
  let offline_html = @agents.drawer(m_offline, dummy_emit()).render_to_string()
  assert_true(
    retry_button_tag(offline_html, "t-dup").contains("aria-disabled=\"true\""),
  )

  // While session is Running, Retry buttons are disabled.
  let running_detail : @app.AgentSessionDetailDto = {
    ..detail,
    summary: { ..detail.summary, status: Running, },
    turns: detail.turns.map(turn => {
      if turn.turn_id == "t-done" {
        {
          ..turn,
          status: Active,
          answer: "",
          streamed_text: "```mermaid\ngraph TD\nA--",
        }
      } else {
        turn
      }
    }),
  }
  let (m_running, _) = @state.step(
    m2,
    AgentSessionRead("sess-err", gen, running_detail),
  )
  let running_html = @agents.drawer(m_running, dummy_emit()).render_to_string()
  assert_true(running_html.contains("mc-agent-stream"))
  assert_true(running_html.contains("```mermaid"))
  assert_false(running_html.contains("mc-diagram-"))
  assert_true(
    retry_button_tag(running_html, "t-dup").contains("aria-disabled=\"true\""),
  )

  // Cancelling mid-stream keeps incomplete fences in plain text, same as Active.
  let cancelling_detail : @app.AgentSessionDetailDto = {
    ..detail,
    summary: { ..detail.summary, status: Cancelling, },
    turns: detail.turns.map(turn => {
      if turn.turn_id == "t-done" {
        {
          ..turn,
          status: Cancelling,
          answer: "",
          streamed_text: "```mermaid\ngraph TD\nA--",
        }
      } else {
        turn
      }
    }),
  }
  let (m_cancelling, _) = @state.step(
    m2,
    AgentSessionRead("sess-err", gen, cancelling_detail),
  )
  let cancelling_html = @agents.drawer(m_cancelling, dummy_emit()).render_to_string()
  assert_true(cancelling_html.contains("mc-agent-stream"))
  assert_true(cancelling_html.contains("```mermaid"))
  assert_false(cancelling_html.contains("mc-diagram-"))

  // A closed session remains readable but cannot be restored or resumed.
  let (closed, _) = @state.step(
    m2,
    AgentSessionRead("sess-err", gen, {
      ..detail,
      summary: { ..detail.summary, status: Closed, },
    }),
  )
  let closed_html = @agents.drawer(closed, dummy_emit()).render_to_string()
  assert_true(closed_html.contains("data-turn-answer=\"t-done\""))
  assert_false(closed_html.contains("Restore session"))
  assert_false(closed_html.contains("Follow-up prompt"))
  assert_false(closed_html.contains("data-agent-retry-turn"))
  assert_true(
    @state.step(closed, AgentArchiveChanged("sess-err", false)).1.is_empty(),
  )
}

///|
test "assist-form session transcript shows Assist form label and Cancel while running, and omits follow-up, Retry, and Apply" {
  let (m0, ws_id) = agents_view_model()
  let (m1, _) = @state.step(m0, ActionChosen(ToggleAgentDrawer))
  let summary_running : @app.AgentSessionSummaryDto = {
    session_id: "sess-fa-view",
    provider_id: "claude",
    workspace_id: ws_id.to_string(),
    action_id: "assist-form",
    mutation_policy: ReadOnly,
    status: Running,
    turn_count: 1,
    active_turn_id: Some("turn-1"),
    external_handle: None,
    total_usage: {
      input_tokens: 0L,
      cached_input_tokens: 0L,
      output_tokens: 0L,
      cost_usd: None,
      note: None,
    },
    last_committed_sequence: 2L,
    target_label: Some("Assist form"),
    provenance: None,
  }
  let (m2, fx) = @state.step(m1, AgentSessionSelected("sess-fa-view"))
  let mut gen = 1
  for eff in fx {
    if eff is Call(ReadAgentSession("sess-fa-view", g, _)) {
      gen = g
    }
  }
  let running_detail : @app.AgentSessionDetailDto = {
    summary: summary_running,
    turns: [
      {
        turn_id: "turn-1",
        prompt: "Fill missing product fields",
        status: Active,
        streamed_text: "",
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
  let (m3, _) = @state.step(
    m2,
    AgentSessionRead("sess-fa-view", gen, running_detail),
  )
  let running_html = @agents.drawer(m3, dummy_emit()).render_to_string()
  assert_true(running_html.contains("Assist form"))
  assert_true(running_html.contains("data-agent-cancel=\"sess-fa-view\""))
  assert_true(running_html.contains("data-assist-history-only=\"true\""))
  assert_false(running_html.contains("mc-agent-followup"))
  assert_false(running_html.contains("data-agent-apply-proposal"))

  // Completed assist-form session still omits follow-up composer, Retry, and Apply!
  let completed_detail : @app.AgentSessionDetailDto = {
    summary: { ..summary_running, status: Ready, active_turn_id: None, },
    turns: [
      {
        ..running_detail.turns[0],
        status: Completed,
        answer: "2 verified suggestion(s) ready.",
      },
    ],
    last_committed_sequence: 3L,
    events: [],
  }
  let (m4, _) = @state.step(
    m2,
    AgentSessionRead("sess-fa-view", gen, completed_detail),
  )
  let done_html = @agents.drawer(m4, dummy_emit()).render_to_string()
  assert_true(done_html.contains("Assist form"))
  assert_true(done_html.contains("data-assist-history-only=\"true\""))
  assert_false(done_html.contains("mc-agent-followup"))
  assert_false(done_html.contains("data-agent-retry-turn"))
  assert_false(done_html.contains("data-agent-apply-proposal"))
}

///|
test "F10: Sessions list and transcript header render latest provenance badges without raw proof_ref and support model search" {
  let (m0, ws_id) = agents_view_model()
  let m0 = @state.step(m0, ActionChosen(ToggleAgentDrawer)).0
  let prov_fresh : @app.AgentSessionProvenanceDto = {
    model_id: Some("claude-sonnet-4-6"),
    context_preparation: FreshContext(proof_ref="host:fresh:SECRET_PROOF_REF"),
    supervisor: None,
  }
  let s_with_prov : @app.AgentSessionSummaryDto = {
    session_id: "sess-prov-1",
    provider_id: "claude",
    status: Ready,
    mutation_policy: ReadOnly,
    action_id: "assist-form",
    workspace_id: ws_id.to_string(),
    turn_count: 1,
    target_label: Some("New Product"),
    provenance: Some(prov_fresh),
    active_turn_id: None,
    external_handle: None,
    total_usage: @app.AgentUsageDto::zero(),
    last_committed_sequence: 3L,
  }
  let s_without_prov : @app.AgentSessionSummaryDto = {
    ..s_with_prov,
    session_id: "sess-no-prov",
    target_label: Some("Edit Product: alpha"),
    provenance: None,
  }
  let m1 = @state.step(m0, AgentSessionsLoaded([s_with_prov, s_without_prov])).0
  let list_html = @agents.session_list_view(m1, dummy_emit(), leave=_ => {
    @cmd.none
  }).render_to_string()
  assert_true(list_html.contains("New Product"))
  assert_true(list_html.contains("Edit Product: alpha"))
  assert_true(list_html.contains("data-provenance-model=\"claude-sonnet-4-6\""))
  assert_true(list_html.contains("Sonnet 4.6"))
  assert_true(list_html.contains("data-provenance-context=\"fresh\""))
  assert_true(list_html.contains("Fresh context"))
  assert_false(list_html.contains("SECRET_PROOF_REF"))

  // Search matches by friendly model label ("Sonnet 4.6") and excludes sess-no-prov.
  let m_search = @state.step(m1, AgentSearchTyped("Sonnet 4.6")).0
  let search_html = @agents.session_list_view(m_search, dummy_emit(), leave=_ => {
    @cmd.none
  }).render_to_string()
  assert_true(search_html.contains("sess-prov-1"))
  assert_false(search_html.contains("sess-no-prov"))

  // Transcript header also renders model + Fresh context badge without raw proof_ref.
  let (m2, fx) = @state.step(m1, AgentSessionSelected("sess-prov-1"))
  let mut gen = 1
  for eff in fx {
    if eff is Call(ReadAgentSession("sess-prov-1", g, _)) {
      gen = g
    }
  }
  let m3 = @state.step(
      m2,
      AgentSessionRead("sess-prov-1", gen, {
        summary: s_with_prov,
        turns: [],
        last_committed_sequence: 3L,
        events: [],
      }),
    ).0
  let tr_html = @agents.drawer(m3, dummy_emit()).render_to_string()
  assert_true(tr_html.contains("data-provenance-model=\"claude-sonnet-4-6\""))
  assert_true(tr_html.contains("Sonnet 4.6"))
  assert_true(tr_html.contains("data-provenance-context=\"fresh\""))
  assert_true(tr_html.contains("Fresh context"))
  assert_false(tr_html.contains("SECRET_PROOF_REF"))
}

///|
test "repair-records drawer shows suggestion gate while damaged and unlocks Add once repaired" {
  let (m0, ws_id) = agents_view_model()
  let pid = try! @app.ProjectId("urn:mc:proj:demo-12345678")
  let suggestion : @app.RepairLedgerSuggestion = AddLink(
    from_ref=WorkItem(
      project=pid,
      work_item_id=try! @app.WireWorkItemKey("bead-153"),
    ),
    to_ref=Milestone(
      project=pid,
      milestone_id=try! @app.WireMilestoneId("traceable-intake"),
    ),
    relation=ContributesTo,
    from_label="Issue 153",
    to_label="Traceable intake",
    damaged_record="Links, record 12",
    reason="Surrounding records target traceable-intake.",
  )
  let output : @app.RepairRecordsSuggestions = {
    project: pid,
    ledger_damaged: true,
    agent_name: "Claude Code",
    suggestions: [suggestion],
    removed: 2,
    unreadable: false,
  }
  let summary : @app.AgentSessionSummaryDto = {
    session_id: "sess-repair-1",
    provider_id: "claude",
    status: Ready,
    mutation_policy: ReadOnly,
    action_id: "repair-records",
    workspace_id: ws_id.to_string(),
    turn_count: 1,
    target_label: Some("Damaged private records of Northwind"),
    provenance: None,
    active_turn_id: None,
    external_handle: None,
    total_usage: @app.AgentUsageDto::zero(),
    last_committed_sequence: 3L,
  }
  let turn : @app.AgentTurnViewDto = {
    turn_id: "turn-1",
    prompt: "Find what record 12 said",
    status: Completed,
    streamed_text: "",
    reasoning_text: "",
    tool_activities: [],
    answer: "Record 12 looks like a link from issue 153 to traceable-intake.",
    structured_output: Some(output.to_json()),
    proposals: [],
    verification: None,
    usage: None,
  }
  let (m1, _) = @state.step(m0, ActionChosen(ToggleAgentDrawer))
  let (m2, _) = @state.step(m1, AgentSessionsLoaded([summary]))
  let (m3, fx) = @state.step(m2, AgentSessionSelected("sess-repair-1"))
  let mut gen = 1
  for eff in fx {
    if eff is Call(ReadAgentSession("sess-repair-1", g, _)) {
      gen = g
    }
  }
  let (m4, _) = @state.step(
    m3,
    AgentSessionRead("sess-repair-1", gen, {
      summary,
      turns: [turn],
      last_committed_sequence: 3L,
      events: [],
    }),
  )
  let damaged_html = @agents.drawer(m4, dummy_emit()).render_to_string()
  assert_true(
    damaged_html.contains("Confirm the repair first before adding this record."),
  )
  assert_true(damaged_html.contains("Links, record 12"))
  assert_true(damaged_html.contains("2 suggestions were removed"))
  assert_true(damaged_html.contains("disabled"))

  // Once a clean check arrives, the warning disappears and Add becomes enabled.
  let clean_check : @app.WireLedgerCheck = {
    project: pid,
    records: 2,
    findings: [],
    copies: [],
    repairs: [],
    fault: None,
    last_auto_repair: None,
  }
  let (m5, _) = @state.step(m4, LedgerCheckChanged(clean_check))
  let repaired_html = @agents.drawer(m5, dummy_emit()).render_to_string()
  assert_false(
    repaired_html.contains(
      "Confirm the repair first before adding this record.",
    ),
  )
  assert_true(repaired_html.contains("Add: Link Issue 153"))
}
