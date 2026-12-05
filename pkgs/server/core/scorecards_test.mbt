///|
test "DocumentScorer and Rego v1 gates evaluate scorecards and fail when below floor or with audit findings" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:payments-11223344")
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: "urn:mc:intent:mask-logs-11111111",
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
              source_lines: [
                "# Mask Logs", "", "Never emit raw CC# values to logs.",
              ],
              requirements: [],
              tasks: [],
            },
            {
              step: 2,
              role: SpecDelta,
              title: "Mask Spec",
              path: "openspec/changes/mask-logs/specs/mask/spec.md",
              summary: "Redaction rules.",
              source_lines: [
                "# Mask Spec", "## ADDED Requirements", "### Requirement: Mask",
                "The server SHALL mask PANs.",
              ],
              requirements: [
                {
                  kind: Added,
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
    problems: [],
  }
  let wf_strict : @app.WireWorkflowConfig = {
    preset: "openspec-sdlc-v1",
    min_scorecard: 95,
    require_security_gate: false,
    source_origin: "test",
  }
  let failed_eval = @core.evaluate_sdlc_pure(
    ws_id, intent, dict_with_finding, wf_strict,
  )
  assert_eq(failed_eval.evaluations.length(), 1)
  assert_false(failed_eval.evaluations[0].gates_passed)
  assert_true(failed_eval.evaluations[0].score < 95)

  let clean_dict : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [],
    concepts: [],
    findings: [],
    problems: [],
  }
  let wf_relaxed : @app.WireWorkflowConfig = {
    preset: "openspec-sdlc-v1",
    min_scorecard: 85,
    require_security_gate: false,
    source_origin: "test",
  }
  let passed_eval = @core.evaluate_sdlc_pure(
    ws_id, intent, clean_dict, wf_relaxed,
  )
  assert_eq(passed_eval.rollup_score, 100)
  assert_eq(passed_eval.rollup_grade, "A")
  assert_true(passed_eval.evaluations[0].gates_passed)
}

///|
test "workflow TOML round-trips and validates preset and scorecard floor" {
  let toml = @core.serialize_workflow_toml(
    preset="regulated-bpmn-v1",
    min_scorecard=92,
    require_security_gate=true,
  )
  let (parsed, notes) = @core.parse_workflow_toml(toml)
  assert_eq(notes.length(), 0)
  assert_eq(parsed.preset, "regulated-bpmn-v1")
  assert_eq(parsed.min_scorecard, 92)
  assert_true(parsed.require_security_gate)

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
