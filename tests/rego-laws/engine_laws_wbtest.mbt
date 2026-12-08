///|
/// Valid exact decimal generator input (coefficient in `Int32` and small scale
/// in `-4..4`), constructed valid by construction with a validity-preserving
/// shrinker.
#derive(Debug)
priv struct DecimalCase {
  coeff : Int32
  scale : Int32
}

///|
impl @quickcheck.Arbitrary for DecimalCase with fn arbitrary(size, state) {
  let (coeff, raw_scale) : (Int32, Int32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  let scale = raw_scale % 5
  { coeff, scale, }
}

///|
impl @shrink.Shrink for DecimalCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.coeff, self.scale)).map(parts => {
    coeff: parts.0,
    scale: parts.1 % 5,
  })
}

///|
fn DecimalCase::to_decimal(self : DecimalCase) -> @value.Decimal {
  let base = @value.Decimal::from_int(self.coeff)
  let exp_str = "1e\{self.scale}"
  let factor = @value.Decimal(exp_str) catch { _ => @value.Decimal::one() }
  base.mul(factor) catch {
    _ => base
  }
}

///|
/// Generator choices for mixed-type Rego `Value` trees covering all 7 OPA
/// runtime variants (`Null`, `Bool`, `Number`, `String`, `Array`, `Object`,
/// `Set`), plus JSON-only projection for JSON round-trip laws.
#derive(Debug)
priv struct ValueCase {
  tag : UInt32
  num : Int32
  flag : Bool
  str_idx : UInt32
  elems : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for ValueCase with fn arbitrary(size, state) {
  let (tag, num, flag, str_idx, elems) : (
    UInt32,
    Int32,
    Bool,
    UInt32,
    ReadOnlyArray[UInt32],
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { tag, num, flag, str_idx, elems, }
}

///|
impl @shrink.Shrink for ValueCase with fn shrink(self) {
  @shrink.Shrink::shrink(
    (self.tag, self.num, self.flag, self.str_idx, self.elems),
  ).map(parts => {
    tag: parts.0,
    num: parts.1,
    flag: parts.2,
    str_idx: parts.3,
    elems: parts.4,
  })
}

///|
fn sample_string(idx : UInt32) -> String {
  match idx % 8 {
    0 => ""
    1 => "a"
    2 => "b"
    3 => "hello"
    4 => "line\nbreak"
    5 => "quote\"slash\\"
    6 => "日本語"
    _ => "z_9"
  }
}

///|
fn ValueCase::to_value(self : ValueCase, json_only : Bool) -> @value.Value {
  let kind = if json_only { self.tag % 6 } else { self.tag % 7 }
  let cap = if self.elems.length() > 4 { 4 } else { self.elems.length() }
  match kind {
    0 => @value.Value::Null
    1 => @value.Value::Bool(self.flag)
    2 => @value.Value::int(self.num % 1000)
    3 => @value.Value::String(sample_string(self.str_idx))
    4 => {
      let arr : Array[@value.Value] = []
      for i in 0..<cap {
        arr.push(@value.Value::int((self.elems[i] % 100).reinterpret_as_int()))
      }
      @value.Value::array(arr)
    }
    5 => {
      let pairs : Array[(String, @value.Value)] = []
      for i in 0..<cap {
        let k = sample_string(self.elems[i])
        let v = @value.Value::int((self.elems[i] % 50).reinterpret_as_int())
        pairs.push((k, v))
      }
      @value.Value::string_object(pairs)
    }
    _ => {
      let items : Array[@value.Value] = []
      for i in 0..<cap {
        items.push(@value.Value::int((self.elems[i] % 20).reinterpret_as_int()))
      }
      @value.Value::set(items)
    }
  }
}

///|
/// Generator choices for `StepBudget` termination tests.
#derive(Debug)
priv struct BudgetCase {
  raw_budget : UInt32
  range_hi : UInt32
}

///|
impl @quickcheck.Arbitrary for BudgetCase with fn arbitrary(size, state) {
  let (raw_budget, range_hi) : (UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { raw_budget, range_hi, }
}

///|
impl @shrink.Shrink for BudgetCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.raw_budget, self.range_hi)).map(parts => {
    raw_budget: parts.0,
    range_hi: parts.1,
  })
}

///|
test "law: exact Decimal arithmetic satisfies algebraic and normalization invariants" {
  @expect.for_all(count=80, max_size=12, max_shrinks=40, seed=20260410, (
    pair : (DecimalCase, DecimalCase),
  ) => {
    let a = pair.0.to_decimal()
    let b = pair.1.to_decimal()
    @expect.expect_all(s => {
      // Commutativity of + and *
      s.expect(a.add(b)).to_equal(b.add(a))
      s.expect(a.mul(b)).to_equal(b.mul(a))
      // Additive inverse and round-trip subtraction
      s.expect(a.add(a.neg())).to_equal(@value.Decimal::zero())
      s.expect(a.add(b).sub(b)).to_equal(a)
      // Canonical normalization across representations
      let text = a.to_string()
      let reparsed = @value.Decimal(text) catch { _ => @value.Decimal::zero() }
      s.expect(reparsed).to_equal(a)
    })
  })
}

///|
test "law: Value total ordering is reflexive, antisymmetric and transitive" {
  @expect.for_all(count=80, max_size=10, max_shrinks=40, seed=20260411, (
    triple : (ValueCase, ValueCase, ValueCase),
  ) => {
    let a = triple.0.to_value(false)
    let b = triple.1.to_value(false)
    let c = triple.2.to_value(false)
    let ab = a.compare(b)
    let ba = b.compare(a)
    let bc = b.compare(c)
    let ac = a.compare(c)
    @expect.expect_all(s => {
      // Reflexivity
      s.expect(a.compare(a)).to_equal(0)
      // Antisymmetry
      s.expect(ab == -ba).to_equal(true)
      // Consistency with Eq
      s.expect(ab == 0).to_equal(a == b)
      // Transitivity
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
test "law: RegoSet and RegoObject are deterministic under insertion order" {
  @expect.for_all(count=60, max_size=10, max_shrinks=40, seed=20260412, (
    cases : ReadOnlyArray[ValueCase],
  ) => {
    let n = if cases.length() > 6 { 6 } else { cases.length() }
    let forward : Array[@value.Value] = []
    let reverse : Array[@value.Value] = []
    let obj_fwd : Array[(@value.Value, @value.Value)] = []
    let obj_rev : Array[(@value.Value, @value.Value)] = []
    for i in 0..<n {
      let v = cases[i].to_value(false)
      forward.push(v)
      // Distinct keys mapped to deterministic values so overwrite order cannot differ.
      let k = @value.Value::int(i)
      obj_fwd.push((k, v))
    }
    let mut j = n - 1
    while j >= 0 {
      reverse.push(forward[j])
      obj_rev.push(obj_fwd[j])
      j -= 1
    }
    @expect.expect_all(s => {
      s
      .expect(@value.RegoSet::of(forward))
      .to_equal(@value.RegoSet::of(reverse))
      s
      .expect(@value.RegoObject::of(obj_fwd))
      .to_equal(@value.RegoObject::of(obj_rev))
    })
  })
}

///|
test "law: JSON-representable Values round-trip losslessly through JSON" {
  @expect.for_all(count=80, max_size=10, max_shrinks=40, seed=20260413, (
    vc : ValueCase,
  ) => {
    let v = vc.to_value(true)
    let encoded = v.to_json_string()
    let decoded = @value.Value::from_json_string(encoded)
    @expect.expect(decoded).to_equal(v)
  })
}

///|
test "law: Plan VM evaluation always terminates cleanly under StepBudget" {
  let policy = @rego.compile_sources([])
  @expect.for_all(count=40, max_size=10, max_shrinks=20, seed=20260414, (
    bc : BudgetCase,
  ) => {
    let limit = (bc.raw_budget % 60).reinterpret_as_int() + 1
    let hi = (bc.range_hi % 30).reinterpret_as_int() + 1
    let opts = @rego.default_options().with_step_budget(
      @rego.step_budget(limit),
    )
    let query = "[x | some x in numbers.range(1, \{hi})]"
    let terminated_cleanly = try {
      let res = @rego.eval_query_source(policy, query, options=opts)
      res.is_defined()
    } catch {
      @rego.Eval(@vm.BudgetExceeded(limit=l)) => l == limit
      _ => false
    }
    @expect.expect(terminated_cleanly).to_equal(true)
  })
}
