///|
fn dec(s : String) -> @numerics.Decimal {
  @numerics.Decimal(s) catch {
    _ => abort("invalid decimal literal: \{s}")
  }
}

///|
test "dictionary profile reports deprecated synonym (15) and normalization (8) on audited docs only" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:dict-11223344")
  let item_id = Show::to_string(
    @core.live_intent_id_for_path(
      ws_id, "openspec/changes/mask-logs/proposal.md",
    ).unwrap(),
  )
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: item_id,
        slug: "mask-logs",
        title: "Mask Logs",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/mask-logs",
        task_progress: { completed: 1, total: 1, },
        packet: {
          documents: [
            {
              step: 1,
              role: Proposal,
              title: "Mask Logs",
              path: "openspec/changes/mask-logs/proposal.md",
              summary: "Never emit raw CC# or card digits.",
              review: None,
              source_lines: [
                "# Mask Logs", "", "Never emit raw CC# or card digits.",
              ],
              requirements: [],
              tasks: [],
            },
          ],
        },
      },
    ],
    specs: [],
    diagnostics: [],
  }
  let dict : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [],
    concepts: [],
    findings: [
      {
        id: "audit-1",
        kind: "deprecated_synonym",
        term: "CC#",
        suggested_label: "Primary Account Number",
        suggested_iri: "https://org.example/pan",
        document_path: "openspec/changes/mask-logs/proposal.md",
        excerpt: "Never emit raw CC#",
      },
      {
        id: "audit-2",
        kind: "synonym_normalization",
        term: "card digits",
        suggested_label: "PAN",
        suggested_iri: "https://org.example/pan",
        document_path: "openspec/changes/mask-logs/proposal.md",
        excerpt: "card digits",
      },
    ],
    ambiguities: [],
    problems: [],
  }
  let wf = @core.WorkspaceWorkflow::default()
  let res = @core.evaluate_sdlc_pure(ws_id, intent, dict, wf, docs=[
    (
      "openspec/changes/mask-logs/proposal.md", "# Mask Logs\n\nNever emit raw CC# or card digits.\n",
    ),
    ("notes/todo.md", "# Todo\n\nUnrelated note.\n"),
  ])
  let prop_reply = res.doc_replies
    .get("openspec/changes/mask-logs/proposal.md")
    .unwrap()
  // 100 - 15 - 8 = 77 (C)
  assert_eq(prop_reply.outcome, Scored(score=dec("77"), grade=C))
  assert_eq(prop_reply.findings.length(), 2)
  assert_true(
    prop_reply.findings
    .iter()
    .any(f => {
      f.rule == "dictionary-deprecated-synonym" &&
      f.severity == Warning &&
      f.points == dec("15") &&
      f.line == None
    }),
  )
  assert_true(
    prop_reply.findings
    .iter()
    .any(f => {
      f.rule == "dictionary-synonym-normalization" &&
      f.severity == Warning &&
      f.points == dec("8") &&
      f.line == None
    }),
  )
  // Unaudited stray note is Unscored.
  let note_reply = res.doc_replies.get("notes/todo.md").unwrap()
  assert_eq(note_reply.outcome, Unscored)
}

///|
test "Rego v1 gates evaluate scorecards, decimal floor 94.99 vs 95, error findings gate, and unscored items" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:payments-11223344")
  let item_id = Show::to_string(
    @core.live_intent_id_for_path(
      ws_id, "openspec/changes/mask-logs/proposal.md",
    ).unwrap(),
  )
  let spec_lines = [
    "# Mask Spec", "", "Redaction rules.", "", "## ADDED Requirements", "", "### Requirement: Mask",
    "The server SHALL mask PANs.", "", "#### Scenario: Masked", "- **WHEN** a log entry is written",
    "- **THEN** PAN digits are redacted",
  ]
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: item_id,
        slug: "mask-logs",
        title: "Mask Logs",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/mask-logs",
        task_progress: { completed: 1, total: 2, },
        packet: {
          documents: [
            {
              step: 1,
              role: Proposal,
              title: "Mask Logs",
              path: "openspec/changes/mask-logs/proposal.md",
              summary: "Mask card numbers before logging.",
              review: None,
              source_lines: [
                "# Mask Logs", "", "Never emit raw CC# values to logs.",
              ],
              requirements: [],
              tasks: [],
            },
            {
              step: 2,
              role: RequirementsSpecification(Proposed),
              title: "Mask Spec",
              path: "openspec/changes/mask-logs/specs/mask/spec.md",
              summary: "Redaction rules.",
              review: None,
              source_lines: ReadOnlyArray::from_array(spec_lines),
              requirements: [
                {
                  change: Some(Added),
                  title: "Mask",
                  text: "The server SHALL mask PANs.",
                  scenarios: [
                    {
                      title: "Masked",
                      when_text: "a log entry is written",
                      then_text: "PAN digits are redacted",
                    },
                  ],
                },
              ],
              tasks: [],
            },
          ],
        },
      },
    ],
    specs: [],
    diagnostics: [],
  }
  let dict_with_finding : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [],
    concepts: [],
    findings: [
      {
        id: "audit-1",
        kind: "deprecated_synonym",
        term: "CC#",
        suggested_label: "Primary Account Number",
        suggested_iri: "https://org.example/pan",
        document_path: "openspec/changes/mask-logs/proposal.md",
        excerpt: "Never emit raw CC# values to logs.",
      },
    ],
    ambiguities: [],
    problems: [],
  }
  let wf_strict = @core.WorkspaceWorkflow::of_settings({
    preset: Some(@core.PresetSetting::parse("openspec-sdlc-v1")),
    min_scorecard: Some(@workflows.ScoreFloor(95)),
    require_security_gate: Some(false),
    origin: "test",
  })
  let failed_eval = @core.evaluate_sdlc_pure(
    ws_id, intent, dict_with_finding, wf_strict,
  )
  assert_eq(failed_eval.sdlc.evaluations.length(), 1)
  assert_false(failed_eval.sdlc.evaluations[0].gates_passed)
  // proposal 85, spec 100 -> mean 92.5 < 95
  assert_eq(
    failed_eval.sdlc.evaluations[0].outcome,
    Scored(score=dec("92.5"), grade=A),
  )

  let clean_dict : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [],
    concepts: [],
    findings: [],
    ambiguities: [],
    problems: [],
  }
  let wf_relaxed = @core.WorkspaceWorkflow::of_settings({
    preset: Some(@core.PresetSetting::parse("openspec-sdlc-v1")),
    min_scorecard: Some(@workflows.ScoreFloor(85)),
    require_security_gate: Some(false),
    origin: "test",
  })
  let passed_eval = @core.evaluate_sdlc_pure(
    ws_id, intent, clean_dict, wf_relaxed,
  )
  assert_eq(passed_eval.sdlc.rollup_outcome, Scored(score=dec("100"), grade=A))
  assert_true(passed_eval.sdlc.evaluations[0].gates_passed)

  // Decimal score 94.99 fails floor 95.
  let cfg_9499 = @core.parse_committed_project_kb_settings([
    (
      "mission-control.toml", "[kb.weight]\ndictionary-deprecated-synonym = \"10.02\"\n",
    ),
  ])
  let settings_9499 = match cfg_9499 {
    Loaded(settings~, ..) => settings
    Failed(reason~, ..) => fail("expected loaded config: \{reason}")
  }
  let eval_9499 = @core.evaluate_sdlc_pure(
    ws_id,
    intent,
    dict_with_finding,
    wf_strict,
    settings=settings_9499,
  )
  // proposal = 100 - 10.02 = 89.98, spec = 100 -> mean = 94.99 < 95
  assert_eq(
    eval_9499.sdlc.evaluations[0].outcome,
    Scored(score=dec("94.99"), grade=A),
  )
  let floor_gate = eval_9499.sdlc.evaluations[0].gates
    .iter()
    .find_first(g => g.name == "Scorecard Floor")
    .unwrap()
  assert_false(floor_gate.passed)
}

///|
test "worked example: add-status scores 95.54, lowest 85, 4 members, 1 error finding fails Error Findings gate" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:worked-example")
  let item_id = Show::to_string(
    @core.live_intent_id_for_path(
      ws_id, "openspec/changes/add-status/proposal.md",
    ).unwrap(),
  )
  let team_pack_yaml =
    #|pack: team-rules
    #|rules:
    #|  - name: requirement-scenario-limit
    #|    severity: info
    #|    weight: 0.5
    #|    select:
    #|      type: Requirements Specification
    #|      baseline: proposed
    #|      part:
    #|        type: Requirement
    #|    parts:
    #|      of:
    #|        type: Scenario
    #|      min: 0
    #|      max: 2
    #|
  let team_pack = @packs.PackLoad::read(
    @packs.PackOrigin("./rules/team.yaml"),
    team_pack_yaml,
  )
  let cfg = @core.parse_committed_project_kb_settings([
    ("mission-control.toml", "[kb]\nuse = [\"./rules/team.yaml\"]\n"),
  ])
  let proposal_md = "# Add status\n\nShow current status without CC# leaks.\n"
  let design_md = "# Design\n\nKeep the status view pure.\n\nNo hidden state.\n"
  let tasks_md = "# Tasks\n\nImplementation plan for status.\n\n- [ ] 1.1 Show status\n"
  let spec_md =
    #|# Spec Delta
    #|
    #|Status requirements.
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: Show status
    #|The system SHALL show the status.
    #|
    #|#### Scenario: Visible
    #|- **WHEN** opened
    #|- **THEN** visible
    #|
    #|### Requirement: Hide status
    #|The system SHALL hide the status.
    #|
    #|### Requirement: Refresh status
    #|The system SHALL refresh the status.
    #|
    #|#### Scenario: S1
    #|- **WHEN** a
    #|- **THEN** b
    #|
    #|#### Scenario: S2
    #|- **WHEN** c
    #|- **THEN** d
    #|
    #|#### Scenario: S3
    #|- **WHEN** e
    #|- **THEN** f
    #|
  let docs = [
    ("openspec/changes/add-status/proposal.md", proposal_md),
    ("openspec/changes/add-status/design.md", design_md),
    ("openspec/changes/add-status/tasks.md", tasks_md),
    ("openspec/changes/add-status/specs/app/status/spec.md", spec_md),
  ]
  let intent_docs = docs.map(p => @app.WirePacketDocument::{
    step: 1,
    role: Proposal,
    title: p.0,
    path: p.0,
    summary: "",
    review: None,
    source_lines: ReadOnlyArray::from_array(
      p.1.split("\n").map(s => s.to_owned()).collect(),
    ),
    requirements: [],
    tasks: [],
  })
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: item_id,
        slug: "add-status",
        title: "Add status",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/add-status",
        task_progress: { completed: 0, total: 1, },
        packet: { documents: ReadOnlyArray::from_array(intent_docs), },
      },
    ],
    specs: [],
    diagnostics: [],
  }
  let dict : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [],
    concepts: [],
    findings: [
      {
        id: "audit-1",
        kind: "deprecated_synonym",
        term: "CC#",
        suggested_label: "PAN",
        suggested_iri: "https://org.example/pan",
        document_path: "openspec/changes/add-status/proposal.md",
        excerpt: "CC#",
      },
    ],
    ambiguities: [],
    problems: [],
  }
  let wf = @core.WorkspaceWorkflow::of_settings({
    preset: Some(@core.PresetSetting::parse("openspec-sdlc-v1")),
    min_scorecard: Some(@workflows.ScoreFloor(95)),
    require_security_gate: Some(false),
    origin: "test",
  })
  let loaded_sources : Map[String, @packs.RuleSource] = Map([
    ("./rules/team.yaml", PackSource(team_pack)),
  ])
  let loaded_settings = match cfg {
    Loaded(settings~, ..) => settings
    Failed(reason~, ..) => fail("expected loaded config: \{reason}")
  }
  let res = @core.evaluate_sdlc_pure(
    ws_id,
    intent,
    dict,
    wf,
    docs=docs[:],
    settings=loaded_settings,
    loaded_root_sources=loaded_sources,
  )
  let ev = res.sdlc.evaluations[0]
  assert_eq(ev.outcome, Scored(score=dec("95.54"), grade=A))
  assert_eq(ev.lowest_member_score, Some(dec("85")))
  assert_eq(ev.member_count, 4)
  assert_eq(ev.error_findings, 1)
  assert_eq(ev.rule_problems, 0)
  let floor_gate = ev.gates
    .iter()
    .find_first(g => g.name == "Scorecard Floor")
    .unwrap()
  let err_gate = ev.gates
    .iter()
    .find_first(g => g.name == "Error Findings")
    .unwrap()
  assert_true(floor_gate.passed)
  assert_false(err_gate.passed)
  assert_false(ev.gates_passed)
}

///|
test "workflow TOML round-trips and validates preset and scorecard floor" {
  let toml = @core.serialize_workflow_toml(
    preset="regulated-bpmn-v1",
    min_scorecard=92,
    require_security_gate=true,
  )
  let (parsed, notes) = @core.parse_workflow_settings(toml)
  assert_eq(notes.length(), 0)
  assert_eq(
    parsed.preset.map(preset => preset.text()),
    Some("regulated-bpmn-v1"),
  )
  assert_eq(parsed.min_scorecard.map(floor => floor.to_int()), Some(92))
  assert_eq(parsed.require_security_gate, Some(true))
  assert_eq(parsed.origin, ".mission-control/workflow.toml")

  let bad_score = try {
    let _ = @core.serialize_workflow_toml(
      preset="openspec-sdlc-v1",
      min_scorecard=150,
      require_security_gate=false,
    )
    false
  } catch {
    ScorecardOutOfRange(150) => true
    _ => false
  }
  assert_true(bad_score)
}

///|
test "evaluate_workspace_scorecards returns InvalidContainer on blank item id instead of aborting" {
  let ws_id = @core.workspace_id_of(
    @core.FolderPath("/tmp/ws-blank-item", Linux),
  )
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: "   ",
        slug: "blank",
        title: "Blank",
        adapter: @app.AdapterId::openspec(),
        stage: "propose",
        status: Active,
        origin_path: "openspec/changes/blank",
        task_progress: { completed: 0, total: 0, },
        packet: { documents: [], },
      },
    ],
    specs: [],
    diagnostics: [],
  }
  let dict : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [],
    concepts: [],
    findings: [],
    ambiguities: [],
    problems: [],
  }
  let dict_prof = @core.DictionaryProfile(findings=[], audited_paths=[])
  let openspec = @openspec.OpenSpecProfile()
  let policy = @core.build_server_policy_layer(
    @packs.KbSettings::empty(),
    openspec~,
    dictionary=dict_prof,
  )
  let root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
  let res : Result[@core.WorkspaceScorecards, @scoring.ScoringError] = Ok(
    @core.evaluate_workspace_scorecards(
      workspace=ws_id,
      intent~,
      dict~,
      workflow=@core.WorkspaceWorkflow::default(),
      root_plan~,
      bundles=[],
      stray_docs=[],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(res is Err(@scoring.ScoringError::InvalidContainer(_)))
}

///|
test "parse_committed_project_kb_settings preserves per-file provenance across TOML and YAML into RulePlan" {
  let cfg = @core.parse_committed_project_kb_settings([
    (
      "mission-control.yaml",
      (
        #|kb:
        #|  disable: [frontmatter-unknown-key]
        #|  severity:
        #|    concept-missing-title: info
        #|
      ),
    ),
    (
      "mission-control.toml",
      (
        #|[kb.severity]
        #|link-broken = "error"
        #|
      ),
    ),
  ])
  guard cfg is Loaded(settings~, problems~, ..) else { fail("expected Loaded") }
  assert_eq(problems.length(), 0)
  let dict_prof = @core.DictionaryProfile(findings=[], audited_paths=[])
  let openspec = @openspec.OpenSpecProfile()
  let policy = @core.build_server_policy_layer(
    settings,
    openspec~,
    dictionary=dict_prof,
  )
  let plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
  let link_broken = plan.rule(@knowledge.RuleName("link-broken")).unwrap()
  let missing_title = plan
    .rule(@knowledge.RuleName("concept-missing-title"))
    .unwrap()
  let unknown_key = plan
    .rule(@knowledge.RuleName("frontmatter-unknown-key"))
    .unwrap()
  assert_true(
    link_broken.steps()[0].changes
    .iter()
    .any(c => {
      c ==
      @packs.StepChange(
        change=SetSeverity(Error),
        source=Setting(file="mission-control.toml", key="kb.severity"),
        result=Applied,
      )
    }),
  )
  assert_true(
    missing_title.steps()[0].changes
    .iter()
    .any(c => {
      c ==
      @packs.StepChange(
        change=SetSeverity(Info),
        source=Setting(file="mission-control.yaml", key="kb.severity"),
        result=Applied,
      )
    }),
  )
  assert_true(
    unknown_key.steps()[0].changes
    .iter()
    .any(c => {
      c ==
      @packs.StepChange(
        change=TurnOff,
        source=Setting(file="mission-control.yaml", key="kb.disable"),
        result=Applied,
      )
    }),
  )
}
