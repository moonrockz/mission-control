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
      { grade: A, min_score: sc_dec("90"), },
      { grade: B, min_score: sc_dec("80"), },
      { grade: C, min_score: sc_dec("70"), },
      { grade: D, min_score: sc_dec("60"), },
      { grade: F, min_score: sc_dec("0"), },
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
    outcome: Scored(score=sc_dec("97.17"), grade=A),
    fingerprint: Some(fp),
    entries: [
      {
        label: "Requirement: Hide status",
        outcome: Scored(score=sc_dec("92"), grade=A),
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
      outcome: Scored(score=sc_dec("95.54"), grade=A),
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
  view.send(ActionChosen(SetPerspective(Build)))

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

  // 2. Malformed reply to save_workspace_workflow through the actual RPC decode path.
  view.send(PresetChosen(LightweightRfcV1))
  assert_true(
    view.waiting().contains(@app.wire_name("save_workspace_workflow")),
  )
  (view.take("save_workspace_workflow").success)("{\"invalid\":true}")
  guard view.model.sdlc_load(ws) is Failed(save_notice) else {
    fail("expected Failed state on save_workspace_workflow decode error")
  }
  assert_true(save_notice.contains("save_workspace_workflow"))
  assert_true(save_notice.to_lower().contains("load the page again"))
  assert_false(save_notice.to_lower().contains("save failed"))
  assert_false(save_notice.to_lower().contains("not saved"))
  assert_eq(view.model.notice, Some(save_notice))

  view.send(ActionChosen(SetPerspective(Review)))
  // 3. Malformed reply to read_scorecard (loaded lazily when Scoring tab is selected).
  assert_false(view.waiting().contains(@app.wire_name("read_scorecard")))
  view.send(InspectorPanelChosen(Inspector, @ui.scoring_panel_id))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))
  (view.take("read_scorecard").success)("{\"invalid\":true}")
  guard view.model.scoring_section()
    is Some(ScoringDecodeFailed(sc_notice, target=ViewingDocument)) else {
    fail("expected ScoringDecodeFailed on read_scorecard decode error")
  }
  assert_true(sc_notice.contains("read_scorecard"))
  assert_true(sc_notice.to_lower().contains("load the page again"))
  assert_false(sc_notice.to_lower().contains("save failed"))
}

///|
test "save_workspace_workflow decode failure preserves existing Ready SDLC state while setting notice" {
  let (view, ws) = comments_view()
  view.send(ActionChosen(SetPerspective(Build)))
  let ready_eval : @app.WorkspaceSdlc = {
    workspace: ws,
    rollup_outcome: Scored(score=sc_dec("94"), grade=A),
    workflow: {
      preset: "openspec-sdlc-v1",
      min_scorecard: 85,
      require_security_gate: false,
      source_origin: "default",
    },
    effective_workflow: default_test_workflow(),
    evaluations: [],
    policy_notes: [],
  }
  view.reply("evaluate_workspace_sdlc", ready_eval)
  assert_eq(view.model.sdlc_load(ws), Ready(ready_eval))

  // Trigger save_workspace_workflow and return malformed JSON.
  view.send(PresetChosen(LightweightRfcV1))
  assert_true(
    view.waiting().contains(@app.wire_name("save_workspace_workflow")),
  )
  (view.take("save_workspace_workflow").success)("{\"malformed\":true}")

  // Existing Ready evaluation is preserved while the reload notice is set.
  assert_eq(view.model.sdlc_load(ws), Ready(ready_eval))
  guard view.model.notice is Some(save_notice) else {
    fail("expected notice on save_workspace_workflow decode error")
  }
  assert_true(save_notice.contains("save_workspace_workflow"))
  assert_true(save_notice.to_lower().contains("load the page again"))
  assert_false(save_notice.to_lower().contains("save failed"))
}

///|
test "line chosen in Scoring tab switches Structured mode to Source, keeps Scoring tab, focuses line, and scrolls; comment mark still switches to Comments" {
  let (view, _ws) = comments_view()
  view.reply_text(proposal_text)
  // Select the Scoring inspector tab while in Structured mode -> loads read_scorecard lazily.
  assert_false(view.waiting().contains(@app.wire_name("read_scorecard")))
  view.send(InspectorPanelChosen(Inspector, @ui.scoring_panel_id))
  view.reply("read_scorecard", test_doc_scorecard(proposal_path, proposal_text))
  assert_eq(view.model.read_mode, Structured)
  assert_eq(view.model.inspector_panel_id(), Some(@ui.scoring_panel_id))

  // Activate finding on line 14.
  let line14 = try! @ui.SourceLine(14)
  let (next, effects) = step(view.model, ScoringActionTaken(LineChosen(line14)))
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
  view.send(InspectorPanelChosen(Inspector, @ui.scoring_panel_id))
  view.reply(
    "read_scorecard",
    test_doc_scorecard(proposal_path, original_text, line=3),
  )
  // Initially fingerprints match -> line 3 is linkable.
  guard view.model.scoring_section() is Some(ScoringReady(data0)) else {
    fail("expected ScoringReady")
  }
  assert_eq(
    @ui.linkable_scoring_line(data0, Some(3)),
    Some(try! @ui.SourceLine(3)),
  )
  guard data0.target is DocumentTarget(fingerprint_stale=false, ..) else {
    fail("expected non-stale DocumentTarget")
  }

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
  assert_eq(@ui.linkable_scoring_line(data_mid, Some(3)), None)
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
  assert_eq(
    @ui.linkable_scoring_line(data_reloaded, Some(5)),
    Some(try! @ui.SourceLine(5)),
  )
  guard data_reloaded.target is DocumentTarget(fingerprint_stale=false, ..) else {
    fail("expected non-stale DocumentTarget after reload")
  }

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
  guard data_stale.target is DocumentTarget(fingerprint_stale=true, ..) else {
    fail("expected stale DocumentTarget")
  }
  assert_eq(@ui.linkable_scoring_line(data_stale, Some(3)), None)
  // No second reload was issued!
  assert_false(view.waiting().contains(@app.wire_name("read_scorecard")))
}

///|
test "dropping and restoring WebSocket during fingerprint retry retries once on reconnect instead of marking stale" {
  let (view, ws) = comments_view()
  let key : CommentDocKey = { workspace: ws, path: proposal_path, }
  let text_v1 = "# Spec\n\nFirst revision.\n"
  let text_v2 = "# Spec\n\nSecond revision.\n"
  view.reply_text(text_v1)
  view.send(InspectorPanelChosen(Inspector, @ui.scoring_panel_id))
  view.reply(
    "read_scorecard",
    test_doc_scorecard(proposal_path, text_v1, line=3),
  )

  // Trigger mismatch -> enters Retrying and queues text + scorecard reload.
  view.send(
    DocumentTextRead(key, {
      text: text_v2,
      fingerprint: @text.fingerprint(@text.document_text(text_v2)).as_str(),
    }),
  )
  assert_true(view.waiting().contains(@app.wire_name("read_document_text")))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))

  // Drop WebSocket before retry replies arrive; clear pending test calls.
  view.app.calls.clear()
  view.send(ConnectionChanged(Reconnecting))
  guard view.model.scoring_section() is Some(ScoringReady(data_dropped)) else {
    fail("expected ScoringReady while reconnecting")
  }
  guard data_dropped.target is DocumentTarget(fingerprint_stale=false, ..) else {
    fail("must not prematurely mark stale on disconnect during retry")
  }

  // Reconnect -> performs the one reload instead of marking stale!
  view.send(ConnectionChanged(Connected))
  assert_true(view.waiting().contains(@app.wire_name("read_document_text")))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))
  guard view.model.scoring_section() is Some(ScoringReady(data_reconnecting)) else {
    fail("expected ScoringReady during post-reconnect retry")
  }
  guard data_reconnecting.target is DocumentTarget(fingerprint_stale=false, ..) else {
    fail("must not mark stale before reconnect retry finishes")
  }

  // Reconnect retry returns matching text and scorecard -> linkable again.
  view.reply_text(text_v2)
  view.reply(
    "read_scorecard",
    test_doc_scorecard(proposal_path, text_v2, line=3),
  )
  guard view.model.scoring_section() is Some(ScoringReady(data_synced)) else {
    fail("expected ScoringReady after reconnect retry")
  }
  assert_eq(
    @ui.linkable_scoring_line(data_synced, Some(3)),
    Some(try! @ui.SourceLine(3)),
  )
}

///|
test "container toggle opens item scorecard and back returns to document scorecard" {
  let (view, _ws) = comments_view()
  view.reply_text(proposal_text)
  view.send(InspectorPanelChosen(Inspector, @ui.scoring_panel_id))
  view.reply("read_scorecard", test_doc_scorecard(proposal_path, proposal_text))

  // Open container scorecard for add-status -> Loading preserves document grade and container target.
  view.send(ScoringActionTaken(ContainerChosen("add-status")))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))
  assert_eq(
    view.model.scoring_section(),
    Some(ScoringLoading(target=ViewingContainer(document_grade=Some("A")))),
  )

  // Refused container scorecard preserves document grade and container target.
  view.refuse("read_scorecard", "Item missing")
  assert_eq(
    view.model.scoring_section(),
    Some(
      ScoringRefused(
        "Item missing",
        target=ViewingContainer(document_grade=Some("A")),
      ),
    ),
  )

  // Decode failure on container scorecard also preserves document grade and container target.
  view.send(ScoringActionTaken(BackToDocumentChosen))
  view.send(ScoringActionTaken(ContainerChosen("add-other")))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))
  (view.take("read_scorecard").success)("{\"broken\":true}")
  guard view.model.scoring_section()
    is Some(
      ScoringDecodeFailed(
        container_decode_msg,
        target=ViewingContainer(document_grade=Some("A")),
      ),
    ) else {
    fail("expected container ScoringDecodeFailed with preserved document_grade")
  }
  assert_true(container_decode_msg.contains("read_scorecard"))

  // Now load a Ready container scorecard for add-ready.
  view.send(ScoringActionTaken(BackToDocumentChosen))
  view.send(ScoringActionTaken(ContainerChosen("add-ready")))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))
  let container_reply : @app.ScorecardReply = {
    target: Item(item_id="add-ready"),
    outcome: Scored(score=sc_dec("95.54"), grade=A),
    fingerprint: None,
    entries: [
      {
        label: "proposal.md",
        outcome: Scored(score=sc_dec("85"), grade=B),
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
  assert_eq(container_data.target, ContainerTarget)
  assert_eq(container_data.document_grade, Some("A"))
  assert_eq(container_data.reply.target, Item(item_id="add-ready"))

  // Go back to document scorecard.
  view.send(ScoringActionTaken(BackToDocumentChosen))
  guard view.model.scoring_section() is Some(ScoringReady(doc_data)) else {
    fail("expected document ScoringReady after back")
  }
  guard doc_data.target is DocumentTarget(..) else {
    fail("expected DocumentTarget after back")
  }
}

///|
test "Preview and KbPreview without range comments load document text when Scoring tab opens and link findings to Source" {
  // 1. Review doc in Preview mode without range comments.
  let (view, ws) = comments_view(threads=[])
  // Open Review in Preview mode on a fresh doc with no loaded text.
  let (preview_view, _pws) = {
    let v = connected_view()
    let p1 = project(1, "/code/payments")
    let w1 = sample_workspace(1, "main", "/code/payments", branch="main")
    v.send(HashChanged(ProjectRoute(p1.id)))
    v.reply("open_project", p1)
    v.reply(
      "list_workspaces",
      @app.ProjectWorkspaces::Populated(
        @app.WorkspaceSet([w1], default_id=w1.id),
      ),
    )
    v.reply("list_workspace_intent", comments_intent(w1.id))
    v.send(ActionChosen(SetPerspective(Review)))
    v.reply("list_workspace_comments", sample_comments(w1.id, []))
    v.send(ReadModeChosen(Preview))
    v.send(LiveIntentSelected("urn:mc:intent:add-thing-11111111"))
    (v, w1.id)
  }
  assert_eq(preview_view.model.read_mode, Preview)
  // Without range comments and without Scoring tab selected, neither text nor scorecard is loaded yet.
  assert_false(
    preview_view.waiting().contains(@app.wire_name("read_document_text")),
  )
  assert_false(
    preview_view.waiting().contains(@app.wire_name("read_scorecard")),
  )

  // Switch to Scoring tab -> issues both read_document_text and read_scorecard!
  preview_view.send(InspectorPanelChosen(Inspector, @ui.scoring_panel_id))
  assert_true(
    preview_view.waiting().contains(@app.wire_name("read_document_text")),
  )
  assert_true(preview_view.waiting().contains(@app.wire_name("read_scorecard")))
  preview_view.reply(
    "read_scorecard",
    test_doc_scorecard(proposal_path, proposal_text, line=3),
  )
  // Still plain text while text is loading.
  guard preview_view.model.scoring_section()
    is Some(ScoringReady(while_loading)) else {
    fail("expected ScoringReady while text loads")
  }
  assert_eq(@ui.linkable_scoring_line(while_loading, Some(3)), None)

  // Once text loads with matching fingerprint -> findings/parts link to Source at line - 1.
  preview_view.reply_text(proposal_text)
  guard preview_view.model.scoring_section() is Some(ScoringReady(after_text)) else {
    fail("expected ScoringReady after text loads")
  }
  let line3 = try! @ui.SourceLine(3)
  assert_eq(@ui.linkable_scoring_line(after_text, Some(3)), Some(line3))
  let (jumped, effects) = step(
    preview_view.model,
    ScoringActionTaken(LineChosen(line3)),
  )
  assert_eq(jumped.read_mode, Source)
  assert_eq(jumped.focused_source_line(), Some(2))
  assert_true(effects.contains(ScrollToSourceLine(2)))

  // 2. KB doc in KbPreview mode without range comments.
  let kb_text = "# Intro\n\nOverview paragraph.\n"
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
  view.send(ActionChosen(SetPerspective(Knowledge)))
  view.send(ActionChosen(SetKnowledgeView(KnowledgeBase)))
  view.reply("list_workspace_knowledge", kb)
  view.send(KbReadModeChosen(KbPreview))
  // Agents can retain Knowledge as the last perspective. A transcript link
  // must switch the visible strip back to the reader in that case.
  view.send(ActionChosen(SelectStripItem(Agents)))
  assert_eq(view.model.strip, Agents)
  view.app.calls.clear()
  view.send(LiveKbDocOpened("intro"))
  assert_eq(view.model.strip, Knowledge)
  assert_eq(view.model.kb_read_mode, KbPreview)
  assert_false(view.waiting().contains(@app.wire_name("read_document_text")))
  assert_false(view.waiting().contains(@app.wire_name("read_scorecard")))

  // Switch to Scoring tab -> issues both read_document_text and read_scorecard!
  view.send(InspectorPanelChosen(Inspector, @ui.scoring_panel_id))
  assert_true(view.waiting().contains(@app.wire_name("read_document_text")))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))
  view.reply(
    "read_scorecard",
    test_doc_scorecard("kb/intro.md", kb_text, line=3),
  )
  // If text load is refused, findings stay plain text.
  view.refuse("read_document_text", "File too large")
  guard view.model.scoring_section() is Some(ScoringReady(after_refuse)) else {
    fail("expected ScoringReady after text refusal")
  }
  assert_eq(@ui.linkable_scoring_line(after_refuse, Some(3)), None)

  // On a second KB doc in KbPreview with Scoring already selected, text loads and links to KbSource.
  view.app.calls.clear()
  view.send(LiveKbDocSelected("setup"))
  assert_true(view.waiting().contains(@app.wire_name("read_document_text")))
  view.reply_text(kb_text)
  view.reply(
    "read_scorecard",
    test_doc_scorecard("kb/setup.md", kb_text, line=3),
  )
  guard view.model.scoring_section() is Some(ScoringReady(kb_ready)) else {
    fail("expected ScoringReady for KB doc")
  }
  assert_eq(@ui.linkable_scoring_line(kb_ready, Some(3)), Some(line3))
  let (kb_jumped, kb_effects) = step(
    view.model,
    ScoringActionTaken(LineChosen(line3)),
  )
  assert_eq(kb_jumped.kb_read_mode, KbSource)
  assert_eq(kb_jumped.focused_source_line(), Some(2))
  assert_true(kb_effects.contains(ScrollToSourceLine(2)))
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
  view.send(ActionChosen(SetPerspective(Knowledge)))
  view.send(ActionChosen(SetKnowledgeView(KnowledgeBase)))
  view.reply("list_workspace_knowledge", kb)

  // Open local intro.md while Links tab is active -> NO read_scorecard yet!
  view.send(LiveKbDocOpened("intro"))
  assert_false(view.waiting().contains(@app.wire_name("read_scorecard")))
  // Select Scoring tab -> read_scorecard is now issued!
  view.send(InspectorPanelChosen(Inspector, @ui.scoring_panel_id))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))
  assert_eq(view.model.inspector_panel_id(), Some(@ui.scoring_panel_id))

  // Navigate to setup.md -> Scoring tab stays selected and issues read_scorecard!
  view.app.calls.clear()
  view.send(LiveKbDocSelected("setup"))
  assert_eq(view.model.inspector_panel_id(), Some(@ui.scoring_panel_id))
  assert_true(view.waiting().contains(@app.wire_name("read_scorecard")))

  // Drain pending calls, then open mounted document -> NO read_scorecard emitted!
  view.app.calls.clear()
  view.send(LiveKbDocSelected("remote"))
  assert_false(view.waiting().contains(@app.wire_name("read_scorecard")))
  assert_eq(view.model.scoring_section(), Some(ScoringUnavailableMount))
}
