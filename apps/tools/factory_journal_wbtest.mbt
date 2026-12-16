///|
/// Cross-target (`wasm+native`) unit tests for Wave 5 `--storage journal`,
/// quarterly `factory/<YYYY>-q<1..4>` stream framing, non-governance quota
/// enforcement, deterministic migration IDs, and `factory migrate` CLI parsing.

///|
test "factory journal branch validation permits __mission-control__ and refuses reserved names" {
  validate_factory_journal_branch("__mission-control__")
  validate_factory_journal_branch("_state_store")
  validate_factory_journal_branch("mc-state")
  for
    bad in [
      "main", "master", "HEAD", "develop", "trunk", "factory-ledger", "-bad", "",
      "___", "bad/slash",
    ] {
    let res : Result[Unit, FactoryJournalError] = Ok(
      validate_factory_journal_branch(bad),
    ) catch {
      e => Err(e)
    }
    assert_true(
      res is Err(InvalidBranch(..)),
      msg="expected InvalidBranch for '\{bad}'",
    )
  }
}

///|
test "quarterly factory stream naming maps UTC timestamps into factory/<YYYY>-q<1..4>" {
  // 2026-01-15T00:00:00Z -> Q1
  assert_eq(factory_quarter_stream_name(1768435200000L), "factory/2026-q1")
  // 2026-04-01T00:00:00Z -> Q2
  assert_eq(factory_quarter_stream_name(1775001600000L), "factory/2026-q2")
  // 2026-07-01T00:00:00Z -> Q3
  assert_eq(factory_quarter_stream_name(1782864000000L), "factory/2026-q3")
  // 2026-10-01T00:00:00Z -> Q4
  assert_eq(factory_quarter_stream_name(1790812800000L), "factory/2026-q4")
  assert_true(is_factory_quarter_stream("factory/2026-q1"))
  assert_true(is_factory_quarter_stream("factory/2026-q4"))
  assert_false(is_factory_quarter_stream("factory/2026-q0"))
  assert_false(is_factory_quarter_stream("factory/2026-q5"))
  assert_false(is_factory_quarter_stream("attest/2026"))
  assert_false(is_factory_quarter_stream("wf/abc"))
}

///|
test "factory journal envelope round-trip, history decode, quota enforcement, and deterministic migration IDs" {
  let cid = @factory.ChangeId("add-wave-five")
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
  assert_eq(mig_id_1, mig_id_2)

  let sid = @eventing.StreamId("factory/2026-q1")
  let batch = @journal.Batch(
    @journal.BatchId("b-1"),
    sid,
    @journal.Prefix::empty(),
    [@journal.Event(mig_id_1, payload)],
  )
  let history = @journal.History::from_committed([batch])
  let by_change = decode_factory_journal_history(history)
  match by_change.get("add-wave-five") {
    Some(evs) => {
      assert_eq(evs.length(), 1)
      assert_eq(evs[0].event_id(), mig_id_1)
      assert_eq(evs[0].event(), open_ev)
    }
    None => fail("expected decoded change add-wave-five")
  }
  // Quota enforcement allows small write and rejects > 8 MiB blob or > 28 MiB cap.
  check_factory_journal_non_governance_quota(
    history~,
    target_stream=sid,
    delta_bytes=1024,
  )
  let too_big_blob : Result[Unit, FactoryJournalError] = Ok(
    check_factory_journal_non_governance_quota(
      history~,
      target_stream=sid,
      delta_bytes=factory_journal_max_blob_bytes,
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(too_big_blob is Err(QuotaExceeded(..)))
  let too_big_ng : Result[Unit, FactoryJournalError] = Ok(
    check_factory_journal_non_governance_quota(
      history~,
      target_stream=sid,
      delta_bytes=factory_journal_max_non_gov_bytes,
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(too_big_ng is Err(QuotaExceeded(..)))
}

///|
test "CLI parser accepts --storage journal and factory migrate with defaults and validation" {
  let cmd = parse_factory(["health", "--storage", "journal", "--json"])
  guard cmd.context().storage() is Journal(branch_name~) else {
    fail("expected Journal storage")
  }
  assert_eq(branch_name.as_string(), "__mission-control__")

  let mig = parse_factory(["migrate", "--json"])
  guard mig.action() is Migrate(from_branch~, to_branch~, format=JsonReport) else {
    fail("expected Migrate action")
  }
  assert_eq(from_branch.as_string(), "factory-ledger")
  assert_eq(to_branch.as_string(), "__mission-control__")

  // Refuses --store-path with --storage journal
  let bad_path : Result[FactoryCommand, UsageError] = Ok(
    parse_factory(["health", "--storage", "journal", "--store-path", ".dev/x"]),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_path is Err(InvalidFactoryArgument(..)))

  // Refuses factory-ledger as --to-branch on migrate
  let bad_to : Result[FactoryCommand, UsageError] = Ok(
    parse_factory(["migrate", "--to-branch", "factory-ledger"]),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_to is Err(InvalidFactoryArgument(..)))
}
