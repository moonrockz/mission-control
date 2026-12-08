///|
fn add_fn(
  list : Array[(String, BuiltinEntry)],
  name : String,
  arity : Int32,
  func : (ReadOnlyArray[@value.Value], BuiltinContext) -> Result[
    @value.Value?,
    BuiltinError,
  ],
) -> Unit {
  list.push(
    (name, { name: BuiltinName::trusted(name), arity: Fixed(arity), func, }),
  )
}

///|
fn count_codepoints(s : String) -> Int32 {
  let mut count = 0
  for _ in s {
    count += 1
  }
  count
}

///|
fn collection_values(v : @value.Value) -> ReadOnlyArray[@value.Value]? {
  match v {
    Array(items) => Some(items)
    Set(s) => Some(s.items())
    _ => None
  }
}

///|
fn object_merge_deep(
  a : @value.RegoObject,
  b : @value.RegoObject,
) -> @value.RegoObject {
  let mut result = a
  for entry in b.entries() {
    let (k, bv) = entry
    let merged = match (result.get(k), bv) {
      (Some(Object(ao)), Object(bo)) =>
        @value.Value::Object(object_merge_deep(ao, bo))
      _ => bv
    }
    result = result.insert(k, merged)
  }
  result
}

///|
fn eval_err(name : String, message : String) -> BuiltinError {
  EvalFailure(name~, message~)
}

///|
fn decimal_err_to_builtin(
  name : String,
  err : @value.DecimalError,
  fallback_msg : String,
) -> BuiltinError {
  match err {
    @value.DecimalError::TooManyDigits(digits~) => DecimalLimit(name~, digits~)
    _ => EvalFailure(name~, message=fallback_msg)
  }
}

///|
/// Returns `10^max_digits` (`1e+10000000`) in 9 squarings of 1-limb decimals.
fn decimal_limit_bound() -> @value.Decimal {
  let s0 = @value.Decimal("1e31250") catch { _ => return @value.Decimal::one() }
  let s1 = s0.mul(s0) catch { _ => return s0 }
  let s2 = s1.mul(s1) catch { _ => return s1 }
  let s3 = s2.mul(s2) catch { _ => return s2 }
  let s4 = s3.mul(s3) catch { _ => return s3 }
  let s5 = s4.mul(s4) catch { _ => return s4 }
  let s6 = s5.mul(s5) catch { _ => return s5 } // 1e2000000
  let s7 = s6.mul(s6) catch { _ => return s6 } // 1e4000000
  let s8 = s7.mul(s7) catch { _ => return s7 } // 1e8000000
  s8.mul(s6) catch {
    _ => s8
  } // 1e10000000
}

///|
/// Converts an integer `Decimal` to `BigInt`, mapping `TooManyDigits` to
/// `DecimalLimit` and non-integers to `EvalFailure`.
fn require_bigint(
  name : String,
  d : @value.Decimal,
  non_int_msg : String,
) -> @bigint.BigInt raise BuiltinError {
  if !d.is_integer() {
    raise eval_err(name, non_int_msg)
  }
  let bi = d.to_bigint() catch {
    err => raise decimal_err_to_builtin(name, err, non_int_msg)
  }
  match bi {
    Some(n) => n
    None => raise eval_err(name, non_int_msg)
  }
}

///|
/// Converts a `BigInt` back to a `Decimal`, mapping `TooManyDigits` to
/// `DecimalLimit`.
fn bigint_to_decimal_value(
  name : String,
  n : @bigint.BigInt,
) -> @value.Value? raise BuiltinError {
  let d = @value.Decimal::from_bigint(n) catch {
    err => raise decimal_err_to_builtin(name, err, "decimal overflow")
  }
  Some(Number(d))
}

///|
fn value_subset(sup : @value.Value, sub : @value.Value) -> Bool {
  match (sup, sub) {
    (Object(a), Object(b)) => {
      for entry in b.entries() {
        let (k, bv) = entry
        match a.get(k) {
          Some(av) => if !value_subset(av, bv) { return false }
          None => return false
        }
      }
      true
    }
    (Set(a), Set(b)) => {
      for item in b.items() {
        if !a.contains(item) {
          return false
        }
      }
      true
    }
    (Array(a), Set(b)) => {
      let a_set = @value.RegoSet::of(copy_values(a))
      for item in b.items() {
        if !a_set.contains(item) {
          return false
        }
      }
      true
    }
    (Array(a), Array(b)) => {
      // OPA `object.subset` checks contiguous subarray or subset? In OPA,
      // for arrays `object.subset(super, sub)` checks that `sub` appears
      // as a contiguous subsequence of `super` (or element-wise subset match).
      let blen = b.length()
      let alen = a.length()
      if blen == 0 {
        return true
      }
      if blen > alen {
        return false
      }
      for start in 0..<=(alen - blen) {
        let mut ok = true
        for j in 0..<blen {
          if !value_subset(a[start + j], b[j]) {
            ok = false
            break
          }
        }
        if ok {
          return true
        }
      }
      false
    }
    (a, b) => a == b
  }
}

///|
fn copy_values(items : ReadOnlyArray[@value.Value]) -> Array[@value.Value] {
  let out : Array[@value.Value] = []
  for item in items {
    out.push(item)
  }
  out
}

///|
fn extract_key_list(v : @value.Value) -> Array[@value.Value]? {
  match v {
    Array(items) => Some(copy_values(items))
    Set(s) => Some(copy_values(s.items()))
    Object(o) => {
      let keys : Array[@value.Value] = []
      for e in o.entries() {
        keys.push(e.0)
      }
      Some(keys)
    }
    _ => None
  }
}

///|
fn register_core_builtins(list : Array[(String, BuiltinEntry)]) -> Unit {
  // --- Aggregates ---
  add_fn(list, "count", 1, (args, _) => {
    match args[0] {
      Array(a) => Ok(Some(@value.Value::int(a.length())))
      Set(s) => Ok(Some(@value.Value::int(s.length())))
      Object(o) => Ok(Some(@value.Value::int(o.length())))
      String(s) => Ok(Some(@value.Value::int(count_codepoints(s))))
      _ => Err(eval_err("count", "operand must be a collection or string"))
    }
  })
  add_fn(list, "sum", 1, (args, _) => {
    guard collection_values(args[0]) is Some(items) else { return Ok(None) }
    let mut acc = @value.Decimal::zero()
    for item in items {
      guard item is Number(d) else { return Ok(None) }
      acc = acc.add(d) catch {
        err => return Err(decimal_err_to_builtin("sum", err, "sum failed"))
      }
    }
    Ok(Some(Number(acc)))
  })
  add_fn(list, "product", 1, (args, _) => {
    guard collection_values(args[0]) is Some(items) else { return Ok(None) }
    let mut acc = @value.Decimal::one()
    for item in items {
      guard item is Number(d) else { return Ok(None) }
      acc = acc.mul(d) catch {
        err =>
          return Err(decimal_err_to_builtin("product", err, "product failed"))
      }
    }
    Ok(Some(Number(acc)))
  })
  add_fn(list, "min", 1, (args, _) => {
    guard collection_values(args[0]) is Some(items) else { return Ok(None) }
    if items.is_empty() {
      return Ok(None)
    }
    let mut best = items[0]
    for i in 1..<items.length() {
      if items[i].compare(best) < 0 {
        best = items[i]
      }
    }
    Ok(Some(best))
  })
  add_fn(list, "max", 1, (args, _) => {
    guard collection_values(args[0]) is Some(items) else { return Ok(None) }
    if items.is_empty() {
      return Ok(None)
    }
    let mut best = items[0]
    for i in 1..<items.length() {
      if items[i].compare(best) > 0 {
        best = items[i]
      }
    }
    Ok(Some(best))
  })
  add_fn(list, "all", 1, (args, _) => {
    guard collection_values(args[0]) is Some(items) else { return Ok(None) }
    for item in items {
      if item != Bool(true) {
        return Ok(Some(Bool(false)))
      }
    }
    Ok(Some(Bool(true)))
  })
  add_fn(list, "any", 1, (args, _) => {
    guard collection_values(args[0]) is Some(items) else { return Ok(None) }
    for item in items {
      if item == Bool(true) {
        return Ok(Some(Bool(true)))
      }
    }
    Ok(Some(Bool(false)))
  })
  add_fn(list, "sort", 1, (args, _) => {
    guard collection_values(args[0]) is Some(items) else { return Ok(None) }
    let sorted = copy_values(items)
    sorted.sort()
    Ok(Some(@value.Value::array(sorted)))
  })

  // --- Arithmetic & Numbers ---
  add_fn(list, "plus", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        let res = a.add(b) catch {
          err => return Err(decimal_err_to_builtin("plus", err, "plus failed"))
        }
        Ok(Some(Number(res)))
      }
      _ => Err(eval_err("plus", "operands must be numbers"))
    }
  })
  add_fn(list, "minus", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        let res = a.sub(b) catch {
          err =>
            return Err(decimal_err_to_builtin("minus", err, "minus failed"))
        }
        Ok(Some(Number(res)))
      }
      (Set(a), Set(b)) => Ok(Some(Set(a.diff(b))))
      _ => Err(eval_err("minus", "operands must be numbers or sets"))
    }
  })
  add_fn(list, "mul", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        let res = a.mul(b) catch {
          err => return Err(decimal_err_to_builtin("mul", err, "mul failed"))
        }
        Ok(Some(Number(res)))
      }
      _ => Err(eval_err("mul", "operands must be numbers"))
    }
  })
  add_fn(list, "div", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        let q = a.div(b) catch {
          err =>
            return Err(decimal_err_to_builtin("div", err, "divide by zero"))
        }
        Ok(Some(Number(q)))
      }
      _ => Err(eval_err("div", "operands must be numbers"))
    }
  })
  add_fn(list, "rem", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        let r = a.rem(b) catch {
          err =>
            return Err(
              decimal_err_to_builtin("rem", err, "invalid modulo operand"),
            )
        }
        Ok(Some(Number(r)))
      }
      _ => Err(eval_err("rem", "operands must be integers"))
    }
  })
  add_fn(list, "abs", 1, (args, _) => {
    match args[0] {
      Number(a) => Ok(Some(Number(a.abs())))
      _ => Err(eval_err("abs", "operand must be a number"))
    }
  })
  add_fn(list, "round", 1, (args, _) => {
    match args[0] {
      Number(a) => Ok(Some(Number(a.round())))
      _ => Err(eval_err("round", "operand must be a number"))
    }
  })
  add_fn(list, "ceil", 1, (args, _) => {
    match args[0] {
      Number(a) => Ok(Some(Number(a.ceil())))
      _ => Err(eval_err("ceil", "operand must be a number"))
    }
  })
  add_fn(list, "floor", 1, (args, _) => {
    match args[0] {
      Number(a) => Ok(Some(Number(a.floor())))
      _ => Err(eval_err("floor", "operand must be a number"))
    }
  })
  add_fn(list, "to_number", 1, (args, _) => {
    match args[0] {
      Number(d) => Ok(Some(Number(d)))
      Bool(true) => Ok(Some(Number(@value.Decimal::one())))
      Bool(false) | Null => Ok(Some(Number(@value.Decimal::zero())))
      String(s) => {
        let d = @value.Decimal(s) catch {
          err =>
            return Err(
              decimal_err_to_builtin("to_number", err, "invalid numeric string"),
            )
        }
        Ok(Some(Number(d)))
      }
      _ => Err(eval_err("to_number", "unsupported operand type"))
    }
  })
  add_fn(list, "numbers.range", 2, (args, ctx) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        let lo = require_bigint("numbers.range", a, "operands must be integers") catch {
          err => return Err(err)
        }
        let hi = require_bigint("numbers.range", b, "operands must be integers") catch {
          err => return Err(err)
        }
        let one = @bigint.BigInt::from_int(1)
        let span = if lo <= hi { hi - lo } else { lo - hi }
        let count = span + one
        let max_len = match ctx.remaining_steps() {
          Some(rem) => if rem < 0 { 0 } else { rem }
          None => 100_000
        }
        if count > @bigint.BigInt::from_int(max_len) {
          return Err(BudgetExceeded(limit=max_len))
        }
        let out : Array[@value.Value] = []
        if lo <= hi {
          let mut cur = lo
          while cur <= hi {
            let d = @value.Decimal::from_bigint(cur) catch {
              err =>
                return Err(
                  decimal_err_to_builtin(
                    "numbers.range", err, "operands must be integers",
                  ),
                )
            }
            out.push(Number(d))
            cur = cur + one
          }
        } else {
          let mut cur = lo
          while cur >= hi {
            let d = @value.Decimal::from_bigint(cur) catch {
              err =>
                return Err(
                  decimal_err_to_builtin(
                    "numbers.range", err, "operands must be integers",
                  ),
                )
            }
            out.push(Number(d))
            cur = cur - one
          }
        }
        Ok(Some(@value.Value::array(out)))
      }
      _ => Err(eval_err("numbers.range", "operands must be integers"))
    }
  })
  add_fn(list, "numbers.range_step", 3, (args, ctx) => {
    match (args[0], args[1], args[2]) {
      (Number(a), Number(b), Number(s)) => {
        let lo = require_bigint(
          "numbers.range_step", a, "operands must be integers",
        ) catch {
          err => return Err(err)
        }
        let hi = require_bigint(
          "numbers.range_step", b, "operands must be integers",
        ) catch {
          err => return Err(err)
        }
        let step = require_bigint(
          "numbers.range_step", s, "operands must be integers",
        ) catch {
          err => return Err(err)
        }
        let zero = @bigint.BigInt::from_int(0)
        if step <= zero {
          return Err(eval_err("numbers.range_step", "step must be positive"))
        }
        let one = @bigint.BigInt::from_int(1)
        let span = if lo <= hi { hi - lo } else { lo - hi }
        let count = span / step + one
        let max_len = match ctx.remaining_steps() {
          Some(rem) => if rem < 0 { 0 } else { rem }
          None => 100_000
        }
        if count > @bigint.BigInt::from_int(max_len) {
          return Err(BudgetExceeded(limit=max_len))
        }
        let out : Array[@value.Value] = []
        if lo <= hi {
          let mut cur = lo
          while cur <= hi {
            let d = @value.Decimal::from_bigint(cur) catch {
              err =>
                return Err(
                  decimal_err_to_builtin(
                    "numbers.range_step", err, "operands must be integers",
                  ),
                )
            }
            out.push(Number(d))
            cur = cur + step
          }
        } else {
          let mut cur = lo
          while cur >= hi {
            let d = @value.Decimal::from_bigint(cur) catch {
              err =>
                return Err(
                  decimal_err_to_builtin(
                    "numbers.range_step", err, "operands must be integers",
                  ),
                )
            }
            out.push(Number(d))
            cur = cur - step
          }
        }
        Ok(Some(@value.Value::array(out)))
      }
      _ => Err(eval_err("numbers.range_step", "operands must be integers"))
    }
  })

  // --- Bitwise (exact BigInt with digit-limit input checks) ---
  add_fn(list, "bits.or", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        let x = require_bigint("bits.or", a, "operands must be integers") catch {
          err => return Err(err)
        }
        let y = require_bigint("bits.or", b, "operands must be integers") catch {
          err => return Err(err)
        }
        Ok(bigint_to_decimal_value("bits.or", x | y)) catch {
          err => Err(err)
        }
      }
      _ => Err(eval_err("bits.or", "operands must be integers"))
    }
  })
  add_fn(list, "bits.and", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        let x = require_bigint("bits.and", a, "operands must be integers") catch {
          err => return Err(err)
        }
        let y = require_bigint("bits.and", b, "operands must be integers") catch {
          err => return Err(err)
        }
        Ok(bigint_to_decimal_value("bits.and", x & y)) catch {
          err => Err(err)
        }
      }
      _ => Err(eval_err("bits.and", "operands must be integers"))
    }
  })
  add_fn(list, "bits.xor", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        let x = require_bigint("bits.xor", a, "operands must be integers") catch {
          err => return Err(err)
        }
        let y = require_bigint("bits.xor", b, "operands must be integers") catch {
          err => return Err(err)
        }
        Ok(bigint_to_decimal_value("bits.xor", x ^ y)) catch {
          err => Err(err)
        }
      }
      _ => Err(eval_err("bits.xor", "operands must be integers"))
    }
  })
  add_fn(list, "bits.negate", 1, (args, _) => {
    match args[0] {
      Number(a) => {
        if !a.is_integer() {
          return Err(eval_err("bits.negate", "operand must be an integer"))
        }
        let bound = decimal_limit_bound()
        if a.abs().compare(bound) >= 0 {
          let _ = a.to_bigint() catch {
            err =>
              return Err(
                decimal_err_to_builtin(
                  "bits.negate", err, "operand must be an integer",
                ),
              )
          }
        }
        // Two's-complement bitwise negation satisfies `~a == -(a + 1)` for
        // every integer `a`.
        let shifted = a.add(@value.Decimal::one()) catch {
          err =>
            return Err(
              decimal_err_to_builtin(
                "bits.negate", err, "operand must be an integer",
              ),
            )
        }
        let res = shifted.neg()
        if res.abs().compare(bound) >= 0 {
          let _ = res.to_bigint() catch {
            err =>
              return Err(
                decimal_err_to_builtin(
                  "bits.negate", err, "operand must be an integer",
                ),
              )
          }
        }
        Ok(Some(Number(res)))
      }
      _ => Err(eval_err("bits.negate", "operand must be an integer"))
    }
  })
  add_fn(list, "bits.lsh", 2, (args, ctx) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        if !a.is_integer() || !b.is_integer() || b.is_negative() {
          return Err(
            eval_err("bits.lsh", "operands must be non-negative shift ints"),
          )
        }
        let x = require_bigint(
          "bits.lsh", a, "operands must be non-negative shift ints",
        ) catch {
          err => return Err(err)
        }
        if x.is_zero() || b.is_zero() {
          return Ok(Some(Number(a)))
        }
        let s = match b.to_int() {
          Some(v) => v
          None => {
            let abs_bits = x.abs().bit_length().to_int64()
            let shift_bits = match b.to_int64() {
              Some(v64) if v64 <= 3_000_000_000_000L => v64
              _ => 3_000_000_000_000L
            }
            let min_digits = (abs_bits + shift_bits - 1L) *
              301029995L /
              1000000000L +
              1L
            return Err(DecimalLimit(name="bits.lsh", digits=min_digits))
          }
        }
        let abs_bits = x.abs().bit_length().to_int64()
        let result_bits = abs_bits + s.to_int64()
        let min_digits = (result_bits - 1L) * 301029995L / 1000000000L + 1L
        if min_digits > @numerics.max_digits.to_int64() {
          return Err(DecimalLimit(name="bits.lsh", digits=min_digits))
        }
        if ctx.remaining_steps() is Some(rem) {
          let max_steps = if rem < 0 { 0L } else { rem.to_int64() }
          // Charge work proportional to decimal digits produced so a large
          // shift below `max_digits` cannot spend unbounded BigInt/Decimal CPU
          // in a single VM step.
          if min_digits > max_steps {
            return Err(BudgetExceeded(limit=if rem < 0 { 0 } else { rem }))
          }
        }
        Ok(bigint_to_decimal_value("bits.lsh", x << s)) catch {
          err => Err(err)
        }
      }
      _ => Err(eval_err("bits.lsh", "operands must be integers"))
    }
  })
  add_fn(list, "bits.rsh", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        if !a.is_integer() {
          return Err(
            eval_err("bits.rsh", "operands must be non-negative shift ints"),
          )
        }
        let s = match b.to_int() {
          Some(v) if v >= 0 => v
          _ =>
            return Err(
              eval_err("bits.rsh", "operands must be non-negative shift ints"),
            )
        }
        let x = require_bigint(
          "bits.rsh", a, "operands must be non-negative shift ints",
        ) catch {
          err => return Err(err)
        }
        Ok(bigint_to_decimal_value("bits.rsh", x >> s)) catch {
          err => Err(err)
        }
      }
      _ => Err(eval_err("bits.rsh", "operands must be integers"))
    }
  })

  // --- Comparisons & Membership ---
  add_fn(list, "equal", 2, (args, _) => Ok(Some(Bool(args[0] == args[1]))))
  add_fn(list, "neq", 2, (args, _) => Ok(Some(Bool(args[0] != args[1]))))
  add_fn(list, "lt", 2, (args, _) => {
    Ok(Some(Bool(args[0].compare(args[1]) < 0)))
  })
  add_fn(list, "lte", 2, (args, _) => {
    Ok(Some(Bool(args[0].compare(args[1]) <= 0)))
  })
  add_fn(list, "gt", 2, (args, _) => {
    Ok(Some(Bool(args[0].compare(args[1]) > 0)))
  })
  add_fn(list, "gte", 2, (args, _) => {
    Ok(Some(Bool(args[0].compare(args[1]) >= 0)))
  })
  add_fn(list, "internal.member_2", 2, (args, _) => {
    let (item, coll) = (args[0], args[1])
    match coll {
      Array(arr) => {
        for elem in arr {
          if elem == item {
            return Ok(Some(Bool(true)))
          }
        }
        Ok(Some(Bool(false)))
      }
      Set(s) => Ok(Some(Bool(s.contains(item))))
      Object(o) => {
        for e in o.entries() {
          if e.1 == item {
            return Ok(Some(Bool(true)))
          }
        }
        Ok(Some(Bool(false)))
      }
      _ => Ok(Some(Bool(false)))
    }
  })
  add_fn(list, "internal.member_3", 3, (args, _) => {
    let (key, val, coll) = (args[0], args[1], args[2])
    match coll {
      Array(arr) => {
        guard key is Number(d) && d.to_int() is Some(idx) else {
          return Ok(Some(Bool(false)))
        }
        if idx >= 0 && idx < arr.length() && arr[idx] == val {
          Ok(Some(Bool(true)))
        } else {
          Ok(Some(Bool(false)))
        }
      }
      Object(o) =>
        match o.get(key) {
          Some(v) if v == val => Ok(Some(Bool(true)))
          _ => Ok(Some(Bool(false)))
        }
      Set(s) => Ok(Some(Bool(key == val && s.contains(key))))
      _ => Ok(Some(Bool(false)))
    }
  })

  // --- Types ---
  add_fn(list, "is_number", 1, (args, _) => Ok(Some(Bool(args[0] is Number(_)))))
  add_fn(list, "is_string", 1, (args, _) => Ok(Some(Bool(args[0] is String(_)))))
  add_fn(list, "is_boolean", 1, (args, _) => Ok(Some(Bool(args[0] is Bool(_)))))
  add_fn(list, "is_array", 1, (args, _) => Ok(Some(Bool(args[0] is Array(_)))))
  add_fn(list, "is_set", 1, (args, _) => Ok(Some(Bool(args[0] is Set(_)))))
  add_fn(list, "is_object", 1, (args, _) => Ok(Some(Bool(args[0] is Object(_)))))
  add_fn(list, "is_null", 1, (args, _) => Ok(Some(Bool(args[0] is Null))))
  add_fn(list, "type_name", 1, (args, _) => {
    Ok(Some(String(args[0].type_name())))
  })

  // --- Sets ---
  add_fn(list, "and", 2, (args, _) => {
    match (args[0], args[1]) {
      (Set(a), Set(b)) => Ok(Some(Set(a.intersection(b))))
      _ => Ok(None)
    }
  })
  add_fn(list, "or", 2, (args, _) => {
    match (args[0], args[1]) {
      (Set(a), Set(b)) => Ok(Some(Set(a.union(b))))
      _ => Ok(None)
    }
  })
  add_fn(list, "union", 1, (args, _) => {
    guard args[0] is Set(outer) else { return Ok(None) }
    let mut acc = @value.RegoSet::empty()
    for item in outer.items() {
      guard item is Set(inner) else { return Ok(None) }
      acc = acc.union(inner)
    }
    Ok(Some(Set(acc)))
  })
  add_fn(list, "intersection", 1, (args, _) => {
    guard args[0] is Set(outer) else { return Ok(None) }
    let items = outer.items()
    if items.is_empty() {
      return Ok(Some(Set(@value.RegoSet::empty())))
    }
    guard items[0] is Set(first) else { return Ok(None) }
    let mut acc = first
    for i in 1..<items.length() {
      guard items[i] is Set(inner) else { return Ok(None) }
      acc = acc.intersection(inner)
    }
    Ok(Some(Set(acc)))
  })

  // --- Arrays ---
  add_fn(list, "array.concat", 2, (args, _) => {
    match (args[0], args[1]) {
      (Array(a), Array(b)) => {
        let out : Array[@value.Value] = []
        for x in a {
          out.push(x)
        }
        for x in b {
          out.push(x)
        }
        Ok(Some(@value.Value::array(out)))
      }
      _ => Err(eval_err("array.concat", "operands must be arrays"))
    }
  })
  add_fn(list, "array.flatten", 1, (args, _) => {
    guard args[0] is Array(arr) else {
      return Err(eval_err("array.flatten", "operand must be an array"))
    }
    let out : Array[@value.Value] = []
    for item in arr {
      match item {
        Array(inner) =>
          for x in inner {
            out.push(x)
          }
        other => out.push(other)
      }
    }
    Ok(Some(@value.Value::array(out)))
  })
  add_fn(list, "array.slice", 3, (args, _) => {
    match (args[0], args[1], args[2]) {
      (Array(arr), Number(s), Number(e)) => {
        guard (s.to_int(), e.to_int()) is (Some(start), Some(stop)) else {
          return Err(eval_err("array.slice", "indices must be integers"))
        }
        let n = arr.length()
        let lo = if start < 0 { 0 } else if start > n { n } else { start }
        let hi = if stop < lo { lo } else if stop > n { n } else { stop }
        let out : Array[@value.Value] = []
        for i in lo..<hi {
          out.push(arr[i])
        }
        Ok(Some(@value.Value::array(out)))
      }
      _ => Err(eval_err("array.slice", "invalid operand types"))
    }
  })
  add_fn(list, "array.reverse", 1, (args, _) => {
    guard args[0] is Array(arr) else {
      return Err(eval_err("array.reverse", "operand must be an array"))
    }
    let out : Array[@value.Value] = []
    let mut i = arr.length() - 1
    while i >= 0 {
      out.push(arr[i])
      i -= 1
    }
    Ok(Some(@value.Value::array(out)))
  })

  // --- Objects ---
  add_fn(list, "object.get", 3, (args, _) => {
    guard args[0] is Object(obj) else {
      return Err(eval_err("object.get", "first operand must be an object"))
    }
    let key_or_path = args[1]
    let default_val = args[2]
    match key_or_path {
      Array(path) => {
        let mut cur : @value.Value = Object(obj)
        for seg in path {
          match cur {
            Object(o) =>
              match o.get(seg) {
                Some(next) => cur = next
                None => return Ok(Some(default_val))
              }
            Array(a) =>
              match seg {
                Number(d) if d.to_int() is Some(idx) &&
                  idx >= 0 &&
                  idx < a.length() => cur = a[idx]
                _ => return Ok(Some(default_val))
              }
            Set(s) =>
              if s.contains(seg) {
                cur = seg
              } else {
                return Ok(Some(default_val))
              }
            _ => return Ok(Some(default_val))
          }
        }
        Ok(Some(cur))
      }
      key =>
        match obj.get(key) {
          Some(v) => Ok(Some(v))
          None => Ok(Some(default_val))
        }
    }
  })
  add_fn(list, "object.keys", 1, (args, _) => {
    guard args[0] is Object(obj) else {
      return Err(eval_err("object.keys", "operand must be an object"))
    }
    let keys : Array[@value.Value] = []
    for entry in obj.entries() {
      keys.push(entry.0)
    }
    Ok(Some(@value.Value::set(keys)))
  })
  add_fn(list, "object.union", 2, (args, _) => {
    match (args[0], args[1]) {
      (Object(a), Object(b)) => Ok(Some(Object(object_merge_deep(a, b))))
      _ => Err(eval_err("object.union", "operands must be objects"))
    }
  })
  add_fn(list, "object.union_n", 1, (args, _) => {
    guard args[0] is Array(items) else {
      return Err(
        eval_err("object.union_n", "operand must be an array of objects"),
      )
    }
    let mut acc = @value.RegoObject::empty()
    for item in items {
      guard item is Object(o) else {
        return Err(eval_err("object.union_n", "array elements must be objects"))
      }
      acc = object_merge_deep(acc, o)
    }
    Ok(Some(Object(acc)))
  })
  add_fn(list, "object.remove", 2, (args, _) => {
    guard args[0] is Object(obj) else {
      return Err(eval_err("object.remove", "first operand must be an object"))
    }
    guard extract_key_list(args[1]) is Some(keys) else {
      return Err(
        eval_err("object.remove", "second operand must be a collection"),
      )
    }
    let mut cur = obj
    for k in keys {
      cur = cur.remove(k)
    }
    Ok(Some(Object(cur)))
  })
  add_fn(list, "object.filter", 2, (args, _) => {
    guard args[0] is Object(obj) else {
      return Err(eval_err("object.filter", "first operand must be an object"))
    }
    guard extract_key_list(args[1]) is Some(keys) else {
      return Err(
        eval_err("object.filter", "second operand must be a collection"),
      )
    }
    let key_set = @value.RegoSet::of(keys)
    let kept : Array[(@value.Value, @value.Value)] = []
    for entry in obj.entries() {
      if key_set.contains(entry.0) {
        kept.push(entry)
      }
    }
    Ok(Some(@value.Value::object(kept)))
  })
  add_fn(list, "object.subset", 2, (args, _) => {
    match (args[0], args[1]) {
      (Object(_), Object(_))
      | (Set(_), Set(_))
      | (Array(_), Array(_))
      | (Array(_), Set(_)) => Ok(Some(Bool(value_subset(args[0], args[1]))))
      _ => Err(eval_err("object.subset", "incompatible operand types"))
    }
  })
}
