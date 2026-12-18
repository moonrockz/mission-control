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

///|
test "BuildIdentity round-trips stable and fast-track descriptions" {
  let commit = "d0053184" + "a".repeat(32)
  let stable = BuildIdentity::parse("0.19.0")
  assert_eq(stable.version().to_string(), "0.19.0")
  assert_eq(stable.channel(), Stable)
  assert_true(stable.fast() is None)
  assert_eq(stable.to_string(), "0.19.0")

  let insiders = BuildIdentity::parse("0.19.0 insiders-42 " + commit)
  assert_eq(insiders.version().to_string(), "0.19.0")
  assert_eq(insiders.channel(), Insiders)
  assert_eq(insiders.to_string(), "0.19.0 insiders-42 " + commit)
  guard insiders.fast() is Some(fast) else { fail("expected fast build") }
  assert_eq(fast.channel(), Insiders)
  assert_eq(fast.number(), 42L)
  assert_eq(fast.commit(), commit)
  assert_eq(fast.tag(), "insiders-42")

  // Smart constructor boundaries on both sides of each limit.
  assert_eq(FastTrackChannel("dev"), Dev)
  assert_eq(FastTrackChannel("insiders"), Insiders)
  assert_true(
    (Ok(FastTrackChannel("stable")) catch { e => Err(e) })
    is Err(InvalidChannel("stable")),
  )
  assert_true(
    (Ok(FastBuildIdentity(Insiders, -1L, commit)) catch { e => Err(e) })
    is Err(InvalidNumber(-1L)),
  )
  assert_true(
    (Ok(FastBuildIdentity(Insiders, 0L, commit)) catch { e => Err(e) })
    is Err(InvalidNumber(0L)),
  )
  assert_eq(FastBuildIdentity(Insiders, 1L, commit).number(), 1L)
  let short_commit = "a".repeat(39)
  let long_commit = "a".repeat(41)
  let upper_commit = "A" + "a".repeat(39)
  assert_true(
    (Ok(FastBuildIdentity(Insiders, 1L, short_commit)) catch { e => Err(e) })
    is Err(InvalidCommit(_)),
  )
  assert_true(
    (Ok(FastBuildIdentity(Insiders, 1L, long_commit)) catch { e => Err(e) })
    is Err(InvalidCommit(_)),
  )
  assert_true(
    (Ok(FastBuildIdentity(Insiders, 1L, upper_commit)) catch { e => Err(e) })
    is Err(InvalidCommit(_)),
  )

  // BuildIdentity::parse boundaries: 18-digit ok, 19-digit rejected, invalid channel/commit/format.
  let max18 = BuildIdentity::parse(
    "0.19.0 insiders-999999999999999999 " + commit,
  )
  assert_eq(max18.fast().unwrap().number(), 999999999999999999L)
  let parse_res = (text : String) => {
    Ok(BuildIdentity::parse(text)) catch {
      e => Err(e)
    }
  }
  assert_true(
    parse_res("0.19.0 insiders-1000000000000000000 " + commit)
    is Err(InvalidFormat(_)),
  )
  assert_true(
    parse_res("0.19.0 stable-1 " + commit) is Err(InvalidChannel("stable")),
  )
  assert_true(parse_res("0.19.0 insiders-0 " + commit) is Err(InvalidFormat(_)))
  assert_true(
    parse_res("0.19.0 insiders-01 " + commit) is Err(InvalidFormat(_)),
  )
  assert_true(
    parse_res("0.19.0 insiders--1 " + commit) is Err(InvalidFormat(_)),
  )
  assert_true(
    parse_res("0.19.0 insiders-1 " + short_commit) is Err(InvalidCommit(_)),
  )
  assert_true(
    parse_res("0.19.0 insiders-1 " + upper_commit) is Err(InvalidCommit(_)),
  )
  assert_true(parse_res("not-a-version") is Err(InvalidFormat(_)))
}
