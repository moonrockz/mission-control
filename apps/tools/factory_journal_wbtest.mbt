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
test "factory_journal_replay_decision dispatches by stream namespace" {
  let empty_hist = @journal.History::from_committed([])
  let flags_stream = @eventing.StreamId("flags/ledger")
  let remote_flag = @journal.Batch(
    @journal.BatchId("f-rem-1"),
    flags_stream,
    empty_hist.tail(flags_stream),
    [
      @journal.Event(
        @eventing.EventId("flag-1"),
        @utf8.encode("{\"FlagRuleUpdated\":{\"key\":\"a\"}}"),
      ),
    ][:],
  )
  let remote_flag_entry = @journal.History::from_committed([remote_flag]).read(
    flags_stream,
  )
  let disjoint_flag = @journal.Batch(
    @journal.BatchId("f-loc-2"),
    flags_stream,
    empty_hist.tail(flags_stream),
    [
      @journal.Event(
        @eventing.EventId("flag-2"),
        @utf8.encode("{\"FlagRuleUpdated\":{\"key\":\"b\"}}"),
      ),
    ][:],
  )
  let conflicting_flag = @journal.Batch(
    @journal.BatchId("f-loc-conflict"),
    flags_stream,
    empty_hist.tail(flags_stream),
    [
      @journal.Event(
        @eventing.EventId("flag-1"),
        @utf8.encode("{\"FlagRuleUpdated\":{\"key\":\"different\"}}"),
      ),
    ][:],
  )
  let attest_stream = @eventing.StreamId("attest/2026-q2")
  let attest_batch = @journal.Batch(
    @journal.BatchId("att-1"),
    attest_stream,
    empty_hist.tail(attest_stream),
    [@journal.Event(@eventing.EventId("att-ev-1"), @utf8.encode("{}"))][:],
  )
  let release_stream = @eventing.StreamId("release/stable")
  let release_batch = @journal.Batch(
    @journal.BatchId("rel-1"),
    release_stream,
    empty_hist.tail(release_stream),
    [@journal.Event(@eventing.EventId("rel-ev-1"), @utf8.encode("{}"))][:],
  )
  let wf_discovery_stream = @eventing.StreamId("wf/discovery/d1")
  let wf_discovery_batch = @journal.Batch(
    @journal.BatchId("wf-disc-1"),
    wf_discovery_stream,
    empty_hist.tail(wf_discovery_stream),
    [@journal.Event(@eventing.EventId("wf-ev-1"), @utf8.encode("{}"))][:],
  )
  let unknown_stream = @eventing.StreamId("custom/other")
  let unknown_batch = @journal.Batch(
    @journal.BatchId("unk-1"),
    unknown_stream,
    empty_hist.tail(unknown_stream),
    [@journal.Event(@eventing.EventId("unk-ev-1"), @utf8.encode("{}"))][:],
  )
  @expect.expect_all(s => {
    s
    .expect(
      factory_journal_replay_decision(disjoint_flag, remote_flag_entry)
      is AcceptReplay,
    )
    .to_equal(true)
    s
    .expect(
      factory_journal_replay_decision(conflicting_flag, remote_flag_entry)
      is RejectReplay,
    )
    .to_equal(true)
    s
    .expect(factory_journal_replay_decision(attest_batch, []) is AcceptReplay)
    .to_equal(true)
    s
    .expect(factory_journal_replay_decision(release_batch, []) is AcceptReplay)
    .to_equal(true)
    s
    .expect(
      factory_journal_replay_decision(wf_discovery_batch, []) is RejectReplay,
    )
    .to_equal(true)
    s
    .expect(factory_journal_replay_decision(unknown_batch, []) is RejectReplay)
    .to_equal(true)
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

///|
test "check_factory_journal_batches_quota measures complete encoded event IDs, JSON framing, and chunked batch headers" {
  // Construct 2 chunked batches of 4096 small events in a single quarterly stream:
  // Each event has a 64-char EventId + 720-byte payload (~5.9 MiB raw across 8192 events).
  // Raw payload * 4/3 + 256 would estimate ~7.86 MiB (< 8 MiB blob limit),
  // but complete `@journal.encode` output (including all 8192 EventIds, JSON
  // per-event wrappers, and 2 batch headers) exceeds the 8 MiB single-blob limit!
  let sid = @eventing.StreamId("factory/2026-q2")
  let small_payload = Bytes::make(720, b'z')
  let mut hist = @journal.History::from_committed([])
  let planned_batches : Array[@journal.Batch] = []
  let mut raw_total : Int32 = 0
  for b_idx in 0..<2 {
    let evs : Array[@journal.Event] = []
    for e_idx in 0..<4096 {
      let id = @eventing.EventId(
        "mig-long-factory-event-identifier-padding-\{b_idx}-\{e_idx}-000000000000000",
      )
      evs.push(@journal.Event(id, small_payload))
      raw_total += small_payload.length()
    }
    let batch = @journal.Batch(
      @journal.BatchId("mig-chunk-\{b_idx}"),
      sid,
      hist.tail(sid),
      evs[:],
    )
    hist = hist.append(batch)
    planned_batches.push(batch)
  }
  let encoded_bytes = @utf8.encode(@journal.encode(planned_batches)).length()
  @expect.expect(encoded_bytes > factory_journal_max_blob_bytes).to_equal(true)
  let empty_hist = @journal.History::from_committed([])
  // Rough raw-delta heuristic would have allowed it, whereas complete encoded batch quota refuses it!
  let raw_est_ok : Result[Unit, FactoryJournalError] = Ok(
    check_factory_journal_plan_quota(history=empty_hist, planned_deltas=[
      (sid, raw_total),
    ]),
  ) catch {
    e => Err(e)
  }
  let exact_refused : Result[Unit, FactoryJournalError] = Ok(
    check_factory_journal_batches_quota(history=empty_hist, planned_batches~),
  ) catch {
    e => Err(e)
  }
  @expect.expect(raw_est_ok is Ok(_)).to_equal(true)
  @expect.expect(exact_refused is Err(QuotaExceeded(..))).to_equal(true)
}
