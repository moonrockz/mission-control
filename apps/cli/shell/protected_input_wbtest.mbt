// The tests do not call `Secret::read`, because it waits for a person when the
// tests run in a terminal.

///|
#cfg(target="native")
fn entry(result : Int32, bytes : Bytes) -> (String?, String?) {
  let buffer : FixedArray[Byte] = FixedArray::makei(8, i => {
    if i < bytes.length() {
      bytes[i]
    } else {
      0
    }
  })
  try SecretEntry::of_native(result, buffer).secret() catch {
    Refused(reason) => (None, Some(reason))
    _ => (None, None)
  } noraise {
    value => (Some(value), None)
  }
}

///|
#cfg(target="native")
test "a hidden entry gives the exact text or the reason that it stopped" {
  assert_eq(entry(5, b"a b\xc3\xa9"), (Some("a bé"), None))
  // An empty entry is not a secret.
  for result in [0, -2] {
    assert_eq(
      entry(result, b"abc"),
      (None, Some("Cancelled. Nothing was sent.")),
    )
  }
  // A cut character and a refused one do not become a different secret.
  for case in [(1, b"\xc3"), (-3, b"abc")] {
    guard entry(case.0, case.1) is (None, Some(reason)) else {
      fail("accepted an unusable entry")
    }
    assert_true(reason.contains("not permitted"))
  }
  for result in [-1, -9, 9] {
    guard entry(result, b"abc") is (None, Some(reason)) else {
      fail("accepted an entry that was not hidden")
    }
    assert_true(reason.contains("cannot hide"))
  }
}
