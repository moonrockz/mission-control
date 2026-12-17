// Property-based laws for AI Agent Sessions web reducer (`UI-1`, `UI-2`):
// 1. Watermarked snapshot + buffered live event permutation invariance.
// 2. Late `(turn_id, proposal_id)` verification/apply routing isolation.
// 3. Full-workspace multi-scope `read_rule_plan` cache invalidation.

///|
#derive(Debug)
priv struct WatermarkCase {
  snapshot_seq : Int64
  seed : Int32
  dup_count : Int32
  include_stale_reply : Bool
  post_sync_count : Int32
  switch_session_before_reply : Bool
}

///|
impl @quickcheck.Arbitrary for WatermarkCase with fn arbitrary(size, state) {
  let (a, b, c, d) : (UInt32, UInt32, UInt32, Bool) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  let (e, f) : (UInt32, Bool) = @quickcheck.Arbitrary::arbitrary(size, state)
  {
    snapshot_seq: (a % 5U + 1U).to_int64(),
    seed: b.reinterpret_as_int(),
    dup_count: (c % 3U).reinterpret_as_int(),
    include_stale_reply: d,
    post_sync_count: (e % 3U).reinterpret_as_int(),
    switch_session_before_reply: f,
  }
}

///|
impl @shrink.Shrink for WatermarkCase with fn shrink(self) {
  let out : Array[WatermarkCase] = []
  if self.snapshot_seq > 1L {
    out.push({ ..self, snapshot_seq: self.snapshot_seq - 1L, })
  }
  if self.dup_count > 0 {
    out.push({ ..self, dup_count: self.dup_count - 1, })
  }
  if self.post_sync_count > 0 {
    out.push({ ..self, post_sync_count: self.post_sync_count - 1, })
  }
  if self.include_stale_reply {
    out.push({ ..self, include_stale_reply: false, })
  }
  if self.switch_session_before_reply {
    out.push({ ..self, switch_session_before_reply: false, })
  }
  out.iter()
}

///|
fn law_summary(
  session_id : String,
  last_seq : Int64,
) -> @app.AgentSessionSummaryDto {
  {
    session_id,
    provider_id: "claude",
    status: Running,
    mutation_policy: ReadOnly,
    action_id: "author-document",
    workspace_id: "urn:mc:ws:law-00000001",
    turn_count: 1,
    target_label: None,
    provenance: None,
    active_turn_id: Some("turn-1"),
    external_handle: None,
    total_usage: @app.AgentUsageDto::zero(),
    last_committed_sequence: last_seq,
  }
}

///|
test "law: watermark reconciliation yields exact-once in-order text across buffered permutations and stale replies" {
  let chunks : ReadOnlyArray[String] = ["A", "B", "C", "D", "E", "F", "G", "H"]
  @expect.for_all(
    (c : WatermarkCase) => {
      let snap_n = c.snapshot_seq.to_int()
      let snap_buf = StringBuilder()
      for i in 0..<snap_n {
        snap_buf.write_string(chunks[i])
      }
      let expected_buf = StringBuilder()
      for ch in chunks {
        expected_buf.write_string(ch)
      }
      let detail : @app.AgentSessionDetailDto = {
        summary: law_summary("sess-law", c.snapshot_seq),
        turns: [
          {
            turn_id: "turn-1",
            prompt: "Run",
            status: Active,
            streamed_text: snap_buf.to_string(),
            reasoning_text: "",
            answer: "",
            structured_output: None,
            tool_activities: [],
            usage: None,
            proposals: [],
            verification: None,
          },
        ],
        last_committed_sequence: c.snapshot_seq,
        events: [],
      }
      let events : Array[@app.AgentSessionEvent] = []
      for i in 0..<chunks.length() {
        let ev : @app.AgentSessionEvent = {
          session_id: "sess-law",
          sequence: (i + 1).to_int64(),
          turn_id: Some("turn-1"),
          payload: TextDelta(turn_id="turn-1", text=chunks[i]),
        }
        events.push(ev)
        if i < c.dup_count {
          events.push(ev)
        }
      }
      let mut rng = c.seed.abs() + 17
      for i = events.length() - 1; i > 0; i = i - 1 {
        rng = (rng * 1103515245 + 12345) & 0x7fffffff
        let j = rng % (i + 1)
        let tmp = events[i]
        events[i] = events[j]
        events[j] = tmp
      }
      let (st0, gen) = @state.AgentsState::initial().begin_session_read(
        "sess-law",
      )
      let mut st = st0
      for ev in events {
        let (next_st, _) = st.receive_live_event(ev)
        st = next_st
      }
      if c.switch_session_before_reply {
        let (switched, _) = st.begin_session_read("sess-other")
        st = switched
      }
      if c.include_stale_reply {
        let stale_detail : @app.AgentSessionDetailDto = {
          ..detail,
          turns: [{ ..detail.turns[0], streamed_text: "STALE_CORRUPTION", }],
        }
        st = st.receive_session_detail("sess-law", gen + 1, stale_detail).0
      }
      let (reconciled, catchup) = st.receive_session_detail(
        "sess-law", gen, detail,
      )
      st = reconciled
      let mut post_seq = chunks.length().to_int64() + 1L
      for p in 0..<c.post_sync_count {
        let suffix = "P\{p}"
        expected_buf.write_string(suffix)
        let (next_st, _) = st.receive_live_event({
          session_id: "sess-law",
          sequence: post_seq,
          turn_id: Some("turn-1"),
          payload: TextDelta(turn_id="turn-1", text=suffix),
        })
        st = next_st
        post_seq += 1L
      }
      let rec = st.record_of("sess-law").unwrap()
      let view_ok = if c.switch_session_before_reply {
        st.selected_session_id == Some("sess-other")
      } else {
        st.selected_session_id == Some("sess-law")
      }
      @expect.expect(
        catchup is None &&
        view_ok &&
        rec.turns[0].streamed_text == expected_buf.to_string(),
      ).to_be_true()
    },
    count=120,
    max_size=20,
    max_shrinks=10,
    seed=2026120801UL,
  )
}

///|
test "law: changing agents removes incompatible model, effort and policy without losing text" {
  @expect.for_all((input : (UInt32, Bool)) => {
    let (n, use_custom) = input
    let (a, _) = @state.step(
      @state.Model(
        surface=Browser,
        instance=@app.InstanceName::of_channel(Stable),
        primary_sidebar=Shown,
        window=Wide,
      ),
      AgentComposerPromptTyped("draft-\{n}"),
    )
    let (b, _) = @state.step(a, AgentComposerProviderSelected("claude"))
    let (c, _) = @state.step(b, AgentModelChosen("model-\{n}", use_custom))
    let (d, _) = @state.step(c, AgentComposerProviderSelected("codex"))
    @expect.expect(d.agents.composer.model).to_equal("")
    @expect.expect(d.agents.composer.custom_model).to_be_false()
    @expect.expect(d.agents.composer.prompt).to_equal(a.agents.composer.prompt)
    @expect.expect(d.agents.composer.mutation_policy).to_equal(ReadOnly)
  })
}

///|
#derive(Debug)
priv struct LateVerifyCase {
  extra_turns : Int32
  eligible : Bool
}

///|
impl @quickcheck.Arbitrary for LateVerifyCase with fn arbitrary(size, state) {
  let (a, b) : (UInt32, Bool) = @quickcheck.Arbitrary::arbitrary(size, state)
  { extra_turns: (a % 4U + 1U).reinterpret_as_int(), eligible: b, }
}

///|
impl @shrink.Shrink for LateVerifyCase with fn shrink(self) {
  let out : Array[LateVerifyCase] = []
  if self.extra_turns > 1 {
    out.push({ ..self, extra_turns: self.extra_turns - 1, })
  }
  if self.eligible {
    out.push({ ..self, eligible: false, })
  }
  out.iter()
}

///|
test "law: late VerificationAttached always binds strictly to owning turn A after newer turns start" {
  @expect.for_all(
    (c : LateVerifyCase) => {
      let detail : @app.AgentSessionDetailDto = {
        summary: law_summary("sess-late", 2L),
        turns: [
          {
            turn_id: "turn-A",
            prompt: "A",
            status: Completed,
            streamed_text: "Ans A",
            reasoning_text: "",
            answer: "Ans A",
            structured_output: None,
            tool_activities: [],
            usage: None,
            proposals: [
              {
                proposal_id: "prop-A",
                turn_id: "turn-A",
                target_path: "spec.md",
                base_fingerprint: Some("sha256:a"),
                content_digest: "sha256:b",
                summary: "Fix",
                proposed_content: "updated",
                admission: PendingVerification,
              },
            ],
            verification: None,
          },
        ],
        last_committed_sequence: 2L,
        events: [],
      }
      let (st0, gen) = @state.AgentsState::initial().begin_session_read(
        "sess-late",
      )
      let mut st = st0.receive_session_detail("sess-late", gen, detail).0
      let mut seq = 3L
      for i in 0..<c.extra_turns {
        let (next_st, _) = st.receive_live_event({
          session_id: "sess-late",
          sequence: seq,
          turn_id: Some("turn-B-\{i}"),
          payload: TurnSubmitted(turn_id="turn-B-\{i}", prompt="Next \{i}"),
        })
        st = next_st
        seq += 1L
      }
      let report : @app.AgentVerificationReportDto = {
        status: if c.eligible {
          Passed
        } else {
          Failed
        },
        checks: [],
        score_delta: None,
      }
      let adm : @app.ProposalAdmissionStateDto = if c.eligible {
        Eligible
      } else {
        BlockedByVerification(reason="failed check")
      }
      let (st_final, _) = st.receive_live_event({
        session_id: "sess-late",
        sequence: seq,
        turn_id: Some("turn-A"),
        payload: VerificationAttached(
          turn_id="turn-A",
          proposal_id=Some("prop-A"),
          report~,
          admission=Some(adm),
        ),
      })
      let rec = st_final.record_of("sess-late").unwrap()
      let turn_a_ok = rec.turns[0].verification == Some(report) &&
        rec.turns[0].proposals[0].admission == adm
      let mut others_untouched = true
      for i in 1..<rec.turns.length() {
        if rec.turns[i].verification is Some(_) {
          others_untouched = false
        }
      }
      @expect.expect(turn_a_ok && others_untouched).to_be_true()
    },
    count=80,
    max_size=10,
    max_shrinks=10,
    seed=2026120802UL,
  )
}

///|
test "law: ApplyAgentProposalReply::Applied invalidates every cached Rules scope for target workspace" {
  let pid = @app.ProjectId("urn:mc:proj:law-00000001") catch { _ => panic() }
  let ws_a = @app.WorkspaceId("urn:mc:ws:alpha-00000001") catch { _ => panic() }
  let b1 = @app.SourceId("urn:mc:src:bundle-1") catch { _ => panic() }
  let b2 = @app.SourceId("urn:mc:src:bundle-2") catch { _ => panic() }
  let proj : @app.Project = {
    id: pid,
    title: @app.ProjectTitle("Alpha") catch {
      _ => panic()
    },
    caption: None,
    name: "alpha",
    demo: false,
    registration: None,
    parent: Some("/work"),
    path: "/work/alpha",
    backend: @app.BackendId::git(),
    folder: Present,
    added: @app.UnixMillis(1L),
    opened: None,
  }
  let ws : @app.Workspace = {
    id: ws_a,
    name: @app.WorkspaceName("main") catch {
      _ => panic()
    },
    path: "/work/alpha",
    backend: @app.BackendId::git(),
    position: Unversioned,
    folder: Present,
    opened: None,
  }
  let ws_set = @app.WorkspaceSet([ws], default_id=ws_a) catch { _ => panic() }
  let plan_root : @app.WorkspaceRulePlan = {
    scope: PolicyRoot,
    bundles: [],
    policies: [],
    rules: [],
    gates: { digest: "", gates: [], },
    problems: [],
    completeness: Complete,
  }
  let plan_b1 : @app.WorkspaceRulePlan = {
    ..plan_root,
    scope: Bundle(source=b1),
  }
  let plan_b2 : @app.WorkspaceRulePlan = {
    ..plan_root,
    scope: Bundle(source=b2),
  }
  let m0 = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let (m1, _) = @state.step(m0, ConnectionChanged(Connected))
  let (m2, _) = @state.step(m1, ProjectsListed([proj]))
  let (m3, _) = @state.step(m2, HashChanged(WorkspaceRoute(pid, ws_a)))
  let (m4, _) = @state.step(m3, WorkspacesListed(pid, Populated(ws_set)))
  let (m5, e_root) = @state.step(m4, ActionChosen(SetKnowledgeView(Rules)))
  let gen_root = match
    e_root.iter().find_first(e => e is Call(ReadRulePlan(_, PolicyRoot, _))) {
    Some(Call(ReadRulePlan(_, PolicyRoot, g))) => g
    _ => panic()
  }
  let (m6, _) = @state.step(
    m5,
    RulePlanRead(ws_a, PolicyRoot, gen_root, Plan(plan_root)),
  )
  let (m7, e_b1) = @state.step(m6, RulesScopeChosen(Bundle(source=b1)))
  let gen_b1 = match
    e_b1.iter().find_first(e => e is Call(ReadRulePlan(_, Bundle(..), _))) {
    Some(Call(ReadRulePlan(_, Bundle(..), g))) => g
    _ => panic()
  }
  let (m8, _) = @state.step(
    m7,
    RulePlanRead(ws_a, Bundle(source=b1), gen_b1, Plan(plan_b1)),
  )
  let (m9, e_b2) = @state.step(m8, RulesScopeChosen(Bundle(source=b2)))
  let gen_b2 = match
    e_b2.iter().find_first(e => e is Call(ReadRulePlan(_, Bundle(..), _))) {
    Some(Call(ReadRulePlan(_, Bundle(..), g))) => g
    _ => panic()
  }
  let (m10, _) = @state.step(
    m9,
    RulePlanRead(ws_a, Bundle(source=b2), gen_b2, Plan(plan_b2)),
  )
  assert_true(m10.rule_plan_load(ws_a, PolicyRoot) is Some(RulePlanReady(_)))
  assert_true(
    m10.rule_plan_load(ws_a, Bundle(source=b1)) is Some(RulePlanReady(_)),
  )
  assert_true(
    m10.rule_plan_load(ws_a, Bundle(source=b2)) is Some(RulePlanReady(_)),
  )
  // ApplyAgentProposalReply::Applied invalidates EVERY scope and immediately re-fetches active Bundle(b2).
  let (m_after, e_after) = @state.step(
    m10,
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
  assert_eq(m_after.rule_plan_load(ws_a, PolicyRoot), None)
  assert_eq(m_after.rule_plan_load(ws_a, Bundle(source=b1)), None)
  assert_true(
    e_after
    .iter()
    .any(e => {
      match e {
        Call(ReadRulePlan(_, Bundle(source=s), g)) => s == b2 && g > gen_b2
        _ => false
      }
    }),
  )
  // Stale delayed reply from gen_root is discarded!
  let (m_stale, _) = @state.step(
    m_after,
    RulePlanRead(ws_a, PolicyRoot, gen_root, Plan(plan_root)),
  )
  assert_eq(m_stale.rule_plan_load(ws_a, PolicyRoot), None)
}

///|
test "law: RulePackTargetPath parsing is idempotent on valid relative rule paths and never accepts unsafe paths" {
  let dirs = ["rules", "kb/billing/rules", "policies/team", "a/b"]
  let stems = ["checks", "my-pack", "scala_style", "v1.rules", "policy-🚀"]
  let exts = [".yaml", ".yml", ".rego", ".YAML", ".REGO"]
  @expect.for_all(
    (tuple : (UInt32, UInt32, UInt32, Bool)) => {
      let (d_raw, s_raw, e_raw, dot_prefix) = tuple
      let dir = dirs[(d_raw % dirs.length().reinterpret_as_uint()).reinterpret_as_int()]
      let stem = stems[(s_raw % stems.length().reinterpret_as_uint()).reinterpret_as_int()]
      let ext = exts[(e_raw % exts.length().reinterpret_as_uint()).reinterpret_as_int()]
      let raw = if dot_prefix {
        "./\{dir}/\{stem}\{ext}"
      } else {
        "\{dir}/\{stem}\{ext}"
      }
      let parsed = @state.RulePackTargetPath(raw) catch { _ => panic() }
      let reparsed = @state.RulePackTargetPath(parsed.as_str()) catch {
        _ => panic()
      }
      @expect.expect(parsed).to_equal(reparsed)
      @expect.expect(parsed.as_str().has_prefix("./")).to_be_false()
      @expect.expect(parsed.as_str().contains("\\")).to_be_false()
    },
    count=80,
    max_size=10,
    max_shrinks=10,
    seed=2026121201UL,
  )
  let unsafe_cases = [
    "", "   ", "./", "/etc/rules.yaml", "C:/rules/a.yaml", "rules/../escape.yaml",
    "./../escape.rego", "rules/./dot.yaml", ".git/hooks.yaml", "git~1/pack.yaml",
    ".git~2/pack.rego", "rules/🚀./pack.yaml", "rules/CON.yaml", "rules/readme.md",
    "rules/.yaml", "rules//double.yaml", "rules/bad\u{0000}.yaml",
  ]
  @expect.for_all(
    (idx_raw : UInt32) => {
      let raw = unsafe_cases[(idx_raw %
        unsafe_cases.length().reinterpret_as_uint()).reinterpret_as_int()]
      let parsed : @state.RulePackTargetPath? = Some(
        @state.RulePackTargetPath(raw),
      ) catch {
        _ => None
      }
      @expect.expect(parsed is None).to_be_true()
    },
    count=80,
    max_size=10,
    max_shrinks=10,
    seed=2026121202UL,
  )
}

///|
test "law: AuthorRegoRule submission never falls back to WorkspaceTarget across arbitrary typed inputs" {
  let pid = @app.ProjectId("urn:mc:proj:law-00000002") catch { _ => panic() }
  let ws_id = @app.WorkspaceId("urn:mc:ws:rego-00000001") catch { _ => panic() }
  let proj : @app.Project = {
    id: pid,
    title: @app.ProjectTitle("RegoLaw") catch {
      _ => panic()
    },
    caption: None,
    name: "rego-law",
    demo: false,
    registration: None,
    parent: Some("/work"),
    path: "/work/rego-law",
    backend: @app.BackendId::git(),
    folder: Present,
    added: @app.UnixMillis(1L),
    opened: None,
  }
  let ws : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main") catch {
      _ => panic()
    },
    path: "/work/rego-law",
    backend: @app.BackendId::git(),
    position: Unversioned,
    folder: Present,
    opened: None,
  }
  let ws_set = @app.WorkspaceSet([ws], default_id=ws_id) catch { _ => panic() }
  let provider : @app.AgentProviderStatus = {
    id: "claude",
    display_name: "Claude",
    availability: Available(version="2.0.0"),
    declared_capabilities: {
      allowed_mutations: [ReadOnly],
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
  let mut base = @state.Model(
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
      AgentProvidersLoaded([provider]),
      ActionChosen(EnlistAgent),
      AgentComposerActionSelected(AuthorRegoRule),
      AgentComposerPromptTyped("Author a check"),
    ] {
    base = @state.step(base, msg).0
  }
  let samples = [
    "", "rules/good.yaml", "./rules/good.rego", "rules/bad.md", "../escape.yaml",
    ".git~1/pack.yaml", "rules/🚀.yml", "rules/🚀./pack.yaml",
  ]
  @expect.for_all(
    (idx_raw : UInt32) => {
      let raw = samples[(idx_raw % samples.length().reinterpret_as_uint()).reinterpret_as_int()]
      let (m1, _) = @state.step(base, AgentComposerRuleTargetPathTyped(raw))
      let (m2, effs) = @state.step(m1, AgentStartSubmitted)
      let start_req = effs
        .iter()
        .find_first(e => e is Call(StartAgentSession(_, _)))
      let parsed : @state.RulePackTargetPath? = Some(
        @state.RulePackTargetPath(raw),
      ) catch {
        _ => None
      }
      match parsed {
        Some(clean) =>
          match start_req {
            Some(Call(StartAgentSession(_, req))) =>
              @expect.expect(req.target).to_equal(
                Some(
                  RulePackTarget(
                    workspace_id=ws_id.to_string(),
                    pack_path=clean.as_str(),
                  ),
                ),
              )
            _ => @expect.expect(false).to_be_true()
          }
        None => {
          @expect.expect(start_req is None).to_be_true()
          @expect.expect(m2.agents.composer.validation_error is Some(_)).to_be_true()
        }
      }
    },
    count=80,
    max_size=10,
    max_shrinks=10,
    seed=2026121203UL,
  )
}
