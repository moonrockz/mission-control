// Property-based laws for `moonrockz/mission-control-factory` across all four
// targets (`wasm`, `wasm-gc`, `js`, `native`).

///|
fn pick(seed : UInt32, modulo : Int32) -> Int32 {
  (seed % modulo.reinterpret_as_uint()).reinterpret_as_int()
}

///|
let slug_pool : ReadOnlyArray[String] = [
  "add-ledger", "fix-parser", "sync-branch", "rdf-stack", "web-ui", "cli-check",
  "rego-policy", "okf-index", "ears-spec", "tools-pack",
]

///|
let digest_pool : ReadOnlyArray[String] = ["d1", "d2", "d3", "d4", "d5", "d6"]

///|
#derive(@debug.Debug)
priv struct TripleSeed {
  a : UInt32
  b : UInt32
  c : UInt32
}

///|
impl @quickcheck.Arbitrary for TripleSeed with fn arbitrary(size, state) {
  {
    a: @quickcheck.Arbitrary::arbitrary(size, state),
    b: @quickcheck.Arbitrary::arbitrary(size, state),
    c: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for TripleSeed with fn shrink(self) {
  @shrink.Shrink::shrink((self.a, self.b, self.c)).map(t => {
    a: t.0,
    b: t.1,
    c: t.2,
  })
}

///|
test "law: ChangeId accepts generated kebab-case and rejects uppercase, dots, and separators" {
  @expect.for_all(
    (input : TripleSeed) => {
      let s1 = slug_pool[pick(input.a, slug_pool.length())]
      let s2 = slug_pool[pick(input.b, slug_pool.length())]
      let raw = s1 + "-" + s2
      let parsed = @factory.ChangeId(raw)
      let upper_rejected = try {
        ignore(@factory.ChangeId("A" + raw))
        false
      } catch {
        _ => true
      }
      let dot_rejected = try {
        ignore(@factory.ChangeId(s1 + "." + s2))
        false
      } catch {
        _ => true
      }
      let slash_rejected = try {
        ignore(@factory.ChangeId(s1 + "/" + s2))
        false
      } catch {
        _ => true
      }
      let double_hyphen_rejected = try {
        ignore(@factory.ChangeId(s1 + "--" + s2))
        false
      } catch {
        _ => true
      }
      @expect.expect_all(s => {
        s.expect(parsed.as_string()).to_equal(raw)
        s.expect(upper_rejected).to_equal(true)
        s.expect(dot_rejected).to_equal(true)
        s.expect(slash_rejected).to_equal(true)
        s.expect(double_hyphen_rejected).to_equal(true)
      })
    },
    count=80U,
    max_size=20U,
    seed=0xFACC_0001UL,
  )
}

///|
test "law: decider replay is deterministic and terminal close rejects every subsequent write" {
  @expect.for_all(
    (input : TripleSeed) => {
      let decider = @factory.factory_decider()
      let cid = @factory.ChangeId(slug_pool[pick(input.a, slug_pool.length())])
      let d1 = @factory.InputDigest(
        digest_pool[pick(input.b, digest_pool.length())],
      )
      let open_ev = @factory.FactoryEvent::ChangeOpened(
        change_id=cid,
        base_branch=@factory.BranchName("main"),
        openspec_change=Some(cid),
        required_checks=@factory.RequiredCheckSet::empty(),
        loop_threshold=@factory.LoopThreshold::default(),
      )
      let sit_ev = @factory.FactoryEvent::SituationOpened(
        situation_id=@factory.SituationId("S1"),
        kind=FlakyCheck,
        summary=@factory.NonEmptyText("transient"),
        input_digest=d1,
        check_name=None,
      )
      let close_ev = if (input.c & 1U) == 0U {
        @factory.FactoryEvent::ChangeClosed(
          outcome=Merged(commit=@factory.Revision("abc1234"), pr_url=None),
        )
      } else {
        @factory.FactoryEvent::ChangeClosed(
          outcome=Abandoned(reason=@factory.NonEmptyText("superseded")),
        )
      }
      let stream : ReadOnlyArray[@factory.FactoryEvent] = [
        open_ev, sit_ev, close_ev,
      ]
      let s1 = decider.fold(stream)
      let s2 = decider.fold(stream)
      let post_close = decider.decide(
        OpenSituation(
          situation_id=@factory.SituationId("S2"),
          kind=Blocker,
          summary=@factory.NonEmptyText("after close"),
          input_digest=d1,
          check_name=None,
        ),
        s1,
      )
      @expect.expect_all(s => {
        s.expect(s1).to_equal(s2)
        s.expect(decider.is_terminal(s1)).to_equal(true)
        s.expect(post_close).to_equal(Err(ChangeAlreadyClosed))
      })
    },
    count=80U,
    max_size=20U,
    seed=0xFACC_0002UL,
  )
}

///|
test "law: latest-evidence precedence and content-addressed freshness (including d1->d2->d1 revert)" {
  @expect.for_all(
    (input : TripleSeed) => {
      let decider = @factory.factory_decider()
      let chk = @factory.CheckName("test:wasm")
      let d1 = @factory.InputDigest(
        digest_pool[pick(input.a, digest_pool.length())],
      )
      let d2 = @factory.InputDigest(
        digest_pool[(pick(input.a, digest_pool.length()) + 1) %
        digest_pool.length()],
      )
      let open_ev = @factory.FactoryEvent::ChangeOpened(
        change_id=@factory.ChangeId("add-ledger"),
        base_branch=@factory.BranchName("main"),
        openspec_change=None,
        required_checks=@factory.RequiredCheckSet([chk]),
        loop_threshold=@factory.LoopThreshold::default(),
      )
      let pass_d1 = @factory.FactoryEvent::EvidenceRecorded(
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
      )
      let fail_d1 = @factory.FactoryEvent::EvidenceRecorded(
        evidence_id=@factory.EvidenceId("ev-fail"),
        check_name=chk,
        kind=Behavioral(reproduced_before_fix=None),
        revision=@factory.Revision("r1"),
        input_digest=d1,
        target_env="wasm",
        command_or_location="moon test",
        addresses_findings=[],
        addresses_situations=[],
        outcome=Failed(detail="later failure"),
      )
      let state_pass = decider.fold([open_ev, pass_d1])
      let at_d1 = @factory.evaluate_check(
        state_pass,
        chk,
        @factory.CurrentInputs([(chk, d1)]),
      )
      let at_d2 = @factory.evaluate_check(
        state_pass,
        chk,
        @factory.CurrentInputs([(chk, d2)]),
      )
      let reverted = @factory.evaluate_check(
        state_pass,
        chk,
        @factory.CurrentInputs([(chk, d1)]),
      )
      let state_superseded = decider.fold([open_ev, pass_d1, fail_d1])
      let after_fail = @factory.evaluate_check(
        state_superseded,
        chk,
        @factory.CurrentInputs([(chk, d1)]),
      )
      @expect.expect_all(s => {
        s.expect(at_d1 is Fresh(..)).to_equal(true)
        s.expect(at_d2 is Stale(..)).to_equal(true)
        s.expect(reverted is Fresh(..)).to_equal(true)
        s.expect(after_fail is Failed(..)).to_equal(true)
      })
    },
    count=80U,
    max_size=20U,
    seed=0xFACC_0003UL,
  )
}

///|
test "law: scope-bound single-use review budget admits exactly 1+K reviews per scope" {
  @expect.for_all(
    (input : TripleSeed) => {
      let decider = @factory.factory_decider()
      let kind : @factory.ReviewKind = if (input.a & 1U) == 0U {
        Adversarial
      } else {
        Code
      }
      let extra_auths = pick(input.b, 4)
      let scope_a = @factory.ReviewScopeId("scope-a")
      let scope_b = @factory.ReviewScopeId("scope-b")
      let owner = @factory.OwnerIdentity("damian")
      let reviewer = @factory.ReviewerIdentity("codex")
      let mut state = decider.fold([
        ChangeOpened(
          change_id=@factory.ChangeId("add-ledger"),
          base_branch=@factory.BranchName("main"),
          openspec_change=None,
          required_checks=@factory.RequiredCheckSet::empty(),
          loop_threshold=@factory.LoopThreshold::default(),
        ),
      ])
      for i in 0..<extra_auths {
        match
          decider.decide(
            AuthorizeAdditionalReview(
              kind~,
              scope_id=scope_a,
              authorized_by=owner,
              reason=@factory.NonEmptyText("round \{i}"),
            ),
            state,
          ) {
          Ok(evts) => state = decider.fold_from(state, evts)
          Err(_) => fail("expected authorization to succeed")
        }
      }
      for i in 0..<(1 + extra_auths) {
        match
          decider.decide(
            RecordReview(
              review_id=@factory.ReviewId("rev-a-\{i}"),
              kind~,
              scope_id=scope_a,
              revision=@factory.Revision("r-\{i}"),
              reviewer~,
              findings=[],
            ),
            state,
          ) {
          Ok(evts) => state = decider.fold_from(state, evts)
          Err(_) => fail("expected authorized review \{i} to succeed")
        }
      }
      let overflow_a = decider.decide(
        RecordReview(
          review_id=@factory.ReviewId("rev-a-overflow"),
          kind~,
          scope_id=scope_a,
          revision=@factory.Revision("r-over"),
          reviewer~,
          findings=[],
        ),
        state,
      )
      let first_b = decider.decide(
        RecordReview(
          review_id=@factory.ReviewId("rev-b-0"),
          kind~,
          scope_id=scope_b,
          revision=@factory.Revision("rb-0"),
          reviewer~,
          findings=[],
        ),
        state,
      )
      let state_b = match first_b {
        Ok(evts) => decider.fold_from(state, evts)
        Err(_) => fail("expected first review of scope_b to succeed")
      }
      let second_b = decider.decide(
        RecordReview(
          review_id=@factory.ReviewId("rev-b-1"),
          kind~,
          scope_id=scope_b,
          revision=@factory.Revision("rb-1"),
          reviewer~,
          findings=[],
        ),
        state_b,
      )
      @expect.expect_all(s => {
        s
        .expect(overflow_a)
        .to_equal(Err(ReviewBudgetReached(kind~, scope_id=scope_a)))
        s
        .expect(second_b)
        .to_equal(Err(ReviewBudgetReached(kind~, scope_id=scope_b)))
      })
    },
    count=60U,
    max_size=20U,
    seed=0xFACC_0004UL,
  )
}

///|
test "law: atomic loop escalation fires on exact threshold N and agrees with pre-flight can_attempt" {
  @expect.for_all(
    (input : TripleSeed) => {
      let n = 1 + pick(input.a, 5)
      let d1 = @factory.InputDigest(
        digest_pool[pick(input.b, digest_pool.length())],
      )
      let d2 = @factory.InputDigest(
        digest_pool[(pick(input.b, digest_pool.length()) + 1) %
        digest_pool.length()],
      )
      let s1 = @factory.SituationId("S1")
      let decider = @factory.factory_decider()
      let mut state = decider.fold([
        ChangeOpened(
          change_id=@factory.ChangeId("add-ledger"),
          base_branch=@factory.BranchName("main"),
          openspec_change=None,
          required_checks=@factory.RequiredCheckSet::empty(),
          loop_threshold=@factory.LoopThreshold(n),
        ),
        SituationOpened(
          situation_id=s1,
          kind=FlakyCheck,
          summary=@factory.NonEmptyText("flaky"),
          input_digest=d1,
          check_name=None,
        ),
      ])
      let fail_cmd = @factory.FactoryCommand::RecordAttempt(
        situation_id=s1,
        input_digest=d1,
        outcome=Failed(detail="failed"),
      )
      for step in 1..<=n {
        assert_eq(@factory.can_attempt(state, s1, d1), Allowed)
        match decider.decide(fail_cmd, state) {
          Ok(evts) => {
            if step < n {
              assert_eq(evts.length(), 1)
            } else {
              assert_eq(evts.length(), 2)
              assert_true(
                evts[1]
                is SituationEscalated(
                  reason=NonConvergingLoop(failures~, input_digest~),
                  ..
                ) &&
                failures == n &&
                input_digest == d1,
              )
            }
            state = decider.fold_from(state, evts)
          }
          Err(_) => fail("expected failure attempt \{step} of \{n} to succeed")
        }
      }
      let pre_d1 = @factory.can_attempt(state, s1, d1)
      let dec_d1 = decider.decide(fail_cmd, state)
      let pre_d2 = @factory.can_attempt(state, s1, d2)
      @expect.expect_all(s => {
        s
        .expect(pre_d1)
        .to_equal(
          Blocked(
            reason=LoopBlockedUntilInputsChange(
              situation_id=s1,
              input_digest=d1,
            ),
          ),
        )
        s
        .expect(dec_d1)
        .to_equal(
          Err(LoopBlockedUntilInputsChange(situation_id=s1, input_digest=d1)),
        )
        s.expect(pre_d2).to_equal(Allowed)
      })
    },
    count=60U,
    max_size=20U,
    seed=0xFACC_0005UL,
  )
}

///|
test "law (CR-7): codec round-trips generated events, upgrades v1->v2 preserving payload, and rejects v99 for Json and Bytes" {
  @expect.for_all(
    (input : TripleSeed) => {
      let codec = @factory.factory_event_codec()
      let cid = @factory.ChangeId(slug_pool[pick(input.a, slug_pool.length())])
      let d1 = @factory.InputDigest(
        digest_pool[pick(input.b, digest_pool.length())],
      )
      let ev : @factory.FactoryEvent = match pick(input.c, 4) {
        0 =>
          ChangeOpened(
            change_id=cid,
            base_branch=@factory.BranchName("main"),
            openspec_change=Some(cid),
            required_checks=@factory.RequiredCheckSet([
              @factory.CheckName("lint"),
            ]),
            loop_threshold=@factory.LoopThreshold(1 + pick(input.a, 4)),
          )
        1 =>
          EvidenceRecorded(
            evidence_id=@factory.EvidenceId("ev-\{pick(input.a, 99)}"),
            check_name=@factory.CheckName("test:wasm"),
            kind=Proof(obligation=@factory.ObligationId("ob-1")),
            revision=@factory.Revision("rev-1"),
            input_digest=d1,
            target_env="wasm",
            command_or_location="moon prove",
            addresses_findings=[@factory.FindingId("F1")],
            addresses_situations=[@factory.SituationId("S1")],
            outcome=if (input.b & 1U) == 0U {
              Passed
            } else {
              Unresolved(reason="timeout")
            },
          )
        2 =>
          SituationEscalated(
            situation_id=@factory.SituationId("S1"),
            reason=NonConvergingLoop(
              failures=1 + pick(input.a, 5),
              input_digest=d1,
            ),
          )
        _ =>
          SituationResolved(
            situation_id=@factory.SituationId("S1"),
            resolution=WaivedByOwner(
              authorized_by=@factory.OwnerIdentity("damian"),
              reason=@factory.NonEmptyText("waived"),
            ),
          )
      }
      let encoded = codec.encode(ev)
      let decoded = codec.decode_encoded(encoded)
      // Built-in v1 -> v2 upgrade for EvidenceRecorded preserves original payload
      let v1_inner : Map[String, Json] = Map([])
      v1_inner["evidence_id"] = Json::string("ev-v1-\{pick(input.a, 99)}")
      v1_inner["check_name"] = Json::string("test:wasm")
      v1_inner["kind"] = Json::string("Structural")
      v1_inner["revision"] = Json::string("rev-1")
      v1_inner["input_digest"] = Json::string(d1.as_string())
      v1_inner["target_env"] = Json::string("wasm")
      v1_inner["command_or_location"] = Json::string("mise run lint")
      v1_inner["addresses_findings"] = Json::array([])
      v1_inner["outcome"] = Json::string("Passed")
      let v1_outer : Map[String, Json] = Map([])
      v1_outer["EvidenceRecorded"] = Json::object(v1_inner)
      let v1_json = Json::object(v1_outer)
      let v1_snapshot = v1_json.stringify()
      let upgraded = codec.decode(
        @factory.event_type_evidence_recorded_v1,
        @eventing.Payload::Json(v1_json),
      )
      let future_type = @eventing.EventType("factory.future.event.v99")
      let future_json_err = try {
        ignore(codec.decode(future_type, encoded.payload()))
        false
      } catch {
        @eventing.CodecError::UnknownEventType(..) => true
        _ => false
      }
      let future_bytes_err = try {
        ignore(
          codec.decode(
            future_type,
            @eventing.Payload::Binary(
              b"opaque",
              content_type=@eventing.ContentType("application/octet-stream"),
            ),
          ),
        )
        false
      } catch {
        @eventing.CodecError::UnknownEventType(..) => true
        _ => false
      }
      @expect.expect_all(s => {
        s.expect(decoded).to_equal(ev)
        s.expect(v1_json.stringify()).to_equal(v1_snapshot)
        s
        .expect(upgraded is EvidenceRecorded(addresses_situations=[], ..))
        .to_equal(true)
        s.expect(future_json_err).to_equal(true)
        s.expect(future_bytes_err).to_equal(true)
      })
    },
    count=80U,
    max_size=20U,
    seed=0xFACC_0006UL,
  )
}

///|
test "law (P1-2): merge_change_streams is idempotent, preserves disjoint appends, and rejects competing closes or tampered EventIds" {
  @expect.for_all(
    (input : TripleSeed) => {
      let cid = @factory.ChangeId(slug_pool[pick(input.a, slug_pool.length())])
      let d1 = @factory.InputDigest(
        digest_pool[pick(input.b, digest_pool.length())],
      )
      let d2 = @factory.InputDigest(
        digest_pool[(pick(input.b, digest_pool.length()) + 1) %
        digest_pool.length()],
      )
      let open_item = @factory.IdentifiedEvent(
        event_id=@eventing.EventId("ev-open"),
        event=ChangeOpened(
          change_id=cid,
          base_branch=@factory.BranchName("main"),
          openspec_change=None,
          required_checks=@factory.RequiredCheckSet::empty(),
          loop_threshold=@factory.LoopThreshold::default(),
        ),
      )
      let sit_a = @factory.IdentifiedEvent(
        event_id=@eventing.EventId("ev-sit-a"),
        event=SituationOpened(
          situation_id=@factory.SituationId("SA-\{pick(input.a, 50)}"),
          kind=FlakyCheck,
          summary=@factory.NonEmptyText("local situation"),
          input_digest=d1,
          check_name=None,
        ),
      )
      let sit_b = @factory.IdentifiedEvent(
        event_id=@eventing.EventId("ev-sit-b"),
        event=SituationOpened(
          situation_id=@factory.SituationId("SB-\{pick(input.c, 50)}"),
          kind=EnvironmentFault,
          summary=@factory.NonEmptyText("remote situation"),
          input_digest=d2,
          check_name=None,
        ),
      )
      let local_stream : ReadOnlyArray[@factory.IdentifiedEvent] = [
        open_item, sit_a,
      ]
      let remote_stream : ReadOnlyArray[@factory.IdentifiedEvent] = [
        open_item, sit_b,
      ]
      // Idempotency
      let self_merged = @factory.merge_change_streams(
        local_stream, local_stream,
      )
      // Disjoint append preservation
      let merged_disjoint = @factory.merge_change_streams(
        local_stream, remote_stream,
      )
      // Competing closes rejected
      let close_a = @factory.IdentifiedEvent(
        event_id=@eventing.EventId("ev-close-a"),
        event=ChangeClosed(
          outcome=Merged(commit=@factory.Revision("abc1234"), pr_url=None),
        ),
      )
      let close_b = @factory.IdentifiedEvent(
        event_id=@eventing.EventId("ev-close-b"),
        event=ChangeClosed(
          outcome=Abandoned(reason=@factory.NonEmptyText("superseded")),
        ),
      )
      let competing_closes = @factory.merge_change_streams(
        [open_item, close_a],
        [open_item, close_b],
      )
      // Tampered EventId payload rejected
      let tampered = @factory.IdentifiedEvent(
        event_id=@eventing.EventId("ev-sit-a"),
        event=SituationOpened(
          situation_id=@factory.SituationId("SA-tampered"),
          kind=Blocker,
          summary=@factory.NonEmptyText("tampered"),
          input_digest=d2,
          check_name=None,
        ),
      )
      let tampered_res = @factory.merge_change_streams([open_item, sit_a], [
        open_item, tampered,
      ])
      @expect.expect_all(s => {
        s.expect(self_merged).to_equal(Ok(local_stream))
        s.expect(merged_disjoint).to_equal(Ok([open_item, sit_b, sit_a]))
        s
        .expect(
          competing_closes
          is Err(InvariantViolation(rejection=ChangeAlreadyClosed, ..)),
        )
        .to_equal(true)
        s
        .expect(tampered_res is Err(ConflictingEventIdPayload(..)))
        .to_equal(true)
      })
    },
    count=80U,
    max_size=20U,
    seed=0xFACC_0007UL,
  )
}
