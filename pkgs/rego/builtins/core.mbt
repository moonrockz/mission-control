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
      _ => Ok(None)
    }
  })
  add_fn(list, "sum", 1, (args, _) => {
    guard collection_values(args[0]) is Some(items) else { return Ok(None) }
    let mut acc = @value.Decimal::zero()
    for item in items {
      guard item is Number(d) else { return Ok(None) }
      acc = acc.add(d)
    }
    Ok(Some(Number(acc)))
  })
  add_fn(list, "product", 1, (args, _) => {
    guard collection_values(args[0]) is Some(items) else { return Ok(None) }
    let mut acc = @value.Decimal::one()
    for item in items {
      guard item is Number(d) else { return Ok(None) }
      acc = acc.mul(d)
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
      (Number(a), Number(b)) => Ok(Some(Number(a.add(b))))
      _ => Ok(None)
    }
  })
  add_fn(list, "minus", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => Ok(Some(Number(a.sub(b))))
      (Set(a), Set(b)) => Ok(Some(Set(a.diff(b))))
      _ => Ok(None)
    }
  })
  add_fn(list, "mul", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => Ok(Some(Number(a.mul(b))))
      _ => Ok(None)
    }
  })
  add_fn(list, "div", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        let q = a.div(b) catch { _ => return Ok(None) }
        Ok(Some(Number(q)))
      }
      _ => Ok(None)
    }
  })
  add_fn(list, "rem", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        let r = a.rem(b) catch { _ => return Ok(None) }
        Ok(Some(Number(r)))
      }
      _ => Ok(None)
    }
  })
  add_fn(list, "abs", 1, (args, _) => {
    match args[0] {
      Number(a) => Ok(Some(Number(a.abs())))
      _ => Ok(None)
    }
  })
  add_fn(list, "round", 1, (args, _) => {
    match args[0] {
      Number(a) => Ok(Some(Number(a.round())))
      _ => Ok(None)
    }
  })
  add_fn(list, "ceil", 1, (args, _) => {
    match args[0] {
      Number(a) => Ok(Some(Number(a.ceil())))
      _ => Ok(None)
    }
  })
  add_fn(list, "floor", 1, (args, _) => {
    match args[0] {
      Number(a) => Ok(Some(Number(a.floor())))
      _ => Ok(None)
    }
  })
  add_fn(list, "to_number", 1, (args, _) => {
    match args[0] {
      Number(d) => Ok(Some(Number(d)))
      Bool(true) => Ok(Some(Number(@value.Decimal::one())))
      Bool(false) | Null => Ok(Some(Number(@value.Decimal::zero())))
      String(s) => {
        let d = @value.Decimal(s) catch { _ => return Ok(None) }
        Ok(Some(Number(d)))
      }
      _ => Ok(None)
    }
  })
  add_fn(list, "numbers.range", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) => {
        guard (a.to_int64(), b.to_int64()) is (Some(lo), Some(hi)) else {
          return Ok(None)
        }
        let out : Array[@value.Value] = []
        if lo <= hi {
          let mut cur = lo
          while cur <= hi {
            out.push(Number(@value.Decimal::from_int64(cur)))
            cur += 1L
          }
        } else {
          let mut cur = lo
          while cur >= hi {
            out.push(Number(@value.Decimal::from_int64(cur)))
            cur -= 1L
          }
        }
        Ok(Some(@value.Value::array(out)))
      }
      _ => Ok(None)
    }
  })
  add_fn(list, "numbers.range_step", 3, (args, _) => {
    match (args[0], args[1], args[2]) {
      (Number(a), Number(b), Number(s)) => {
        guard (a.to_int64(), b.to_int64(), s.to_int64())
          is (Some(lo), Some(hi), Some(step)) else {
          return Ok(None)
        }
        if step <= 0L {
          return Ok(None)
        }
        let out : Array[@value.Value] = []
        if lo <= hi {
          let mut cur = lo
          while cur <= hi {
            out.push(Number(@value.Decimal::from_int64(cur)))
            cur += step
          }
        } else {
          let mut cur = lo
          while cur >= hi {
            out.push(Number(@value.Decimal::from_int64(cur)))
            cur -= step
          }
        }
        Ok(Some(@value.Value::array(out)))
      }
      _ => Ok(None)
    }
  })

  // --- Bitwise (exact BigInt) ---
  add_fn(list, "bits.or", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) =>
        match (a.to_bigint(), b.to_bigint()) {
          (Some(x), Some(y)) =>
            Ok(Some(Number(@value.Decimal::from_bigint(x | y))))
          _ => Ok(None)
        }
      _ => Ok(None)
    }
  })
  add_fn(list, "bits.and", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) =>
        match (a.to_bigint(), b.to_bigint()) {
          (Some(x), Some(y)) =>
            Ok(Some(Number(@value.Decimal::from_bigint(x & y))))
          _ => Ok(None)
        }
      _ => Ok(None)
    }
  })
  add_fn(list, "bits.xor", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) =>
        match (a.to_bigint(), b.to_bigint()) {
          (Some(x), Some(y)) =>
            Ok(Some(Number(@value.Decimal::from_bigint(x ^ y))))
          _ => Ok(None)
        }
      _ => Ok(None)
    }
  })
  add_fn(list, "bits.negate", 1, (args, _) => {
    match args[0] {
      Number(a) =>
        match a.to_bigint() {
          Some(x) =>
            Ok(
              Some(
                Number(
                  @value.Decimal::from_bigint(-x - @bigint.BigInt::from_int(1)),
                ),
              ),
            )
          None => Ok(None)
        }
      _ => Ok(None)
    }
  })
  add_fn(list, "bits.lsh", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) =>
        match (a.to_bigint(), b.to_int()) {
          (Some(x), Some(s)) if s >= 0 =>
            Ok(Some(Number(@value.Decimal::from_bigint(x << s))))
          _ => Ok(None)
        }
      _ => Ok(None)
    }
  })
  add_fn(list, "bits.rsh", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(a), Number(b)) =>
        match (a.to_bigint(), b.to_int()) {
          (Some(x), Some(s)) if s >= 0 =>
            Ok(Some(Number(@value.Decimal::from_bigint(x >> s))))
          _ => Ok(None)
        }
      _ => Ok(None)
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
      _ => Ok(None)
    }
  })
  add_fn(list, "array.slice", 3, (args, _) => {
    match (args[0], args[1], args[2]) {
      (Array(arr), Number(s), Number(e)) => {
        guard (s.to_int(), e.to_int()) is (Some(start), Some(stop)) else {
          return Ok(None)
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
      _ => Ok(None)
    }
  })
  add_fn(list, "array.reverse", 1, (args, _) => {
    guard args[0] is Array(arr) else { return Ok(None) }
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
    guard args[0] is Object(obj) else { return Ok(None) }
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
    guard args[0] is Object(obj) else { return Ok(None) }
    let keys : Array[@value.Value] = []
    for entry in obj.entries() {
      keys.push(entry.0)
    }
    Ok(Some(@value.Value::set(keys)))
  })
  add_fn(list, "object.union", 2, (args, _) => {
    match (args[0], args[1]) {
      (Object(a), Object(b)) => Ok(Some(Object(object_merge_deep(a, b))))
      _ => Ok(None)
    }
  })
  add_fn(list, "object.union_n", 1, (args, _) => {
    guard args[0] is Array(items) else { return Ok(None) }
    let mut acc = @value.RegoObject::empty()
    for item in items {
      guard item is Object(o) else { return Ok(None) }
      acc = object_merge_deep(acc, o)
    }
    Ok(Some(Object(acc)))
  })
  add_fn(list, "object.remove", 2, (args, _) => {
    guard args[0] is Object(obj) else { return Ok(None) }
    guard extract_key_list(args[1]) is Some(keys) else { return Ok(None) }
    let mut cur = obj
    for k in keys {
      cur = cur.remove(k)
    }
    Ok(Some(Object(cur)))
  })
  add_fn(list, "object.filter", 2, (args, _) => {
    guard args[0] is Object(obj) else { return Ok(None) }
    guard extract_key_list(args[1]) is Some(keys) else { return Ok(None) }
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
    Ok(Some(Bool(value_subset(args[0], args[1]))))
  })
}
