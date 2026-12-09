// Laws of the host contract of `moonrockz/resource/extension`: the limits of
// a call and the digest of a module.

///|
fn host_limit_kind(
  make : () -> Unit raise @extension.HostLimitError,
) -> (@extension.HostLimitKind, Int64)? {
  try make() catch {
    InvalidHostLimit(limit~, value~, ..) => Some((limit, value))
  } noraise {
    _ => None
  }
}

///|
test "law: an accepted limit is equal to its number, and a number outside the range raises" {
  @expect.for_all(
    (seeds : (UInt32, UInt32)) => {
      let (first, second) = seeds
      // One number inside each range.
      let memory = 1 + pick(first, 1024)
      let instructions = 1000000L +
        pick(first, 19999).to_int64() * 1000000L +
        pick(second, 1000001).to_int64()
      let deadline = 100 + pick(second, 299901)
      let total = 1000 + pick(first >> 3, 3599001)
      // One number below and one number above each range.
      let memory_above = 1025 + pick(second, 100000)
      let instructions_below = pick(second, 1000000).to_int64()
      let instructions_above = 20000000001L + pick(first, 1000000).to_int64()
      let deadline_below = pick(first, 100)
      let deadline_above = 300001 + pick(second, 100000)
      let total_below = pick(second, 1000)
      let total_above = 3600001 + pick(first, 100000)
      let limits = try
        @extension.HostLimits(
          memory=@extension.MemoryCeiling(memory),
          instructions=@extension.InstructionBudget(instructions),
          deadline=@extension.CallDeadline(deadline),
          total=@extension.TotalCallTime(total),
        )
      catch {
        _ => abort("each generated limit is inside its range")
      } noraise {
        limits => limits
      }
      @expect.expect_all(s => {
        s.expect(limits.memory().mebibytes()).to_equal(memory)
        s.expect(limits.memory().pages()).to_equal(memory * 16)
        s.expect(limits.instructions().instructions()).to_equal(instructions)
        s.expect(limits.deadline().milliseconds()).to_equal(deadline)
        s.expect(limits.total().milliseconds()).to_equal(total)
        s
        .expect(
          host_limit_kind(() => {
            ignore(@extension.MemoryCeiling(-pick(first, 100000)))
          }),
        )
        .to_equal(
          Some(
            (@extension.HostLimitKind::Memory, -pick(first, 100000).to_int64()),
          ),
        )
        s
        .expect(
          host_limit_kind(() => ignore(@extension.MemoryCeiling(memory_above))),
        )
        .to_equal(
          Some((@extension.HostLimitKind::Memory, memory_above.to_int64())),
        )
        s
        .expect(
          host_limit_kind(() => {
            ignore(@extension.InstructionBudget(instructions_below))
          }),
        )
        .to_equal(
          Some((@extension.HostLimitKind::Instructions, instructions_below)),
        )
        s
        .expect(
          host_limit_kind(() => {
            ignore(@extension.InstructionBudget(-instructions))
          }),
        )
        .to_equal(Some((@extension.HostLimitKind::Instructions, -instructions)))
        s
        .expect(
          host_limit_kind(() => {
            ignore(@extension.InstructionBudget(instructions_above))
          }),
        )
        .to_equal(
          Some((@extension.HostLimitKind::Instructions, instructions_above)),
        )
        s
        .expect(
          host_limit_kind(() => ignore(@extension.CallDeadline(deadline_below))),
        )
        .to_equal(
          Some((@extension.HostLimitKind::Deadline, deadline_below.to_int64())),
        )
        s
        .expect(
          host_limit_kind(() => ignore(@extension.CallDeadline(deadline_above))),
        )
        .to_equal(
          Some((@extension.HostLimitKind::Deadline, deadline_above.to_int64())),
        )
        s
        .expect(
          host_limit_kind(() => ignore(@extension.TotalCallTime(total_below))),
        )
        .to_equal(
          Some((@extension.HostLimitKind::TotalTime, total_below.to_int64())),
        )
        s
        .expect(
          host_limit_kind(() => ignore(@extension.TotalCallTime(total_above))),
        )
        .to_equal(
          Some((@extension.HostLimitKind::TotalTime, total_above.to_int64())),
        )
      })
    },
    seed=0xe106_0101UL,
    count=128U,
    max_size=32U,
  )
}

///|
let digest_digits : String = "0123456789abcdef"

///|
/// The 32 bytes of a hash.
fn gen_hash(first : UInt32, second : UInt32) -> Bytes {
  Bytes::makei(32, index => {
    let seed = if index % 2 == 0 { first } else { second }
    pick(seed >> (index % 24), 256).to_byte()
  })
}

///|
fn sha256_digest_rule(text : String) -> @extension.Sha256DigestRule? {
  try @extension.Sha256Digest(text) catch {
    InvalidSha256Digest(rule~, ..) => Some(rule)
  } noraise {
    _ => None
  }
}

///|
test "law: an accepted digest is equal to its text, and a text with one broken rule raises" {
  @expect.for_all(
    (seeds : (UInt32, UInt32)) => {
      let hash = gen_hash(seeds.0, seeds.1)
      let digest = @extension.Sha256Digest::of_hash(hash) catch {
        _ => abort("a hash of 32 bytes has a digest")
      }
      let text = digest.as_str()
      let again = @extension.Sha256Digest(text) catch {
        _ => abort("the text of a digest is a digest: \{text}")
      }
      // The text has the two digits of each byte, in the order of the bytes.
      let expected = StringBuilder()
      for index in 0..<32 {
        let byte = hash[index].to_int()
        expected.write_string(unit_text(digest_digits, byte >> 4))
        expected.write_string(unit_text(digest_digits, byte & 0xF))
      }
      let place = pick(seeds.0 >> 4, 64)
      let before = text.unsafe_substring(start=0, end=place)
      let after = text.unsafe_substring(start=place + 1, end=64)
      @expect.expect_all(s => {
        s.expect(text).to_equal(expected.to_string())
        s.expect(again).to_equal(digest)
        s.expect(again.as_str()).to_equal(text)
        // One broken rule for each text.
        s
        .expect(sha256_digest_rule(before + after))
        .to_equal(Some(@extension.Sha256DigestRule::WrongLength))
        s
        .expect(sha256_digest_rule(text + "0"))
        .to_equal(Some(@extension.Sha256DigestRule::WrongLength))
        s
        .expect(sha256_digest_rule(before + "A" + after))
        .to_equal(Some(@extension.Sha256DigestRule::InvalidCharacter))
        s
        .expect(sha256_digest_rule(before + "g" + after))
        .to_equal(Some(@extension.Sha256DigestRule::InvalidCharacter))
        s
        .expect(sha256_digest_rule(before + "-" + after))
        .to_equal(Some(@extension.Sha256DigestRule::InvalidCharacter))
      })
    },
    seed=0xe106_0102UL,
    count=128U,
    max_size=32U,
  )
}
