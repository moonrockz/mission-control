///|
/// Generator for arbitrary valid UTF-8 strings covering ASCII, punctuation,
/// spaces, metacharacters, and Unicode codepoints.
#derive(Debug)
priv struct TextCase {
  indices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for TextCase with fn arbitrary(size, state) {
  let indices : ReadOnlyArray[UInt32] = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { indices, }
}

///|
impl @shrink.Shrink for TextCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.indices).map(xs => { indices: xs, })
}

///|
let law_alphabet : Array[Char] = [
  'a', 'Z', '0', '9', ' ', '+', '/', '=', '?', '&', '%', '*', '[', ']', '{', '}',
  '\\', '.', '-', '_', 'é', '日',
]

///|
fn TextCase::render(self : TextCase) -> String {
  let buf = StringBuilder()
  let cap = if self.indices.length() > 24 { 24 } else { self.indices.length() }
  let n = law_alphabet.length().reinterpret_as_uint()
  for i in 0..<cap {
    let idx = (self.indices[i] % n).reinterpret_as_int()
    buf.write_char(law_alphabet[idx])
  }
  buf.to_string()
}

///|
/// Generator for valid SemVer 2.0.0 strings by construction.
#derive(Debug)
priv struct SemVerCase {
  major : UInt32
  minor : UInt32
  patch : UInt32
  pre_tag : UInt32
  pre_num : UInt32
  build_num : UInt32
}

///|
impl @quickcheck.Arbitrary for SemVerCase with fn arbitrary(size, state) {
  let (major, minor, patch, pre_tag, pre_num, build_num) : (
    UInt32,
    UInt32,
    UInt32,
    UInt32,
    UInt32,
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { major, minor, patch, pre_tag, pre_num, build_num, }
}

///|
impl @shrink.Shrink for SemVerCase with fn shrink(self) {
  @shrink.Shrink::shrink(
    (
      self.major,
      self.minor,
      self.patch,
      self.pre_tag,
      self.pre_num,
      self.build_num,
    ),
  ).map(t => {
    major: t.0,
    minor: t.1,
    patch: t.2,
    pre_tag: t.3,
    pre_num: t.4,
    build_num: t.5,
  })
}

///|
fn SemVerCase::render(self : SemVerCase, with_build : Bool) -> String {
  let core = "\{self.major % 5}.\{self.minor % 5}.\{self.patch % 5}"
  let with_pre = match self.pre_tag % 4 {
    0 => core
    1 => "\{core}-\{self.pre_num % 12}"
    2 => "\{core}-alpha.\{self.pre_num % 12}"
    _ => "\{core}-beta"
  }
  if with_build {
    "\{with_pre}+build.\{self.build_num % 100}"
  } else {
    with_pre
  }
}

///|
fn call_std(
  reg : @builtins.BuiltinRegistry,
  ctx : @builtins.BuiltinContext,
  name : String,
  args : Array[@value.Value],
) -> @value.Value? raise {
  guard reg.lookup(name) is Some(entry) else { fail("missing builtin \{name}") }
  entry.call(args, ctx)
}

///|
test "law: base64, base64url, hex and urlquery round-trip losslessly" {
  let reg = @builtins.BuiltinRegistry::standard()
  let ctx = @builtins.BuiltinContext::empty()
  @expect.for_all(count=100, max_size=24, max_shrinks=40, seed=20261201, fn(
    tc : TextCase,
  ) raise {
    let raw = tc.render()
    let v = @value.Value::String(raw)

    guard call_std(reg, ctx, "base64.encode", [v]) is Some(b64) else {
      fail("base64.encode failed")
    }
    guard call_std(reg, ctx, "base64url.encode_no_pad", [v]) is Some(b64u) else {
      fail("base64url.encode_no_pad failed")
    }
    guard call_std(reg, ctx, "hex.encode", [v]) is Some(hx) else {
      fail("hex.encode failed")
    }
    guard call_std(reg, ctx, "urlquery.encode", [v]) is Some(uq) else {
      fail("urlquery.encode failed")
    }

    @expect.expect_all(s => {
      s
      .expect(call_std(reg, ctx, "base64.is_valid", [b64]))
      .to_equal(Some(@value.Value::Bool(true)))
      s.expect(call_std(reg, ctx, "base64.decode", [b64])).to_equal(Some(v))
      s.expect(call_std(reg, ctx, "base64url.decode", [b64u])).to_equal(Some(v))
      s.expect(call_std(reg, ctx, "hex.decode", [hx])).to_equal(Some(v))
      s.expect(call_std(reg, ctx, "urlquery.decode", [uq])).to_equal(Some(v))
    })
  })
}

///|
test "law: semver.compare is a strict total order invariant to build metadata" {
  let reg = @builtins.BuiltinRegistry::standard()
  let ctx = @builtins.BuiltinContext::empty()
  @expect.for_all(count=100, max_size=12, max_shrinks=40, seed=20261202, fn(
    triple : (SemVerCase, SemVerCase, SemVerCase),
  ) raise {
    let a = @value.Value::String(triple.0.render(false))
    let a_build = @value.Value::String(triple.0.render(true))
    let b = @value.Value::String(triple.1.render(false))
    let c = @value.Value::String(triple.2.render(false))

    guard call_std(reg, ctx, "semver.compare", [a, b]) is Some(Number(ab_d)) &&
      ab_d.to_int() is Some(ab) else {
      fail("semver.compare(a,b) failed")
    }
    guard call_std(reg, ctx, "semver.compare", [b, a]) is Some(Number(ba_d)) &&
      ba_d.to_int() is Some(ba) else {
      fail("semver.compare(b,a) failed")
    }
    guard call_std(reg, ctx, "semver.compare", [b, c]) is Some(Number(bc_d)) &&
      bc_d.to_int() is Some(bc) else {
      fail("semver.compare(b,c) failed")
    }
    guard call_std(reg, ctx, "semver.compare", [a, c]) is Some(Number(ac_d)) &&
      ac_d.to_int() is Some(ac) else {
      fail("semver.compare(a,c) failed")
    }

    @expect.expect_all(s => {
      s
      .expect(call_std(reg, ctx, "semver.is_valid", [a_build]))
      .to_equal(Some(@value.Value::Bool(true)))
      s
      .expect(call_std(reg, ctx, "semver.compare", [a, a]))
      .to_equal(Some(@value.Value::int(0)))
      s
      .expect(call_std(reg, ctx, "semver.compare", [a, a_build]))
      .to_equal(Some(@value.Value::int(0)))
      s.expect(ab + ba).to_equal(0)
      if ab <= 0 && bc <= 0 {
        s.expect(ac <= 0).to_equal(true)
      }
      if ab >= 0 && bc >= 0 {
        s.expect(ac >= 0).to_equal(true)
      }
    })
  })
}

///|
test "law: injected Clock and RandomSeed replay deterministically" {
  let reg = @builtins.BuiltinRegistry::standard()
  @expect.for_all(count=60, max_size=16, max_shrinks=40, seed=20261203, fn(
    input : (Int64, UInt64, TextCase),
  ) raise {
    let nanos = input.0
    let seed = input.1
    let key = @value.Value::String(input.2.render())
    let ctx1 = @builtins.BuiltinContext::empty()
      .with_clock(@builtins.Clock::from_unix_nanos(nanos))
      .with_random_seed(@builtins.RandomSeed::from_u64(seed))
    let ctx2 = @builtins.BuiltinContext::empty()
      .with_clock(@builtins.Clock::from_unix_nanos(nanos))
      .with_random_seed(@builtins.RandomSeed::from_u64(seed))

    let t1 = call_std(reg, ctx1, "time.now_ns", [])
    let t2 = call_std(reg, ctx2, "time.now_ns", [])
    let r1 = call_std(reg, ctx1, "rand.intn", [key, @value.Value::int(1000)])
    let r2 = call_std(reg, ctx2, "rand.intn", [key, @value.Value::int(1000)])
    let u1 = call_std(reg, ctx1, "uuid.rfc4122", [key])
    let u2 = call_std(reg, ctx2, "uuid.rfc4122", [key])

    @expect.expect_all(s => {
      s
      .expect(t1)
      .to_equal(Some(@value.Value::Number(@value.Decimal::from_int64(nanos))))
      s.expect(t1).to_equal(t2)
      s.expect(r1).to_equal(r2)
      s.expect(u1).to_equal(u2)
    })
  })
}

///|
test "law: linear-time RE2 regex safety and glob.quote_meta literal round-trip" {
  let reg = @builtins.BuiltinRegistry::standard()
  let ctx = @builtins.BuiltinContext::empty()
  @expect.for_all(count=60, max_size=24, max_shrinks=40, seed=20261204, fn(
    pair : (UInt32, TextCase),
  ) raise {
    let n = (pair.0 % 25U).reinterpret_as_int() + 1
    let pat_buf = StringBuilder()
    let txt_buf = StringBuilder()
    for _ in 0..<n {
      pat_buf.write_string("a?")
      txt_buf.write_char('a')
    }
    for _ in 0..<n {
      pat_buf.write_char('a')
    }
    let matched = call_std(reg, ctx, "regex.match", [
      @value.Value::String(pat_buf.to_string()),
      @value.Value::String(txt_buf.to_string()),
    ])

    let raw = @value.Value::String(pair.1.render())
    guard call_std(reg, ctx, "glob.quote_meta", [raw]) is Some(quoted) else {
      fail("glob.quote_meta failed")
    }
    let glob_ok = call_std(reg, ctx, "glob.match", [
      quoted,
      @value.Value::Null,
      raw,
    ])

    @expect.expect_all(s => {
      s.expect(matched).to_equal(Some(@value.Value::Bool(true)))
      s.expect(glob_ok).to_equal(Some(@value.Value::Bool(true)))
    })
  })
}
