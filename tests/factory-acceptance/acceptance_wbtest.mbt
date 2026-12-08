///|
struct FactoryWorld {
  events : Array[@factory.FactoryEvent]
  mut state : @factory.ChangeState
  mut last_rejection : @factory.FactoryRejection?
  mut last_event_count : Int32
  mut local_stream : ReadOnlyArray[@factory.IdentifiedEvent]
  mut remote_stream : ReadOnlyArray[@factory.IdentifiedEvent]
  mut merge_result : Result[
    ReadOnlyArray[@factory.IdentifiedEvent],
    @factory.StreamMergeConflict,
  ]?
}

///|
fn FactoryWorld::FactoryWorld() -> FactoryWorld {
  {
    events: [],
    state: Unopened,
    last_rejection: None,
    last_event_count: 0,
    local_stream: [],
    remote_stream: [],
    merge_result: None,
  }
}

///|
fn FactoryWorld::run_cmd(
  self : FactoryWorld,
  cmd : @factory.FactoryCommand,
) -> Unit raise {
  let decider = @factory.factory_decider()
  let codec = @factory.factory_event_codec()
  match decider.decide(cmd, self.state) {
    Err(rej) => {
      self.last_rejection = Some(rej)
      self.last_event_count = 0
    }
    Ok(emitted) => {
      self.last_rejection = None
      self.last_event_count = emitted.length()
      for ev in emitted {
        // Round-trip every event through wire codec to verify serialization fidelity
        let round_tripped = codec.decode_encoded(codec.encode(ev))
        self.events.push(round_tripped)
      }
      self.state = decider.fold(ReadOnlyArray::from_array(self.events))
    }
  }
}

///|
fn FactoryWorld::load_state(self : FactoryWorld) -> @factory.ChangeState {
  self.state
}

///|
fn parse_kind(raw : String) -> @factory.ReviewKind raise {
  match raw {
    "adversarial" => Adversarial
    "code" => Code
    _ => fail("unknown review kind: \{raw}")
  }
}

///|
fn rejection_tag(rej : @factory.FactoryRejection) -> String {
  match rej {
    ReviewBudgetReached(..) => "ReviewBudgetReached"
    EvidenceDoesNotAddressFinding(..) => "EvidenceDoesNotAddressFinding"
    LoopBlockedUntilInputsChange(..) => "LoopBlockedUntilInputsChange"
    ChangeAlreadyClosed => "ChangeAlreadyClosed"
    _ => @debug.to_string(rej)
  }
}

///|
fn id_event(
  id : String,
  ev : @factory.FactoryEvent,
) -> @factory.IdentifiedEvent raise {
  @factory.IdentifiedEvent(event_id=@eventing.EventId(id), event=ev)
}

///|
impl @moonspec.World for FactoryWorld with fn configure(self, setup) {
  setup.given2("an open change {string} requiring check {string}", (
    cid_str : String,
    chk_str : String,
  ) => {
    let cid = @factory.ChangeId(cid_str)
    self.run_cmd(
      OpenChange(
        change_id=cid,
        base_branch=@factory.BranchName("main"),
        openspec_change=Some(cid),
        required_checks=@factory.RequiredCheckSet([@factory.CheckName(chk_str)]),
        loop_threshold=@factory.LoopThreshold::default(),
      ),
    )
    @expect.expect(self.last_rejection is None).to_be_true()
  })

  setup.given3(
    "a review {string} opened behavioral blocker finding {string} on check {string} requiring reproduction",
    (rev_id : String, fid : String, chk : String) => {
      self.run_cmd(
        RecordReview(
          review_id=@factory.ReviewId(rev_id),
          kind=Adversarial,
          scope_id=@factory.ReviewScopeId("proposal"),
          revision=@factory.Revision("r0"),
          reviewer=@factory.ReviewerIdentity("codex"),
          findings=[
            @factory.FindingOpened(
              finding_id=@factory.FindingId(fid),
              severity=Blocker,
              required_evidence=Behavioral(require_reproduction=true),
              expected_check=Some(@factory.CheckName(chk)),
              closure_condition=@factory.NonEmptyText("regression passes"),
              summary=@factory.NonEmptyText("behavioral defect"),
            ),
          ],
        ),
      )
      @expect.expect(self.last_rejection is None).to_be_true()
    },
  )

  setup.given2("a blocker situation {string} is opened on digest {string}", (
    sid : String,
    dig : String,
  ) => {
    self.run_cmd(
      OpenSituation(
        situation_id=@factory.SituationId(sid),
        kind=Blocker,
        summary=@factory.NonEmptyText("blocker"),
        input_digest=@factory.InputDigest(dig),
        check_name=None,
      ),
    )
    @expect.expect(self.last_rejection is None).to_be_true()
  })

  setup.when4(
    "a {string} review {string} is recorded for scope {string} at revision {string}",
    (kind_str : String, rid : String, scope : String, rev : String) => {
      self.run_cmd(
        RecordReview(
          review_id=@factory.ReviewId(rid),
          kind=parse_kind(kind_str),
          scope_id=@factory.ReviewScopeId(scope),
          revision=@factory.Revision(rev),
          reviewer=@factory.ReviewerIdentity("codex"),
          findings=[],
        ),
      )
      @expect.expect(self.last_rejection is None).to_be_true()
    },
  )

  setup.when4(
    "a {string} review {string} is attempted for scope {string} at revision {string}",
    (kind_str : String, rid : String, scope : String, rev : String) => {
      self.run_cmd(
        RecordReview(
          review_id=@factory.ReviewId(rid),
          kind=parse_kind(kind_str),
          scope_id=@factory.ReviewScopeId(scope),
          revision=@factory.Revision(rev),
          reviewer=@factory.ReviewerIdentity("codex"),
          findings=[],
        ),
      )
    },
  )

  setup.when3(
    "owner {string} authorizes an additional {string} review for scope {string}",
    (owner : String, kind_str : String, scope : String) => {
      self.run_cmd(
        AuthorizeAdditionalReview(
          kind=parse_kind(kind_str),
          scope_id=@factory.ReviewScopeId(scope),
          authorized_by=@factory.OwnerIdentity(owner),
          reason=@factory.NonEmptyText("owner approved extra round"),
        ),
      )
      @expect.expect(self.last_rejection is None).to_be_true()
    },
  )

  setup.when4(
    "passing evidence {string} is recorded for check {string} on digest {string} without addressing {string}",
    (eid : String, chk : String, dig : String, _ignored : String) => {
      self.run_cmd(
        RecordEvidence(
          evidence_id=@factory.EvidenceId(eid),
          check_name=@factory.CheckName(chk),
          kind=Behavioral(reproduced_before_fix=None),
          revision=@factory.Revision("r1"),
          input_digest=@factory.InputDigest(dig),
          target_env="wasm",
          command_or_location="mise run lint",
          addresses_findings=[],
          addresses_situations=[],
          outcome=Passed,
        ),
      )
      @expect.expect(self.last_rejection is None).to_be_true()
    },
  )

  setup.when3(
    "closing finding {string} with evidence {string} is attempted on digest {string}",
    (fid : String, eid : String, dig : String) => {
      let d = @factory.InputDigest(dig)
      self.run_cmd(
        CloseFinding(
          finding_id=@factory.FindingId(fid),
          evidence_id=@factory.EvidenceId(eid),
          current_inputs=@factory.CurrentInputs([
            (@factory.CheckName("lint"), d),
            (@factory.CheckName("test:wasm"), d),
          ]),
          note="attempt",
        ),
      )
    },
  )

  setup.when4(
    "failed behavioral reproduction {string} is recorded for check {string} on digest {string} addressing {string}",
    (eid : String, chk : String, dig : String, fid : String) => {
      self.run_cmd(
        RecordEvidence(
          evidence_id=@factory.EvidenceId(eid),
          check_name=@factory.CheckName(chk),
          kind=Behavioral(reproduced_before_fix=None),
          revision=@factory.Revision("r0"),
          input_digest=@factory.InputDigest(dig),
          target_env="wasm",
          command_or_location="moon test",
          addresses_findings=[@factory.FindingId(fid)],
          addresses_situations=[],
          outcome=Failed(detail="reproduced"),
        ),
      )
      @expect.expect(self.last_rejection is None).to_be_true()
    },
  )

  setup.when5(
    "passing behavioral evidence {string} is recorded for check {string} on digest {string} addressing {string} with reproduction {string}",
    (eid : String, chk : String, dig : String, fid : String, repro : String) => {
      self.run_cmd(
        RecordEvidence(
          evidence_id=@factory.EvidenceId(eid),
          check_name=@factory.CheckName(chk),
          kind=Behavioral(
            reproduced_before_fix=Some(@factory.EvidenceId(repro)),
          ),
          revision=@factory.Revision("r1"),
          input_digest=@factory.InputDigest(dig),
          target_env="wasm",
          command_or_location="moon test",
          addresses_findings=[@factory.FindingId(fid)],
          addresses_situations=[],
          outcome=Passed,
        ),
      )
      @expect.expect(self.last_rejection is None).to_be_true()
    },
  )

  setup.when3(
    "finding {string} is closed with evidence {string} on digest {string}",
    (fid : String, eid : String, dig : String) => {
      let d = @factory.InputDigest(dig)
      self.run_cmd(
        CloseFinding(
          finding_id=@factory.FindingId(fid),
          evidence_id=@factory.EvidenceId(eid),
          current_inputs=@factory.CurrentInputs([
            (@factory.CheckName("test:wasm"), d),
          ]),
          note="fixed",
        ),
      )
      @expect.expect(self.last_rejection is None).to_be_true()
    },
  )

  setup.when3(
    "failed attempt {int} is recorded on situation {string} and digest {string}",
    (num : Int32, sid : String, dig : String) => {
      self.run_cmd(
        RecordAttempt(
          situation_id=@factory.SituationId(sid),
          input_digest=@factory.InputDigest(dig),
          outcome=Failed(detail="fail \{num}"),
        ),
      )
      @expect.expect(self.last_rejection is None).to_be_true()
    },
  )

  setup.then1("the last command is rejected with {string}", (expected : String) => {
    guard self.last_rejection is Some(rej) else {
      fail("expected rejection \{expected}, got None")
    }
    @expect.expect(rejection_tag(rej)).to_equal(expected)
  })

  setup.then1("the last command persisted {int} events atomically", (
    expected : Int32,
  ) => @expect.expect(self.last_event_count).to_equal(expected))

  setup.then2("landing readiness on digest {string} is {string}", (
    dig : String,
    expected : String,
  ) => {
    let state = self.load_state()
    let readiness = @factory.evaluate_readiness(
      state,
      @factory.CurrentInputs([
        (@factory.CheckName("test:wasm"), @factory.InputDigest(dig)),
      ]),
    )
    let actual = match readiness {
      Ready => "Ready"
      Blocked(..) => "Blocked"
    }
    @expect.expect(actual).to_equal(expected)
  })

  setup.then3(
    "pre-flight attempt check on situation {string} and digest {string} is {string}",
    (sid : String, dig : String, expected : String) => {
      let state = self.load_state()
      let decision = @factory.can_attempt(
        state,
        @factory.SituationId(sid),
        @factory.InputDigest(dig),
      )
      let actual = match decision {
        Allowed => "Allowed"
        Blocked(..) => "Blocked"
      }
      @expect.expect(actual).to_equal(expected)
    },
  )

  setup.given3(
    "two offline streams for change {string} with independent situations {string} and {string}",
    (cid_str : String, sa : String, sb : String) => {
      let open = id_event(
        "e-open",
        ChangeOpened(
          change_id=@factory.ChangeId(cid_str),
          base_branch=@factory.BranchName("main"),
          openspec_change=None,
          required_checks=@factory.RequiredCheckSet::empty(),
          loop_threshold=@factory.LoopThreshold::default(),
        ),
      )
      let ev_a = id_event(
        "e-sa",
        SituationOpened(
          situation_id=@factory.SituationId(sa),
          kind=FlakyCheck,
          summary=@factory.NonEmptyText("local"),
          input_digest=@factory.InputDigest("d1"),
          check_name=None,
        ),
      )
      let ev_b = id_event(
        "e-sb",
        SituationOpened(
          situation_id=@factory.SituationId(sb),
          kind=ExternalWait,
          summary=@factory.NonEmptyText("remote"),
          input_digest=@factory.InputDigest("d2"),
          check_name=None,
        ),
      )
      self.local_stream = [open, ev_a]
      self.remote_stream = [open, ev_b]
    },
  )

  setup.given1(
    "two offline streams for change {string} with competing closes",
    (cid_str : String) => {
      let open = id_event(
        "e-open",
        ChangeOpened(
          change_id=@factory.ChangeId(cid_str),
          base_branch=@factory.BranchName("main"),
          openspec_change=None,
          required_checks=@factory.RequiredCheckSet::empty(),
          loop_threshold=@factory.LoopThreshold::default(),
        ),
      )
      let close_a = id_event(
        "e-ca",
        ChangeClosed(
          outcome=Merged(commit=@factory.Revision("abc1234"), pr_url=None),
        ),
      )
      let close_b = id_event(
        "e-cb",
        ChangeClosed(
          outcome=Abandoned(reason=@factory.NonEmptyText("superseded")),
        ),
      )
      self.local_stream = [open, close_a]
      self.remote_stream = [open, close_b]
    },
  )

  setup.when0("the two offline streams are merged", () => {
    self.merge_result = Some(
      @factory.merge_change_streams(self.local_stream, self.remote_stream),
    )
  })

  setup.then1("the offline merge succeeds with {int} events", (expected : Int32) => {
    guard self.merge_result is Some(Ok(merged)) else {
      fail("expected merge Ok")
    }
    @expect.expect(merged.length()).to_equal(expected)
  })

  setup.then1("the offline merge fails with {string}", (expected : String) => {
    guard self.merge_result is Some(Err(InvariantViolation(rejection~, ..))) else {
      fail("expected InvariantViolation")
    }
    @expect.expect(rejection_tag(rejection)).to_equal(expected)
  })
}

///|
async test "factory situation ledger BDD acceptance scenarios" {
  @moonspec.run_or_fail(
    () => FactoryWorld::FactoryWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "factory-acceptance/features/situation_ledger.feature",
      ),
    ]),
  )
}
