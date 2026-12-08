///|
fn id_evt(
  id : String,
  event : @factory.FactoryEvent,
) -> @factory.IdentifiedEvent raise {
  @factory.IdentifiedEvent(event_id=@eventing.EventId(id), event~)
}

///|
test "merge (P1-2): competing closes, competing first reviews, identical retry, independent appends, and loop-threshold crossing" {
  let open = id_evt("e-1", open_event(required_checks=["lint"], threshold=2))
  let rev = @factory.Revision("abc123")
  // 1. Competing closes (Merged vs Abandoned) rejected with InvariantViolation(ChangeAlreadyClosed)
  let local_closed = [
    open,
    id_evt("e-close-a", ChangeClosed(outcome=Merged(commit=rev, pr_url=None))),
  ]
  let remote_closed = [
    open,
    id_evt(
      "e-close-b",
      ChangeClosed(
        outcome=Abandoned(reason=@factory.NonEmptyText("superseded")),
      ),
    ),
  ]
  assert_eq(
    @factory.merge_change_streams(
      ReadOnlyArray::from_array(local_closed),
      ReadOnlyArray::from_array(remote_closed),
    ),
    Err(
      InvariantViolation(
        event_id=@eventing.EventId("e-close-a"),
        rejection=ChangeAlreadyClosed,
      ),
    ),
  )
  // 2. Competing first reviews for same (Code, scope-1) rejected with ReviewBudgetReached
  let scope1 = @factory.ReviewScopeId("scope-1")
  let reviewer = @factory.ReviewerIdentity("codex")
  let rev_a = id_evt(
    "e-rev-a",
    ReviewRecorded(
      review_id=@factory.ReviewId("r-a"),
      kind=Code,
      scope_id=scope1,
      revision=rev,
      reviewer~,
      findings=[],
    ),
  )
  let rev_b = id_evt(
    "e-rev-b",
    ReviewRecorded(
      review_id=@factory.ReviewId("r-b"),
      kind=Code,
      scope_id=scope1,
      revision=rev,
      reviewer~,
      findings=[],
    ),
  )
  assert_eq(
    @factory.merge_change_streams([open, rev_a], [open, rev_b]),
    Err(
      InvariantViolation(
        event_id=@eventing.EventId("e-rev-a"),
        rejection=ReviewBudgetReached(kind=Code, scope_id=scope1),
      ),
    ),
  )
  // 3. Identical-event retry deduplicates cleanly
  let ev_lint = id_evt(
    "e-lint",
    EvidenceRecorded(
      evidence_id=@factory.EvidenceId("ev-lint"),
      check_name=@factory.CheckName("lint"),
      kind=Structural,
      revision=rev,
      input_digest=@factory.InputDigest("d1"),
      target_env="wasm",
      command_or_location="mise run lint",
      addresses_findings=[],
      addresses_situations=[],
      outcome=Passed,
    ),
  )
  assert_eq(
    @factory.merge_change_streams([open, ev_lint], [open, ev_lint]),
    Ok([open, ev_lint]),
  )
  // 4. Valid independent appends merge cleanly (remote suffix then unique local suffix)
  let ev_wasm = id_evt(
    "e-wasm",
    EvidenceRecorded(
      evidence_id=@factory.EvidenceId("ev-wasm"),
      check_name=@factory.CheckName("test:wasm"),
      kind=Behavioral(reproduced_before_fix=None),
      revision=rev,
      input_digest=@factory.InputDigest("d1"),
      target_env="wasm",
      command_or_location="moon test",
      addresses_findings=[],
      addresses_situations=[],
      outcome=Passed,
    ),
  )
  assert_eq(
    @factory.merge_change_streams([open, ev_wasm], [open, ev_lint]),
    Ok([open, ev_lint, ev_wasm]),
  )
  // 5. Same EventId with different payload rejected with ConflictingEventIdPayload
  let tampered = id_evt(
    "e-lint",
    EvidenceRecorded(
      evidence_id=@factory.EvidenceId("ev-lint"),
      check_name=@factory.CheckName("lint"),
      kind=Structural,
      revision=rev,
      input_digest=@factory.InputDigest("d2"),
      target_env="wasm",
      command_or_location="mise run lint",
      addresses_findings=[],
      addresses_situations=[],
      outcome=Passed,
    ),
  )
  assert_eq(
    @factory.merge_change_streams([open, tampered], [open, ev_lint]),
    Err(ConflictingEventIdPayload(event_id=@eventing.EventId("e-lint"))),
  )
  // 6. Two independent 1st failures on same (S1, d3) crossing LoopThreshold without escalation -> conflict
  let s1 = @factory.SituationId("S1")
  let d3 = @factory.InputDigest("d3")
  let sit = id_evt(
    "e-s1",
    SituationOpened(
      situation_id=s1,
      kind=FlakyCheck,
      summary=@factory.NonEmptyText("lock flake"),
      input_digest=d3,
      check_name=None,
    ),
  )
  let fail_local = id_evt(
    "e-f-local",
    AttemptRecorded(
      situation_id=s1,
      input_digest=d3,
      outcome=Failed(detail="local fail"),
    ),
  )
  let fail_remote = id_evt(
    "e-f-remote",
    AttemptRecorded(
      situation_id=s1,
      input_digest=d3,
      outcome=Failed(detail="remote fail"),
    ),
  )
  assert_eq(
    @factory.merge_change_streams([open, sit, fail_local], [
      open, sit, fail_remote,
    ]),
    Err(
      LoopThresholdCrossedWithoutEscalation(
        event_id=@eventing.EventId("e-f-local"),
        situation_id=s1,
        input_digest=d3,
      ),
    ),
  )
}

///|
test "merge (AR-1): rejects blocker resolution when remote supersedes the passing evidence" {
  let chk = @factory.CheckName("test:wasm")
  let d1 = @factory.InputDigest("d1")
  let s1 = @factory.SituationId("S1")
  let ev_pass = @factory.EvidenceId("ev-pass")
  let ev_fail = @factory.EvidenceId("ev-fail")
  let open = id_evt(
    "e-open",
    ChangeOpened(
      change_id=@factory.ChangeId("add-widget"),
      base_branch=@factory.BranchName("main"),
      openspec_change=None,
      required_checks=@factory.RequiredCheckSet([chk]),
      loop_threshold=@factory.LoopThreshold::default(),
    ),
  )
  let sit = id_evt(
    "e-sit",
    SituationOpened(
      situation_id=s1,
      kind=Blocker,
      summary=@factory.NonEmptyText("broken build"),
      input_digest=d1,
      check_name=Some(chk),
    ),
  )
  let pass_ev = id_evt(
    "e-pass",
    EvidenceRecorded(
      evidence_id=ev_pass,
      check_name=chk,
      kind=Behavioral(reproduced_before_fix=None),
      revision=@factory.Revision("r1"),
      input_digest=d1,
      target_env="wasm",
      command_or_location="moon test",
      addresses_findings=[],
      addresses_situations=[s1],
      outcome=Passed,
    ),
  )
  let resolve_local = id_evt(
    "e-res",
    SituationResolved(
      situation_id=s1,
      resolution=ClosedByEvidence(evidence_id=ev_pass),
    ),
  )
  let fail_remote = id_evt(
    "e-fail",
    EvidenceRecorded(
      evidence_id=ev_fail,
      check_name=chk,
      kind=Behavioral(reproduced_before_fix=None),
      revision=@factory.Revision("r1"),
      input_digest=d1,
      target_env="wasm",
      command_or_location="moon test",
      addresses_findings=[],
      addresses_situations=[s1],
      outcome=Failed(detail="later failure"),
    ),
  )
  assert_eq(
    @factory.merge_change_streams([open, sit, pass_ev, resolve_local], [
      open, sit, pass_ev, fail_remote,
    ]),
    Err(
      InvariantViolation(
        event_id=@eventing.EventId("e-res"),
        rejection=SupersededEvidence(evidence_id=ev_pass, check_name=chk),
      ),
    ),
  )
}

///|
test "merge (AR-2): preserves relative evidence order across deduplication and rejects order cycles" {
  let chk = @factory.CheckName("test:wasm")
  let d1 = @factory.InputDigest("d1")
  let open = id_evt(
    "e-open",
    ChangeOpened(
      change_id=@factory.ChangeId("add-widget"),
      base_branch=@factory.BranchName("main"),
      openspec_change=None,
      required_checks=@factory.RequiredCheckSet([chk]),
      loop_threshold=@factory.LoopThreshold::default(),
    ),
  )
  let pass_ev = id_evt(
    "e-pass",
    EvidenceRecorded(
      evidence_id=@factory.EvidenceId("ev-pass"),
      check_name=chk,
      kind=Behavioral(reproduced_before_fix=None),
      revision=@factory.Revision("r1"),
      input_digest=d1,
      target_env="wasm",
      command_or_location="moon test",
      addresses_findings=[],
      addresses_situations=[],
      outcome=Passed,
    ),
  )
  let fail_ev = id_evt(
    "e-fail",
    EvidenceRecorded(
      evidence_id=@factory.EvidenceId("ev-fail"),
      check_name=chk,
      kind=Behavioral(reproduced_before_fix=None),
      revision=@factory.Revision("r1"),
      input_digest=d1,
      target_env="wasm",
      command_or_location="moon test",
      addresses_findings=[],
      addresses_situations=[],
      outcome=Failed(detail="regression"),
    ),
  )
  // Local has [open, pass, fail]; remote has [open, fail] with shared fail EventId.
  // Merged order MUST keep pass before fail so readiness stays Blocked.
  let merged = match
    @factory.merge_change_streams([open, pass_ev, fail_ev], [open, fail_ev]) {
    Ok(items) => items
    Err(_) => fail("expected order-preserving merge")
  }
  assert_eq(merged, [open, pass_ev, fail_ev])
  let decider = @factory.factory_decider()
  let state = decider.fold(merged.map(item => item.event()))
  let readiness = @factory.evaluate_readiness(
    state,
    @factory.CurrentInputs([(chk, d1)]),
  )
  assert_true(readiness is Blocked(..))

  // Contradictory order [open, A, B] vs [open, B, A] must fail with OrderCycle.
  let sit_a = id_evt(
    "e-a",
    SituationOpened(
      situation_id=@factory.SituationId("SA"),
      kind=FlakyCheck,
      summary=@factory.NonEmptyText("a"),
      input_digest=d1,
      check_name=None,
    ),
  )
  let sit_b = id_evt(
    "e-b",
    SituationOpened(
      situation_id=@factory.SituationId("SB"),
      kind=FlakyCheck,
      summary=@factory.NonEmptyText("b"),
      input_digest=d1,
      check_name=None,
    ),
  )
  assert_true(
    @factory.merge_change_streams([open, sit_a, sit_b], [open, sit_b, sit_a])
    is Err(OrderCycle(..)),
  )
}

///|
test "merge (AR-3): accepts valid finding-closure refresh and rejects competing fresh closes" {
  let chk = @factory.CheckName("test:wasm")
  let d1 = @factory.InputDigest("d1")
  let d2 = @factory.InputDigest("d2")
  let f1 = @factory.FindingId("F1")
  let ev_d2 = @factory.EvidenceId("ev-d2")
  let ev_d1 = @factory.EvidenceId("ev-d1")
  let ev_d1_b = @factory.EvidenceId("ev-d1-b")
  let open = id_evt(
    "e-open",
    ChangeOpened(
      change_id=@factory.ChangeId("add-widget"),
      base_branch=@factory.BranchName("main"),
      openspec_change=None,
      required_checks=@factory.RequiredCheckSet([chk]),
      loop_threshold=@factory.LoopThreshold::default(),
    ),
  )
  let rev = id_evt(
    "e-rev",
    ReviewRecorded(
      review_id=@factory.ReviewId("r1"),
      kind=Code,
      scope_id=@factory.ReviewScopeId("s1"),
      revision=@factory.Revision("rev1"),
      reviewer=@factory.ReviewerIdentity("codex"),
      findings=[
        @factory.FindingOpened(
          finding_id=f1,
          severity=Blocker,
          required_evidence=Behavioral(require_reproduction=false),
          expected_check=Some(chk),
          closure_condition=@factory.NonEmptyText("test passes"),
          summary=@factory.NonEmptyText("bug"),
        ),
      ],
    ),
  )
  let pass_d2 = id_evt(
    "e-ev-d2",
    EvidenceRecorded(
      evidence_id=ev_d2,
      check_name=chk,
      kind=Behavioral(reproduced_before_fix=None),
      revision=@factory.Revision("rev2"),
      input_digest=d2,
      target_env="wasm",
      command_or_location="moon test",
      addresses_findings=[f1],
      addresses_situations=[],
      outcome=Passed,
    ),
  )
  let pass_d1 = id_evt(
    "e-ev-d1",
    EvidenceRecorded(
      evidence_id=ev_d1,
      check_name=chk,
      kind=Behavioral(reproduced_before_fix=None),
      revision=@factory.Revision("rev1"),
      input_digest=d1,
      target_env="wasm",
      command_or_location="moon test",
      addresses_findings=[f1],
      addresses_situations=[],
      outcome=Passed,
    ),
  )
  let close_d1 = id_evt(
    "e-close-d1",
    FindingClosed(finding_id=f1, evidence_id=ev_d1, note="closed on d1"),
  )
  let refresh_d2 = id_evt(
    "e-close-d2",
    FindingClosed(finding_id=f1, evidence_id=ev_d2, note="refreshed on d2"),
  )
  // Valid closure refresh after inputs moved from d1 to d2 must be accepted!
  let valid_refresh : ReadOnlyArray[@factory.IdentifiedEvent] = [
    open, rev, pass_d2, pass_d1, close_d1, refresh_d2,
  ]
  assert_eq(
    @factory.merge_change_streams(valid_refresh, [open, rev, pass_d2, pass_d1]),
    Ok(valid_refresh),
  )

  // Competing closes on the SAME fresh digest d1 must be rejected with FindingAlreadyClosed.
  let pass_d1_b = id_evt(
    "e-ev-d1-b",
    EvidenceRecorded(
      evidence_id=ev_d1_b,
      check_name=chk,
      kind=Behavioral(reproduced_before_fix=None),
      revision=@factory.Revision("rev1"),
      input_digest=d1,
      target_env="wasm",
      command_or_location="moon test",
      addresses_findings=[f1],
      addresses_situations=[],
      outcome=Passed,
    ),
  )
  let close_d1_b = id_evt(
    "e-close-d1-b",
    FindingClosed(finding_id=f1, evidence_id=ev_d1_b, note="competing close"),
  )
  assert_eq(
    @factory.merge_change_streams([open, rev, pass_d1, pass_d1_b, close_d1], [
      open, rev, pass_d1, pass_d1_b, close_d1_b,
    ]),
    Err(
      InvariantViolation(
        event_id=@eventing.EventId("e-close-d1"),
        rejection=FindingAlreadyClosed(finding_id=f1),
      ),
    ),
  )
}

///|
test "admission (AR-5): validate_change_stream rejects unauthorized owner grants and waivers under AllowList" {
  let open = id_evt("e-open", open_event())
  let policy = @factory.OwnerPolicy::AllowList(owners=[
    @factory.OwnerIdentity("damian"),
  ])
  let unauth_grant = id_evt(
    "e-grant",
    AdditionalReviewAuthorized(
      kind=Code,
      scope_id=@factory.ReviewScopeId("s1"),
      authorized_by=@factory.OwnerIdentity("intruder"),
      reason=@factory.NonEmptyText("forged"),
    ),
  )
  assert_eq(
    @factory.validate_change_stream([open, unauth_grant], owner_policy=policy),
    Err(
      InvariantViolation(
        event_id=@eventing.EventId("e-grant"),
        rejection=UnauthorizedOwner(owner=@factory.OwnerIdentity("intruder")),
      ),
    ),
  )
  let sit = id_evt(
    "e-sit",
    SituationOpened(
      situation_id=@factory.SituationId("S1"),
      kind=Blocker,
      summary=@factory.NonEmptyText("blocked"),
      input_digest=@factory.InputDigest("d1"),
      check_name=None,
    ),
  )
  let unauth_waiver = id_evt(
    "e-waive",
    SituationResolved(
      situation_id=@factory.SituationId("S1"),
      resolution=WaivedByOwner(
        authorized_by=@factory.OwnerIdentity("intruder"),
        reason=@factory.NonEmptyText("forged waiver"),
      ),
    ),
  )
  assert_eq(
    @factory.validate_change_stream(
      [open, sit, unauth_waiver],
      owner_policy=policy,
    ),
    Err(
      InvariantViolation(
        event_id=@eventing.EventId("e-waive"),
        rejection=UnauthorizedOwner(owner=@factory.OwnerIdentity("intruder")),
      ),
    ),
  )
}

///|
test "merge (AR-6): rejects duplicate automatic escalation attached to one threshold-crossing attempt" {
  let open = id_evt("e-open", open_event())
  let s1 = @factory.SituationId("S1")
  let d1 = @factory.InputDigest("d1")
  let sit = id_evt(
    "e-sit",
    SituationOpened(
      situation_id=s1,
      kind=FlakyCheck,
      summary=@factory.NonEmptyText("flaky"),
      input_digest=d1,
      check_name=None,
    ),
  )
  let fail1 = id_evt(
    "e-f1",
    AttemptRecorded(
      situation_id=s1,
      input_digest=d1,
      outcome=Failed(detail="1st"),
    ),
  )
  let fail2 = id_evt(
    "e-f2",
    AttemptRecorded(
      situation_id=s1,
      input_digest=d1,
      outcome=Failed(detail="2nd"),
    ),
  )
  let esc_local = id_evt(
    "e-esc-local",
    SituationEscalated(
      situation_id=s1,
      reason=NonConvergingLoop(failures=2, input_digest=d1),
    ),
  )
  let esc_remote = id_evt(
    "e-esc-remote",
    SituationEscalated(
      situation_id=s1,
      reason=NonConvergingLoop(failures=2, input_digest=d1),
    ),
  )
  assert_eq(
    @factory.merge_change_streams([open, sit, fail1, fail2, esc_local], [
      open, sit, fail1, fail2, esc_remote,
    ]),
    Err(
      InvariantViolation(
        event_id=@eventing.EventId("e-esc-local"),
        rejection=ManualLoopEscalationNotAllowed(situation_id=s1),
      ),
    ),
  )
}
