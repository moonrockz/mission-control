///|
fn ex_open_with_blocker(
  decider : @eventing.Decider[
    @factory.FactoryCommand,
    @factory.ChangeState,
    @factory.FactoryEvent,
    @factory.FactoryRejection,
  ],
) -> (
  @factory.ChangeState,
  @factory.ChangeId,
  @factory.FindingId,
  @factory.CheckName,
  @factory.InputDigest,
) {
  let cid = @factory.ChangeId("exc-change") catch { _ => panic() }
  let fid = @factory.FindingId("F-EX-1") catch { _ => panic() }
  let chk = @factory.CheckName("test:wasm") catch { _ => panic() }
  let d1 = @factory.InputDigest("d1") catch { _ => panic() }
  let mut st = decider.initial()
  let ev1 = match
    decider.decide(
      OpenChange(
        change_id=cid,
        base_branch=@factory.BranchName("main") catch { _ => panic() },
        openspec_change=Some(cid),
        required_checks=@factory.RequiredCheckSet([chk]),
        loop_threshold=@factory.LoopThreshold::default(),
      ),
      st,
    ) {
    Ok(evs) => evs
    Err(_) => panic()
  }
  for e in ev1 {
    st = decider.evolve(st, e)
  }
  let ev2 = match
    decider.decide(
      RecordReview(
        review_id=@factory.ReviewId("rev-1") catch { _ => panic() },
        kind=Code,
        scope_id=@factory.ReviewScopeId("stage-1") catch { _ => panic() },
        revision=@factory.Revision("abc123") catch { _ => panic() },
        reviewer=@factory.ReviewerIdentity("reviewer-a") catch { _ => panic() },
        findings=[
          @factory.FindingOpened(
            finding_id=fid,
            severity=Blocker,
            required_evidence=Structural,
            expected_check=Some(chk),
            closure_condition=@factory.NonEmptyText("fix check") catch {
              _ => panic()
            },
            summary=@factory.NonEmptyText("blocker issue") catch {
              _ => panic()
            },
          ),
        ],
      ),
      st,
    ) {
    Ok(evs) => evs
    Err(_) => panic()
  }
  for e in ev2 {
    st = decider.evolve(st, e)
  }
  let ev3 = match
    decider.decide(
      RecordEvidence(
        evidence_id=@factory.EvidenceId("ev-1") catch { _ => panic() },
        check_name=chk,
        kind=Structural,
        revision=@factory.Revision("abc123") catch { _ => panic() },
        input_digest=d1,
        target_env="linux",
        command_or_location="moon test --target wasm",
        addresses_findings=[],
        addresses_situations=[],
        outcome=Passed,
      ),
      st,
    ) {
    Ok(evs) => evs
    Err(_) => panic()
  }
  for e in ev3 {
    st = decider.evolve(st, e)
  }
  (st, cid, fid, chk, d1)
}

///|
test "ExceptionId rejects invalid forms and accepts portable lowercase identifiers" {
  let valid = @factory.ExceptionId("ex-01_wasm")
  assert_eq(valid.as_string(), "ex-01_wasm")
  let bad = [
    "", "Ex-1", "-leading-dash", "_leading", "with space", "with/slash", "ex\n1",
    "a1234567890123456789012345678901234567890123456789012345678901234",
  ]
  for raw in bad {
    let rejected = try {
      ignore(@factory.ExceptionId(raw))
      false
    } catch {
      _ => true
    }
    assert_true(rejected, msg="expected invalid ExceptionId: \{raw}")
  }
}

///|
test "codec round-trips ExceptionRecorded and ExceptionInvalidated and rejects missing or malformed fields" {
  let codec = @factory.factory_event_codec()
  let ex_id = @factory.ExceptionId("ex-1")
  let fid = @factory.FindingId("F1")
  let chk = @factory.CheckName("test:wasm")
  let d1 = @factory.InputDigest("d1")
  let d2 = @factory.InputDigest("d2")
  let events : Array[@factory.FactoryEvent] = [
    ExceptionRecorded(
      exception_id=ex_id,
      finding_id=fid,
      scope=@factory.NonEmptyText("pkgs/okf/reviews"),
      rationale=@factory.NonEmptyText("deferred to Wave 7"),
      evidence_ref=@factory.NonEmptyText("issue#184#comment-1"),
      authorized_by=@factory.OwnerIdentity("damian"),
      author_actor=@factory.ReviewerIdentity("ada"),
      check_name=chk,
      input_digest=d1,
      recorded_at_ms=1000L,
      expires_at_ms=Some(5000L),
    ),
    ExceptionInvalidated(
      exception_id=ex_id,
      reason=Expired,
      invalidated_at_ms=5000L,
    ),
    ExceptionInvalidated(
      exception_id=ex_id,
      reason=ScopeChanged(new_digest=d2),
      invalidated_at_ms=6000L,
    ),
    ExceptionInvalidated(
      exception_id=ex_id,
      reason=Revoked(
        by=@factory.OwnerIdentity("damian"),
        note=@factory.NonEmptyText("reopened by owner"),
      ),
      invalidated_at_ms=7000L,
    ),
  ]
  for ev in events {
    let encoded = codec.encode(ev)
    let decoded = codec.decode_encoded(encoded)
    assert_eq(decoded, ev)
  }
  // Missing author_actor or evidence_ref or fractional timestamp fails decode
  let missing_author = "{\"ExceptionRecorded\":{\"exception_id\":\"ex-1\",\"finding_id\":\"F1\",\"scope\":\"s\",\"rationale\":\"r\",\"evidence_ref\":\"e\",\"authorized_by\":\"damian\",\"check_name\":\"test:wasm\",\"input_digest\":\"d1\",\"recorded_at_ms\":1000,\"expires_at_ms\":5000}}"
  let missing_author_err = try {
    ignore(
      @factory.decode_factory_event_raw_json(
        @factory.event_type_exception_recorded_v1, missing_author,
      ),
    )
    false
  } catch {
    @eventing.CodecError::MalformedPayload(..) => true
    _ => false
  }
  assert_true(missing_author_err)

  let missing_evidence = "{\"ExceptionRecorded\":{\"exception_id\":\"ex-1\",\"finding_id\":\"F1\",\"scope\":\"s\",\"rationale\":\"r\",\"authorized_by\":\"damian\",\"author_actor\":\"ada\",\"check_name\":\"test:wasm\",\"input_digest\":\"d1\",\"recorded_at_ms\":1000,\"expires_at_ms\":5000}}"
  let missing_ev_err = try {
    ignore(
      @factory.decode_factory_event_raw_json(
        @factory.event_type_exception_recorded_v1, missing_evidence,
      ),
    )
    false
  } catch {
    @eventing.CodecError::MalformedPayload(..) => true
    _ => false
  }
  assert_true(missing_ev_err)

  let fractional_ts = "{\"ExceptionRecorded\":{\"exception_id\":\"ex-1\",\"finding_id\":\"F1\",\"scope\":\"s\",\"rationale\":\"r\",\"evidence_ref\":\"e\",\"authorized_by\":\"damian\",\"author_actor\":\"ada\",\"check_name\":\"test:wasm\",\"input_digest\":\"d1\",\"recorded_at_ms\":1000.5,\"expires_at_ms\":5000}}"
  let frac_err = try {
    ignore(
      @factory.decode_factory_event_raw_json(
        @factory.event_type_exception_recorded_v1, fractional_ts,
      ),
    )
    false
  } catch {
    @eventing.CodecError::MalformedPayload(..) => true
    _ => false
  }
  assert_true(frac_err)
}

///|
test "decider and replay identically enforce self-approval, owner policy, and expiry invariants" {
  let policy = @factory.OwnerPolicy::AllowList(owners=[
    @factory.OwnerIdentity("damian"),
  ])
  let decider = @factory.factory_decider(owner_policy=policy)
  let (st, cid, fid, chk, d1) = ex_open_with_blocker(decider)
  let ex_id = @factory.ExceptionId("ex-1")

  // 1. Self-approval rejected in decider
  let self_res = decider.decide(
    RecordException(
      exception_id=ex_id,
      finding_id=fid,
      scope=@factory.NonEmptyText("scope"),
      rationale=@factory.NonEmptyText("rationale"),
      evidence_ref=@factory.NonEmptyText("ref-1"),
      authorized_by=@factory.OwnerIdentity("damian"),
      author_actor=@factory.ReviewerIdentity("damian"),
      check_name=chk,
      input_digest=d1,
      recorded_at_ms=1000L,
      expires_at_ms=Some(5000L),
    ),
    st,
  )
  assert_true(self_res is Err(ExceptionRequiresIndependentApprover(..)))

  // 2. Unauthorized owner rejected in decider
  let unauth_res = decider.decide(
    RecordException(
      exception_id=ex_id,
      finding_id=fid,
      scope=@factory.NonEmptyText("scope"),
      rationale=@factory.NonEmptyText("rationale"),
      evidence_ref=@factory.NonEmptyText("ref-1"),
      authorized_by=@factory.OwnerIdentity("intruder"),
      author_actor=@factory.ReviewerIdentity("ada"),
      check_name=chk,
      input_digest=d1,
      recorded_at_ms=1000L,
      expires_at_ms=Some(5000L),
    ),
    st,
  )
  assert_true(unauth_res is Err(UnauthorizedOwner(..)))

  // 3. Invalid expiry (expires_at_ms <= recorded_at_ms) rejected in decider
  let bad_exp_res = decider.decide(
    RecordException(
      exception_id=ex_id,
      finding_id=fid,
      scope=@factory.NonEmptyText("scope"),
      rationale=@factory.NonEmptyText("rationale"),
      evidence_ref=@factory.NonEmptyText("ref-1"),
      authorized_by=@factory.OwnerIdentity("damian"),
      author_actor=@factory.ReviewerIdentity("ada"),
      check_name=chk,
      input_digest=d1,
      recorded_at_ms=5000L,
      expires_at_ms=Some(5000L),
    ),
    st,
  )
  assert_true(bad_exp_res is Err(InvalidExceptionExpiry(..)))

  // 4. Same violations rejected identically by validate_change_stream on imported streams
  let base_stream : Array[@factory.IdentifiedEvent] = [
    @factory.IdentifiedEvent(
      event_id=@eventing.EventId("e1"),
      event=ChangeOpened(
        change_id=cid,
        base_branch=@factory.BranchName("main"),
        openspec_change=Some(cid),
        required_checks=@factory.RequiredCheckSet([chk]),
        loop_threshold=@factory.LoopThreshold::default(),
      ),
    ),
    @factory.IdentifiedEvent(
      event_id=@eventing.EventId("e2"),
      event=ReviewRecorded(
        review_id=@factory.ReviewId("rev-1"),
        kind=Code,
        scope_id=@factory.ReviewScopeId("stage-1"),
        revision=@factory.Revision("abc123"),
        reviewer=@factory.ReviewerIdentity("reviewer-a"),
        findings=[
          @factory.FindingOpened(
            finding_id=fid,
            severity=Blocker,
            required_evidence=Structural,
            expected_check=Some(chk),
            closure_condition=@factory.NonEmptyText("fix"),
            summary=@factory.NonEmptyText("blocker"),
          ),
        ],
      ),
    ),
  ]
  let self_stream = base_stream.copy()
  self_stream.push(
    @factory.IdentifiedEvent(
      event_id=@eventing.EventId("e3"),
      event=ExceptionRecorded(
        exception_id=ex_id,
        finding_id=fid,
        scope=@factory.NonEmptyText("scope"),
        rationale=@factory.NonEmptyText("rationale"),
        evidence_ref=@factory.NonEmptyText("ref-1"),
        authorized_by=@factory.OwnerIdentity("damian"),
        author_actor=@factory.ReviewerIdentity("damian"),
        check_name=chk,
        input_digest=d1,
        recorded_at_ms=1000L,
        expires_at_ms=Some(5000L),
      ),
    ),
  )
  assert_true(
    @factory.validate_change_stream(
      ReadOnlyArray::from_array(self_stream),
      owner_policy=policy,
    )
    is Err(
      InvariantViolation(rejection=ExceptionRequiresIndependentApprover(..), ..),
    ),
  )

  let bad_exp_stream = base_stream.copy()
  bad_exp_stream.push(
    @factory.IdentifiedEvent(
      event_id=@eventing.EventId("e3"),
      event=ExceptionRecorded(
        exception_id=ex_id,
        finding_id=fid,
        scope=@factory.NonEmptyText("scope"),
        rationale=@factory.NonEmptyText("rationale"),
        evidence_ref=@factory.NonEmptyText("ref-1"),
        authorized_by=@factory.OwnerIdentity("damian"),
        author_actor=@factory.ReviewerIdentity("ada"),
        check_name=chk,
        input_digest=d1,
        recorded_at_ms=5000L,
        expires_at_ms=Some(4000L),
      ),
    ),
  )
  assert_true(
    @factory.validate_change_stream(
      ReadOnlyArray::from_array(bad_exp_stream),
      owner_policy=policy,
    )
    is Err(InvariantViolation(rejection=InvalidExceptionExpiry(..), ..)),
  )
}

///|
test "exception lifecycle: active waives blocker, expiry/digest change/unknown inputs block, and explicit invalidation is permanent" {
  let decider = @factory.factory_decider()
  let (st0, _, fid, chk, d1) = ex_open_with_blocker(decider)
  let d2 = @factory.InputDigest("d2")
  let ex_id = @factory.ExceptionId("ex-1")

  let evs = match
    decider.decide(
      RecordException(
        exception_id=ex_id,
        finding_id=fid,
        scope=@factory.NonEmptyText("wasm check"),
        rationale=@factory.NonEmptyText("deferred"),
        evidence_ref=@factory.NonEmptyText("ref-1"),
        authorized_by=@factory.OwnerIdentity("damian"),
        author_actor=@factory.ReviewerIdentity("ada"),
        check_name=chk,
        input_digest=d1,
        recorded_at_ms=1000L,
        expires_at_ms=Some(5000L),
      ),
      st0,
    ) {
    Ok(es) => es
    Err(_) => fail("unexpected exception record rejection")
  }
  let mut st = st0
  for e in evs {
    st = decider.evolve(st, e)
  }

  // 1. At now_ms = 4000 with matching digest d1 -> Active, Ready!
  let inputs_d1 = @factory.CurrentInputs([(chk, d1)])
  assert_eq(@factory.evaluate_readiness(st, inputs_d1, now_ms=4000L), Ready)
  let brief_active = @factory.project_resume_brief(st, inputs_d1, now_ms=4000L)
  assert_eq(brief_active.evaluated_at_ms(), 4000L)
  assert_eq(brief_active.exceptions().length(), 1)
  assert_eq(brief_active.exceptions()[0].status(), Active)

  // 2. At now_ms = 5000 (exact expiry boundary) -> Expired, Blocked, history preserved!
  match @factory.evaluate_readiness(st, inputs_d1, now_ms=5000L) {
    Blocked(reasons~) => {
      assert_true(
        reasons
        .iter()
        .any(r => r is OpenBlockerFinding(finding_id=f, ..) && f == fid),
      )
      assert_true(
        reasons
        .iter()
        .any(r => {
          r is ExpiredException(exception_id=id, expired_at_ms=5000L, ..) &&
          id == ex_id
        }),
      )
    }
    Ready => fail("expected Blocked when exception expires at 5000")
  }

  // 3. Scope digest changes to d2 at now_ms = 4000 -> InvalidatedByScopeChange, Blocked!
  let inputs_d2 = @factory.CurrentInputs([(chk, d2)])
  let ex_d2 = @factory.evaluate_exceptions(st, inputs_d2, now_ms=4000L)
  assert_eq(
    ex_d2[0].status(),
    InvalidatedByScopeChange(recorded_digest=d1, current_digest=d2),
  )
  match @factory.evaluate_readiness(st, inputs_d2, now_ms=4000L) {
    Blocked(reasons~) =>
      assert_true(
        reasons
        .iter()
        .any(r => r is InvalidatedException(exception_id=id, ..) && id == ex_id),
      )
    Ready => fail("expected Blocked when scope digest changes")
  }

  // 4. Missing check in CurrentInputs -> UnknownInputs, NOT active, Blocked!
  let empty_inputs = @factory.CurrentInputs::empty()
  let ex_unknown = @factory.evaluate_exceptions(st, empty_inputs, now_ms=4000L)
  assert_eq(ex_unknown[0].status(), UnknownInputs(check_name=chk))
  match @factory.evaluate_readiness(st, empty_inputs, now_ms=4000L) {
    Blocked(reasons~) =>
      assert_true(
        reasons
        .iter()
        .any(r => {
          r is ExceptionInputsUnknown(exception_id=id, ..) && id == ex_id
        }),
      )
    Ready =>
      fail(
        "expected Blocked when exception check is missing from CurrentInputs",
      )
  }

  // 5. Explicit ExceptionInvalidated is PERMANENT: reverting to d1 at now_ms = 4000 does NOT reactivate it!
  let inv_evs = match
    decider.decide(
      InvalidateException(
        exception_id=ex_id,
        reason=ScopeChanged(new_digest=d2),
        invalidated_at_ms=4500L,
      ),
      st,
    ) {
    Ok(es) => es
    Err(_) => fail("unexpected invalidation rejection")
  }
  for e in inv_evs {
    st = decider.evolve(st, e)
  }
  let ex_reverted = @factory.evaluate_exceptions(st, inputs_d1, now_ms=4000L)
  assert_eq(
    ex_reverted[0].status(),
    InvalidatedByScopeChange(recorded_digest=d1, current_digest=d2),
  )
  assert_true(
    @factory.evaluate_readiness(st, inputs_d1, now_ms=4000L) is Blocked(..),
  )
  // Second invalidation rejected
  assert_true(
    decider.decide(
      InvalidateException(
        exception_id=ex_id,
        reason=Expired,
        invalidated_at_ms=5000L,
      ),
      st,
    )
    is Err(ExceptionAlreadyInvalidated(..)),
  )
}

///|
test "merge_change_streams resolves competing valid offline invalidations deterministically while rejecting unauthorized revocations" {
  let cid = @factory.ChangeId("merge-ex")
  let fid = @factory.FindingId("F1")
  let chk = @factory.CheckName("test:wasm")
  let d1 = @factory.InputDigest("d1")
  let d2 = @factory.InputDigest("d2")
  let ex_id = @factory.ExceptionId("ex-1")
  let shared : Array[@factory.IdentifiedEvent] = [
    @factory.IdentifiedEvent(
      event_id=@eventing.EventId("e1"),
      event=ChangeOpened(
        change_id=cid,
        base_branch=@factory.BranchName("main"),
        openspec_change=None,
        required_checks=@factory.RequiredCheckSet([chk]),
        loop_threshold=@factory.LoopThreshold::default(),
      ),
    ),
    @factory.IdentifiedEvent(
      event_id=@eventing.EventId("e2"),
      event=ReviewRecorded(
        review_id=@factory.ReviewId("rev-1"),
        kind=Code,
        scope_id=@factory.ReviewScopeId("s1"),
        revision=@factory.Revision("r1"),
        reviewer=@factory.ReviewerIdentity("codex"),
        findings=[
          @factory.FindingOpened(
            finding_id=fid,
            severity=Blocker,
            required_evidence=Structural,
            expected_check=Some(chk),
            closure_condition=@factory.NonEmptyText("fix"),
            summary=@factory.NonEmptyText("issue"),
          ),
        ],
      ),
    ),
    @factory.IdentifiedEvent(
      event_id=@eventing.EventId("e3"),
      event=ExceptionRecorded(
        exception_id=ex_id,
        finding_id=fid,
        scope=@factory.NonEmptyText("scope"),
        rationale=@factory.NonEmptyText("reason"),
        evidence_ref=@factory.NonEmptyText("ev-ref"),
        authorized_by=@factory.OwnerIdentity("damian"),
        author_actor=@factory.ReviewerIdentity("ada"),
        check_name=chk,
        input_digest=d1,
        recorded_at_ms=1000L,
        expires_at_ms=Some(5000L),
      ),
    ),
  ]
  let remote_stream = shared.copy()
  remote_stream.push(
    @factory.IdentifiedEvent(
      event_id=@eventing.EventId("e4-remote"),
      event=ExceptionInvalidated(
        exception_id=ex_id,
        reason=ScopeChanged(new_digest=d2),
        invalidated_at_ms=4200L,
      ),
    ),
  )
  let local_stream = shared.copy()
  local_stream.push(
    @factory.IdentifiedEvent(
      event_id=@eventing.EventId("e4-local"),
      event=ExceptionInvalidated(
        exception_id=ex_id,
        reason=Expired,
        invalidated_at_ms=5000L,
      ),
    ),
  )
  let merged = match
    @factory.merge_change_streams(
      ReadOnlyArray::from_array(local_stream),
      ReadOnlyArray::from_array(remote_stream),
    ) {
    Ok(m) => m
    Err(_) => fail("expected deterministic merge")
  }
  // Keeps the first valid invalidation (remote-first) and drops the redundant competing one
  assert_eq(merged.length(), 4)
  assert_eq(merged[3].event_id(), @eventing.EventId("e4-remote"))

  // Unauthorized competing revocation is NOT silently dropped under strict owner policy
  let strict_policy = @factory.OwnerPolicy::AllowList(owners=[
    @factory.OwnerIdentity("damian"),
  ])
  let bad_local = shared.copy()
  bad_local.push(
    @factory.IdentifiedEvent(
      event_id=@eventing.EventId("e4-bad"),
      event=ExceptionInvalidated(
        exception_id=ex_id,
        reason=Revoked(
          by=@factory.OwnerIdentity("intruder"),
          note=@factory.NonEmptyText("forged"),
        ),
        invalidated_at_ms=4300L,
      ),
    ),
  )
  assert_true(
    @factory.merge_change_streams(
      ReadOnlyArray::from_array(bad_local),
      ReadOnlyArray::from_array(remote_stream),
      owner_policy=strict_policy,
    )
    is Err(InvariantViolation(rejection=UnauthorizedOwner(..), ..)),
  )
}

///|
test "POL-1: expired or invalidated exception on a Normal finding never turns it into a landing blocker" {
  let cid = @factory.ChangeId("normal-finding-exc")
  let chk = @factory.CheckName("lint")
  let d1 = @factory.InputDigest("sha256:1111111111111111")
  let d2 = @factory.InputDigest("sha256:2222222222222222")
  let fid = @factory.FindingId("f-norm")
  let ex_id = @factory.ExceptionId("ex-norm")
  let decider = @factory.factory_decider()
  let mut st = decider.initial()
  let cmds : Array[@factory.FactoryCommand] = [
    OpenChange(
      change_id=cid,
      base_branch=@factory.BranchName("main"),
      openspec_change=Some(cid),
      required_checks=@factory.RequiredCheckSet([chk]),
      loop_threshold=@factory.LoopThreshold::default(),
    ),
    RecordEvidence(
      evidence_id=@factory.EvidenceId("ev-1"),
      check_name=chk,
      kind=Structural,
      revision=@factory.Revision("abc123"),
      input_digest=d1,
      target_env="linux",
      command_or_location="mise run lint",
      addresses_findings=[],
      addresses_situations=[],
      outcome=Passed,
    ),
    RecordReview(
      review_id=@factory.ReviewId("rev-1"),
      kind=Code,
      scope_id=@factory.ReviewScopeId("stage-1"),
      revision=@factory.Revision("abc123"),
      reviewer=@factory.ReviewerIdentity("reviewer-a"),
      findings=[
        @factory.FindingOpened(
          finding_id=fid,
          severity=Normal,
          required_evidence=Structural,
          expected_check=Some(chk),
          closure_condition=@factory.NonEmptyText("clean up"),
          summary=@factory.NonEmptyText("normal advisory finding"),
        ),
      ],
    ),
    RecordException(
      exception_id=ex_id,
      finding_id=fid,
      scope=@factory.NonEmptyText("pkgs/x"),
      rationale=@factory.NonEmptyText("defer cleanup"),
      evidence_ref=@factory.NonEmptyText("issue://1"),
      authorized_by=@factory.OwnerIdentity("owner"),
      author_actor=@factory.ReviewerIdentity("ada"),
      check_name=chk,
      input_digest=d1,
      recorded_at_ms=1000L,
      expires_at_ms=Some(2000L),
    ),
  ]
  for cmd in cmds {
    guard decider.decide(cmd, st) is Ok(evts) else {
      fail("expected command Ok")
    }
    for e in evts {
      st = decider.evolve(st, e)
    }
  }
  let inputs_d1 = @factory.CurrentInputs([(chk, d1)])
  let inputs_d2 = @factory.CurrentInputs([(chk, d2)])
  // Expired on Normal finding -> STILL Ready!
  assert_eq(@factory.evaluate_readiness(st, inputs_d1, now_ms=3000L), Ready)
  // Scope changed on Normal finding -> STILL Ready (only MissingOrStaleCheck if check digest differs, NOT InvalidatedException)!
  match @factory.evaluate_readiness(st, inputs_d2, now_ms=1500L) {
    Blocked(reasons~) =>
      assert_false(
        reasons
        .iter()
        .any(r => {
          r is InvalidatedException(..) ||
          r is ExpiredException(..) ||
          r is ExceptionInputsUnknown(..)
        }),
      )
    Ready => ()
  }
  // Explicitly revoked on Normal finding -> STILL Ready!
  guard decider.decide(
      InvalidateException(
        exception_id=ex_id,
        reason=Revoked(
          by=@factory.OwnerIdentity("owner"),
          note=@factory.NonEmptyText("no longer needed"),
        ),
        invalidated_at_ms=1500L,
      ),
      st,
    )
    is Ok(rev_evts) else {
    fail("expected revoke Ok")
  }
  for e in rev_evts {
    st = decider.evolve(st, e)
  }
  assert_eq(@factory.evaluate_readiness(st, inputs_d1, now_ms=1600L), Ready)
}
