///|
fn string_to_chars(s : String) -> Array[Char] {
  let out : Array[Char] = []
  for c in s {
    out.push(c)
  }
  out
}

///|
fn chars_to_string(chars : ArrayView[Char]) -> String {
  let buf = StringBuilder()
  for c in chars {
    buf.write_char(c)
  }
  buf.to_string()
}

///|
fn is_unicode_space(c : Char) -> Bool {
  let cp = c.to_int()
  cp == 0x20 ||
  cp == 0x09 ||
  cp == 0x0A ||
  cp == 0x0B ||
  cp == 0x0C ||
  cp == 0x0D ||
  cp == 0x85 ||
  cp == 0xA0 ||
  cp == 0x1680 ||
  (cp >= 0x2000 && cp <= 0x200A) ||
  cp == 0x2028 ||
  cp == 0x2029 ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000
}

///|
fn in_cutset(c : Char, cutset : Array[Char]) -> Bool {
  for x in cutset {
    if x == c {
      return true
    }
  }
  false
}

///|
fn indexof_chars(
  hay : Array[Char],
  needle : Array[Char],
  from : Int32,
) -> Int32 {
  let hlen = hay.length()
  let nlen = needle.length()
  if nlen == 0 {
    return if from <= hlen { from } else { -1 }
  }
  if from + nlen > hlen {
    return -1
  }
  for i in from..<=(hlen - nlen) {
    let mut ok = true
    for j in 0..<nlen {
      if hay[i + j] != needle[j] {
        ok = false
        break
      }
    }
    if ok {
      return i
    }
  }
  -1
}

///|
fn format_bigint_base(n : @bigint.BigInt, base : Int32) -> String {
  let zero = @bigint.BigInt::from_int(0)
  if n == zero {
    return "0"
  }
  let neg = n < zero
  let mut cur = if neg { -n } else { n }
  let b = @bigint.BigInt::from_int(base)
  let alphabet = "0123456789abcdef"
  let digits : Array[Char] = []
  while cur > zero {
    let rem = (cur % b).to_int()
    digits.push(alphabet.code_unit_at(rem).to_int().unsafe_to_char())
    cur = cur / b
  }
  let buf = StringBuilder()
  if neg {
    buf.write_char('-')
  }
  let mut i = digits.length() - 1
  while i >= 0 {
    buf.write_char(digits[i])
    i -= 1
  }
  buf.to_string()
}

///|
fn pad_formatted(
  s : String,
  width : Int32,
  left_align : Bool,
  zero_pad : Bool,
) -> String {
  let len = count_codepoints(s)
  if width <= len {
    return s
  }
  let pad = width - len
  let buf = StringBuilder()
  if left_align {
    buf.write_string(s)
    for _ in 0..<pad {
      buf.write_char(' ')
    }
  } else if zero_pad && (s.has_prefix("-") || s.has_prefix("+")) {
    buf.write_string(s[:1].to_owned())
    for _ in 0..<pad {
      buf.write_char('0')
    }
    buf.write_string(s[1:].to_owned())
  } else {
    let ch = if zero_pad { '0' } else { ' ' }
    for _ in 0..<pad {
      buf.write_char(ch)
    }
    buf.write_string(s)
  }
  buf.to_string()
}

///|
fn format_fixed_decimal(
  d : @value.Decimal,
  prec : Int32,
) -> String raise @value.DecimalError {
  let p = if prec < 0 { 6 } else { prec }
  let factor = @value.Decimal("1e\{p}") catch { _ => @value.Decimal::one() }
  let scaled = d.mul(factor).round()
  let neg = scaled.is_negative()
  let abs_int = match scaled.abs().to_bigint() {
    Some(n) => n.to_string()
    None => "0"
  }
  let buf = StringBuilder()
  if neg {
    buf.write_char('-')
  }
  if p == 0 {
    buf.write_string(abs_int)
    return buf.to_string()
  }
  let dlen = abs_int.length()
  if dlen <= p {
    buf.write_string("0.")
    for _ in 0..<(p - dlen) {
      buf.write_char('0')
    }
    buf.write_string(abs_int)
  } else {
    let split = dlen - p
    buf.write_string(abs_int[:split].to_owned())
    buf.write_char('.')
    buf.write_string(abs_int[split:].to_owned())
  }
  buf.to_string()
}

///|
fn string_to_utf8_bytes(s : String) -> Array[Int32] {
  let bytes : Array[Int32] = []
  for ch in s {
    let cp = ch.to_int()
    if cp <= 0x7F {
      bytes.push(cp)
    } else if cp <= 0x7FF {
      bytes.push(0xC0 | (cp >> 6))
      bytes.push(0x80 | (cp & 0x3F))
    } else if cp <= 0xFFFF {
      bytes.push(0xE0 | (cp >> 12))
      bytes.push(0x80 | ((cp >> 6) & 0x3F))
      bytes.push(0x80 | (cp & 0x3F))
    } else {
      bytes.push(0xF0 | (cp >> 18))
      bytes.push(0x80 | ((cp >> 12) & 0x3F))
      bytes.push(0x80 | ((cp >> 6) & 0x3F))
      bytes.push(0x80 | (cp & 0x3F))
    }
  }
  bytes
}

///|
fn format_bytes_hex(bytes : Array[Int32], prec : Int32, upper : Bool) -> String {
  let hex = if upper { "0123456789ABCDEF" } else { "0123456789abcdef" }
  let limit = if prec >= 0 && prec < bytes.length() {
    prec
  } else {
    bytes.length()
  }
  let buf = StringBuilder()
  for i in 0..<limit {
    let b = bytes[i]
    buf.write_char(hex.code_unit_at((b >> 4) & 0xF).to_int().unsafe_to_char())
    buf.write_char(hex.code_unit_at(b & 0xF).to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn eval_sprintf(
  fmt : String,
  args : ReadOnlyArray[@value.Value],
) -> String? raise @value.DecimalError {
  let chars = string_to_chars(fmt)
  let n = chars.length()
  let buf = StringBuilder()
  let mut i = 0
  let mut arg_idx = 0
  while i < n {
    if chars[i] != '%' {
      buf.write_char(chars[i])
      i += 1
      continue
    }
    i += 1
    if i >= n {
      return None
    }
    if chars[i] == '%' {
      buf.write_char('%')
      i += 1
      continue
    }
    // Parse flags: '-', '+', ' ', '0', '#'
    let mut left_align = false
    let mut zero_pad = false
    let mut plus_sign = false
    while i < n {
      match chars[i] {
        '-' => {
          left_align = true
          i += 1
        }
        '0' => {
          zero_pad = true
          i += 1
        }
        '+' => {
          plus_sign = true
          i += 1
        }
        ' ' | '#' => i += 1
        _ => break
      }
    }
    // Width
    let mut width = 0
    while i < n && chars[i] >= '0' && chars[i] <= '9' {
      width = width * 10 + (chars[i].to_int() - '0'.to_int())
      i += 1
    }
    // Precision
    let mut prec = -1
    if i < n && chars[i] == '.' {
      i += 1
      prec = 0
      while i < n && chars[i] >= '0' && chars[i] <= '9' {
        prec = prec * 10 + (chars[i].to_int() - '0'.to_int())
        i += 1
      }
    }
    if i >= n || arg_idx >= args.length() {
      return None
    }
    let verb = chars[i]
    i += 1
    let val = args[arg_idx]
    arg_idx += 1
    let formatted = match verb {
      's' => {
        let raw = match val {
          String(s) => s
          other => other.format_template()
        }
        if prec >= 0 {
          let cs = string_to_chars(raw)
          if prec < cs.length() {
            chars_to_string(cs[:prec])
          } else {
            raw
          }
        } else {
          raw
        }
      }
      'v' =>
        match val {
          Number(d) => d.to_string().replace_all(old="e+", new="e")
          other => other.format_template()
        }
      't' =>
        match val {
          Bool(true) => "true"
          Bool(false) => "false"
          _ => return None
        }
      'd' =>
        match val {
          Number(d) =>
            match d.to_bigint() {
              Some(bi) => {
                let s = bi.to_string()
                if plus_sign && !d.is_negative() {
                  "+" + s
                } else {
                  s
                }
              }
              None => return None
            }
          _ => return None
        }
      'b' =>
        match val {
          Number(d) =>
            match d.to_bigint() {
              Some(bi) => format_bigint_base(bi, 2)
              None => return None
            }
          _ => return None
        }
      'o' =>
        match val {
          Number(d) =>
            match d.to_bigint() {
              Some(bi) => format_bigint_base(bi, 8)
              None => return None
            }
          _ => return None
        }
      'x' =>
        match val {
          Number(d) =>
            match d.to_bigint() {
              Some(bi) => format_bigint_base(bi, 16)
              None => return None
            }
          String(s) => format_bytes_hex(string_to_utf8_bytes(s), prec, false)
          _ => return None
        }
      'X' =>
        match val {
          Number(d) =>
            match d.to_bigint() {
              Some(bi) => format_bigint_base(bi, 16).to_upper()
              None => return None
            }
          String(s) => format_bytes_hex(string_to_utf8_bytes(s), prec, true)
          _ => return None
        }
      'f' | 'F' =>
        match val {
          Number(d) => {
            let s = format_fixed_decimal(d, prec)
            if plus_sign && !d.is_negative() {
              "+" + s
            } else {
              s
            }
          }
          _ => return None
        }
      'g' | 'G' | 'e' | 'E' =>
        match val {
          Number(d) => d.to_string().replace_all(old="e+", new="e")
          _ => return None
        }
      _ => return None
    }
    buf.write_string(pad_formatted(formatted, width, left_align, zero_pad))
  }
  Some(buf.to_string())
}

///|
/// Collects all `(path, value)` pre-order pairs for OPA `walk(x)`.
pub fn walk_pairs(root : @value.Value) -> ReadOnlyArray[@value.Value] {
  let out : Array[@value.Value] = []
  fn visit(path : Array[@value.Value], cur : @value.Value) -> Unit {
    out.push(@value.Value::array([@value.Value::array(path), cur]))
    match cur {
      Array(items) =>
        for i in 0..<items.length() {
          path.push(@value.Value::int(i))
          visit(path, items[i])
          let _ = path.pop()
        }
      Object(obj) =>
        for entry in obj.entries() {
          path.push(entry.0)
          visit(path, entry.1)
          let _ = path.pop()
        }
      Set(set) =>
        for item in set.items() {
          path.push(item)
          visit(path, item)
          let _ = path.pop()
        }
      _ => ()
    }
  }
  visit([], root)
  ReadOnlyArray::from_array(out)
}

///|
fn parse_json_pointer_path(path : @value.Value) -> Array[@value.Value]? {
  match path {
    String(s) => {
      let trimmed = if s.has_prefix("/") { s[1:].to_owned() } else { s }
      if trimmed.is_empty() {
        return Some([])
      }
      let segs : Array[@value.Value] = []
      for part in trimmed.split("/") {
        let unescaped = part
          .to_owned()
          .replace_all(old="~1", new="/")
          .replace_all(old="~0", new="~")
        segs.push(String(unescaped))
      }
      Some(segs)
    }
    Array(items) => Some(copy_values(items))
    _ => None
  }
}

///|
fn parse_array_index_seg(seg : @value.Value) -> Int32? {
  match seg {
    Number(d) => d.to_int()
    String(s) => {
      if s.is_empty() || (s.length() > 1 && s.has_prefix("0")) {
        return None
      }
      for i in 0..<s.length() {
        let cu = s.code_unit_at(i).to_int()
        if cu < 0x30 || cu > 0x39 {
          return None
        }
      }
      let d = @value.Decimal(s) catch { _ => return None }
      d.to_int()
    }
    _ => None
  }
}

///|
fn json_remove_path(
  cur : @value.Value,
  path : ArrayView[@value.Value],
) -> @value.Value {
  if path.is_empty() {
    return cur
  }
  match cur {
    Object(obj) => {
      let key = path[0]
      if path.length() == 1 {
        Object(obj.remove(key))
      } else {
        match obj.get(key) {
          Some(child) =>
            Object(obj.insert(key, json_remove_path(child, path[1:])))
          None => cur
        }
      }
    }
    Array(items) => {
      guard parse_array_index_seg(path[0]) is Some(idx) &&
        idx >= 0 &&
        idx < items.length() else {
        return cur
      }
      let next : Array[@value.Value] = []
      if path.length() == 1 {
        for i in 0..<items.length() {
          if i != idx {
            next.push(items[i])
          }
        }
      } else {
        for i in 0..<items.length() {
          if i == idx {
            next.push(json_remove_path(items[i], path[1:]))
          } else {
            next.push(items[i])
          }
        }
      }
      @value.Value::array(next)
    }
    Set(s) =>
      if path.length() == 1 {
        Set(s.diff(@value.RegoSet::of([path[0]])))
      } else {
        cur
      }
    _ => cur
  }
}

///|
/// Sparse tree node used to combine multiple `json.filter` paths cleanly
/// across nested objects and arrays (preserving array index order and
/// collapsing filtered arrays into compact arrays matching OPA).
priv enum FilterNode {
  FLeaf(@value.Value)
  FObj(Array[(@value.Value, FilterNode)])
  FArr(Array[(Int32, FilterNode)])
}

///|
fn filter_insert(
  target : FilterNode?,
  cur : @value.Value,
  path : ArrayView[@value.Value],
) -> FilterNode? {
  if path.is_empty() {
    return Some(FLeaf(cur))
  }
  match cur {
    Object(obj) => {
      let key = path[0]
      guard obj.get(key) is Some(child) else { return target }
      match target {
        Some(FLeaf(_)) => target
        _ => {
          let entries : Array[(@value.Value, FilterNode)] = match target {
            Some(FObj(es)) => es
            _ => []
          }
          let mut found_idx = -1
          for i in 0..<entries.length() {
            if entries[i].0 == key {
              found_idx = i
              break
            }
          }
          let existing = if found_idx >= 0 {
            Some(entries[found_idx].1)
          } else {
            None
          }
          match filter_insert(existing, child, path[1:]) {
            Some(updated) => {
              if found_idx >= 0 {
                entries[found_idx] = (key, updated)
              } else {
                entries.push((key, updated))
              }
              Some(FObj(entries))
            }
            None => target
          }
        }
      }
    }
    Array(items) => {
      guard parse_array_index_seg(path[0]) is Some(idx) &&
        idx >= 0 &&
        idx < items.length() else {
        return target
      }
      match target {
        Some(FLeaf(_)) => target
        _ => {
          let entries : Array[(Int32, FilterNode)] = match target {
            Some(FArr(es)) => es
            _ => []
          }
          let mut found_idx = -1
          for i in 0..<entries.length() {
            if entries[i].0 == idx {
              found_idx = i
              break
            }
          }
          let existing = if found_idx >= 0 {
            Some(entries[found_idx].1)
          } else {
            None
          }
          match filter_insert(existing, items[idx], path[1:]) {
            Some(updated) => {
              if found_idx >= 0 {
                entries[found_idx] = (idx, updated)
              } else {
                entries.push((idx, updated))
              }
              Some(FArr(entries))
            }
            None => target
          }
        }
      }
    }
    _ => target
  }
}

///|
fn filter_node_to_value(node : FilterNode) -> @value.Value {
  match node {
    FLeaf(v) => v
    FObj(entries) => {
      let pairs : Array[(@value.Value, @value.Value)] = []
      for e in entries {
        pairs.push((e.0, filter_node_to_value(e.1)))
      }
      @value.Value::object(pairs)
    }
    FArr(entries) => {
      let sorted = entries.copy()
      sorted.sort_by((a, b) => a.0.compare(b.0))
      let vals : Array[@value.Value] = []
      for e in sorted {
        vals.push(filter_node_to_value(e.1))
      }
      @value.Value::array(vals)
    }
  }
}

///|
/// RFC 6902 JSON Patch helpers (including OPA's Set patch extensions and
/// non-string path segments in array-form pointers).
fn parse_patch_pointer(v : @value.Value) -> Array[@value.Value]? {
  match v {
    String(s) => {
      if s.is_empty() {
        return Some([])
      }
      let trimmed = if s.has_prefix("/") { s[1:].to_owned() } else { s }
      let segs : Array[@value.Value] = []
      for part in trimmed.split("/") {
        segs.push(
          String(
            part
            .to_owned()
            .replace_all(old="~1", new="/")
            .replace_all(old="~0", new="~"),
          ),
        )
      }
      Some(segs)
    }
    Array(items) => Some(copy_values(items))
    _ => None
  }
}

///|
fn patch_get(
  cur : @value.Value,
  path : ArrayView[@value.Value],
) -> @value.Value? {
  if path.is_empty() {
    return Some(cur)
  }
  let seg = path[0]
  match cur {
    Object(o) =>
      match o.get(seg) {
        Some(child) => patch_get(child, path[1:])
        None => None
      }
    Array(items) => {
      guard parse_array_index_seg(seg) is Some(idx) &&
        idx >= 0 &&
        idx < items.length() else {
        return None
      }
      patch_get(items[idx], path[1:])
    }
    Set(s) => if s.contains(seg) { patch_get(seg, path[1:]) } else { None }
    _ => None
  }
}

///|
fn patch_add(
  cur : @value.Value,
  path : ArrayView[@value.Value],
  val : @value.Value,
) -> @value.Value? {
  if path.is_empty() {
    return Some(val)
  }
  let seg = path[0]
  if path.length() == 1 {
    match cur {
      Object(o) => Some(Object(o.insert(seg, val)))
      Array(items) => {
        let out = copy_values(items)
        if seg == String("-") {
          out.push(val)
          return Some(@value.Value::array(out))
        }
        guard parse_array_index_seg(seg) is Some(idx) &&
          idx >= 0 &&
          idx <= out.length() else {
          return None
        }
        let next : Array[@value.Value] = []
        for i in 0..<idx {
          next.push(out[i])
        }
        next.push(val)
        for i in idx..<out.length() {
          next.push(out[i])
        }
        Some(@value.Value::array(next))
      }
      Set(s) =>
        if seg == String("-") || val == seg {
          Some(Set(s.insert(val)))
        } else {
          None
        }
      _ => None
    }
  } else {
    match cur {
      Object(o) =>
        match o.get(seg) {
          Some(child) =>
            match patch_add(child, path[1:], val) {
              Some(updated) => Some(Object(o.insert(seg, updated)))
              None => None
            }
          None => None
        }
      Array(items) => {
        guard parse_array_index_seg(seg) is Some(idx) &&
          idx >= 0 &&
          idx < items.length() else {
          return None
        }
        match patch_add(items[idx], path[1:], val) {
          Some(updated) => {
            let out = copy_values(items)
            out[idx] = updated
            Some(@value.Value::array(out))
          }
          None => None
        }
      }
      Set(s) =>
        if s.contains(seg) {
          match patch_add(seg, path[1:], val) {
            Some(updated) =>
              Some(Set(s.diff(@value.RegoSet::of([seg])).insert(updated)))
            None => None
          }
        } else {
          None
        }
      _ => None
    }
  }
}

///|
fn patch_remove(
  cur : @value.Value,
  path : ArrayView[@value.Value],
) -> @value.Value? {
  if path.is_empty() {
    return None
  }
  let seg = path[0]
  if path.length() == 1 {
    match cur {
      Object(o) =>
        match o.get(seg) {
          Some(_) => Some(Object(o.remove(seg)))
          None => None
        }
      Array(items) => {
        guard parse_array_index_seg(seg) is Some(idx) &&
          idx >= 0 &&
          idx < items.length() else {
          return None
        }
        let next : Array[@value.Value] = []
        for i in 0..<items.length() {
          if i != idx {
            next.push(items[i])
          }
        }
        Some(@value.Value::array(next))
      }
      Set(s) =>
        if s.contains(seg) {
          Some(Set(s.diff(@value.RegoSet::of([seg]))))
        } else {
          None
        }
      _ => None
    }
  } else {
    match cur {
      Object(o) =>
        match o.get(seg) {
          Some(child) =>
            match patch_remove(child, path[1:]) {
              Some(updated) => Some(Object(o.insert(seg, updated)))
              None => None
            }
          None => None
        }
      Array(items) => {
        guard parse_array_index_seg(seg) is Some(idx) &&
          idx >= 0 &&
          idx < items.length() else {
          return None
        }
        match patch_remove(items[idx], path[1:]) {
          Some(updated) => {
            let out = copy_values(items)
            out[idx] = updated
            Some(@value.Value::array(out))
          }
          None => None
        }
      }
      Set(s) =>
        if s.contains(seg) {
          match patch_remove(seg, path[1:]) {
            Some(updated) =>
              Some(Set(s.diff(@value.RegoSet::of([seg])).insert(updated)))
            None => None
          }
        } else {
          None
        }
      _ => None
    }
  }
}

///|
fn patch_replace(
  cur : @value.Value,
  path : ArrayView[@value.Value],
  val : @value.Value,
) -> @value.Value? {
  if path.is_empty() {
    return Some(val)
  }
  let seg = path[0]
  if path.length() == 1 {
    match cur {
      Object(o) =>
        match o.get(seg) {
          Some(_) => Some(Object(o.insert(seg, val)))
          None => None
        }
      Array(items) => {
        guard parse_array_index_seg(seg) is Some(idx) &&
          idx >= 0 &&
          idx < items.length() else {
          return None
        }
        let out = copy_values(items)
        out[idx] = val
        Some(@value.Value::array(out))
      }
      _ => None
    }
  } else {
    match cur {
      Object(o) =>
        match o.get(seg) {
          Some(child) =>
            match patch_replace(child, path[1:], val) {
              Some(updated) => Some(Object(o.insert(seg, updated)))
              None => None
            }
          None => None
        }
      Array(items) => {
        guard parse_array_index_seg(seg) is Some(idx) &&
          idx >= 0 &&
          idx < items.length() else {
          return None
        }
        match patch_replace(items[idx], path[1:], val) {
          Some(updated) => {
            let out = copy_values(items)
            out[idx] = updated
            Some(@value.Value::array(out))
          }
          None => None
        }
      }
      Set(s) =>
        if s.contains(seg) {
          match patch_replace(seg, path[1:], val) {
            Some(updated) =>
              Some(Set(s.diff(@value.RegoSet::of([seg])).insert(updated)))
            None => None
          }
        } else {
          None
        }
      _ => None
    }
  }
}

///|
fn apply_json_patches(
  doc : @value.Value,
  patches : ReadOnlyArray[@value.Value],
) -> @value.Value? {
  let mut cur = doc
  for p in patches {
    guard p is Object(op_obj) else { return None }
    guard op_obj.get_string("op") is Some(String(op)) else { return None }
    guard op_obj.get_string("path") is Some(path_v) &&
      parse_patch_pointer(path_v) is Some(path) else {
      return None
    }
    match op {
      "add" => {
        guard op_obj.get_string("value") is Some(val) else { return None }
        guard patch_add(cur, path, val) is Some(next) else { return None }
        cur = next
      }
      "remove" => {
        guard patch_remove(cur, path) is Some(next) else { return None }
        cur = next
      }
      "replace" => {
        guard op_obj.get_string("value") is Some(val) else { return None }
        guard patch_replace(cur, path, val) is Some(next) else { return None }
        cur = next
      }
      "copy" => {
        guard op_obj.get_string("from") is Some(from_v) &&
          parse_patch_pointer(from_v) is Some(from_path) else {
          return None
        }
        guard patch_get(cur, from_path) is Some(val) else { return None }
        guard patch_add(cur, path, val) is Some(next) else { return None }
        cur = next
      }
      "move" => {
        guard op_obj.get_string("from") is Some(from_v) &&
          parse_patch_pointer(from_v) is Some(from_path) else {
          return None
        }
        // RFC 6902: `from` must not be a proper prefix of `path`.
        if from_path.length() < path.length() {
          let mut is_pref = true
          for i in 0..<from_path.length() {
            if from_path[i] != path[i] {
              is_pref = false
              break
            }
          }
          if is_pref {
            return None
          }
        }
        guard patch_get(cur, from_path) is Some(val) else { return None }
        if from_path != path {
          guard patch_remove(cur, from_path) is Some(removed) else {
            return None
          }
          guard patch_add(removed, path, val) is Some(next) else { return None }
          cur = next
        }
      }
      "test" => {
        guard op_obj.get_string("value") is Some(expected) else { return None }
        guard patch_get(cur, path) is Some(actual) && actual == expected else {
          return None
        }
      }
      _ => return None
    }
  }
  Some(cur)
}

///|
fn repeat_indent(prefix : String, indent : String, depth : Int32) -> String {
  let buf = StringBuilder()
  buf.write_string(prefix)
  for _ in 0..<depth {
    buf.write_string(indent)
  }
  buf.to_string()
}

///|
fn marshal_json_pretty(
  v : @value.Value,
  prefix : String,
  indent : String,
  depth : Int32,
) -> String {
  match v {
    Array(items) => {
      if items.is_empty() {
        return "[]"
      }
      let buf = StringBuilder()
      buf.write_string("[\n")
      for i in 0..<items.length() {
        if i > 0 {
          buf.write_string(",\n")
        }
        buf.write_string(repeat_indent(prefix, indent, depth + 1))
        buf.write_string(
          marshal_json_pretty(items[i], prefix, indent, depth + 1),
        )
      }
      buf.write_char('\n')
      buf.write_string(repeat_indent(prefix, indent, depth))
      buf.write_char(']')
      buf.to_string()
    }
    Set(s) => {
      let items = s.items()
      if items.is_empty() {
        return "[]"
      }
      let buf = StringBuilder()
      buf.write_string("[\n")
      for i in 0..<items.length() {
        if i > 0 {
          buf.write_string(",\n")
        }
        buf.write_string(repeat_indent(prefix, indent, depth + 1))
        buf.write_string(
          marshal_json_pretty(items[i], prefix, indent, depth + 1),
        )
      }
      buf.write_char('\n')
      buf.write_string(repeat_indent(prefix, indent, depth))
      buf.write_char(']')
      buf.to_string()
    }
    Object(o) => {
      let entries = o.entries()
      if entries.is_empty() {
        return "{}"
      }
      let buf = StringBuilder()
      buf.write_string("{\n")
      for i in 0..<entries.length() {
        if i > 0 {
          buf.write_string(",\n")
        }
        buf.write_string(repeat_indent(prefix, indent, depth + 1))
        let k_str = match entries[i].0 {
          String(s) => s
          other => other.to_json_string()
        }
        buf.write_string(@value.Value::String(k_str).to_json_string())
        buf.write_string(": ")
        buf.write_string(
          marshal_json_pretty(entries[i].1, prefix, indent, depth + 1),
        )
      }
      buf.write_char('\n')
      buf.write_string(repeat_indent(prefix, indent, depth))
      buf.write_char('}')
      buf.to_string()
    }
    _ => v.to_json_string()
  }
}

///|
fn register_string_graph_builtins(list : Array[(String, BuiltinEntry)]) -> Unit {
  // --- Strings ---
  add_fn(list, "concat", 2, (args, _) => {
    guard args[0] is String(delim) else { return Ok(None) }
    guard collection_values(args[1]) is Some(items) else { return Ok(None) }
    let parts : Array[String] = []
    for item in items {
      guard item is String(s) else { return Ok(None) }
      parts.push(s)
    }
    Ok(Some(String(parts.join(delim))))
  })
  add_fn(list, "contains", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(sub)) => Ok(Some(Bool(s.contains(sub))))
      _ => Ok(None)
    }
  })
  add_fn(list, "startswith", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(p)) => Ok(Some(Bool(s.has_prefix(p))))
      _ => Ok(None)
    }
  })
  add_fn(list, "endswith", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(p)) => Ok(Some(Bool(s.has_suffix(p))))
      _ => Ok(None)
    }
  })
  add_fn(list, "lower", 1, (args, _) => {
    match args[0] {
      String(s) => Ok(Some(String(s.to_lower())))
      _ => Ok(None)
    }
  })
  add_fn(list, "upper", 1, (args, _) => {
    match args[0] {
      String(s) => Ok(Some(String(s.to_upper())))
      _ => Ok(None)
    }
  })
  add_fn(list, "replace", 3, (args, _) => {
    match (args[0], args[1], args[2]) {
      (String(s), String(old), String(new_str)) =>
        Ok(Some(String(s.replace_all(old~, new=new_str))))
      _ => Ok(None)
    }
  })
  add_fn(list, "strings.replace_n", 2, (args, _) => {
    match (args[0], args[1]) {
      (Object(patterns), String(s)) => {
        let non_empty : Array[(String, String)] = []
        let mut empty_repl : String? = None
        for entry in patterns.entries() {
          guard (entry.0, entry.1) is (String(k), String(v)) else {
            return Err(
              eval_err(
                "strings.replace_n", "pattern keys and values must be strings",
              ),
            )
          }
          if k.is_empty() {
            empty_repl = Some(v)
          } else {
            non_empty.push((k, v))
          }
        }
        // Go `strings.NewReplacer` tries patterns in sorted key order (first
        // matching key wins at each position; empty key inserts at every
        // codepoint boundary).
        non_empty.sort_by((a, b) => a.0.compare(b.0))
        let buf = StringBuilder()
        let chars = string_to_chars(s)
        let mut i = 0
        let n = chars.length()
        if empty_repl is Some(er) {
          buf.write_string(er)
        }
        while i < n {
          let mut matched = false
          for pair in non_empty {
            let (k, v) = pair
            let kchars = string_to_chars(k)
            let klen = kchars.length()
            if i + klen <= n {
              let mut eq = true
              for j in 0..<klen {
                if chars[i + j] != kchars[j] {
                  eq = false
                  break
                }
              }
              if eq {
                buf.write_string(v)
                i += klen
                matched = true
                if empty_repl is Some(er) {
                  buf.write_string(er)
                }
                break
              }
            }
          }
          if !matched {
            buf.write_char(chars[i])
            i += 1
            if empty_repl is Some(er) {
              buf.write_string(er)
            }
          }
        }
        Ok(Some(String(buf.to_string())))
      }
      _ =>
        Err(
          eval_err(
            "strings.replace_n", "operands must be object of string pairs and string",
          ),
        )
    }
  })
  add_fn(list, "split", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(delim)) => {
        let out : Array[@value.Value] = []
        if delim.is_empty() {
          for c in s {
            out.push(String(c.to_string()))
          }
        } else {
          for part in s.split(delim) {
            out.push(String(part.to_owned()))
          }
        }
        Ok(Some(@value.Value::array(out)))
      }
      _ => Err(eval_err("split", "operands must be strings"))
    }
  })
  add_fn(list, "strings.split_n", 3, (args, _) => {
    match (args[0], args[1], args[2]) {
      (String(s), String(delim), Number(nd)) => {
        guard nd.to_int() is Some(n) else {
          return Err(eval_err("strings.split_n", "count must be an integer"))
        }
        if n == 0 {
          return Ok(Some(@value.Value::array([])))
        }
        let all_parts : Array[String] = []
        if delim.is_empty() {
          for c in s {
            all_parts.push(c.to_string())
          }
        } else {
          for part in s.split(delim) {
            all_parts.push(part.to_owned())
          }
        }
        let out : Array[@value.Value] = []
        let total = all_parts.length()
        if n > 0 {
          let take = if n < total { n } else { total }
          for i in 0..<take {
            out.push(String(all_parts[i]))
          }
        } else {
          let want = -n
          let start = if want >= total { 0 } else { total - want }
          for i in start..<total {
            out.push(String(all_parts[i]))
          }
        }
        Ok(Some(@value.Value::array(out)))
      }
      _ => Err(eval_err("strings.split_n", "invalid operand types"))
    }
  })
  add_fn(list, "trim", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(cut)) => {
        let chars = string_to_chars(s)
        let cut_chars = string_to_chars(cut)
        let mut lo = 0
        let mut hi = chars.length()
        while lo < hi && in_cutset(chars[lo], cut_chars) {
          lo += 1
        }
        while hi > lo && in_cutset(chars[hi - 1], cut_chars) {
          hi -= 1
        }
        Ok(Some(String(chars_to_string(chars[lo:hi]))))
      }
      _ => Ok(None)
    }
  })
  add_fn(list, "trim_left", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(cut)) => {
        let chars = string_to_chars(s)
        let cut_chars = string_to_chars(cut)
        let mut lo = 0
        while lo < chars.length() && in_cutset(chars[lo], cut_chars) {
          lo += 1
        }
        Ok(Some(String(chars_to_string(chars[lo:]))))
      }
      _ => Ok(None)
    }
  })
  add_fn(list, "trim_right", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(cut)) => {
        let chars = string_to_chars(s)
        let cut_chars = string_to_chars(cut)
        let mut hi = chars.length()
        while hi > 0 && in_cutset(chars[hi - 1], cut_chars) {
          hi -= 1
        }
        Ok(Some(String(chars_to_string(chars[:hi]))))
      }
      _ => Ok(None)
    }
  })
  add_fn(list, "trim_prefix", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(prefix)) =>
        if s.has_prefix(prefix) {
          Ok(Some(String(s[prefix.length():].to_owned())))
        } else {
          Ok(Some(String(s)))
        }
      _ => Ok(None)
    }
  })
  add_fn(list, "trim_suffix", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(suffix)) =>
        if s.has_suffix(suffix) {
          Ok(Some(String(s[:s.length() - suffix.length()].to_owned())))
        } else {
          Ok(Some(String(s)))
        }
      _ => Ok(None)
    }
  })
  add_fn(list, "trim_space", 1, (args, _) => {
    match args[0] {
      String(s) => {
        let chars = string_to_chars(s)
        let mut lo = 0
        let mut hi = chars.length()
        while lo < hi && is_unicode_space(chars[lo]) {
          lo += 1
        }
        while hi > lo && is_unicode_space(chars[hi - 1]) {
          hi -= 1
        }
        Ok(Some(String(chars_to_string(chars[lo:hi]))))
      }
      _ => Ok(None)
    }
  })
  add_fn(list, "substring", 3, (args, _) => {
    match (args[0], args[1], args[2]) {
      (String(s), Number(start_d), Number(len_d)) => {
        guard (start_d.to_int(), len_d.to_int()) is (Some(start), Some(len)) else {
          return Err(eval_err("substring", "indices must be integers"))
        }
        if start < 0 {
          return Err(eval_err("substring", "negative offset"))
        }
        let chars = string_to_chars(s)
        let n = chars.length()
        if start >= n {
          return Ok(Some(String("")))
        }
        let end = if len < 0 || start + len > n { n } else { start + len }
        Ok(Some(String(chars_to_string(chars[start:end]))))
      }
      _ => Err(eval_err("substring", "invalid operand types"))
    }
  })
  add_fn(list, "indexof", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(sub)) => {
        if sub.is_empty() {
          return Err(eval_err("indexof", "empty search string"))
        }
        let idx = indexof_chars(string_to_chars(s), string_to_chars(sub), 0)
        Ok(Some(@value.Value::int(idx)))
      }
      _ => Err(eval_err("indexof", "operands must be strings"))
    }
  })
  add_fn(list, "indexof_n", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(sub)) => {
        if sub.is_empty() {
          return Err(eval_err("indexof_n", "empty search string"))
        }
        let hay = string_to_chars(s)
        let needle = string_to_chars(sub)
        let out : Array[@value.Value] = []
        let mut pos = 0
        while pos <= hay.length() - needle.length() {
          let found = indexof_chars(hay, needle, pos)
          if found < 0 {
            break
          }
          out.push(@value.Value::int(found))
          pos = found + needle.length()
        }
        Ok(Some(@value.Value::array(out)))
      }
      _ => Err(eval_err("indexof_n", "operands must be strings"))
    }
  })
  add_fn(list, "strings.count", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(sub)) => {
        let hay = string_to_chars(s)
        let needle = string_to_chars(sub)
        if needle.is_empty() {
          return Ok(Some(@value.Value::int(hay.length() + 1)))
        }
        let mut count = 0
        let mut pos = 0
        while pos <= hay.length() - needle.length() {
          let found = indexof_chars(hay, needle, pos)
          if found < 0 {
            break
          }
          count += 1
          pos = found + needle.length()
        }
        Ok(Some(@value.Value::int(count)))
      }
      _ => Err(eval_err("strings.count", "operands must be strings"))
    }
  })
  add_fn(list, "strings.reverse", 1, (args, _) => {
    guard args[0] is String(s) else {
      return Err(eval_err("strings.reverse", "operand must be a string"))
    }
    let chars = string_to_chars(s)
    let buf = StringBuilder()
    let mut i = chars.length() - 1
    while i >= 0 {
      buf.write_char(chars[i])
      i -= 1
    }
    Ok(Some(String(buf.to_string())))
  })
  add_fn(list, "strings.any_prefix_match", 2, (args, _) => {
    let searches : Array[String] = match args[0] {
      String(s) => [s]
      Array(a) => {
        let out = []
        for x in a {
          guard x is String(s) else { return Ok(None) }
          out.push(s)
        }
        out
      }
      Set(s) => {
        let out = []
        for x in s.items() {
          guard x is String(st) else { return Ok(None) }
          out.push(st)
        }
        out
      }
      _ => return Ok(None)
    }
    let bases : Array[String] = match args[1] {
      String(s) => [s]
      Array(a) => {
        let out = []
        for x in a {
          guard x is String(s) else { return Ok(None) }
          out.push(s)
        }
        out
      }
      Set(s) => {
        let out = []
        for x in s.items() {
          guard x is String(st) else { return Ok(None) }
          out.push(st)
        }
        out
      }
      _ => return Ok(None)
    }
    for s in searches {
      for b in bases {
        if s.has_prefix(b) {
          return Ok(Some(Bool(true)))
        }
      }
    }
    Ok(Some(Bool(false)))
  })
  add_fn(list, "strings.any_suffix_match", 2, (args, _) => {
    let searches : Array[String] = match args[0] {
      String(s) => [s]
      Array(a) => {
        let out = []
        for x in a {
          guard x is String(s) else { return Ok(None) }
          out.push(s)
        }
        out
      }
      Set(s) => {
        let out = []
        for x in s.items() {
          guard x is String(st) else { return Ok(None) }
          out.push(st)
        }
        out
      }
      _ => return Ok(None)
    }
    let bases : Array[String] = match args[1] {
      String(s) => [s]
      Array(a) => {
        let out = []
        for x in a {
          guard x is String(s) else { return Ok(None) }
          out.push(s)
        }
        out
      }
      Set(s) => {
        let out = []
        for x in s.items() {
          guard x is String(st) else { return Ok(None) }
          out.push(st)
        }
        out
      }
      _ => return Ok(None)
    }
    for s in searches {
      for b in bases {
        if s.has_suffix(b) {
          return Ok(Some(Bool(true)))
        }
      }
    }
    Ok(Some(Bool(false)))
  })
  add_fn(list, "format_int", 2, (args, _) => {
    match (args[0], args[1]) {
      (Number(n), Number(b)) => {
        let bi_opt = n.trunc().to_bigint() catch {
            err =>
              return Err(
                decimal_err_to_builtin(
                  "format_int", err, "invalid integer or base",
                ),
              )
          }
        guard (bi_opt, b.to_int()) is (Some(bi), Some(base)) else {
          return Err(eval_err("format_int", "invalid integer or base"))
        }
        if base != 2 && base != 8 && base != 10 && base != 16 {
          return Err(eval_err("format_int", "base must be 2, 8, 10, or 16"))
        }
        Ok(Some(String(format_bigint_base(bi, base))))
      }
      _ => Err(eval_err("format_int", "operands must be numbers"))
    }
  })
  add_fn(list, "sprintf", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(fmt), Array(vals)) => {
        let formatted = eval_sprintf(fmt, vals) catch {
          err =>
            return Err(
              decimal_err_to_builtin(
                "sprintf", err, "invalid format or arguments",
              ),
            )
        }
        match formatted {
          Some(s) => Ok(Some(String(s)))
          None => Err(eval_err("sprintf", "invalid format or arguments"))
        }
      }
      _ => Err(eval_err("sprintf", "operands must be format string and array"))
    }
  })

  // --- Graph & Traversal ---
  add_fn(list, "walk", 1, (args, _) => {
    Ok(Some(@value.Value::Array(walk_pairs(args[0]))))
  })
  add_fn(list, "graph.reachable", 2, (args, _) => {
    guard args[0] is Object(graph) else {
      return Err(eval_err("graph.reachable", "graph must be an object"))
    }
    guard collection_values(args[1]) is Some(initial) else {
      return Err(eval_err("graph.reachable", "initial must be an array or set"))
    }
    let mut visited = @value.RegoSet::empty()
    let queue : Array[@value.Value] = []
    for start in initial {
      if graph.get(start) is Some(_) && !visited.contains(start) {
        visited = visited.insert(start)
        queue.push(start)
      }
    }
    let mut head = 0
    while head < queue.length() {
      let node = queue[head]
      head += 1
      if graph.get(node) is Some(neighbors_val) {
        if collection_values(neighbors_val) is Some(neighbors) {
          for nb in neighbors {
            if !visited.contains(nb) {
              visited = visited.insert(nb)
              queue.push(nb)
            }
          }
        }
      }
    }
    Ok(Some(Set(visited)))
  })
  add_fn(list, "graph.reachable_paths", 2, (args, _) => {
    guard args[0] is Object(graph) else {
      return Err(eval_err("graph.reachable_paths", "graph must be an object"))
    }
    guard collection_values(args[1]) is Some(initial) else {
      return Err(
        eval_err("graph.reachable_paths", "initial must be an array or set"),
      )
    }
    let paths : Array[@value.Value] = []
    fn dfs(cur : @value.Value, path : Array[@value.Value]) -> Unit {
      let nexts : Array[@value.Value] = match graph.get(cur) {
        Some(v) =>
          match collection_values(v) {
            Some(items) => copy_values(items)
            None => []
          }
        None => []
      }
      let mut extended = false
      for nb in nexts {
        // OPA only extends paths into neighbors that exist in `graph` and are
        // not already on the current path (preventing cycles and dangling ends).
        if graph.get(nb) is Some(_) && !path.contains(nb) {
          extended = true
          path.push(nb)
          dfs(nb, path)
          let _ = path.pop()
        }
      }
      if !extended {
        paths.push(@value.Value::array(path))
      }
    }
    for start in initial {
      if graph.get(start) is Some(_) {
        dfs(start, [start])
      }
    }
    Ok(Some(@value.Value::set(paths)))
  })

  // --- JSON & YAML ---
  add_fn(list, "json.marshal", 1, (args, _) => {
    Ok(Some(String(args[0].to_json_string())))
  })
  add_fn(list, "json.marshal_with_options", 2, (args, _) => {
    guard args[1] is Object(opts) else {
      return Err(
        eval_err("json.marshal_with_options", "options must be an object"),
      )
    }
    let mut pretty : Bool? = None
    let mut indent = "\t"
    let mut prefix = ""
    let mut has_format_opt = false
    for entry in opts.entries() {
      guard entry.0 is String(k) else {
        return Err(
          eval_err("json.marshal_with_options", "option keys must be strings"),
        )
      }
      match k {
        "pretty" =>
          match entry.1 {
            Bool(b) => pretty = Some(b)
            _ =>
              return Err(
                eval_err("json.marshal_with_options", "pretty must be boolean"),
              )
          }
        "indent" =>
          match entry.1 {
            String(s) => {
              indent = s
              has_format_opt = true
            }
            _ =>
              return Err(
                eval_err("json.marshal_with_options", "indent must be string"),
              )
          }
        "prefix" =>
          match entry.1 {
            String(s) => {
              prefix = s
              has_format_opt = true
            }
            _ =>
              return Err(
                eval_err("json.marshal_with_options", "prefix must be string"),
              )
          }
        _ =>
          return Err(
            eval_err("json.marshal_with_options", "unknown option `\{k}`"),
          )
      }
    }
    let use_pretty = match pretty {
      Some(b) => b
      None => has_format_opt
    }
    if !use_pretty {
      Ok(Some(String(args[0].to_json_string())))
    } else {
      Ok(Some(String(prefix + marshal_json_pretty(args[0], prefix, indent, 0))))
    }
  })
  add_fn(list, "json.unmarshal", 1, (args, _) => {
    guard args[0] is String(s) else {
      return Err(eval_err("json.unmarshal", "operand must be a string"))
    }
    let v = @value.Value::from_json_string(s) catch {
      @value.InvalidNumber(@value.DecimalError::TooManyDigits(digits~)) =>
        return Err(DecimalLimit(name="json.unmarshal", digits~))
      _ => return Err(eval_err("json.unmarshal", "invalid JSON input"))
    }
    Ok(Some(v))
  })
  add_fn(list, "json.is_valid", 1, (args, _) => {
    guard args[0] is String(s) else { return Ok(Some(Bool(false))) }
    let ok = try {
      let _ = @value.Value::from_json_string(s)
      true
    } catch {
      @value.InvalidNumber(@value.DecimalError::TooManyDigits(digits~)) =>
        return Err(DecimalLimit(name="json.is_valid", digits~))
      _ => false
    }
    Ok(Some(Bool(ok)))
  })
  add_fn(list, "json.pointer_escape", 1, (args, _) => {
    guard args[0] is String(s) else {
      return Err(eval_err("json.pointer_escape", "operand must be a string"))
    }
    let escaped = s
      .replace_all(old="~", new="~0")
      .replace_all(old="/", new="~1")
    Ok(Some(String(escaped)))
  })
  add_fn(list, "json.remove", 2, (args, _) => {
    guard args[0] is Object(_) else {
      return Err(eval_err("json.remove", "first operand must be an object"))
    }
    guard collection_values(args[1]) is Some(paths) else {
      return Err(eval_err("json.remove", "paths must be an array or set"))
    }
    let mut cur = args[0]
    for p in paths {
      guard parse_json_pointer_path(p) is Some(segs) else {
        return Err(eval_err("json.remove", "invalid path element"))
      }
      cur = json_remove_path(cur, segs)
    }
    Ok(Some(cur))
  })
  add_fn(list, "json.filter", 2, (args, _) => {
    guard args[0] is Object(_) else {
      return Err(eval_err("json.filter", "first operand must be an object"))
    }
    guard collection_values(args[1]) is Some(paths) else {
      return Err(eval_err("json.filter", "paths must be an array or set"))
    }
    let mut tree : FilterNode? = None
    for p in paths {
      guard parse_json_pointer_path(p) is Some(segs) else {
        return Err(eval_err("json.filter", "invalid path element"))
      }
      tree = filter_insert(tree, args[0], segs)
    }
    match tree {
      Some(node) => Ok(Some(filter_node_to_value(node)))
      None => Ok(Some(@value.Value::object([])))
    }
  })
  add_fn(list, "json.patch", 2, (args, _) => {
    guard args[1] is Array(patches) else {
      return Err(eval_err("json.patch", "patches must be an array"))
    }
    match apply_json_patches(args[0], patches) {
      Some(updated) => Ok(Some(updated))
      None => Err(eval_err("json.patch", "patch operation failed"))
    }
  })
  add_fn(list, "yaml.marshal", 1, (args, _) => {
    Ok(Some(String(args[0].to_yaml_string())))
  })
  add_fn(list, "yaml.unmarshal", 1, (args, _) => {
    guard args[0] is String(s) else {
      return Err(eval_err("yaml.unmarshal", "operand must be a string"))
    }
    let v = @value.Value::from_yaml_string(s) catch {
      @value.InvalidNumber(@value.DecimalError::TooManyDigits(digits~)) =>
        return Err(DecimalLimit(name="yaml.unmarshal", digits~))
      _ => return Err(eval_err("yaml.unmarshal", "invalid YAML input"))
    }
    Ok(Some(v))
  })
  add_fn(list, "yaml.is_valid", 1, (args, _) => {
    guard args[0] is String(s) else { return Ok(Some(Bool(false))) }
    // YAML 1.2 forbids tab indentation on block structure lines.
    for line in s.split("\n") {
      if line.has_prefix("\t") {
        return Ok(Some(Bool(false)))
      }
    }
    let ok = try {
      let _ = @value.Value::from_yaml_string(s)
      true
    } catch {
      @value.MultipleYamlDocuments(_) => true
      @value.InvalidNumber(@value.DecimalError::TooManyDigits(digits~)) =>
        return Err(DecimalLimit(name="yaml.is_valid", digits~))
      _ => false
    }
    Ok(Some(Bool(ok)))
  })

  // --- Metadata ---
  add_fn(list, "rego.metadata.rule", 0, (_, ctx) => {
    match ctx.rule_metadata() {
      Some(v) => Ok(Some(v))
      None => Ok(Some(@value.Value::object([])))
    }
  })
  add_fn(list, "rego.metadata.chain", 0, (_, ctx) => {
    match ctx.chain_metadata() {
      Some(v) => Ok(Some(v))
      None => Ok(Some(@value.Value::array([])))
    }
  })
}
