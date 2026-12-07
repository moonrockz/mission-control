///|
let max_ulid_time : Int64 = 281474976710655L

///|
test "law: next_ulid advances on a later, equal, or earlier clock or reports random overflow" {
  @expect.for_all(
    (seed : (UInt64, UInt64)) => {
      let time = (seed.0 & 0xFFFFFFFFFFFFUL).reinterpret_as_int64()
      let entropy = @resource.RandomBits::of_bytes(
        Bytes::makei(10, i => {
          let bits = if i < 8 {
            seed.1 >> (i * 8)
          } else {
            seed.0 >> (i * 8 - 16)
          }
          bits.to_byte()
        }),
      )
      let previous = generated_ulid(time, entropy)
      let full = generated_ulid(time, random(0xFF))
      let earlier = time / 2L
      let later = time + (max_ulid_time - time + 1L) / 2L
      for
        (last, now) in [
          (previous, earlier),
          (previous, time),
          (previous, later),
          (full, earlier),
          (full, time),
          (full, later),
        ] {
        let overflow = last == full && now <= time
        try @resource.next_ulid(last=Some(last), now~, random=entropy) catch {
          RandomOverflow(last=reported) =>
            @expect.expect_all(s => {
              s.expect(overflow).to_equal(true)
              s.expect(reported).to_equal(last)
            })
          ClockOutOfRange(time=reported) =>
            fail("unexpected clock error for \{reported}")
        } noraise {
          next =>
            @expect.expect_all(s => {
              s.expect(overflow).to_equal(false)
              s.expect(next > last).to_equal(true)
              s.expect(next.to_text() > last.to_text()).to_equal(true)
              s
              .expect(next.time())
              .to_equal(if now > time { now } else { time })
            })
        }
      }
    },
    seed=0xa226_0005UL,
    count=64U,
    max_size=64U,
  )
}

///|
test "law: next_ulid rejects times outside 48 bits even when a last ID exists" {
  @expect.for_all(
    (seed : UInt32) => {
      let entropy = random(0xFF)
      let previous = generated_ulid(max_ulid_time, entropy)
      let delta = seed.to_int64() + 1L
      @expect.expect_all(s => {
        for now in [-1L, -delta, max_ulid_time + 1L, max_ulid_time + delta] {
          for last in [None, Some(previous)] {
            let error = try
              @resource.next_ulid(last~, now~, random=entropy)
            catch {
              ClockOutOfRange(time~) => Some(time)
              RandomOverflow(..) => None
            } noraise {
              _ => None
            }
            s.expect(error).to_equal(Some(now))
          }
        }
      })
    },
    seed=0xa226_0006UL,
    count=48U,
    max_size=64U,
  )
}
