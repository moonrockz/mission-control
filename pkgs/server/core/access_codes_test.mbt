///|
test "AccessCode::of_bytes requires 32 bytes and formats as XXXX-XXXX" {
  let short = try @core.AccessCode::of_bytes(Bytes::make(31, b'\x01')) catch {
    error => Some(error)
  } noraise {
    _ => None
  }
  assert_eq(short, Some(TooFewBytes(31)))
  let zeros = @core.AccessCode::of_bytes(Bytes::make(32, b'\x00'))
  assert_eq(zeros.to_text(), "0000-0000")
  assert_eq(zeros.compact(), "00000000")
  assert_eq(@debug.to_string(zeros), "<access-code>")
  assert_false(@debug.to_string(zeros).contains("0000"))
}

///|
test "AccessCode smart constructor parses formatted and compact codes and rejects bad input" {
  let a = @core.AccessCode("4829-1037")
  let b = @core.AccessCode("48291037")
  let c = @core.AccessCode(" 4829 1037\n")
  assert_eq(a, b)
  assert_eq(b, c)
  assert_eq(a.to_text(), "4829-1037")
  for bad in ["", "1234-567", "1234-56789", "4829-103a", "4829_1037"] {
    let err = try @core.AccessCode(bad) catch {
      e => Some(e)
    } noraise {
      _ => None
    }
    assert_eq(err, Some(InvalidFormat), msg=bad)
  }
}

///|
test "AccessCodes enforces single-use, 5-minute TTL, and 5-failure lockout" {
  let code = @core.AccessCode("1234-5678")
  let wrong = @core.AccessCode("9999-9999")
  let t0 = time_of(1_000_000L)
  let store = @core.AccessCodes::empty().issue(code, browser_grant, t0)

  // Single-use redemption succeeds once and consumes the code.
  guard store.redeem(code, time_of(1_060_000L)) is Redeemed(grant, after_use) else {
    fail("expected code redemption to succeed")
  }
  assert_eq(grant, browser_grant)
  assert_true(after_use.redeem(code, time_of(1_060_001L)) is Rejected(_))

  // Expiry after 5 minutes (300_000 ms).
  assert_true(store.redeem(code, time_of(1_300_000L)) is Rejected(_))

  // 5 consecutive wrong guesses lock out and clear active codes.
  let mut cur = store
  for attempt = 0; attempt < 4; attempt = attempt + 1 {
    guard cur.redeem(wrong, time_of(1_010_000L)) is Rejected(next) else {
      fail("expected Rejected before 5th failure")
    }
    cur = next
  }
  guard cur.redeem(wrong, time_of(1_010_000L)) is LockedOut(cleared) else {
    fail("expected LockedOut on 5th failure")
  }
  // Even the original valid code no longer works after lockout.
  assert_true(cleared.redeem(code, time_of(1_010_001L)) is Rejected(_))
}
