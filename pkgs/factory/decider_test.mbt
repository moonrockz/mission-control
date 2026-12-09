///|
fn txt(s : String) -> @factory.NonEmptyText raise {
  @factory.NonEmptyText(s)
}

///|
fn open_event(
  required_checks~ : Array[String] = ["lint", "test:wasm"],
  threshold~ : Int32 = 2,
) -> @factory.FactoryEvent raise {
  let checks : Array[@factory.CheckName] = []
  for name in required_checks {
    checks.push(@factory.CheckName(name))
  }
  ChangeOpened(
    change_id=@factory.ChangeId("add-widget"),
    base_branch=@factory.BranchName("main"),
    openspec_change=Some(@factory.ChangeId("add-widget")),
    required_checks=@factory.RequiredCheckSet(ReadOnlyArray::from_array(checks)),
    loop_threshold=@factory.LoopThreshold(threshold),
  )
}

///|
test "BDD: change lifecycle opens, closes, and rejects writes after terminal close" {
  let decider = @factory.factory_decider()
  let open = open_event()
  let rev = @factory.Revision("8cc9c3a")
  @eventing_testing.given(decider, [])
  .when(
    OpenChange(
      change_id=@factory.ChangeId("add-widget"),
      base_branch=@factory.BranchName("main"),
      openspec_change=Some(@factory.ChangeId("add-widget")),
      required_checks=@factory.RequiredCheckSet([
        @factory.CheckName("lint"),
        @factory.CheckName("test:wasm"),
      ]),
      loop_threshold=@factory.LoopThreshold::default(),
    ),
  )
  .then_events([open])
  let closed = @factory.FactoryEvent::ChangeClosed(
    outcome=Merged(commit=rev, pr_url=Some("https://example.invalid/pr/1")),
  )
  let when_closed = @eventing_testing.given(decider, [open]).when(
    CloseChange(
      outcome=Merged(commit=rev, pr_url=Some("https://example.invalid/pr/1")),
    ),
  )
  when_closed.then_events([closed])
  assert_true(when_closed.is_terminal())
  @eventing_testing.given(decider, [open, closed])
  .when(
    OpenSituation(
      situation_id=@factory.SituationId("s1"),
      kind=Blocker,
      summary=txt("late blocker"),
      input_digest=@factory.InputDigest("d1"),
      check_name=None,
    ),
  )
  .then_rejected(ChangeAlreadyClosed)
}

///|
test "BDD (P1-6): scope-bound one-review limit, single-use override, new scope, and owner allow-list" {
  let owner = @factory.OwnerIdentity("damian")
  let outsider = @factory.OwnerIdentity("outsider")
  let policy = @factory.OwnerPolicy::AllowList(owners=[owner])
  let decider = @factory.factory_decider(owner_policy=policy)
  let open = open_event()
  let scope1 = @factory.ReviewScopeId("stage-1")
  let scope2 = @factory.ReviewScopeId("stage-2")
  let reviewer = @factory.ReviewerIdentity("codex-reviewer")
  let first_review = @factory.FactoryEvent::ReviewRecorded(
    review_id=@factory.ReviewId("rev-1"),
    kind=Code,
    scope_id=scope1,
    revision=@factory.Revision("aaa111"),
    reviewer~,
    findings=[],
  )
  // Routine correction changes revision in SAME scope -> still rejected
  @eventing_testing.given(decider, [open, first_review])
  .when(
    RecordReview(
      review_id=@factory.ReviewId("rev-2"),
      kind=Code,
      scope_id=scope1,
      revision=@factory.Revision("bbb222"),
      reviewer~,
      findings=[],
    ),
  )
  .then_rejected(ReviewBudgetReached(kind=Code, scope_id=scope1))
  // Unauthorized owner rejected
  @eventing_testing.given(decider, [open, first_review])
  .when(
    AuthorizeAdditionalReview(
      kind=Code,
      scope_id=scope1,
      authorized_by=outsider,
      reason=txt("wants another round"),
    ),
  )
  .then_rejected(UnauthorizedOwner(owner=outsider))
  // Added work in a new scope (stage-2) gets its first review without override
  let scope2_review = @factory.FactoryEvent::ReviewRecorded(
    review_id=@factory.ReviewId("rev-scope2"),
    kind=Code,
    scope_id=scope2,
    revision=@factory.Revision("ccc333"),
    reviewer~,
    findings=[],
  )
  @eventing_testing.given(decider, [open, first_review])
  .when(
    RecordReview(
      review_id=@factory.ReviewId("rev-scope2"),
      kind=Code,
      scope_id=scope2,
      revision=@factory.Revision("ccc333"),
      reviewer~,
      findings=[],
    ),
  )
  .then_events([scope2_review])
  // Authorization for (Code, stage-1) CANNOT authorize stage-2
  let auth_scope1 = @factory.FactoryEvent::AdditionalReviewAuthorized(
    kind=Code,
    scope_id=scope1,
    authorized_by=owner,
    reason=txt("re-check after refactor"),
  )
  @eventing_testing.given(decider, [
    open, first_review, scope2_review, auth_scope1,
  ])
  .when(
    RecordReview(
      review_id=@factory.ReviewId("rev-scope2-dup"),
      kind=Code,
      scope_id=scope2,
      revision=@factory.Revision("ddd444"),
      reviewer~,
      findings=[],
    ),
  )
  .then_rejected(ReviewBudgetReached(kind=Code, scope_id=scope2))
  // Single-use: second review of stage-1 succeeds, third is rejected
  let second_review_s1 = @factory.FactoryEvent::ReviewRecorded(
    review_id=@factory.ReviewId("rev-s1-2"),
    kind=Code,
    scope_id=scope1,
    revision=@factory.Revision("eee555"),
    reviewer~,
    findings=[],
  )
  @eventing_testing.given(decider, [open, first_review, auth_scope1])
  .when(
    RecordReview(
      review_id=@factory.ReviewId("rev-s1-2"),
      kind=Code,
      scope_id=scope1,
      revision=@factory.Revision("eee555"),
      reviewer~,
      findings=[],
    ),
  )
  .then_events([second_review_s1])
  @eventing_testing.given(decider, [
    open, first_review, auth_scope1, second_review_s1,
  ])
  .when(
    RecordReview(
      review_id=@factory.ReviewId("rev-s1-3"),
      kind=Code,
      scope_id=scope1,
      revision=@factory.Revision("fff666"),
      reviewer~,
      findings=[],
    ),
  )
  .then_rejected(ReviewBudgetReached(kind=Code, scope_id=scope1))
}

///|
test "BDD (P1-5, CR-1, CR-4, CR-6): finding closure, reproduction provenance, spec errors, and stale-closure refresh" {
  let decider = @factory.factory_decider()
  let open = open_event(required_checks=["test:parser"])
  let f1_id = @factory.FindingId("F1")
  let f2_id = @factory.FindingId("F2")
  let parser_check = @factory.CheckName("test:parser")
  let proof_check = @factory.CheckName("prove:inv")
  let cli_check = @factory.CheckName("test:cli")
  let ob1 = @factory.ObligationId("inv-1")
  let ob2 = @factory.ObligationId("inv-2")
  let review = @factory.FactoryEvent::ReviewRecorded(
    review_id=@factory.ReviewId("adv-1"),
    kind=Adversarial,
    scope_id=@factory.ReviewScopeId("proposal"),
    revision=@factory.Revision("r1"),
    reviewer=@factory.ReviewerIdentity("codex"),
    findings=[
      @factory.FindingOpened(
        finding_id=f1_id,
        severity=Blocker,
        required_evidence=Behavioral(require_reproduction=true),
        expected_check=Some(parser_check),
        closure_condition=txt("regression fails before fix and passes after"),
        summary=txt("parser accepts invalid input"),
      ),
      @factory.FindingOpened(
        finding_id=f2_id,
        severity=Blocker,
        required_evidence=Proof(obligation=ob1),
        closure_condition=txt("discharge inv-1 proof obligation"),
        summary=txt("invariant unproved"),
      ),
    ],
  )
  let d1 = @factory.InputDigest("d1")
  let d2 = @factory.InputDigest("d2")
  let inputs_d1 = @factory.CurrentInputs([
    (parser_check, d1),
    (proof_check, d1),
    (cli_check, d1),
  ])
  let inputs_d2 = @factory.CurrentInputs([
    (parser_check, d2),
    (proof_check, d2),
    (cli_check, d1),
  ])
  let ev_struct = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-struct"),
    check_name=parser_check,
    kind=Structural,
    revision=@factory.Revision("r1"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="openspec validate",
    addresses_findings=[f1_id],
    addresses_situations=[],
    outcome=Passed,
  )
  let ev_unrelated = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-unrelated"),
    check_name=parser_check,
    kind=Behavioral(reproduced_before_fix=None),
    revision=@factory.Revision("r1"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="moon test",
    addresses_findings=[],
    addresses_situations=[],
    outcome=Passed,
  )
  let ev_wrong_check = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-wrong-check"),
    check_name=cli_check,
    kind=Behavioral(reproduced_before_fix=None),
    revision=@factory.Revision("r1"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="moon test cli",
    addresses_findings=[f1_id],
    addresses_situations=[],
    outcome=Passed,
  )
  // CR-4: An unrelated failed behavioral run (wrong check / does not address F1) cannot satisfy reproduction
  let ev_unrelated_fail = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-unrelated-fail"),
    check_name=cli_check,
    kind=Behavioral(reproduced_before_fix=None),
    revision=@factory.Revision("r1"),
    input_digest=@factory.InputDigest("d0"),
    target_env="macos-arm64",
    command_or_location="moon test cli",
    addresses_findings=[],
    addresses_situations=[],
    outcome=Failed(detail="unrelated cli failure"),
  )
  let ev_fix_bad_repro = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-fix-bad-repro"),
    check_name=parser_check,
    kind=Behavioral(
      reproduced_before_fix=Some(@factory.EvidenceId("ev-unrelated-fail")),
    ),
    revision=@factory.Revision("r2"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="moon test parser",
    addresses_findings=[f1_id],
    addresses_situations=[],
    outcome=Passed,
  )
  let ev_repro = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-repro"),
    check_name=parser_check,
    kind=Behavioral(reproduced_before_fix=None),
    revision=@factory.Revision("r1"),
    input_digest=@factory.InputDigest("d0"),
    target_env="macos-arm64",
    command_or_location="moon test parser",
    addresses_findings=[f1_id],
    addresses_situations=[],
    outcome=Failed(detail="reproduced defect"),
  )
  let ev_fix = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-fix"),
    check_name=parser_check,
    kind=Behavioral(reproduced_before_fix=Some(@factory.EvidenceId("ev-repro"))),
    revision=@factory.Revision("r2"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="moon test parser",
    addresses_findings=[f1_id],
    addresses_situations=[],
    outcome=Passed,
  )
  let ev_proof_unresolved = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-proof-bad"),
    check_name=proof_check,
    kind=Proof(obligation=ob1),
    revision=@factory.Revision("r2"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="moon prove",
    addresses_findings=[f2_id],
    addresses_situations=[],
    outcome=Unresolved(reason="solver timeout"),
  )
  let ev_proof_wrong_ob = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-proof-ob2"),
    check_name=proof_check,
    kind=Proof(obligation=ob2),
    revision=@factory.Revision("r2"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="moon prove",
    addresses_findings=[f2_id],
    addresses_situations=[],
    outcome=Passed,
  )
  let ev_proof_ok = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-proof-ok"),
    check_name=proof_check,
    kind=Proof(obligation=ob1),
    revision=@factory.Revision("r2"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="moon prove",
    addresses_findings=[f2_id],
    addresses_situations=[],
    outcome=Passed,
  )
  let history : ReadOnlyArray[@factory.FactoryEvent] = [
    open, review, ev_struct, ev_unrelated, ev_wrong_check, ev_unrelated_fail, ev_fix_bad_repro,
    ev_repro, ev_fix, ev_proof_unresolved, ev_proof_wrong_ob, ev_proof_ok,
  ]
  // Structural cannot close Behavioral
  @eventing_testing.given(decider, history)
  .when(
    CloseFinding(
      finding_id=f1_id,
      evidence_id=@factory.EvidenceId("ev-struct"),
      current_inputs=inputs_d1,
      note="try structural",
    ),
  )
  .then_rejected(
    InsufficientEvidenceKind(
      finding_id=f1_id,
      evidence_id=@factory.EvidenceId("ev-struct"),
    ),
  )
  // Unrelated evidence and wrong check both return EvidenceDoesNotAddressFinding (CR-6)
  @eventing_testing.given(decider, history)
  .when(
    CloseFinding(
      finding_id=f1_id,
      evidence_id=@factory.EvidenceId("ev-unrelated"),
      current_inputs=inputs_d1,
      note="try unrelated",
    ),
  )
  .then_rejected(
    EvidenceDoesNotAddressFinding(
      finding_id=f1_id,
      evidence_id=@factory.EvidenceId("ev-unrelated"),
    ),
  )
  @eventing_testing.given(decider, history)
  .when(
    CloseFinding(
      finding_id=f1_id,
      evidence_id=@factory.EvidenceId("ev-wrong-check"),
      current_inputs=inputs_d1,
      note="try wrong check",
    ),
  )
  .then_rejected(
    EvidenceDoesNotAddressFinding(
      finding_id=f1_id,
      evidence_id=@factory.EvidenceId("ev-wrong-check"),
    ),
  )
  // CR-4: Unrelated failure rejected as reproduction reference
  @eventing_testing.given(decider, history)
  .when(
    CloseFinding(
      finding_id=f1_id,
      evidence_id=@factory.EvidenceId("ev-fix-bad-repro"),
      current_inputs=inputs_d1,
      note="try unrelated repro",
    ),
  )
  .then_rejected(
    InvalidReproductionReference(
      reproduction_id=@factory.EvidenceId("ev-unrelated-fail"),
    ),
  )
  // CR-6: Unresolved proof and wrong-obligation proof both return InsufficientEvidenceKind
  @eventing_testing.given(decider, history)
  .when(
    CloseFinding(
      finding_id=f2_id,
      evidence_id=@factory.EvidenceId("ev-proof-bad"),
      current_inputs=inputs_d1,
      note="undischarged",
    ),
  )
  .then_rejected(
    InsufficientEvidenceKind(
      finding_id=f2_id,
      evidence_id=@factory.EvidenceId("ev-proof-bad"),
    ),
  )
  @eventing_testing.given(decider, history)
  .when(
    CloseFinding(
      finding_id=f2_id,
      evidence_id=@factory.EvidenceId("ev-proof-ob2"),
      current_inputs=inputs_d1,
      note="wrong ob",
    ),
  )
  .then_rejected(
    InsufficientEvidenceKind(
      finding_id=f2_id,
      evidence_id=@factory.EvidenceId("ev-proof-ob2"),
    ),
  )
  // CR-1: Ready -> StaleClosureEvidence -> Ready (and unrelated pass leaves finding blocked)
  let close_f1 = @factory.FactoryEvent::FindingClosed(
    finding_id=f1_id,
    evidence_id=@factory.EvidenceId("ev-fix"),
    note="regression verified",
  )
  let close_f2 = @factory.FactoryEvent::FindingClosed(
    finding_id=f2_id,
    evidence_id=@factory.EvidenceId("ev-proof-ok"),
    note="proof discharged",
  )
  let closed_events = history.iter().collect()
  closed_events.push(close_f1)
  closed_events.push(close_f2)
  let state_ready = decider.fold(ReadOnlyArray::from_array(closed_events))
  assert_eq(@factory.evaluate_readiness(state_ready, inputs_d1), Ready)
  // Move inputs to d2 -> StaleClosureEvidence blocks readiness
  match @factory.evaluate_readiness(state_ready, inputs_d2) {
    Blocked(reasons~) =>
      assert_true(
        reasons
        .iter()
        .any(r => {
          r is StaleClosureEvidence(finding_id~, ..) && finding_id == f1_id
        }),
      )
    Ready => fail("expected StaleClosureEvidence on d2")
  }
  // An unrelated fresh pass on d2 does NOT clear StaleClosureEvidence
  let ev_unrelated_d2 = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-unrelated-d2"),
    check_name=parser_check,
    kind=Behavioral(reproduced_before_fix=Some(@factory.EvidenceId("ev-repro"))),
    revision=@factory.Revision("r3"),
    input_digest=d2,
    target_env="macos-arm64",
    command_or_location="moon test parser",
    addresses_findings=[],
    addresses_situations=[],
    outcome=Passed,
  )
  let with_unrelated_d2 = closed_events.copy()
  with_unrelated_d2.push(ev_unrelated_d2)
  let state_still_stale = decider.fold(
    ReadOnlyArray::from_array(with_unrelated_d2),
  )
  match @factory.evaluate_readiness(state_still_stale, inputs_d2) {
    Blocked(reasons~) =>
      assert_true(
        reasons
        .iter()
        .any(r => {
          r is StaleClosureEvidence(finding_id~, ..) && finding_id == f1_id
        }),
      )
    Ready => fail("unrelated pass on d2 must leave F1 blocked")
  }
  // Fresh qualifying evidence on d2 addressing F1 and F2 restores Ready (and allows refreshing CloseFinding)
  let ev_fix_d2 = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-fix-d2"),
    check_name=parser_check,
    kind=Behavioral(reproduced_before_fix=Some(@factory.EvidenceId("ev-repro"))),
    revision=@factory.Revision("r3"),
    input_digest=d2,
    target_env="macos-arm64",
    command_or_location="moon test parser",
    addresses_findings=[f1_id],
    addresses_situations=[],
    outcome=Passed,
  )
  let ev_proof_d2 = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-proof-d2"),
    check_name=proof_check,
    kind=Proof(obligation=ob1),
    revision=@factory.Revision("r3"),
    input_digest=d2,
    target_env="macos-arm64",
    command_or_location="moon prove",
    addresses_findings=[f2_id],
    addresses_situations=[],
    outcome=Passed,
  )
  let refreshed_events = closed_events.copy()
  refreshed_events.push(ev_fix_d2)
  refreshed_events.push(ev_proof_d2)
  let state_restored = decider.fold(ReadOnlyArray::from_array(refreshed_events))
  assert_eq(@factory.evaluate_readiness(state_restored, inputs_d2), Ready)
}

///|
test "BDD (P1-4, CR-9): missing checks, UnknownInputs, revert d1->d2->d1 freshness, and pass-then-fail supersession" {
  let decider = @factory.factory_decider()
  let lint = @factory.CheckName("lint")
  let wasm = @factory.CheckName("test:wasm")
  let open = open_event(required_checks=["lint", "test:wasm"])
  let d1 = @factory.InputDigest("d1")
  let d2 = @factory.InputDigest("d2")
  let state_empty = decider.fold([open])
  match
    @factory.evaluate_readiness(
      state_empty,
      @factory.CurrentInputs([(lint, d1), (wasm, d1)]),
    ) {
    Blocked(reasons~) => assert_eq(reasons.length(), 2)
    Ready => fail("missing checks must block landing")
  }
  let lint_pass = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-lint"),
    check_name=lint,
    kind=Structural,
    revision=@factory.Revision("r1"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="mise run lint",
    addresses_findings=[],
    addresses_situations=[],
    outcome=Passed,
  )
  let wasm_pass = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-wasm-pass"),
    check_name=wasm,
    kind=Behavioral(reproduced_before_fix=None),
    revision=@factory.Revision("r1"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="moon test --target wasm",
    addresses_findings=[],
    addresses_situations=[],
    outcome=Passed,
  )
  let state_pass = decider.fold([open, lint_pass, wasm_pass])
  // UnknownInputs when current_inputs omits wasm
  assert_true(
    @factory.evaluate_check(
      state_pass,
      wasm,
      @factory.CurrentInputs([(lint, d1)]),
    )
    is UnknownInputs(..),
  )
  assert_true(
    @factory.evaluate_readiness(
      state_pass,
      @factory.CurrentInputs([(lint, d1)]),
    )
    is Blocked(..),
  )
  // d1 -> Fresh, d2 -> Stale, revert to d1 -> Fresh
  assert_true(
    @factory.evaluate_check(
      state_pass,
      wasm,
      @factory.CurrentInputs([(wasm, d1)]),
    )
    is Fresh(..),
  )
  assert_true(
    @factory.evaluate_check(
      state_pass,
      wasm,
      @factory.CurrentInputs([(wasm, d2)]),
    )
    is Stale(..),
  )
  assert_true(
    @factory.evaluate_check(
      state_pass,
      wasm,
      @factory.CurrentInputs([(wasm, d1)]),
    )
    is Fresh(..),
  )
  // Pass followed by Fail on d1 -> Failed supersedes Pass
  let wasm_fail = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-wasm-fail"),
    check_name=wasm,
    kind=Behavioral(reproduced_before_fix=None),
    revision=@factory.Revision("r1"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="moon test --target wasm",
    addresses_findings=[],
    addresses_situations=[],
    outcome=Failed(detail="flaked"),
  )
  let state_superseded = decider.fold([open, lint_pass, wasm_pass, wasm_fail])
  assert_true(
    @factory.evaluate_check(
      state_superseded,
      wasm,
      @factory.CurrentInputs([(wasm, d1)]),
    )
    is Failed(..),
  )
  assert_true(
    @factory.evaluate_readiness(
      state_superseded,
      @factory.CurrentInputs([(lint, d1), (wasm, d1)]),
    )
    is Blocked(..),
  )
}

///|
test "BDD (P1-7, CR-3): atomic loop escalation survives manual escalation and blocks forged manual loop escalation" {
  let decider = @factory.factory_decider()
  let open = open_event(required_checks=[], threshold=2)
  let s1 = @factory.SituationId("S1")
  let d3 = @factory.InputDigest("d3")
  let d4 = @factory.InputDigest("d4")
  let opened_s1 = @factory.FactoryEvent::SituationOpened(
    situation_id=s1,
    kind=FlakyCheck,
    summary=txt("server-lock failure"),
    input_digest=d3,
    check_name=None,
  )
  // CR-3: Manual NonConvergingLoop escalation without threshold batch is rejected
  @eventing_testing.given(decider, [open, opened_s1])
  .when(
    EscalateSituation(
      situation_id=s1,
      reason=NonConvergingLoop(failures=2, input_digest=d3),
    ),
  )
  .then_rejected(ManualLoopEscalationNotAllowed(situation_id=s1))
  let fail_cmd = @factory.FactoryCommand::RecordAttempt(
    situation_id=s1,
    input_digest=d3,
    outcome=Failed(detail="lock timeout"),
  )
  let attempt_evt = @factory.FactoryEvent::AttemptRecorded(
    situation_id=s1,
    input_digest=d3,
    outcome=Failed(detail="lock timeout"),
  )
  let esc_evt = @factory.FactoryEvent::SituationEscalated(
    situation_id=s1,
    reason=NonConvergingLoop(failures=2, input_digest=d3),
  )
  @eventing_testing.given(decider, [open, opened_s1])
  .when(fail_cmd)
  .then_events([attempt_evt])
  @eventing_testing.given(decider, [open, opened_s1, attempt_evt])
  .when(fail_cmd)
  .then_events([attempt_evt, esc_evt])
  // CR-3: Manual OwnerDecisionNeeded escalation preserves the loop block on d3 after replay!
  let manual_esc = @factory.FactoryEvent::SituationEscalated(
    situation_id=s1,
    reason=OwnerDecisionNeeded(question=txt("should we skip lock test?")),
  )
  let after_manual = decider.fold([
    open, opened_s1, attempt_evt, attempt_evt, esc_evt, manual_esc,
  ])
  assert_eq(
    @factory.can_attempt(after_manual, s1, d3),
    Blocked(
      reason=LoopBlockedUntilInputsChange(situation_id=s1, input_digest=d3),
    ),
  )
  @eventing_testing.given(decider, [
    open, opened_s1, attempt_evt, attempt_evt, esc_evt, manual_esc,
  ])
  .when(fail_cmd)
  .then_rejected(LoopBlockedUntilInputsChange(situation_id=s1, input_digest=d3))
  // New digest d4 clears loop block and succeeds
  assert_eq(@factory.can_attempt(after_manual, s1, d4), Allowed)
  let progress_d4 = @factory.FactoryEvent::AttemptRecorded(
    situation_id=s1,
    input_digest=d4,
    outcome=Progress(detail="held lock continuously"),
  )
  @eventing_testing.given(decider, [
    open, opened_s1, attempt_evt, attempt_evt, esc_evt, manual_esc,
  ])
  .when(
    RecordAttempt(
      situation_id=s1,
      input_digest=d4,
      outcome=Progress(detail="held lock continuously"),
    ),
  )
  .then_events([progress_d4])
  // Stateless escalation reactor
  let reactor = @factory.escalation_reactor()
  assert_eq(reactor.react(attempt_evt), [])
  assert_eq(reactor.react(esc_evt), [
    PauseAndNotifyOwner(
      situation_id=s1,
      reason=NonConvergingLoop(failures=2, input_digest=d3),
    ),
  ])
}

///|
test "BDD (CR-2, CR-9): blocker requires situation-addressed evidence or owner waiver; non-blocker mitigates cleanly" {
  let owner = @factory.OwnerIdentity("damian")
  let decider = @factory.factory_decider(owner_policy=AllowList(owners=[owner]))
  let open = open_event(required_checks=[])
  let s1 = @factory.SituationId("S1")
  let s2 = @factory.SituationId("S2")
  let lint = @factory.CheckName("lint")
  let d1 = @factory.InputDigest("d1")
  // Blocker opened WITHOUT check_name
  let blocker = @factory.FactoryEvent::SituationOpened(
    situation_id=s1,
    kind=Blocker,
    summary=txt("rdf wasm stack overflow"),
    input_digest=d1,
    check_name=None,
  )
  let flaky = @factory.FactoryEvent::SituationOpened(
    situation_id=s2,
    kind=FlakyCheck,
    summary=txt("intermittent lock timing"),
    input_digest=d1,
    check_name=None,
  )
  let unrelated_lint = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-lint"),
    check_name=lint,
    kind=Structural,
    revision=@factory.Revision("r1"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="mise run lint",
    addresses_findings=[],
    addresses_situations=[],
    outcome=Passed,
  )
  let matching_ev = @factory.FactoryEvent::EvidenceRecorded(
    evidence_id=@factory.EvidenceId("ev-s1"),
    check_name=lint,
    kind=Behavioral(reproduced_before_fix=None),
    revision=@factory.Revision("r1"),
    input_digest=d1,
    target_env="macos-arm64",
    command_or_location="moon test rdf",
    addresses_findings=[],
    addresses_situations=[s1],
    outcome=Passed,
  )
  let inputs = @factory.CurrentInputs([(lint, d1)])
  // CR-2: Unrelated fresh lint pass cannot resolve Blocker S1
  @eventing_testing.given(decider, [
    open, blocker, flaky, unrelated_lint, matching_ev,
  ])
  .when(
    ResolveSituation(
      situation_id=s1,
      resolution=ClosedByEvidence(evidence_id=@factory.EvidenceId("ev-lint")),
      current_inputs=inputs,
    ),
  )
  .then_rejected(
    EvidenceDoesNotAddressSituation(
      situation_id=s1,
      evidence_id=@factory.EvidenceId("ev-lint"),
    ),
  )
  // Matching fresh evidence addressing S1 resolves Blocker S1
  @eventing_testing.given(decider, [
    open, blocker, flaky, unrelated_lint, matching_ev,
  ])
  .when(
    ResolveSituation(
      situation_id=s1,
      resolution=ClosedByEvidence(evidence_id=@factory.EvidenceId("ev-s1")),
      current_inputs=inputs,
    ),
  )
  .then_events([
    SituationResolved(
      situation_id=s1,
      resolution=ClosedByEvidence(evidence_id=@factory.EvidenceId("ev-s1")),
    ),
  ])
  // Mitigation rejected on Blocker, accepted on non-blocker FlakyCheck (CR-9)
  @eventing_testing.given(decider, [open, blocker, flaky])
  .when(
    ResolveSituation(
      situation_id=s1,
      resolution=Mitigated(note=txt("seems fine")),
      current_inputs=inputs,
    ),
  )
  .then_rejected(BlockerRequiresEvidenceOrWaiver(situation_id=s1))
  @eventing_testing.given(decider, [open, blocker, flaky])
  .when(
    ResolveSituation(
      situation_id=s2,
      resolution=Mitigated(note=txt("held lock continuously in fixture")),
      current_inputs=inputs,
    ),
  )
  .then_events([
    SituationResolved(
      situation_id=s2,
      resolution=Mitigated(note=txt("held lock continuously in fixture")),
    ),
  ])
  // Authorized owner waiver also resolves Blocker S1
  @eventing_testing.given(decider, [open, blocker])
  .when(
    ResolveSituation(
      situation_id=s1,
      resolution=WaivedByOwner(
        authorized_by=owner,
        reason=txt("deferred to tracked follow-up"),
      ),
      current_inputs=@factory.CurrentInputs::empty(),
    ),
  )
  .then_events([
    SituationResolved(
      situation_id=s1,
      resolution=WaivedByOwner(
        authorized_by=owner,
        reason=txt("deferred to tracked follow-up"),
      ),
    ),
  ])
}
