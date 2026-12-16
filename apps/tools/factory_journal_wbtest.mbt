///|
/// Cross-target (`wasm+native`) unit tests for Wave 5 `--storage journal`,
/// `JournalBranchName`, quarterly `factory/<YYYY>-q<1..4>` stream framing,
/// non-governance quota enforcement (including `manifest.json` + negative delta
/// + cumulative multi-stream refusal), per-change replay conflict rejection,
/// deterministic migration IDs, and `factory migrate` CLI parsing.

///|
test "JournalBranchName permits __mission-control__ and boundary lengths, refuses reserved and invalid names" {
  let max_128 = "_" + "a".repeat(127)
  let over_129 = "_" + "a".repeat(128)
  let ok_single = JournalBranchName("a")
  let ok_default = JournalBranchName("__mission-control__")
  let ok_128 = JournalBranchName(max_128)
  @expect.expect_all(s => {
    s.expect(ok_single.as_string()).to_equal("a")
    s.expect(ok_default.as_string()).to_equal("__mission-control__")
    s.expect(ok_128.as_string().length()).to_equal(128)
  })
  for
    bad in [
      "main", "master", "HEAD", "develop", "trunk", "factory-ledger", "-bad", "",
      "___", "bad/slash", over_129,
    ] {
    let res : Result[JournalBranchName, FactoryJournalError] = Ok(
      JournalBranchName(bad),
    ) catch {
      e => Err(e)
    }
    @expect.expect(res is Err(InvalidBranch(..)), label="branch '\{bad}'").to_equal(
      true,
    )
  }
}

///|
test "quarterly factory stream naming maps UTC timestamps into factory/<YYYY>-q<1..4>" {
  @expect.expect_all(s => {
    s
    .expect(factory_quarter_stream_name(1768435200000L))
    .to_equal("factory/2026-q1")
    s
    .expect(factory_quarter_stream_name(1775001600000L))
    .to_equal("factory/2026-q2")
    s
    .expect(factory_quarter_stream_name(1782864000000L))
    .to_equal("factory/2026-q3")
    s
    .expect(factory_quarter_stream_name(1790812800000L))
    .to_equal("factory/2026-q4")
    s.expect(is_factory_quarter_stream("factory/2026-q1")).to_equal(true)
    s.expect(is_factory_quarter_stream("factory/2026-q4")).to_equal(true)
    s.expect(is_factory_quarter_stream("factory/2026-q0")).to_equal(false)
    s.expect(is_factory_quarter_stream("factory/2026-q5")).to_equal(false)
    s.expect(is_factory_quarter_stream("attest/2026")).to_equal(false)
    s.expect(is_factory_quarter_stream("wf/abc")).to_equal(false)
  })
}

///|
test "factory journal envelope round-trip, replay conflict detection, quota boundaries, and deterministic migration IDs" {
  let cid = @factory.ChangeId("add-wave-five")
  let other_cid = @factory.ChangeId("add-disjoint")
  let base = @factory.BranchName("main")
  let checks = @factory.RequiredCheckSet([@factory.CheckName("lint")])
  let open_ev : @factory.FactoryEvent = ChangeOpened(
    change_id=cid,
    base_branch=base,
    openspec_change=None,
    required_checks=checks,
    loop_threshold=@factory.LoopThreshold::default(),
  )
  let payload = encode_factory_journal_envelope(
    change_id=cid,
    version=1L,
    timestamp_ms=1768435200000L,
    event=open_ev,
  )
  let src_id = @eventing.EventId("ev-orig-1")
  let mig_id_1 = deterministic_migration_event_id(
    change_id=cid,
    source_event_id=src_id,
    version=1L,
    payload_bytes=payload,
  )
  let mig_id_2 = deterministic_migration_event_id(
    change_id=cid,
    source_event_id=src_id,
    version=1L,
    payload_bytes=payload,
  )
  let sid = @eventing.StreamId("factory/2026-q1")
  let batch = @journal.Batch(
    @journal.BatchId("b-1"),
    sid,
    @journal.Prefix::empty(),
    [@journal.Event(mig_id_1, payload)],
  )
  let history = @journal.History::from_committed([batch])
  let by_change = decode_factory_journal_history(history)
  guard by_change.get("add-wave-five") is Some(evs) else {
    fail("expected decoded change add-wave-five")
  }
  // Concurrent replay: disjoint change accepted, same (change_id, version) with different EventId rejected (P1-4).
  let disjoint_payload = encode_factory_journal_envelope(
    change_id=other_cid,
    version=1L,
    timestamp_ms=1768435200000L,
    event=ChangeOpened(
      change_id=other_cid,
      base_branch=base,
      openspec_change=None,
      required_checks=checks,
      loop_threshold=@factory.LoopThreshold::default(),
    ),
  )
  let disjoint_batch = @journal.Batch(
    @journal.BatchId("b-disjoint"),
    sid,
    @journal.Prefix::empty(),
    [@journal.Event(@eventing.EventId("ev-disjoint-1"), disjoint_payload)],
  )
  let colliding_ver_batch = @journal.Batch(
    @journal.BatchId("b-collide"),
    sid,
    @journal.Prefix::empty(),
    [@journal.Event(@eventing.EventId("ev-collide-v1"), payload)],
  )
  let remote_entries = history.read(sid)
  let d_disjoint = factory_journal_replay_decision(
    disjoint_batch, remote_entries,
  )
  let d_collide = factory_journal_replay_decision(
    colliding_ver_batch, remote_entries,
  )
  // Quota checks: negative delta, > 8 MiB blob, > 28 MiB cap, and 959 vs 960 streams (+ manifest.json = 960 vs 961) (P2-2).
  check_factory_journal_non_governance_quota(
    history~,
    target_stream=sid,
    delta_bytes=1024,
  )
  let neg_res : Result[Unit, FactoryJournalError] = Ok(
    check_factory_journal_non_governance_quota(
      history~,
      target_stream=sid,
      delta_bytes=-1,
    ),
  ) catch {
    e => Err(e)
  }
  let too_big_blob : Result[Unit, FactoryJournalError] = Ok(
    check_factory_journal_non_governance_quota(
      history~,
      target_stream=sid,
      delta_bytes=factory_journal_max_blob_bytes,
    ),
  ) catch {
    e => Err(e)
  }
  let too_big_ng : Result[Unit, FactoryJournalError] = Ok(
    check_factory_journal_non_governance_quota(
      history~,
      target_stream=sid,
      delta_bytes=factory_journal_max_non_gov_bytes,
    ),
  ) catch {
    e => Err(e)
  }
  // 958 archives + 1 existing stream + 1 manifest.json = 960 non-gov files (ok for existing stream, rejected for new stream!).
  let sid_q2 = @eventing.StreamId("factory/2026-q2")
  let at_cap_ok : Result[Unit, FactoryJournalError] = Ok(
    check_factory_journal_plan_quota(
      history~,
      planned_deltas=[(sid, 64)],
      archive_count=958,
    ),
  ) catch {
    e => Err(e)
  }
  let over_cap_new_stream : Result[Unit, FactoryJournalError] = Ok(
    check_factory_journal_plan_quota(
      history~,
      planned_deltas=[(sid_q2, 64)],
      archive_count=958,
    ),
  ) catch {
    e => Err(e)
  }
  // Cumulative multi-stream refusal: two 15 MiB writes together exceed 28 MiB cap.
  let multi_over_cap : Result[Unit, FactoryJournalError] = Ok(
    check_factory_journal_plan_quota(history~, planned_deltas=[
      (sid, 11000000),
      (sid_q2, 11000000),
    ]),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s.expect(mig_id_1).to_equal(mig_id_2)
    s.expect(evs.length()).to_equal(1)
    s.expect(evs[0].event_id()).to_equal(mig_id_1)
    s.expect(evs[0].event()).to_equal(open_ev)
    s.expect(d_disjoint is AcceptReplay).to_equal(true)
    s.expect(d_collide is RejectReplay).to_equal(true)
    s.expect(neg_res is Err(QuotaExceeded(..))).to_equal(true)
    s.expect(too_big_blob is Err(QuotaExceeded(..))).to_equal(true)
    s.expect(too_big_ng is Err(QuotaExceeded(..))).to_equal(true)
    s.expect(at_cap_ok is Ok(_)).to_equal(true)
    s.expect(over_cap_new_stream is Err(QuotaExceeded(..))).to_equal(true)
    s.expect(multi_over_cap is Err(QuotaExceeded(..))).to_equal(true)
  })
}

///|
test "CLI parser accepts --storage journal and factory migrate, and rejects inapplicable migrate flags" {
  let cmd = parse_factory(["health", "--storage", "journal", "--json"])
  guard cmd.context().storage() is Journal(branch_name~) else {
    fail("expected Journal storage")
  }
  let mig = parse_factory(["migrate", "--json"])
  guard mig.action() is Migrate(from_branch~, to_branch~, format=JsonReport) else {
    fail("expected Migrate action")
  }
  let bad_path : Result[FactoryCommand, UsageError] = Ok(
    parse_factory(["health", "--storage", "journal", "--store-path", ".dev/x"]),
  ) catch {
    e => Err(e)
  }
  let bad_to : Result[FactoryCommand, UsageError] = Ok(
    parse_factory(["migrate", "--to-branch", "factory-ledger"]),
  ) catch {
    e => Err(e)
  }
  // P3-2: factory migrate rejects inapplicable --storage / --store-path / --branch flags!
  let mig_storage : Result[FactoryCommand, UsageError] = Ok(
    parse_factory(["migrate", "--storage", "local"]),
  ) catch {
    e => Err(e)
  }
  let mig_store_path : Result[FactoryCommand, UsageError] = Ok(
    parse_factory(["migrate", "--store-path", ".dev/factory"]),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s.expect(branch_name.as_string()).to_equal("__mission-control__")
    s.expect(from_branch.as_string()).to_equal("factory-ledger")
    s.expect(to_branch.as_string()).to_equal("__mission-control__")
    s.expect(bad_path is Err(InvalidFactoryArgument(..))).to_equal(true)
    s.expect(bad_to is Err(InvalidFactoryArgument(..))).to_equal(true)
    s.expect(mig_storage is Err(UnknownOption(_))).to_equal(true)
    s.expect(mig_store_path is Err(UnknownOption(_))).to_equal(true)
  })
}
