///|
/// Valid-by-construction 32-byte seed for generating `AccessCode` values in
/// QuickCheck laws.
#derive(Debug)
priv struct CodeSeed {
  bytes : ReadOnlyArray[Byte]
}

///|
impl @quickcheck.Arbitrary for CodeSeed with fn arbitrary(size, state) {
  let out : Array[Byte] = Array(capacity=32)
  for _ in 0..<32 {
    let v : UInt32 = @quickcheck.Arbitrary::arbitrary(size, state)
    out.push((v & 0xffU).reinterpret_as_int().to_byte())
  }
  { bytes: ReadOnlyArray::from_array(out), }
}

///|
impl @shrink.Shrink for CodeSeed with fn shrink(_self) {
  Iter::empty()
}

///|
fn CodeSeed::to_code(self : CodeSeed) -> @core.AccessCode {
  let buf : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i in 0..<32 {
    buf[i] = self.bytes[i]
  }
  @core.AccessCode::of_bytes(Bytes::from_array(buf)) catch {
    _ => abort("32-byte seed always yields a valid AccessCode")
  }
}

///|
test "law: AccessCode round-trips formatted and compact forms and redacts debug output" {
  @expect.for_all(
    (seed : CodeSeed) => {
      @expect.expect_all(s => {
        let code = seed.to_code()
        let from_text = @core.AccessCode(code.to_text()) catch {
          _ => {
            s
            .expect(false, label="formatted AccessCode must parse")
            .to_be_true()
            return
          }
        }
        let from_compact = @core.AccessCode(code.compact()) catch {
          _ => {
            s.expect(false, label="compact AccessCode must parse").to_be_true()
            return
          }
        }
        let debug_repr = @debug.to_string(code)
        s.expect(from_text == code, label="formatted round-trip").to_be_true()
        s.expect(from_compact == code, label="compact round-trip").to_be_true()
        s
        .expect(code.matches(from_text), label="constant-time match")
        .to_be_true()
        s.expect(code.to_text().length(), label="formatted length").to_equal(9)
        s.expect(code.compact().length(), label="compact length").to_equal(8)
        s
        .expect(debug_repr.contains(code.compact()), label="redacts compact")
        .to_be_false()
        s
        .expect(debug_repr.contains(code.to_text()), label="redacts formatted")
        .to_be_false()
      })
    },
    count=120,
    max_size=10,
    max_shrinks=50,
    seed=4010,
  )
}

///|
test "law: AccessCodes enforces single-use redemption, expiry, immutability, and 5-failure lockout" {
  let grant : @core.Grant = { surface: Browser, project: None, }
  @expect.for_all(
    (pair : (CodeSeed, CodeSeed)) => {
      @expect.expect_all(s => {
        let (valid_seed, wrong_seed) = pair
        let valid = valid_seed.to_code()
        let wrong = wrong_seed.to_code()
        let t0 = @app.UnixMillis(1_000_000L)
        let issued = @core.AccessCodes::empty().issue(valid, grant, t0)

        // Redeeming within TTL succeeds once and consumes the code.
        let t_ok = @app.UnixMillis(1_000_000L + 10_000L)
        match issued.redeem(valid, t_ok) {
          Redeemed(got, after) => {
            s.expect(got, label="redeemed grant").to_equal(grant)
            s
            .expect(
              after.redeem(valid, t_ok) is Rejected(_),
              label="single-use rejects replay",
            )
            .to_be_true()
            // Immutability: original snapshot still redeems cleanly.
            match issued.redeem(valid, t_ok) {
              Redeemed(orig, _) =>
                s
                .expect(orig, label="original snapshot immutable")
                .to_equal(grant)
              _ =>
                s
                .expect(false, label="original snapshot must stay redeemable")
                .to_be_true()
            }
          }
          _ =>
            s
            .expect(false, label="valid code within TTL must redeem")
            .to_be_true()
        }

        // Redeeming after TTL expires cleanly.
        let t_expired = @app.UnixMillis(
          1_000_000L + @core.access_code_life_seconds.to_int64() * 1000L + 1L,
        )
        s
        .expect(
          issued.redeem(valid, t_expired) is Rejected(_),
          label="expired code rejected",
        )
        .to_be_true()

        // Five consecutive wrong attempts lock out and invalidate active codes.
        if wrong != valid {
          let mut st = issued
          let mut locked = false
          for attempt in 0..<5 {
            match st.redeem(wrong, t_ok) {
              Rejected(next) => st = next
              LockedOut(next) => {
                st = next
                locked = attempt == 4
              }
              Redeemed(_, _) => {
                s
                .expect(false, label="wrong code must never redeem")
                .to_be_true()
                return
              }
            }
          }
          s.expect(locked, label="locks out on 5th failure").to_be_true()
          s
          .expect(
            st.redeem(valid, t_ok) is Rejected(_),
            label="lockout invalidates pending valid codes",
          )
          .to_be_true()
        }
      })
    },
    count=80,
    max_size=10,
    max_shrinks=50,
    seed=4011,
  )
}
