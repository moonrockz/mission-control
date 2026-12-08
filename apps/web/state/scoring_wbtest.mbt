// Unit tests for live scoring state: read_scorecard calls, mounted document
// omission, decode failure notices for all three commands, kept tab selection,
// container drill-down, jump-to-source line, fingerprint retry-once/stale
// notice, and comment-mark tab switching (UI-1, UI-2, UI-3, WIRE-1).

///|
fn sc_dec(s : String) -> @numerics.Decimal {
  try! @numerics.Decimal(s)
}

///|
fn test_rubric() -> @app.WireRubric {
  {
    base: sc_dec("100"),
    bands: [
      { grade: "A", min_score: sc_dec("90"), },
      { grade: "B", min_score: sc_dec("80"), },
      { grade: "C", min_score: sc_dec("70"), },
      { grade: "D", min_score: sc_dec("60"), },
      { grade: "F", min_score: sc_dec("0"), },
    ],
    formula: [{ level: "Document", text: "mean of scored parts", }],
    rules: [],
    digest: "sha256:test",
  }
}

///|
fn test_doc_scorecard(
  path : String,
  text : String,
  line~ : Int32 = 14,
) -> @app.ScorecardReply {
  let fp = @text.fingerprint(@text.document_text(text)).as_str()
  {
    target: Document(path~),
    outcome: Scored(score=sc_dec("97.17"), grade="A"),
    fingerprint: Some(fp),
    entries: [
      {
        label: "Requirement: Hide status",
        outcome: Scored(score=sc_dec("92"), grade="A"),
        line: Some(line),
        findings: [
          {
            rule: "openspec-requirement-no-scenario",
            severity: Warning,
            message: "Requirement has no scenario",
            points: sc_dec("8"),
            document_path: Some(path),
            line: Some(line),
          },
        ],
      },
    ],
    scored_count: 1,
    lowest: Some({ label: "Requirement: Hide status", score: sc_dec("92"), }),
    findings: [],
    error_findings: 0,
    container: Some({
      item_id: "add-status",
      label: "add-status",
      outcome: Scored(score=sc_dec("95.54"), grade="A"),
      member_count: 4,
      lowest_member_score: Some(sc_dec("85")),
    }),
    rule_problems: [],
    problems: [],
    rubric: test_rubric(),
  }
}

///|
test "decode failures of evaluate_workspace_sdlc, save_workspace_workflow, and read_scorecard show reload notice and never claim save failed" {
  let (view, ws) = comments_view()

  // 1. Old-release integer-score WorkspaceSdlc reply to evaluate_workspace_sdlc.
  let legacy_sdlc =
    #|{"workspace":"ws-1","rollup_score":94,"rollup_grade":"A","workflow":{"preset":"openspec-sdlc-v1","min_scorecard":85,"require_security_gate":false,"source_origin":"default"},"evaluations":[],"policy_notes":[]}
  (view.take("evaluate_workspace_sdlc").success)(legacy_sdlc)
  guard view.model.sdlc_load(ws) is Failed(eval_notice) else {
    fail("expected Failed state on evaluate_workspace_sdlc decode error")
  }
  assert_true(eval_notice.contains("evaluate_workspace_sdlc"))
  assert_true(eval_notice.to_lower().contains("load the page again"))
  assert_false(eval_notice.to_lower().contains("save failed"))
  assert_eq(view.model.notice, Some(eval_notice))

  // 2. Malformed reply to save_workspace_workflow.
  view.send(
    SdlcDecodeFailed(
      ws, "save_workspace_workflow", "missing field rollup_outcome",
    ),
  )
  guard view.model.sdlc_load(ws) is Failed(save_notice) else {
    fail("expected Failed state on save_workspace_workflow decode error")
  }
  assert_true(save_notice.contains("save_workspace_workflow"))
  assert_true(save_notice.to_lower().contains("load the page again"))
  assert_false(save_notice.to_lower().contains("save failed"))
  assert_false(save_notice.to_lower().contains("not saved"))
  assert_eq(view.model.notice, Some(save_notice))

  // 3. Malformed reply to read_scorecard.
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))
  (view.take("read_scorecard").success)("{\"invalid\":true}")
  guard view.model.scoring_section() is Some(ScoringDecodeFailed(sc_notice)) else {
    fail("expected ScoringDecodeFailed on read_scorecard decode error")
  }
  assert_true(sc_notice.contains("read_scorecard"))
  assert_true(sc_notice.to_lower().contains("load the page again"))
  assert_false(sc_notice.to_lower().contains("save failed"))
}

///|
test "line chosen in Scoring tab switches Structured mode to Source, keeps Scoring tab, focuses line, and scrolls; comment mark still switches to Comments" {
  let (view, _ws) = comments_view()
  view.reply_text(proposal_text)
  view.reply("read_scorecard", test_doc_scorecard(proposal_path, proposal_text))
  // Select the Scoring inspector tab while in Structured mode.
  view.send(InspectorPanelChosen(Inspector, @ui.scoring_panel_id))
  assert_eq(view.model.read_mode, Structured)
  assert_eq(view.model.inspector_panel_id(), Some(@ui.scoring_panel_id))

  // Activate finding on line 14.
  let (next, effects) = step(view.model, ScoringActionTaken(LineChosen(14)))
  assert_eq(next.read_mode, Source)
  assert_eq(next.inspector_panel_id(), Some(@ui.scoring_panel_id))
  assert_eq(next.focused_source_line(), Some(13))
  assert_true(effects.contains(ScrollToSourceLine(13)))

  // Clicking a comment mark while Scoring is selected still selects Comments.
  let (after_mark, _) = step(
    next,
    CommentActionTaken(
      SourceMarkChosen(
        @ui.SourceMarkId("urn:mc:comment:00000000000000000000000001"),
      ),
    ),
  )
  assert_eq(after_mark.inspector_panel_id(), Some(@ui.comments_panel_id))
}

///|
test "fingerprint mismatch after text change disables controls, reloads once, then links at new line; persistent mismatch marks stale with no second reload" {
  let (view, ws) = comments_view()
  let key : CommentDocKey = { workspace: ws, path: proposal_path, }
  let original_text = "# Spec\n\n### Requirement: Hide status\n"
  let updated_text = "# Spec\n\nAdded intro paragraph.\n\n### Requirement: Hide status\n"
  view.reply_text(original_text)
  view.reply(
    "read_scorecard",
    test_doc_scorecard(proposal_path, original_text, line=3),
  )
  // Initially fingerprints match -> line 3 is linkable.
  guard view.model.scoring_section() is Some(ScoringReady(data0)) else {
    fail("expected ScoringReady")
  }
  assert_true(@ui.is_scoring_line_linkable(data0, Some(3)))
  assert_false(data0.fingerprint_stale)

  // Reader receives updated text while scorecard still has old fingerprint.
  view.send(
    DocumentTextRead(key, {
      text: updated_text,
      fingerprint: @text.fingerprint(@text.document_text(updated_text)).as_str(),
    }),
  )
  // Immediately: controls disabled AND one reload of text + scorecard queued!
  guard view.model.scoring_section() is Some(ScoringReady(data_mid)) else {
    fail("expected ScoringReady during mismatch reload")
  }
  assert_false(@ui.is_scoring_line_linkable(data_mid, Some(3)))
  assert_true(view.waiting().contains(@app.wire_name("read_document_text")))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))

  // Server returns matching updated text and updated scorecard (line moved to 5).
  view.reply_text(updated_text)
  view.reply(
    "read_scorecard",
    test_doc_scorecard(proposal_path, updated_text, line=5),
  )
  guard view.model.scoring_section() is Some(ScoringReady(data_reloaded)) else {
    fail("expected ScoringReady after reload")
  }
  assert_true(@ui.is_scoring_line_linkable(data_reloaded, Some(5)))
  assert_false(data_reloaded.fingerprint_stale)

  // Now simulate fingerprints that STAY different after the one retry.
  let text_v3 = "# Spec\n\nThird revision.\n"
  let text_v4 = "# Spec\n\nFourth revision.\n"
  view.send(
    DocumentTextRead(key, {
      text: text_v3,
      fingerprint: @text.fingerprint(@text.document_text(text_v3)).as_str(),
    }),
  )
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))
  // Retry returns v3 text, but scorecard still carries v4 fingerprint (different!).
  view.reply_text(text_v3)
  view.reply(
    "read_scorecard",
    test_doc_scorecard(proposal_path, text_v4, line=3),
  )
  guard view.model.scoring_section() is Some(ScoringReady(data_stale)) else {
    fail("expected ScoringReady with stale flag")
  }
  assert_true(data_stale.fingerprint_stale)
  assert_false(@ui.is_scoring_line_linkable(data_stale, Some(3)))
  // No second reload was issued!
  assert_false(view.waiting().contains(@app.wire_name("read_scorecard")))
}

///|
test "container toggle opens item scorecard and back returns to document scorecard" {
  let (view, _ws) = comments_view()
  view.reply_text(proposal_text)
  view.reply("read_scorecard", test_doc_scorecard(proposal_path, proposal_text))

  // Open container scorecard for add-status.
  view.send(ScoringActionTaken(ContainerChosen("add-status")))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))
  let container_reply : @app.ScorecardReply = {
    target: Item(item_id="add-status"),
    outcome: Scored(score=sc_dec("95.54"), grade="A"),
    fingerprint: None,
    entries: [
      {
        label: "proposal.md",
        outcome: Scored(score=sc_dec("85"), grade="B"),
        line: None,
        findings: [],
      },
    ],
    scored_count: 1,
    lowest: Some({ label: "proposal.md", score: sc_dec("85"), }),
    findings: [],
    error_findings: 0,
    container: None,
    rule_problems: [],
    problems: [],
    rubric: test_rubric(),
  }
  view.reply("read_scorecard", container_reply)
  guard view.model.scoring_section() is Some(ScoringReady(container_data)) else {
    fail("expected container ScoringReady")
  }
  assert_true(container_data.viewing_container)
  assert_eq(container_data.reply.target, Item(item_id="add-status"))

  // Go back to document scorecard.
  view.send(ScoringActionTaken(BackToDocumentChosen))
  guard view.model.scoring_section() is Some(ScoringReady(doc_data)) else {
    fail("expected document ScoringReady after back")
  }
  assert_false(doc_data.viewing_container)
}

///|
test "mounted KB document emits no read_scorecard call, and selected Scoring tab stays selected across KB docs" {
  let (view, ws) = comments_view()
  let base_kb = kb_fixture(ws)
  let setup_doc : @app.WireKnowledgeDocument = {
    ..base_kb.documents[0],
    id: "setup",
    bundle_path: "/setup.md",
    title: "setup",
  }
  let kb : @app.WorkspaceKnowledge = {
    ..base_kb,
    documents: [base_kb.documents[0], setup_doc, base_kb.documents[1]],
  }
  view.reply("list_workspace_knowledge", kb)

  // Open local intro.md and select Scoring tab.
  view.send(LiveKbDocOpened("intro"))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))
  view.send(InspectorPanelChosen(Inspector, @ui.scoring_panel_id))
  assert_eq(view.model.inspector_panel_id(), Some(@ui.scoring_panel_id))

  // Navigate to setup.md -> Scoring tab stays selected!
  view.send(LiveKbDocSelected("setup"))
  assert_eq(view.model.inspector_panel_id(), Some(@ui.scoring_panel_id))

  // Drain pending calls, then open mounted document -> NO read_scorecard emitted!
  view.app.calls.clear()
  view.send(LiveKbDocSelected("remote"))
  assert_false(view.waiting().contains(@app.wire_name("read_scorecard")))
  assert_eq(view.model.scoring_section(), Some(ScoringUnavailableMount))
}
