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
  let html = @agents.drawer(m2, dummy_emit()).render_to_string()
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
