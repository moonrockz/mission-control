///|
fn authoring_test_ws() -> @app.WorkspaceId raise {
  @app.WorkspaceId("urn:mc:ws:authoring-11223344")
}

///|
test "pack_authoring_context enforces exact UTF-8 byte boundary on Unicode targets and records omitted sections" {
  let target = @app.AgentActionTargetDto::DocumentPath(
    workspace_id="urn:mc:ws:authoring-11223344",
    path="docs/spec.md",
  )
  // Multi-byte Unicode content ("世界" = 6 UTF-8 bytes, "🚀" = 4 UTF-8 bytes)
  let required = "Spec 世界 🚀"
  let prompt = "Improve clarity"
  let rel = @core.AuthoringRelPath("docs/spec.md", Linux)
  let baseline = @core.pack_authoring_context(
    @core.AuthoringContextInput(
      action=AuthorDocument,
      target~,
      target_rel_path=rel,
      prompt~,
      required_content=required,
      optional_sections=[],
      budget_bytes=65_536,
      include_proposal_schema=true,
    ),
  )
  let exact_budget = baseline.used_bytes()

  // Exactly at budget -> succeeds with optional section omitted cleanly.
  let at_budget = @core.pack_authoring_context(
    @core.AuthoringContextInput(
      action=AuthorDocument,
      target~,
      target_rel_path=rel,
      prompt~,
      required_content=required,
      optional_sections=[
        @core.ContextSection(
          name="surrounding-outline",
          content="Extra context bytes",
        ),
      ],
      budget_bytes=exact_budget,
      include_proposal_schema=true,
    ),
  )
  assert_eq(at_budget.used_bytes(), exact_budget)
  assert_eq(at_budget.omitted_sections(), ["surrounding-outline"])
  assert_true(at_budget.output_schema() is Some(_))

  // One UTF-8 byte over budget -> deterministic ContextBudgetExceeded.
  let over_err : @core.ContextPackError? = try {
    let _ = @core.pack_authoring_context(
      @core.AuthoringContextInput(
        action=AuthorDocument,
        target~,
        target_rel_path=rel,
        prompt~,
        required_content=required,
        optional_sections=[],
        budget_bytes=exact_budget - 1,
        include_proposal_schema=true,
      ),
    )
    None
  } catch {
    e => Some(e)
  }
  assert_eq(
    over_err,
    Some(
      @core.ContextBudgetExceeded(
        required_bytes=exact_budget,
        budget_bytes=exact_budget - 1,
      ),
    ),
  )
  // Non-positive budget raises InvalidBudget instead of silently defaulting.
  let bad_budget : @core.ContextPackError? = try {
    let _ = @core.AuthoringContextInput(
      action=AuthorDocument,
      target~,
      target_rel_path=rel,
      prompt~,
      required_content=required,
      budget_bytes=0,
    )
    None
  } catch {
    e => Some(e)
  }
  assert_eq(bad_budget, Some(@core.InvalidBudget(0)))
}

///|
test "extract_single_file_proposal enforces bounds, single-file schema, lexical safety, and action scopes" {
  // 1. Valid structured_output
  let ok_json : Json = {
    "path": "docs/spec.md",
    "content": "# Spec\n\nWHEN ready, the system SHALL respond.\n",
    "summary": "Clarify requirement",
  }
  let ok = @core.extract_single_file_proposal(Some(ok_json), "")
  assert_eq(ok.path().as_str(), "docs/spec.md")
  assert_eq(ok.summary(), "Clarify requirement")
  assert_true(ok.content_digest().has_prefix("fnv1a64:"))

  // 2. Fallback to single fenced json block when structured_output is None
  let answer = "Here is the draft:\n```json\n{\"path\":\"docs/spec.md\",\"content\":\"# Fixed\\n\",\"summary\":\"Fix\"}\n```\n"
  let fb = @core.extract_single_file_proposal(None, answer)
  assert_eq(fb.path().as_str(), "docs/spec.md")
  assert_eq(fb.content(), "# Fixed\n")

  // 3. Reject multi-file edits array
  let multi_err : @core.ProposalParseError? = try {
    let _ = @core.extract_single_file_proposal(
      Some({ "files": [{ "path": "a.md", "content": "x" }] }),
      "",
    )
    None
  } catch {
    e => Some(e)
  }
  assert_true(multi_err is Some(@core.MultipleEditsRefused(_)))

  // 4. Reject oversized payload
  let over_err : @core.ProposalParseError? = try {
    let _ = @core.extract_single_file_proposal(Some(ok_json), "", max_bytes=16)
    None
  } catch {
    e => Some(e)
  }
  assert_true(over_err is Some(@core.OversizedPayload(..)))

  // 5. Reject excessive nesting depth
  let mut deep : Json = Json::number(1.0)
  for _ in 0..<20 {
    deep = { "a": deep }
  }
  let depth_err : @core.ProposalParseError? = try {
    let _ = @core.extract_single_file_proposal(Some(deep), "")
    None
  } catch {
    e => Some(e)
  }
  assert_true(depth_err is Some(@core.DepthExceeded(..)))

  // 6. Reject lexical traversal, .git, ADS colons, Windows reserved names, and case-folded aliases
  let auth_doc = @core.AuthoringRelPath("docs/spec.md", MacOs)
  for
    bad in [
      "../escape.md", ".git/config", "sub/.GIT/hooks/pre-commit", ".git./config",
      "GIT~1/config", "docs/spec.md:ads", "/etc/passwd", "C:\\Windows\\win.ini",
      "\\\\server\\share\\file.md",
    ] {
    let rejected = try {
      ignore(
        @core.check_proposal_in_action_scope(
          AuthorDocument,
          auth_doc,
          bad,
          MacOs,
        ),
      )
      false
    } catch {
      _ => true
    }
    assert_true(rejected, msg=bad)
  }
  for win_bad in ["docs/NUL", "docs/CON.md", "docs/spec.md.", "docs/spec.md "] {
    let rejected = try {
      ignore(@core.AuthoringRelPath(win_bad, Windows))
      false
    } catch {
      @core.WindowsReservedOrTrailingSegment(_) => true
      _ => false
    }
    assert_true(rejected, msg=win_bad)
  }
  // Case-folded alias rejected on case-insensitive hosts
  let alias_err : @core.ScopeError? = try {
    ignore(
      @core.check_proposal_in_action_scope(
        AuthorDocument,
        auth_doc,
        "Docs/Spec.md",
        MacOs,
      ),
    )
    None
  } catch {
    e => Some(e)
  }
  assert_true(alias_err is Some(@core.CaseAliasConflict(..)))
  // In-tree out-of-scope file rejected for AuthorRegoRule
  let auth_rego = @core.AuthoringRelPath("rules/team.rego", Linux)
  let oos_err : @core.ScopeError? = try {
    ignore(
      @core.check_proposal_in_action_scope(
        AuthorRegoRule,
        auth_rego,
        "docs/spec.md",
        Linux,
      ),
    )
    None
  } catch {
    e => Some(e)
  }
  assert_true(oos_err is Some(@core.DisallowedExtension(..)))
  // Lossless UTF-8 rejects malformed bytes while raw_byte_fingerprint hashes exact bytes
  assert_eq(@core.decode_lossless_utf8(b"\xff\xfe"), None)
  assert_eq(@core.decode_lossless_utf8(b"ok"), Some("ok"))
  assert_true(
    @core.raw_byte_fingerprint(b"abc") != @core.raw_byte_fingerprint(b"abd"),
  )
}

///|
test "verify_document_overlay computes coherent before/after overlay scores and matches moved findings" {
  let ws = authoring_test_ws()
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
  // Before: OpenSpec spec with two requirements where Requirement 1 is non-EARS
  // (deduction lowers document score) and Requirement 2 is valid EARS.
  let before_doc =
    #|# Spec
    #|
    #|## Requirements
    #|
    #|### Requirement: Handle timeout
    #|The system handles timeouts nicely.
    #|
    #|#### Scenario: Timeout handled
    #|- **WHEN** a timeout occurs
    #|- **THEN** the system responds
    #|
    #|### Requirement: Emit metric
    #|WHEN a request completes, the system SHALL emit a metric.
    #|
    #|#### Scenario: Metric emitted
    #|- **WHEN** a request completes
    #|- **THEN** a metric is recorded
    #|
  // After: Requirement 1 rewritten in EARS form with extra blank lines (shifting lines)
  let after_doc =
    #|# Spec
    #|
    #|## Requirements
    #|
    #|
    #|### Requirement: Handle timeout
    #|WHEN a timeout occurs, the system SHALL return a timeout error.
    #|
    #|#### Scenario: Timeout handled
    #|- **WHEN** a timeout occurs
    #|- **THEN** the system responds
    #|
    #|### Requirement: Emit metric
    #|WHEN a request completes, the system SHALL emit a metric.
    #|
    #|#### Scenario: Metric emitted
    #|- **WHEN** a request completes
    #|- **THEN** a metric is recorded
    #|
  let target_path = "openspec/specs/demo/spec.md"
  let before_snap = @core.OverlayBundleSnapshot(
    root_rel="openspec",
    label="openspec",
    files=[(target_path, before_doc)],
    plan=root_plan,
  )
  let after_snap = @core.OverlayBundleSnapshot(
    root_rel="openspec",
    label="openspec",
    files=[(target_path, after_doc)],
    plan=root_plan,
  )
  let outcome = @core.verify_document_overlay(
    workspace=ws,
    target_rel_path=target_path,
    proposed_content=after_doc,
    root_plan~,
    bundles=[before_snap],
  )
  // Verify exact parity with evaluating the post-edit document directly
  let disk_outcome = @core.verify_document_overlay(
    workspace=ws,
    target_rel_path=target_path,
    proposed_content=after_doc,
    root_plan~,
    bundles=[after_snap],
  )
  assert_eq(outcome.report.status, disk_outcome.report.status)
  assert_eq(outcome.admission, Eligible)
  guard outcome.report.score_delta is Some(sd) else {
    fail(
      "expected exact ScoreDelta, report=\{@debug.to_string(outcome.report)}",
    )
  }
  let before_d = @numerics.Decimal(sd.before)
  let after_d = @numerics.Decimal(sd.after)
  let delta_d = @numerics.Decimal(sd.delta)
  assert_eq(after_d.sub(before_d), delta_d)
  assert_true(
    after_d > before_d,
    msg="before=\{sd.before} after=\{sd.after} delta=\{sd.delta} resolved=\{sd.resolved_findings}",
  )
  assert_true(sd.resolved_findings >= 1)
  assert_eq(sd.new_findings, 0)
}

///|
test "verify_rego_rule_overlay distinguishes Passed, Failed, NoTests, SkippedOnly, TooLarge, and BudgetTruncated" {
  let valid_rego =
    #|package mc.rules.demo
    #|
    #|# METADATA
    #|# scope: rule
    #|# description: Flags bad inputs in documents.
    #|# custom:
    #|#   okf:
    #|#     rule: demo-bad-input
    #|#     severity: warn
    #|deny contains msg if {
    #|  input.bad == true
    #|  msg := {"path": "doc.md", "message": "bad input"}
    #|}
    #|
  let pass_test =
    #|package mc.rules.demo_test
    #|
    #|import data.mc.rules.demo
    #|
    #|test_allows_clean if {
    #|  count(demo.deny) == 0 with input as {"bad": false}
    #|}
    #|
  let fail_test =
    #|package mc.rules.demo_test
    #|
    #|import data.mc.rules.demo
    #|
    #|test_fails if {
    #|  count(demo.deny) == 99 with input as {"bad": false}
    #|}
    #|
  let skip_test =
    #|package mc.rules.demo_test
    #|
    #|todo_test_skipped if {
    #|  true
    #|}
    #|
  // 1. Passing suite
  let pass_res = @core.verify_rego_rule_overlay(
    Read(
      path="rules/demo.rego",
      is_rego=true,
      raw_text=valid_rego,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Loaded(
        path="rules/demo_test.rego",
        raw_text=pass_test,
      ),
    ),
  )
  assert_eq(pass_res.report.status, Passed)
  assert_eq(pass_res.admission, Eligible)

  // 2. Failing sibling test -> Failed + BlockedByVerification
  let fail_res = @core.verify_rego_rule_overlay(
    Read(
      path="rules/demo.rego",
      is_rego=true,
      raw_text=valid_rego,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Loaded(
        path="rules/demo_test.rego",
        raw_text=fail_test,
      ),
    ),
  )
  assert_eq(fail_res.report.status, Failed)
  assert_true(fail_res.admission is BlockedByVerification(..))

  // 3. NoTests -> PassedWithWarnings (never silent Passed)
  let no_tests_res = @core.verify_rego_rule_overlay(
    Read(
      path="rules/demo.rego",
      is_rego=true,
      raw_text=valid_rego,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Absent,
    ),
  )
  assert_eq(no_tests_res.report.status, PassedWithWarnings)
  assert_true(
    no_tests_res.report.checks.iter().any(c => c.id == "rego.tests.no_tests"),
  )

  // 4. SkippedOnly -> PassedWithWarnings with rego.tests.skipped_only
  let skip_res = @core.verify_rego_rule_overlay(
    Read(
      path="rules/demo.rego",
      is_rego=true,
      raw_text=valid_rego,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Loaded(
        path="rules/demo_test.rego",
        raw_text=skip_test,
      ),
    ),
  )
  assert_eq(skip_res.report.status, PassedWithWarnings)
  assert_true(
    skip_res.report.checks.iter().any(c => c.id == "rego.tests.skipped_only"),
  )

  // 5. Pack 1 byte over 262,144-byte admission limit -> Failed + BlockedByVerification
  let too_large_res = @core.verify_rego_rule_overlay(
    TooLarge(
      path="rules/huge.yaml",
      is_rego=false,
      size_bytes=262_145L,
      limit_bytes=262_144L,
    ),
  )
  assert_eq(too_large_res.report.status, Failed)
  assert_true(too_large_res.admission is BlockedByVerification(..))

  // 6. BudgetTruncated (step budget exhausted) -> Failed + BlockedByVerification
  let tiny_limits = @core.RulePlanLimits(max_rego_test_steps=0L)
  let trunc_res = @core.verify_rego_rule_overlay(
    Read(
      path="rules/demo.rego",
      is_rego=true,
      raw_text=valid_rego,
      admission_refusal=None,
      fixtures=[],
      companion_rego_test=Loaded(
        path="rules/demo_test.rego",
        raw_text=pass_test,
      ),
    ),
    limits=tiny_limits,
  )
  assert_eq(trunc_res.report.status, Failed)
  assert_true(trunc_res.admission is BlockedByVerification(..))
  assert_true(
    trunc_res.report.checks
    .iter()
    .any(c => c.id == "rego.tests.budget_truncated"),
  )
}

///|
test "verify_data_dictionary_overlay parses Turtle with violated SHACL shape and reports ShaclConformanceNotEvaluated" {
  let ws = authoring_test_ws()
  let intent : @app.WorkspaceIntent = {
    workspace: ws,
    items: [],
    specs: [],
    diagnostics: [],
  }
  // Valid Turtle declaring a SHACL shape plus a data triple violating minCount 1
  let shacl_ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix sh: <http://www.w3.org/ns/shacl#> .
    #|@prefix ex: <https://example.org/dict/> .
    #|
    #|ex:Order a skos:Concept ;
    #|  skos:prefLabel "Order" ;
    #|  skos:definition "A customer purchase order." .
    #|
    #|ex:OrderShape a sh:NodeShape ;
    #|  sh:targetClass ex:Order ;
    #|  sh:property [ sh:path ex:requiredField ; sh:minCount 1 ] .
    #|
    #|ex:badOrder a ex:Order .
    #|
  let ok = @core.verify_data_dictionary_overlay(
    target_rel_path=".mission-control/dictionary/local.ttl",
    proposed_content=shacl_ttl,
    intent~,
  )
  assert_eq(ok.admission, Eligible)
  assert_eq(ok.report.status, PassedWithWarnings)
  assert_true(
    ok.report.checks
    .iter()
    .any(c => {
      c.id == "rdf.shacl_conformance_not_evaluated" &&
      c.message.contains("ShaclConformanceNotEvaluated")
    }),
  )

  // Invalid Turtle -> Failed + BlockedByVerification
  let bad = @core.verify_data_dictionary_overlay(
    target_rel_path=".mission-control/dictionary/local.ttl",
    proposed_content="@prefix broken <nope",
    intent~,
  )
  assert_eq(bad.report.status, Failed)
  assert_true(bad.admission is BlockedByVerification(..))
}

///|
test "diff_checkout_manifests isolates turn changes from pre-existing dirty files and detects renames" {
  let pre : Map[String, String] = Map([
    ("dirty-untouched.md", "fnv1a64:0001:10"),
    ("edited.md", "fnv1a64:0002:20"),
    ("old-name.md", "fnv1a64:0003:30"),
    ("removed.md", "fnv1a64:0004:40"),
  ])
  let post : Map[String, String] = Map([
    ("dirty-untouched.md", "fnv1a64:0001:10"),
    ("edited.md", "fnv1a64:0099:25"),
    ("new-name.md", "fnv1a64:0003:30"),
    ("untracked-new.md", "fnv1a64:0005:50"),
  ])
  let shared_diff = @core.diff_checkout_manifests(pre, post)
  assert_eq(shared_diff.label(), "observed workspace changes")
  assert_eq(shared_diff.origin(), ObservedWorkspaceChanges)
  assert_eq(shared_diff.status(), Complete)
  assert_eq(shared_diff.changes().length(), 4)
  assert_false(
    shared_diff
    .changes()
    .iter()
    .any(c => @debug.to_string(c).contains("dirty-untouched.md")),
  )
  assert_true(
    shared_diff
    .changes()
    .contains(
      Renamed(
        from_path="old-name.md",
        to_path="new-name.md",
        fingerprint="fnv1a64:0003:30",
      ),
    ),
  )
  assert_true(
    shared_diff
    .changes()
    .contains(Added(path="untracked-new.md", fingerprint="fnv1a64:0005:50")),
  )
  assert_true(
    shared_diff
    .changes()
    .contains(Deleted(path="removed.md", fingerprint="fnv1a64:0004:40")),
  )
  assert_true(
    shared_diff
    .changes()
    .contains(
      Modified(
        path="edited.md",
        before_fingerprint="fnv1a64:0002:20",
        after_fingerprint="fnv1a64:0099:25",
      ),
    ),
  )
  let wt_diff = @core.diff_checkout_manifests(
    pre,
    post,
    origin=IsolatedWorktreeChanges,
    status=Truncated(limit=2000),
  )
  assert_eq(wt_diff.label(), "isolated worktree changes")
  assert_eq(wt_diff.status(), Truncated(limit=2000))
}

///|
test "verify_document_overlay worked case computes exact 92.5 -> 93.75 delta = 1.25 and prevents bundle prefix collisions" {
  let ws = authoring_test_ws()
  let rn = (s : String) => {
    @knowledge.RuleName(s) catch {
      _ => abort("valid rule")
    }
  }
  let pts = (s : String) => {
    @knowledge.Points(s) catch {
      _ => abort("valid pts")
    }
  }
  let dec = (s : String) => {
    @numerics.Decimal(s) catch {
      _ => abort("valid dec")
    }
  }
  // Custom rules reproducing the exact worked spec scenario:
  // Part 1 starts at 90 (2.5pt EARS deduction + 7.5pt advisory), Part 2 at 95 (5pt advisory).
  // Mean before = (90 + 95) / 2 = 92.5.
  // Clearing the 2.5pt finding raises Part 1 to 92.5 -> mean after = (92.5 + 95) / 2 = 93.75, delta = 1.25.
  let find_line = (doc : @okf.Document, needle : String) => {
    let mut ln = 1
    for raw in doc.text().split("\n") {
      if raw.to_owned().contains(needle) {
        return Some(ln)
      }
      ln += 1
    }
    None
  }
  let select_req_parts = (view : @view.ResourceView, _text : @text.DocumentText) => {
    let keys : Array[@view.PartKey] = []
    for p in view.outline().all_parts() {
      if p.title() is Some(t) && t.has_prefix("Requirement:") {
        keys.push(p.key())
      }
    }
    if keys.is_empty() {
      @knowledge.Selection::NotSelected
    } else {
      let rest : Array[@view.PartKey] = []
      for i = 1; i < keys.length(); i = i + 1 {
        rest.push(keys[i])
      }
      @knowledge.Selection::Parts(@knowledge.PartKeys(keys[0], rest=rest[:]))
    }
  }
  let make_needle_rule = (
    name : String,
    needle : String,
    message : String,
    weight : String,
  ) => {
    @knowledge.Rule(rn(name), Warning, ctx => {
      let out : Array[@knowledge.Issue] = []
      for bundle in ctx.knowledge.bundles() {
        for doc in bundle.documents() {
          if find_line(doc, needle) is Some(line) {
            out.push(@knowledge.Issue::at(bundle, doc, message, line~))
          }
        }
      }
      out
    })
    .with_weight(pts(weight))
    .with_scored_parts(select_req_parts)
  }
  let r_ears_25 = make_needle_rule(
    "worked-ears-deduction", "FIX_ME_EARS", "Requirement is not in EARS form", "2.5",
  )
  let r_part1_75 = make_needle_rule(
    "worked-part1-note", "KEEP_PART1_75", "Part 1 advisory note", "7.5",
  )
  let r_part2_5 = make_needle_rule(
    "worked-part2-note", "KEEP_PART2_5", "Part 2 advisory note", "5",
  )
  let worked_set = @knowledge.RuleSet("worked", [
    r_ears_25, r_part1_75, r_part2_5,
  ])
  let empty_policy = @core.build_server_policy_layer(
    @packs.KbSettings::empty(),
    openspec=@openspec.OpenSpecProfile(),
    dictionary=@core.DictionaryProfile(findings=[], audited_paths=[]),
  )
  let root_plan = @packs.RulePlan::merge([worked_set], empty_policy, [])
  let before_doc =
    #|# Worked Spec
    #|
    #|## Requirements
    #|
    #|### Requirement: First Part
    #|WHEN triggered, the system SHALL handle FIX_ME_EARS and KEEP_PART1_75.
    #|
    #|#### Scenario: First
    #|- **WHEN** triggered
    #|- **THEN** handled
    #|
    #|### Requirement: Second Part
    #|WHEN triggered, the system SHALL handle KEEP_PART2_5.
    #|
    #|#### Scenario: Second
    #|- **WHEN** triggered
    #|- **THEN** handled
    #|
  let after_doc = before_doc.replace(old="FIX_ME_EARS", new="CLEAN_EARS")
  let target_path = "openspec/specs/worked/spec.md"
  let snap = @core.OverlayBundleSnapshot(
    root_rel="openspec",
    label="openspec",
    files=[
      (target_path, before_doc),
      ("openspec/README.md", "# Bundle Readme\n"),
    ],
    plan=root_plan,
  )
  let outcome = @core.verify_document_overlay(
    workspace=ws,
    target_rel_path=target_path,
    proposed_content=after_doc,
    root_plan~,
    bundles=[snap],
  )
  assert_eq(outcome.admission, Eligible)
  guard outcome.report.score_delta is Some(sd) else {
    fail("expected exact worked ScoreDelta")
  }
  assert_eq(sd.before, "92.5")
  assert_eq(sd.after, "93.75")
  assert_eq(sd.delta, "1.25")
  assert_eq(sd.resolved_findings, 1)
  assert_eq(sd.new_findings, 0)

  // Verify action-specific ResolveFindings packer embeds exact finding weight and excerpt.
  let finding_ctx = @core.ResolvedFindingContext(
    rule_id="worked-ears-deduction",
    part_label="Requirement: First Part",
    message="Requirement is not in EARS form",
    points=dec("2.5"),
    line=Some(6),
    part_excerpt="6: WHEN triggered, the system SHALL handle FIX_ME_EARS.",
  )
  let packed = @core.pack_resolve_findings_context(
    target=FindingRef(
      workspace_id=ws.to_string(),
      document_path=target_path,
      document_fingerprint="fnv1a64:1:10",
      rule_id="worked-ears-deduction",
      part_id_or_ordinal="Requirement: First Part",
      occurrence_index=0,
    ),
    target_rel_path=@core.AuthoringRelPath(target_path, Linux),
    prompt="Resolve finding",
    finding=finding_ctx,
    full_document=before_doc,
  )
  assert_true(packed.system_context().contains("2.5 points"))
  assert_true(packed.system_context().contains("FIX_ME_EARS"))
}

///|
test "verify_rego_rule_overlay: a pack with more test cases of an extension than the load limit is a failed suite, not a truncated one" {
  // The verification runs without extensions. Each of the 33 test cases names an
  // extension, which is unavailable, so each one is an error.
  let yaml = rtc_check_pack +
    rtc_tests(
      "release-note-fix-has-ticket",
      Array::make(33, ("fixtures/open", [])),
    )
  let result = @core.verify_rego_rule_overlay(
    Read(
      path="rules/notes.yaml",
      is_rego=false,
      raw_text=yaml,
      admission_refusal=None,
      fixtures=[("fixtures/open", rtc_fixture([("1.4", "PAY-2000")]))],
      companion_rego_test=Absent,
    ),
  )
  let ids = result.report.checks.iter().map(check => check.id).collect()
  assert_eq(result.report.status, Failed)
  assert_true(ids.contains("rego.tests.failed"), msg=@debug.to_string(ids))
  assert_false(
    ids.contains("rego.tests.budget_truncated"),
    msg=@debug.to_string(ids),
  )
}
