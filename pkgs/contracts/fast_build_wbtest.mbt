///|
test "only a stamped build adds its channel, number and revision" {
  let commit = "d0053184" + "a".repeat(32)
  let v = Version::Version("0.19.0")
  assert_eq(describe_build(v, None), "0.19.0")
  assert_eq(build_description(), version().to_string())
  assert_eq(
    describe_build(v, parse_stamp("insiders", 42L, commit)),
    "0.19.0 insiders-42 " + commit,
  )
  assert_eq(
    describe_build(v, parse_stamp("dev", 1L, commit)),
    "0.19.0 dev-1 " + commit,
  )
  assert_true(parse_stamp("insiders", 0L, commit) is None)
  assert_true(parse_stamp("insiders", 1L, commit + "a") is None)
  assert_true(parse_stamp("insiders", 1L, "x".repeat(40)) is None)
}
