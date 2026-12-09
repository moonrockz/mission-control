///|
test "codec round-trips all 10 FactoryEvent variants and rejects blank required text on decode" {
  let codec = @factory.factory_event_codec()
  let cid = @factory.ChangeId("add-widget")
  let f1 = @factory.FindingId("F1")
  let ev1 = @factory.EvidenceId("ev-1")
  let ev2 = @factory.EvidenceId("ev-2")
  let s1 = @factory.SituationId("S1")
  let d1 = @factory.InputDigest("d1")
  let chk = @factory.CheckName("test:wasm")
  let events : Array[@factory.FactoryEvent] = [
    ChangeOpened(
      change_id=cid,
      base_branch=@factory.BranchName("main"),
      openspec_change=Some(cid),
      required_checks=@factory.RequiredCheckSet([chk]),
      loop_threshold=@factory.LoopThreshold::default(),
    ),
    ChangeClosed(
      outcome=Merged(
        commit=@factory.Revision("8cc9c3a"),
        pr_url=Some("https://example.invalid/pr/96"),
      ),
    ),
    ReviewRecorded(
      review_id=@factory.ReviewId("adv-1"),
      kind=Adversarial,
      scope_id=@factory.ReviewScopeId("proposal"),
      revision=@factory.Revision("a1b2"),
      reviewer=@factory.ReviewerIdentity("codex"),
      findings=[
        @factory.FindingOpened(
          finding_id=f1,
          severity=Blocker,
          required_evidence=Behavioral(require_reproduction=true),
          expected_check=Some(chk),
          closure_condition=@factory.NonEmptyText(
            "regression fails before fix and passes after",
          ),
          summary=@factory.NonEmptyText("stack overflow"),
        ),
      ],
    ),
    AdditionalReviewAuthorized(
      kind=Code,
      scope_id=@factory.ReviewScopeId("stage-1"),
      authorized_by=@factory.OwnerIdentity("damian"),
      reason=@factory.NonEmptyText("major refactor"),
    ),
    FindingClosed(finding_id=f1, evidence_id=ev2, note="regression verified"),
    EvidenceRecorded(
      evidence_id=ev2,
      check_name=chk,
      kind=Behavioral(reproduced_before_fix=Some(ev1)),
      revision=@factory.Revision("c3d4"),
      input_digest=d1,
      target_env="macos-arm64",
      command_or_location="moon test --target wasm",
      addresses_findings=[f1],
      addresses_situations=[s1],
      outcome=Passed,
    ),
    SituationOpened(
      situation_id=s1,
      kind=Blocker,
      summary=@factory.NonEmptyText("rdf wasm stack overflow"),
      input_digest=d1,
      check_name=Some(chk),
    ),
    AttemptRecorded(
      situation_id=s1,
      input_digest=d1,
      outcome=Failed(detail="stack overflow"),
    ),
    SituationEscalated(
      situation_id=s1,
      reason=NonConvergingLoop(failures=2, input_digest=d1),
    ),
    SituationResolved(
      situation_id=s1,
      resolution=WaivedByOwner(
        authorized_by=@factory.OwnerIdentity("damian"),
        reason=@factory.NonEmptyText("tracked separately"),
      ),
    ),
  ]
  for ev in events {
    let encoded = codec.encode(ev)
    match encoded.payload() {
      Json(Object(map)) => {
        assert_eq(map.length(), 1)
        assert_true(map.get("type") is None)
        assert_true(map.get("kind") is None)
      }
      _ => fail("expected externally tagged JSON object")
    }
    let decoded = codec.decode_encoded(encoded)
    assert_eq(decoded, ev)
  }
  // CR-5: Blank reason in wire JSON fails decode with MalformedPayload
  let bad_auth_inner : Map[String, Json] = Map([])
  bad_auth_inner["kind"] = Json::string("Code")
  bad_auth_inner["scope_id"] = Json::string("stage-1")
  bad_auth_inner["authorized_by"] = Json::string("damian")
  bad_auth_inner["reason"] = Json::string("   ")
  let bad_auth_outer : Map[String, Json] = Map([])
  bad_auth_outer["AdditionalReviewAuthorized"] = Json::object(bad_auth_inner)
  let blank_rejected = try {
    ignore(
      codec.decode(
        @factory.event_type_additional_review_authorized_v1,
        @eventing.Payload::Json(Json::object(bad_auth_outer)),
      ),
    )
    false
  } catch {
    @eventing.CodecError::MalformedPayload(..) => true
    _ => false
  }
  assert_true(blank_rejected)
}

///|
test "codec (P2-3, CR-7): default factory_upcaster upgrades v1 EvidenceRecorded to v2 and rejects v99 for Json and Bytes payloads" {
  let codec = @factory.factory_event_codec()
  let inner : Map[String, Json] = Map([])
  inner["evidence_id"] = Json::string("ev-legacy")
  inner["check_name"] = Json::string("test:wasm")
  inner["kind"] = Json::string("Structural")
  inner["revision"] = Json::string("r1")
  inner["input_digest"] = Json::string("d1")
  inner["target_env"] = Json::string("wasm")
  inner["command_or_location"] = Json::string("mise run lint")
  inner["addresses_findings"] = Json::array([Json::string("F1")])
  inner["outcome"] = Json::string("Passed")
  // Note: NO addresses_situations field (legacy v1 schema)
  let outer : Map[String, Json] = Map([])
  outer["EvidenceRecorded"] = Json::object(inner)
  let original_json = Json::object(outer)
  let original_snapshot = original_json.stringify()
  let v1_payload = @eventing.Payload::Json(original_json)
  let decoded = codec.decode(
    @factory.event_type_evidence_recorded_v1, v1_payload,
  )
  assert_eq(
    decoded,
    EvidenceRecorded(
      evidence_id=@factory.EvidenceId("ev-legacy"),
      check_name=@factory.CheckName("test:wasm"),
      kind=Structural,
      revision=@factory.Revision("r1"),
      input_digest=@factory.InputDigest("d1"),
      target_env="wasm",
      command_or_location="mise run lint",
      addresses_findings=[@factory.FindingId("F1")],
      addresses_situations=[],
      outcome=Passed,
    ),
  )
  // Source JSON must remain untouched
  assert_eq(original_json.stringify(), original_snapshot)
  // Unsupported future v99 returns UnknownEventType for BOTH Json and Bytes payloads
  let future_type = @eventing.EventType("factory.evidence.recorded.v99")
  let json_future_ok = try {
    ignore(codec.decode(future_type, v1_payload))
    false
  } catch {
    @eventing.CodecError::UnknownEventType(event_type~) =>
      event_type == future_type
    _ => false
  }
  let bytes_future_ok = try {
    ignore(
      codec.decode(
        future_type,
        @eventing.Payload::Binary(
          b"raw-bytes",
          content_type=@eventing.ContentType("application/octet-stream"),
        ),
      ),
    )
    false
  } catch {
    @eventing.CodecError::UnknownEventType(event_type~) =>
      event_type == future_type
    _ => false
  }
  assert_true(json_future_ok)
  assert_true(bytes_future_ok)
}

///|
test "DeciderRunner (CR-9): atomic loop escalation persists correlation/causation metadata on both events and blocks reload retry" {
  let clock = @eventing_testing.FakeClock(initial=@eventing.Timestamp(10_000L))
  let store = @eventing_mem.InMemoryEventStore(clock=clock.clock())
  let ids = @eventing_testing.SequentialIdGenerator(prefix="fct")
  let runner = @eventing.DeciderRunner(
    store~,
    decider=@factory.factory_decider(),
    codec=@factory.factory_event_codec(),
    id_generator=ids.id_generator(),
    stream_type=@eventing.StreamType("factory-change"),
  )
  let cid = @factory.ChangeId("add-widget")
  let sid = cid.to_stream_id()
  let s1 = @factory.SituationId("S1")
  let d3 = @factory.InputDigest("d3")
  let corr = @eventing.CorrelationId("corr-run-42")
  let cause = @eventing.CausationId("cmd-attempt-2")
  let meta = @eventing.EventMetadata(correlation_id=corr, causation_id=cause)
  @eventing_testing.run_async_now(() => {
    ignore(
      runner.execute(
        sid,
        OpenChange(
          change_id=cid,
          base_branch=@factory.BranchName("main"),
          openspec_change=Some(cid),
          required_checks=@factory.RequiredCheckSet::empty(),
          loop_threshold=@factory.LoopThreshold::default(),
        ),
      ),
    )
    ignore(
      runner.execute(
        sid,
        OpenSituation(
          situation_id=s1,
          kind=FlakyCheck,
          summary=@factory.NonEmptyText("lock fixture flaked"),
          input_digest=d3,
          check_name=None,
        ),
      ),
    )
    let first = runner.execute(
      sid,
      RecordAttempt(
        situation_id=s1,
        input_digest=d3,
        outcome=Failed(detail="1st"),
      ),
    )
    assert_eq(first.events().length(), 1)
    let second = runner.execute(
      sid,
      RecordAttempt(
        situation_id=s1,
        input_digest=d3,
        outcome=Failed(detail="2nd"),
      ),
      metadata=meta,
    )
    let batch = second.events()
    assert_eq(batch.length(), 2)
    // Both persisted events carry the supplied correlation and causation metadata
    assert_eq(batch[0].metadata().correlation_id(), Some(corr))
    assert_eq(batch[0].metadata().causation_id(), Some(cause))
    assert_eq(batch[1].metadata().correlation_id(), Some(corr))
    assert_eq(batch[1].metadata().causation_id(), Some(cause))
    // Fresh runner simulating restart reloads stream and rejects 3rd identical retry
    let fresh_runner = @eventing.DeciderRunner(
      store~,
      decider=@factory.factory_decider(),
      codec=@factory.factory_event_codec(),
      id_generator=ids.id_generator(),
      stream_type=@eventing.StreamType("factory-change"),
    )
    let third = fresh_runner.execute(
      sid,
      RecordAttempt(
        situation_id=s1,
        input_digest=d3,
        outcome=Failed(detail="3rd"),
      ),
    )
    assert_eq(
      third.rejection(),
      Some(LoopBlockedUntilInputsChange(situation_id=s1, input_digest=d3)),
    )
  })
}

///|
test "views (CR-8, CR-9): ResumeBrief renders typed closure targets under 2 KB/35 lines and FactoryHealth matches across fresh stores after different rejections/reads" {
  let decider = @factory.factory_decider()
  let cid = @factory.ChangeId("tighten-factory-verification")
  let lint = @factory.CheckName("lint")
  let validate = @factory.CheckName("validate")
  let wasm = @factory.CheckName("test:wasm")
  let browser = @factory.CheckName("test:browser")
  let d1 = @factory.InputDigest("d1")
  let d2 = @factory.InputDigest("d2")
  let d3 = @factory.InputDigest("d3")
  let f1 = @factory.FindingId("F1")
  let f2 = @factory.FindingId("F2")
  let f3 = @factory.FindingId("F3")
  let s1 = @factory.SituationId("S1")
  let s2 = @factory.SituationId("S2")
  let stream : ReadOnlyArray[@factory.FactoryEvent] = [
    ChangeOpened(
      change_id=cid,
      base_branch=@factory.BranchName("main"),
      openspec_change=Some(cid),
      required_checks=@factory.RequiredCheckSet([lint, validate, wasm, browser]),
      loop_threshold=@factory.LoopThreshold::default(),
    ),
    ReviewRecorded(
      review_id=@factory.ReviewId("adv-1"),
      kind=Adversarial,
      scope_id=@factory.ReviewScopeId("proposal"),
      revision=@factory.Revision("a1b2c3"),
      reviewer=@factory.ReviewerIdentity("codex"),
      findings=[
        @factory.FindingOpened(
          finding_id=f1,
          severity=Blocker,
          required_evidence=Behavioral(require_reproduction=false),
          expected_check=Some(validate),
          closure_condition=@factory.NonEmptyText(
            "crlf and outer-pipe fixtures pass",
          ),
          summary=@factory.NonEmptyText("crlf normalization defect"),
        ),
        @factory.FindingOpened(
          finding_id=f2,
          severity=Normal,
          required_evidence=Behavioral(require_reproduction=true),
          expected_check=Some(validate),
          closure_condition=@factory.NonEmptyText(
            "invalid baseline entry continues",
          ),
          summary=@factory.NonEmptyText("bad baseline stops runner"),
        ),
        @factory.FindingOpened(
          finding_id=f3,
          severity=Normal,
          required_evidence=Proof(obligation=@factory.ObligationId("inv-1")),
          closure_condition=@factory.NonEmptyText("discharge invariant"),
          summary=@factory.NonEmptyText("pure invariant unproved"),
        ),
      ],
    ),
    EvidenceRecorded(
      evidence_id=@factory.EvidenceId("ev-lint"),
      check_name=lint,
      kind=Structural,
      revision=@factory.Revision("e5f6a7"),
      input_digest=d1,
      target_env="macos-arm64",
      command_or_location="mise run lint",
      addresses_findings=[],
      addresses_situations=[],
      outcome=Passed,
    ),
    EvidenceRecorded(
      evidence_id=@factory.EvidenceId("ev-val"),
      check_name=validate,
      kind=Behavioral(reproduced_before_fix=None),
      revision=@factory.Revision("e5f6a7"),
      input_digest=d1,
      target_env="macos-arm64",
      command_or_location="mise run validate",
      addresses_findings=[f1],
      addresses_situations=[],
      outcome=Passed,
    ),
    FindingClosed(
      finding_id=f1,
      evidence_id=@factory.EvidenceId("ev-val"),
      note="regression passed",
    ),
    EvidenceRecorded(
      evidence_id=@factory.EvidenceId("ev-wasm"),
      check_name=wasm,
      kind=Behavioral(reproduced_before_fix=None),
      revision=@factory.Revision("e5f6a7"),
      input_digest=d2,
      target_env="macos-arm64",
      command_or_location="moon test --target wasm",
      addresses_findings=[],
      addresses_situations=[s1],
      outcome=Passed,
    ),
    SituationOpened(
      situation_id=s1,
      kind=Blocker,
      summary=@factory.NonEmptyText("RDF wasm stack overflow"),
      input_digest=d1,
      check_name=Some(wasm),
    ),
    SituationResolved(
      situation_id=s1,
      resolution=ClosedByEvidence(evidence_id=@factory.EvidenceId("ev-wasm")),
    ),
    SituationOpened(
      situation_id=s2,
      kind=FlakyCheck,
      summary=@factory.NonEmptyText("server-lock replacement fixture"),
      input_digest=d3,
      check_name=Some(wasm),
    ),
    AttemptRecorded(
      situation_id=s2,
      input_digest=d3,
      outcome=Failed(detail="lock busy"),
    ),
    AttemptRecorded(
      situation_id=s2,
      input_digest=d3,
      outcome=Failed(detail="lock busy"),
    ),
    SituationEscalated(
      situation_id=s2,
      reason=NonConvergingLoop(failures=2, input_digest=d3),
    ),
    AdditionalReviewAuthorized(
      kind=Adversarial,
      scope_id=@factory.ReviewScopeId("proposal"),
      authorized_by=@factory.OwnerIdentity("damian"),
      reason=@factory.NonEmptyText("owner requested follow-up"),
    ),
  ]
  let state = decider.fold(stream)
  let current = @factory.CurrentInputs([
    (lint, d1),
    (validate, d1),
    (wasm, d2),
    (browser, d1),
  ])
  let brief = @factory.project_resume_brief(state, current)
  let text = brief.to_text()
  let line_count = text.split("\n").iter().count()
  @expect.expect_all(s => {
    s.expect(text.length() < 2048).to_equal(true)
    s.expect(line_count < 35).to_equal(true)
    // CR-8: typed closure targets rendered explicitly in plain text
    s.expect(text.contains("Behavioral(repro) on validate")).to_equal(true)
    s.expect(text.contains("Proof(inv-1)")).to_equal(true)
    s.expect(brief.open_findings().length()).to_equal(2)
    s.expect(brief.active_situations().length()).to_equal(1)
    s.expect(brief.owner_attestations().length()).to_equal(1)
  })
  // PrSummary surfaces trusted-writer attestation explicitly
  let pr_md = @factory.project_pr_summary(state, current).to_markdown()
  assert_true(pr_md.contains("Owner attestations (trusted-writer"))
  assert_true(pr_md.contains("damian"))
  // CR-9: Two independent stores with identical accepted events and different rejected commands + reads yield identical FactoryHealth
  let codec = @factory.factory_event_codec()
  let run_trial = (extra_rejected_and_reads : Bool) => {
    let clock = @eventing_testing.FakeClock(initial=@eventing.Timestamp(1_000L))
    let store = @eventing_mem.InMemoryEventStore(clock=clock.clock())
    let ids = @eventing_testing.SequentialIdGenerator(prefix="hlth")
    let runner = @eventing.DeciderRunner(
      store~,
      decider=@factory.factory_decider(),
      codec~,
      id_generator=ids.id_generator(),
    )
    let sid = cid.to_stream_id()
    let mut folded_events : Array[@factory.FactoryEvent] = []
    @eventing_testing.run_async_now(() => {
      ignore(
        runner.execute(
          sid,
          OpenChange(
            change_id=cid,
            base_branch=@factory.BranchName("main"),
            openspec_change=Some(cid),
            required_checks=@factory.RequiredCheckSet::empty(),
            loop_threshold=@factory.LoopThreshold::default(),
          ),
        ),
      )
      ignore(
        runner.execute(
          sid,
          RecordReview(
            review_id=@factory.ReviewId("r-1"),
            kind=Code,
            scope_id=@factory.ReviewScopeId("s1"),
            revision=@factory.Revision("abc"),
            reviewer=@factory.ReviewerIdentity("codex"),
            findings=[],
          ),
        ),
      )
      if extra_rejected_and_reads {
        // Rejected duplicate review + multiple ResumeBrief reads
        let rej = runner.execute(
          sid,
          RecordReview(
            review_id=@factory.ReviewId("r-dup"),
            kind=Code,
            scope_id=@factory.ReviewScopeId("s1"),
            revision=@factory.Revision("def"),
            reviewer=@factory.ReviewerIdentity("codex"),
            findings=[],
          ),
        )
        assert_true(rej.is_rejected())
        let st = @eventing.project_stream(
          store,
          sid,
          @factory.change_state_view(),
          codec,
        )
        ignore(@factory.project_resume_brief(st, current).to_text())
        ignore(@factory.project_resume_brief(st, current).to_json())
      }
      let stored = @eventing.EventStore::read_stream(
        store,
        sid,
        options=@eventing.ReadStreamOptions(),
      )
      let decoded_arr : Array[@factory.FactoryEvent] = []
      for raw in stored {
        decoded_arr.push(codec.decode_stored(raw).data())
      }
      folded_events = decoded_arr
    })
    @factory.fold_factory_health([ReadOnlyArray::from_array(folded_events)])
  }
  assert_eq(run_trial(false), run_trial(true))
}

///|
test "codec (AR-7): raw JSON rejects near-integer floats, overflow, and duplicate keys for loop_threshold and failures" {
  let ok_open = "{\"ChangeOpened\":{\"change_id\":\"add-widget\",\"base_branch\":\"main\",\"openspec_change\":null,\"required_checks\":[],\"loop_threshold\":2147483647}}"
  let decoded_open = @factory.decode_factory_event_raw_json(
    @factory.event_type_change_opened_v1, ok_open,
  )
  assert_true(
    decoded_open is ChangeOpened(loop_threshold~, ..) &&
    loop_threshold.to_int() == 2147483647,
  )
  let bad_opens = [
    "{\"ChangeOpened\":{\"change_id\":\"add-widget\",\"base_branch\":\"main\",\"openspec_change\":null,\"required_checks\":[],\"loop_threshold\":2.0000000000000001}}",
    "{\"ChangeOpened\":{\"change_id\":\"add-widget\",\"base_branch\":\"main\",\"openspec_change\":null,\"required_checks\":[],\"loop_threshold\":2.5}}",
    "{\"ChangeOpened\":{\"change_id\":\"add-widget\",\"base_branch\":\"main\",\"openspec_change\":null,\"required_checks\":[],\"loop_threshold\":2147483648}}",
    "{\"ChangeOpened\":{\"change_id\":\"add-widget\",\"base_branch\":\"main\",\"openspec_change\":null,\"required_checks\":[],\"loop_threshold\":1,\"loop_threshold\":2}}",
  ]
  for raw in bad_opens {
    let rejected = try {
      ignore(
        @factory.decode_factory_event_raw_json(
          @factory.event_type_change_opened_v1, raw,
        ),
      )
      false
    } catch {
      @eventing.CodecError::MalformedPayload(..) => true
      _ => false
    }
    assert_true(rejected)
  }

  let ok_esc = "{\"SituationEscalated\":{\"situation_id\":\"S1\",\"reason\":{\"NonConvergingLoop\":{\"failures\":2147483647,\"input_digest\":\"d1\"}}}}"
  let decoded_esc = @factory.decode_factory_event_raw_json(
    @factory.event_type_situation_escalated_v1, ok_esc,
  )
  assert_true(
    decoded_esc
    is SituationEscalated(reason=NonConvergingLoop(failures=2147483647, ..), ..),
  )
  let bad_escs = [
    "{\"SituationEscalated\":{\"situation_id\":\"S1\",\"reason\":{\"NonConvergingLoop\":{\"failures\":2.0000000000000001,\"input_digest\":\"d1\"}}}}",
    "{\"SituationEscalated\":{\"situation_id\":\"S1\",\"reason\":{\"NonConvergingLoop\":{\"failures\":2147483648,\"input_digest\":\"d1\"}}}}",
  ]
  for raw in bad_escs {
    let rejected = try {
      ignore(
        @factory.decode_factory_event_raw_json(
          @factory.event_type_situation_escalated_v1, raw,
        ),
      )
      false
    } catch {
      @eventing.CodecError::MalformedPayload(..) => true
      _ => false
    }
    assert_true(rejected)
  }
}

///|
test "codec (AR-8): v1 EvidenceRecorded carrying v2-only addresses_situations is rejected" {
  let raw_v1_with_v2_field = "{\"EvidenceRecorded\":{\"evidence_id\":\"ev-1\",\"check_name\":\"test:wasm\",\"kind\":\"Structural\",\"revision\":\"r1\",\"input_digest\":\"d1\",\"target_env\":\"wasm\",\"command_or_location\":\"moon test\",\"addresses_findings\":[],\"addresses_situations\":[\"S1\"],\"outcome\":\"Passed\"}}"
  let rejected = try {
    ignore(
      @factory.decode_factory_event_raw_json(
        @factory.event_type_evidence_recorded_v1, raw_v1_with_v2_field,
      ),
    )
    false
  } catch {
    @eventing.CodecError::MalformedPayload(..) => true
    _ => false
  }
  assert_true(rejected)
}
