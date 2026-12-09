// Unit tests for the Scoring inspector tab, linkability rules, rule problems,
// rubric rendering, decode notices, and focused source lines (UI-1, UI-2, UI-3).

///|
fn dec(s : String) -> @numerics.Decimal {
  try! @numerics.Decimal(s)
}

///|
fn sample_rubric() -> @app.WireRubric {
  {
    base: dec("100"),
    bands: [
      { grade: A, min_score: dec("90"), },
      { grade: B, min_score: dec("80"), },
      { grade: C, min_score: dec("70"), },
      { grade: D, min_score: dec("60"), },
      { grade: F, min_score: dec("0"), },
    ],
    formula: [
      {
        level: "Part",
        text: "max(0, 100 - sum of weights of findings on the part)",
      },
      {
        level: "Document",
        text: "mean of scored parts, minus findings on the document itself",
      },
      {
        level: "Container",
        text: "mean of scored members, rounded to 2 places",
      },
    ],
    rules: [
      {
        rule: "openspec-requirement-no-scenario",
        weight: dec("8"),
        default_weight: dec("8"),
        source: "openspec",
        defined_in: "built-in",
        weight_layer: None,
      },
      {
        rule: "requirement-scenario-limit",
        weight: dec("0.5"),
        default_weight: dec("0.25"),
        source: "./rules/specs.yaml",
        defined_in: "policy root",
        weight_layer: Some("configuration"),
      },
    ],
    digest: "sha256:0123456789abcdef",
  }
}

///|
fn worked_spec_reply(fingerprint : String) -> @app.ScorecardReply {
  {
    target: Document(path="openspec/changes/add-status/specs/status/spec.md"),
    outcome: Scored(score=dec("97.17"), grade=A),
    fingerprint: Some(fingerprint),
    entries: [
      {
        label: "Requirement: Show status",
        outcome: Scored(score=dec("100"), grade=A),
        line: Some(5),
        findings: [],
      },
      {
        label: "Requirement: Hide status",
        outcome: Scored(score=dec("92"), grade=A),
        line: Some(14),
        findings: [
          {
            rule: "openspec-requirement-no-scenario",
            severity: Warning,
            message: "Requirement has no scenario",
            points: dec("8"),
            document_path: Some(
              "openspec/changes/add-status/specs/status/spec.md",
            ),
            line: Some(14),
          },
        ],
      },
      {
        label: "Requirement: Refresh status",
        outcome: Scored(score=dec("99.5"), grade=A),
        line: Some(20),
        findings: [
          {
            rule: "requirement-scenario-limit",
            severity: Warning,
            message: "Requirement has 3 scenarios (max 2)",
            points: dec("0.5"),
            document_path: Some(
              "openspec/changes/add-status/specs/status/spec.md",
            ),
            line: Some(20),
          },
        ],
      },
    ],
    scored_count: 3,
    lowest: Some({ label: "Requirement: Hide status", score: dec("92"), }),
    findings: [],
    error_findings: 0,
    container: Some({
      item_id: "add-status",
      label: "add-status",
      outcome: Scored(score=dec("95.54"), grade=A),
      member_count: 4,
      lowest_member_score: Some(dec("85")),
    }),
    rule_problems: [],
    problems: [],
    rubric: sample_rubric(),
  }
}

///|
test "Scoring tab renders worked example with exact scores, lowest part, findings, container, and rubric" {
  let reply = worked_spec_reply("fp-1")
  let section : ScoringSection = ScoringReady({
    reply,
    document_grade: Some("A"),
    target: DocumentTarget(
      text_fingerprint=Some("fp-1"),
      text_line_count=Some(30),
      fingerprint_stale=false,
    ),
  })
  let panel = scoring_dock_panel(section, _ => @cmd.none)
  assert_eq(panel.id, "scoring")
  assert_eq(panel.label, "Scoring")
  assert_eq(panel.count, "")
  let html = @html.div(panel.content).render_to_string()
  assert_true(html.contains("A · 97.17"))
  assert_true(html.contains("Requirement: Show status"))
  assert_true(html.contains("Requirement: Hide status"))
  assert_true(html.contains("Requirement: Refresh status"))
  assert_true(html.contains("lowest 92 (Requirement: Hide status)"))
  assert_true(html.contains("-8"))
  assert_true(html.contains("openspec-requirement-no-scenario"))
  assert_true(html.contains("-0.5"))
  assert_true(html.contains("requirement-scenario-limit"))
  assert_true(html.contains("configuration changed the weight from 0.25"))
  assert_true(html.contains("committed project configuration files"))
  assert_true(html.contains("sha256:0123456789abcdef"))
  assert_true(html.contains("In add-status"))
  assert_true(html.contains("95.54"))
  assert_true(html.contains("data-scoring-line=\"14\""))
  assert_true(html.contains("data-scoring-entry-line=\"20\""))
}

///|
test "Scoring tab renders rule problem with rule name and without rule name before scored parts" {
  let with_rule = {
    ..worked_spec_reply("fp-1"),
    rule_problems: [
      {
        rule: Some("runbook-has-owner"),
        subject: "rules/runbooks.rego",
        message: "step limit reached",
        count: 1,
      },
    ],
  }
  let html_with_rule = scoring_section(
    ScoringReady({
      reply: with_rule,
      document_grade: Some("A"),
      target: DocumentTarget(
        text_fingerprint=Some("fp-1"),
        text_line_count=Some(30),
        fingerprint_stale=false,
      ),
    }),
    _ => @cmd.none,
  ).render_to_string()
  assert_true(
    html_with_rule.contains("1 rule problem. The score is not complete."),
  )
  assert_true(html_with_rule.contains("runbook-has-owner"))
  assert_true(html_with_rule.contains("rules/runbooks.rego"))
  assert_true(html_with_rule.contains("step limit reached"))
  // Rule problems MUST appear before scored parts.
  let rp_idx = html_with_rule.find("mc-scoring-rule-problems").unwrap()
  let part_idx = html_with_rule.find("Requirement: Show status").unwrap()
  assert_true(rp_idx < part_idx)

  // Two rule problems use the plural noun.
  let with_two_rules = {
    ..worked_spec_reply("fp-1"),
    rule_problems: [
      {
        rule: Some("runbook-has-owner"),
        subject: "rules/runbooks.rego",
        message: "step limit reached",
        count: 1,
      },
      {
        rule: Some("runbook-has-owner"),
        subject: "rules/other.rego",
        message: "runtime error",
        count: 1,
      },
    ],
  }
  let html_two_rules = scoring_section(
    ScoringReady({
      reply: with_two_rules,
      document_grade: Some("A"),
      target: DocumentTarget(
        text_fingerprint=Some("fp-1"),
        text_line_count=Some(30),
        fingerprint_stale=false,
      ),
    }),
    _ => @cmd.none,
  ).render_to_string()
  assert_true(
    html_two_rules.contains("2 rule problems. The score is not complete."),
  )

  // File-level problem with no rule name: must not say "a rule did not run".
  let without_rule = {
    ..worked_spec_reply("fp-1"),
    rule_problems: [
      {
        rule: None,
        subject: "rules/runbooks.rego",
        message: "syntax error at line 3",
        count: 1,
      },
    ],
  }
  let html_no_rule = scoring_section(
    ScoringReady({
      reply: without_rule,
      document_grade: Some("A"),
      target: DocumentTarget(
        text_fingerprint=Some("fp-1"),
        text_line_count=Some(30),
        fingerprint_stale=false,
      ),
    }),
    _ => @cmd.none,
  ).render_to_string()
  assert_true(html_no_rule.contains("rules/runbooks.rego"))
  assert_true(html_no_rule.contains("syntax error at line 3"))
  assert_true(html_no_rule.contains("The score is not complete"))
  assert_false(html_no_rule.to_lower().contains("rule did not run"))
}

///|
test "Scoring tab handles unscored document, container view, mounted document, refused, and decode failure" {
  let unscored_reply : @app.ScorecardReply = {
    target: Document(path="docs/guide.md"),
    outcome: Unscored,
    fingerprint: Some("fp-g"),
    entries: [],
    scored_count: 0,
    lowest: None,
    findings: [],
    error_findings: 0,
    container: None,
    rule_problems: [],
    problems: [],
    rubric: sample_rubric(),
  }
  let unscored_panel = scoring_dock_panel(
    ScoringReady({
      reply: unscored_reply,
      document_grade: None,
      target: DocumentTarget(
        text_fingerprint=Some("fp-g"),
        text_line_count=Some(5),
        fingerprint_stale=false,
      ),
    }),
    _ => @cmd.none,
  )
  assert_eq(unscored_panel.count, "")
  let unscored_html = @html.div(unscored_panel.content).render_to_string()
  assert_true(unscored_html.contains("No score"))
  assert_true(unscored_html.contains("No scoring rule selects this document"))
  assert_true(unscored_html.contains("How this score is made"))

  // Container view shows members, lowest member, count, item findings heading, and back control.
  let container_reply : @app.ScorecardReply = {
    target: Item(item_id="add-status"),
    outcome: Scored(score=dec("95.54"), grade=A),
    fingerprint: None,
    entries: [
      {
        label: "proposal.md",
        outcome: Scored(score=dec("85"), grade=B),
        line: None,
        findings: [],
      },
      {
        label: "design.md",
        outcome: Scored(score=dec("100"), grade=A),
        line: None,
        findings: [],
      },
      {
        label: "spec.md",
        outcome: Scored(score=dec("97.17"), grade=A),
        line: None,
        findings: [],
      },
      {
        label: "tasks.md",
        outcome: Scored(score=dec("100"), grade=A),
        line: None,
        findings: [],
      },
    ],
    scored_count: 4,
    lowest: Some({ label: "proposal.md", score: dec("85"), }),
    findings: [
      {
        rule: "change-missing-tasks",
        severity: Warning,
        message: "Change item has an open blocker",
        points: dec("4"),
        document_path: None,
        line: None,
      },
    ],
    error_findings: 0,
    container: None,
    rule_problems: [],
    problems: [],
    rubric: sample_rubric(),
  }
  let container_panel = scoring_dock_panel(
    ScoringReady({
      reply: container_reply,
      document_grade: Some("A"),
      target: ContainerTarget,
    }),
    _ => @cmd.none,
  )
  assert_eq(container_panel.count, "")
  let container_html = @html.div(container_panel.content).render_to_string()
  assert_true(container_html.contains("← Back to document"))
  assert_true(container_html.contains("4 scored members"))
  assert_true(container_html.contains("lowest 85 (proposal.md)"))
  assert_true(container_html.contains("Findings on the item"))
  assert_false(container_html.contains("Findings on the document"))

  // Container Loading, Refused, and DecodeFailed states preserve document grade badge AND back button.
  let container_target : ScoringSectionTarget = ViewingContainer(
    document_grade=Some("B"),
  )
  for
    section in [
      ScoringLoading(target=container_target),
      ScoringRefused("Container unavailable", target=container_target),
      ScoringDecodeFailed(
        sdlc_decode_notice(ReadScorecard),
        target=container_target,
      ),
    ] {
    let p = scoring_dock_panel(section, _ => @cmd.none)
    assert_eq(p.count, "")
    let h = @html.div(p.content).render_to_string()
    assert_true(h.contains("← Back to document"))
  }

  // Mounted document: unavailable, no badge.
  let mount_panel = scoring_dock_panel(ScoringUnavailableMount, _ => @cmd.none)
  assert_eq(mount_panel.count, "")
  assert_true(
    @html.div(mount_panel.content).render_to_string().contains("not available"),
  )

  // Refused document scorecard shows server message, no score, and no back button.
  let refused_html = scoring_section(
    ScoringRefused("Target path escapes workspace", target=ViewingDocument),
    _ => @cmd.none,
  ).render_to_string()
  assert_true(refused_html.contains("Target path escapes workspace"))
  assert_false(refused_html.contains("Document score"))
  assert_false(refused_html.contains("Back to document"))

  // Decode notices name command, ask to load the page again, never claim save failed.
  for
    cmd in [
      SdlcWireCommand::EvaluateWorkspaceSdlc,
      SaveWorkspaceWorkflow,
      ReadScorecard,
    ] {
    let notice = sdlc_decode_notice(cmd)
    assert_true(notice.contains(cmd.wire_name()))
    assert_true(notice.to_lower().contains("load the page again"))
    assert_false(notice.to_lower().contains("save failed"))
    assert_false(notice.to_lower().contains("not saved"))
  }
}

///|
test "Scoring tab uses singular grammar for 1 part, 1 member, and 1 container member" {
  let single_doc_reply : @app.ScorecardReply = {
    target: Document(path="proposal.md"),
    outcome: Scored(score=dec("92"), grade=A),
    fingerprint: Some("fp-1"),
    entries: [
      {
        label: "Only part",
        outcome: Scored(score=dec("92"), grade=A),
        line: Some(1),
        findings: [],
      },
    ],
    scored_count: 1,
    lowest: Some({ label: "Only part", score: dec("92"), }),
    findings: [],
    error_findings: 0,
    container: Some({
      item_id: "solo-change",
      label: "solo-change",
      outcome: Scored(score=dec("92"), grade=A),
      member_count: 1,
      lowest_member_score: Some(dec("92")),
    }),
    rule_problems: [],
    problems: [],
    rubric: sample_rubric(),
  }
  let doc_html = scoring_section(
    ScoringReady({
      reply: single_doc_reply,
      document_grade: Some("A"),
      target: DocumentTarget(
        text_fingerprint=Some("fp-1"),
        text_line_count=Some(5),
        fingerprint_stale=false,
      ),
    }),
    _ => @cmd.none,
  ).render_to_string()
  assert_true(doc_html.contains("1 scored part, lowest 92 (Only part)"))
  assert_true(doc_html.contains("· 1 member, lowest 92"))
  assert_false(doc_html.contains("1 scored parts"))
  assert_false(doc_html.contains("1 members"))

  let single_container_html = scoring_section(
    ScoringReady({
      reply: { ..single_doc_reply, target: Item(item_id="solo-change"), },
      document_grade: Some("A"),
      target: ContainerTarget,
    }),
    _ => @cmd.none,
  ).render_to_string()
  assert_true(
    single_container_html.contains("1 scored member, lowest 92 (Only part)"),
  )
  assert_false(single_container_html.contains("1 scored members"))
}

///|
test "SourceLine smart constructor rejects non-positive lines and maps 1-based to 0-based" {
  let line1 = try! SourceLine(1)
  assert_eq(line1.one_based(), 1)
  assert_eq(line1.zero_based(), 0)
  assert_eq(line1.to_string(), "1")
  let zero_rejected : Bool = match
    (Ok(SourceLine(0)) catch {
      NonPositiveLine(0) => Err(true)
      _ => Err(false)
    }) {
    Err(true) => true
    _ => false
  }
  assert_true(zero_rejected)
  let neg_rejected : Bool = match
    (Ok(SourceLine(-3)) catch {
      NonPositiveLine(-3) => Err(true)
      _ => Err(false)
    }) {
    Err(true) => true
    _ => false
  }
  assert_true(neg_rejected)
}

///|
test "Scoring tab linkability enforces fingerprint equality, presence of line, and line bounds" {
  let no_line_reply : @app.ScorecardReply = {
    target: Document(path="proposal.md"),
    outcome: Scored(score=dec("85"), grade=B),
    fingerprint: Some("fp-p"),
    entries: [
      {
        label: "Scheme part",
        outcome: Scored(score=dec("100"), grade=A),
        line: None,
        findings: [],
      },
    ],
    scored_count: 1,
    lowest: Some({ label: "Scheme part", score: dec("100"), }),
    findings: [
      {
        rule: "dictionary-deprecated-synonym",
        severity: Warning,
        message: "Deprecated synonym CC#",
        points: dec("15"),
        document_path: Some("proposal.md"),
        line: None,
      },
      {
        rule: "out-of-bounds-rule",
        severity: Warning,
        message: "Line past end of file",
        points: dec("5"),
        document_path: Some("proposal.md"),
        line: Some(99),
      },
    ],
    error_findings: 0,
    container: None,
    rule_problems: [],
    problems: [],
    rubric: sample_rubric(),
  }
  let html = scoring_section(
    ScoringReady({
      reply: no_line_reply,
      document_grade: Some("B"),
      target: DocumentTarget(
        text_fingerprint=Some("fp-p"),
        text_line_count=Some(3),
        fingerprint_stale=false,
      ),
    }),
    _ => @cmd.none,
  ).render_to_string()
  // Neither finding (None, line 99 > 3) nor entry (None) becomes a button.
  assert_false(html.contains("data-scoring-line"))
  assert_false(html.contains("data-scoring-entry-line"))
  // Line 99 finding keeps its points and shows its line as text.
  assert_true(html.contains("-5"))
  assert_true(html.contains("L99"))
  assert_true(html.contains("Scheme part"))

  // Unloaded text disables all controls even when lines exist.
  let no_text_html = scoring_section(
    ScoringReady({
      reply: worked_spec_reply("fp-1"),
      document_grade: Some("A"),
      target: DocumentTarget(
        text_fingerprint=None,
        text_line_count=None,
        fingerprint_stale=false,
      ),
    }),
    _ => @cmd.none,
  ).render_to_string()
  assert_false(no_text_html.contains("data-scoring-line"))
  assert_false(no_text_html.contains("data-scoring-entry-line"))

  // Mismatched fingerprint + stale shows notice and no controls.
  let stale_html = scoring_section(
    ScoringReady({
      reply: worked_spec_reply("fp-old"),
      document_grade: Some("A"),
      target: DocumentTarget(
        text_fingerprint=Some("fp-new"),
        text_line_count=Some(30),
        fingerprint_stale=true,
      ),
    }),
    _ => @cmd.none,
  ).render_to_string()
  assert_false(stale_html.contains("data-scoring-line"))
  assert_false(stale_html.contains("data-scoring-entry-line"))
  assert_true(stale_html.contains("The document changed"))
}

///|
test "long Source view keeps a focused line from Scoring tab and lines around it" {
  guard source_kept_lines(700, [], None) is Some(without) else {
    fail("expected long document mask without focus lines")
  }
  guard source_kept_lines(700, [500], None) is Some(kept) else {
    fail("expected long document mask with focused line")
  }
  // Without focused_line, line 500 in a 700-line document is skipped (beyond head 400 and before tail 600).
  assert_false(without[500])
  assert_true(kept[500])
  assert_true(kept[498])
  assert_true(kept[502])
  // And source_view with focused_line=500 renders data-line="500".
  let lines = Array::makei(700, i => "line-\{i + 1}").join("\n")
  let rendered = source_view(
    @text.document_text(lines),
    lang=Markdown,
    label="long.md",
    copy_id="copy-long",
    word_wrap=WordWrap::default(),
    on_toggle_wrap=@cmd.none,
    focused_line=500,
  ).render_to_string()
  assert_true(rendered.contains("data-line=\"500\""))
}

///|
test "scoring findings emit distinct occurrence_index for two findings on the same line and hide enlist on changed fingerprint" {
  let reply : @app.ScorecardReply = {
    target: Document(path="openspec/specs/sample/spec.md"),
    outcome: Scored(score=dec("75"), grade=C),
    fingerprint: Some("sha256:fp-1"),
    entries: [
      {
        label: "Requirement: Auth",
        outcome: Scored(score=dec("75"), grade=C),
        line: Some(10),
        findings: [
          {
            rule: "ears-not-ears",
            severity: Error,
            message: "First EARS violation on line 12",
            points: dec("10"),
            document_path: None,
            line: Some(12),
          },
          {
            rule: "ears-not-ears",
            severity: Error,
            message: "Second EARS violation on line 12",
            points: dec("15"),
            document_path: None,
            line: Some(12),
          },
        ],
      },
    ],
    scored_count: 1,
    lowest: Some({ label: "Requirement: Auth", score: dec("75"), }),
    findings: [],
    error_findings: 2,
    container: None,
    rule_problems: [],
    problems: [],
    rubric: sample_rubric(),
  }
  let fresh_html = scoring_section(
    ScoringReady({
      reply,
      document_grade: Some("C"),
      target: DocumentTarget(
        text_fingerprint=Some("sha256:fp-1"),
        text_line_count=Some(30),
        fingerprint_stale=false,
      ),
    }),
    _ => @cmd.none,
  ).render_to_string()
  assert_true(
    fresh_html.contains("data-enlist-finding=\"ears-not-ears::entry:0::0\""),
  )
  assert_true(
    fresh_html.contains("data-enlist-finding=\"ears-not-ears::entry:0::1\""),
  )
  assert_true(fresh_html.contains("data-finding-fingerprint=\"sha256:fp-1\""))

  // Duplicate-label entries still emit distinct unambiguous entry:<idx> keys.
  let dup_reply : @app.ScorecardReply = {
    ..reply,
    entries: [
      {
        label: "Requirement: Auth",
        outcome: Scored(score=dec("75"), grade=C),
        line: Some(10),
        findings: [
          {
            rule: "ears-not-ears",
            severity: Error,
            message: "First block finding",
            points: dec("10"),
            document_path: None,
            line: Some(12),
          },
        ],
      },
      {
        label: "Requirement: Auth",
        outcome: Scored(score=dec("75"), grade=C),
        line: Some(20),
        findings: [
          {
            rule: "ears-not-ears",
            severity: Error,
            message: "Second block finding",
            points: dec("10"),
            document_path: None,
            line: Some(22),
          },
        ],
      },
    ],
    scored_count: 2,
  }
  let dup_html = scoring_section(
    ScoringReady({
      reply: dup_reply,
      document_grade: Some("C"),
      target: DocumentTarget(
        text_fingerprint=Some("sha256:fp-1"),
        text_line_count=Some(30),
        fingerprint_stale=false,
      ),
    }),
    _ => @cmd.none,
  ).render_to_string()
  assert_true(
    dup_html.contains("data-enlist-finding=\"ears-not-ears::entry:0::0\""),
  )
  assert_true(
    dup_html.contains("data-enlist-finding=\"ears-not-ears::entry:1::0\""),
  )

  // Changed document fingerprint suppresses finding enlist triggers!
  let stale_html = scoring_section(
    ScoringReady({
      reply,
      document_grade: Some("C"),
      target: DocumentTarget(
        text_fingerprint=Some("sha256:fp-changed"),
        text_line_count=Some(30),
        fingerprint_stale=false,
      ),
    }),
    _ => @cmd.none,
  ).render_to_string()
  assert_false(stale_html.contains("data-enlist-finding"))
}
