///|
test "ChangeId accepts canonical lowercase kebab-case and rejects portable path hazards" {
  let valid = @factory.ChangeId("add-factory-situation-ledger")
  let min = @factory.ChangeId("a")
  let ok64 = @factory.ChangeId("a" + "b".repeat(63))
  @expect.expect_all(s => {
    s.expect(valid.as_string()).to_equal("add-factory-situation-ledger")
    s
    .expect(valid.to_stream_id().as_string())
    .to_equal("change:add-factory-situation-ledger")
    s.expect(min.as_string()).to_equal("a")
    s.expect(ok64.as_string().length()).to_equal(64)
  })
  let empty_failed = try {
    ignore(@factory.ChangeId(""))
    false
  } catch {
    @factory.ChangeIdError::Empty(..) => true
    _ => false
  }
  assert_true(empty_failed)
  let too_long_failed = try {
    ignore(@factory.ChangeId("a" + "b".repeat(64)))
    false
  } catch {
    @factory.ChangeIdError::TooLong(..) => true
    _ => false
  }
  assert_true(too_long_failed)
  // Case aliases, dots, separators, leading digits/hyphens, double/trailing hyphens, Windows reserved names
  let invalid_cases : Array[String] = [
    "ChangeA", "UPPER", "change_a", ".", "..", ".hidden", "a.b", "a/b", "a\\b", "1change",
    "-change", "change-", "change--two", " lead", "trail ", "con", "prn", "aux",
    "nul", "com1", "com9", "lpt1", "lpt9",
  ]
  for bad in invalid_cases {
    let rejected = try {
      ignore(@factory.ChangeId(bad))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "general identifiers reject empty, surrounding whitespace, control chars, and over-length" {
  let ok = @factory.ReviewScopeId("stage-1")
  assert_eq(ok.as_string(), "stage-1")
  let empty_failed = try {
    ignore(@factory.OwnerIdentity(""))
    false
  } catch {
    @factory.IdentifierError::Empty(..) => true
    _ => false
  }
  assert_true(empty_failed)
  let ws_failed = try {
    ignore(@factory.CheckName(" lint "))
    false
  } catch {
    @factory.IdentifierError::SurroundingWhitespace(..) => true
    _ => false
  }
  assert_true(ws_failed)
  let ctrl_failed = try {
    ignore(@factory.FindingId("f1\n"))
    false
  } catch {
    @factory.IdentifierError::ControlCharacter(..) => true
    _ => false
  }
  assert_true(ctrl_failed)
  let long_failed = try {
    ignore(@factory.InputDigest("a".repeat(129)))
    false
  } catch {
    @factory.IdentifierError::TooLong(..) => true
    _ => false
  }
  assert_true(long_failed)
  let ok128 = @factory.InputDigest("a".repeat(128))
  assert_eq(ok128.as_string().length(), 128)
  let non_empty = @factory.NonEmptyText("regression passes")
  assert_eq(non_empty.as_string(), "regression passes")
  let blank_empty = try {
    ignore(@factory.NonEmptyText("", field="closure_condition"))
    false
  } catch {
    @factory.NonEmptyTextError::Blank(field="closure_condition", ..) => true
    _ => false
  }
  assert_true(blank_empty)
  let blank_ws = try {
    ignore(@factory.NonEmptyText("   \t  ", field="reason"))
    false
  } catch {
    @factory.NonEmptyTextError::Blank(field="reason", ..) => true
    _ => false
  }
  assert_true(blank_ws)
}

///|
test "LoopThreshold enforces positive bounds and defaults to 2" {
  assert_eq(@factory.LoopThreshold::default().to_int(), 2)
  let one = @factory.LoopThreshold(1)
  assert_eq(one.to_int(), 1)
  let zero_failed = try {
    ignore(@factory.LoopThreshold(0))
    false
  } catch {
    @factory.LoopThresholdError::NonPositive(value=0) => true
    _ => false
  }
  assert_true(zero_failed)
  let neg_failed = try {
    ignore(@factory.LoopThreshold(-3))
    false
  } catch {
    @factory.LoopThresholdError::NonPositive(value=-3) => true
    _ => false
  }
  assert_true(neg_failed)
}

///|
test "RequiredCheckSet and CurrentInputs canonicalize deterministically" {
  let lint = @factory.CheckName("lint")
  let wasm = @factory.CheckName("test:wasm")
  let set = @factory.RequiredCheckSet([wasm, lint, wasm])
  assert_eq(set.checks(), [lint, wasm])
  assert_true(set.contains(lint))
  assert_true(set.contains(wasm))
  let d1 = @factory.InputDigest("d1")
  let d2 = @factory.InputDigest("d2")
  let inputs = @factory.CurrentInputs([(wasm, d1), (lint, d1), (wasm, d2)])
  assert_eq(inputs.get(wasm), Some(d2))
  assert_eq(inputs.get(lint), Some(d1))
}

///|
test "BranchName (AR-10) enforces Git ref format rules" {
  for valid in ["main", "factory-ledger", "feat/a-b", "release/v0.10.0"] {
    assert_eq(@factory.BranchName(valid).as_string(), valid)
  }
  let invalid = [
    "feature..ledger", "-bad", "@", "a.lock", "a/.hidden", "a//b", "a/", "/a", "a@{b}",
    "a~1", "a^2", "a:b", "a?b", "a*b", "a[b", "a\\b", "a.", "a b",
  ]
  for bad in invalid {
    let rejected = try {
      ignore(@factory.BranchName(bad))
      false
    } catch {
      @factory.IdentifierError::InvalidFormat(field="BranchName", ..) => true
      _ => false
    }
    assert_true(rejected)
  }
}
