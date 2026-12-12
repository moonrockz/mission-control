///|
test "byte fingerprints require the exact digest width and a canonical nonnegative byte count" {
  let hex = "0123456789abcdef"
  for length in ["0", "1", "4194304"] {
    let input = "fnv1a64:" + hex + ":" + length
    @expect.expect(@text.ByteFingerprint(input).as_str()).to_equal(input)
  }
  for
    invalid in [
      "",
      " ",
      "fnv1a64:" + hex,
      "fnv1a64:" + hex + "0:0",
      "fnv1a64:0123456789abcde:1",
      "fnv1a64:0123456789abcdeg:1",
      "fnv1a64:0123456789ABCDEf:1",
      "fnv1a64:" + hex + ":",
      "fnv1a64:" + hex + ":00",
      "fnv1a64:" + hex + ":-1",
      "fnv1a64:" + hex + ":1 ",
      "fnv1a32:" + hex + ":1",
    ] {
    let refused = try {
      ignore(@text.ByteFingerprint(invalid))
      false
    } catch {
      InvalidByteFingerprint(..) => true
    }
    @expect.expect(refused).to_equal(true)
  }
}
