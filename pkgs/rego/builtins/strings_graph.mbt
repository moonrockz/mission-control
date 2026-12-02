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
fn format_fixed_decimal(d : @value.Decimal, prec : Int32) -> String {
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
fn eval_sprintf(fmt : String, args : ReadOnlyArray[@value.Value]) -> String? {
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
      's' =>
        match val {
          String(s) => s
          other => other.format_template()
        }
      'v' => val.format_template()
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
          Number(d) if d.to_bigint() is Some(bi) => format_bigint_base(bi, 2)
          _ => return None
        }
      'o' =>
        match val {
          Number(d) if d.to_bigint() is Some(bi) => format_bigint_base(bi, 8)
          _ => return None
        }
      'x' =>
        match val {
          Number(d) if d.to_bigint() is Some(bi) => format_bigint_base(bi, 16)
          _ => return None
        }
      'X' =>
        match val {
          Number(d) if d.to_bigint() is Some(bi) =>
            format_bigint_base(bi, 16).to_upper()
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
          Number(d) => d.to_string()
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
fn json_remove_path(
  cur : @value.Value,
  path : ArrayView[@value.Value],
) -> @value.Value {
  if path.is_empty() {
    return cur
  }
  match cur {
    Object(obj) =>
      if path.length() == 1 {
        Object(obj.remove(path[0]))
      } else {
        match obj.get(path[0]) {
          Some(child) =>
            Object(obj.insert(path[0], json_remove_path(child, path[1:])))
          None => cur
        }
      }
    _ => cur
  }
}

///|
fn json_filter_path(
  cur : @value.Value,
  path : ArrayView[@value.Value],
) -> @value.Value? {
  if path.is_empty() {
    return Some(cur)
  }
  match cur {
    Object(obj) =>
      match obj.get(path[0]) {
        Some(child) =>
          match json_filter_path(child, path[1:]) {
            Some(filtered) => Some(@value.Value::object([(path[0], filtered)]))
            None => None
          }
        None => None
      }
    _ => None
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
        let pairs : Array[(String, String)] = []
        for entry in patterns.entries() {
          guard (entry.0, entry.1) is (String(k), String(v)) else {
            return Ok(None)
          }
          pairs.push((k, v))
        }
        // Longest pattern first, simultaneous single-pass replacement.
        pairs.sort_by((a, b) => b.0.length().compare(a.0.length()))
        let buf = StringBuilder()
        let slen = s.length()
        let mut i = 0
        while i < slen {
          let mut matched = false
          for pair in pairs {
            let (k, v) = pair
            let klen = k.length()
            if klen > 0 && i + klen <= slen && s[i:i + klen].to_owned() == k {
              buf.write_string(v)
              i += klen
              matched = true
              break
            }
          }
          if !matched {
            buf.write_string(s[i:i + 1].to_owned())
            i += 1
          }
        }
        Ok(Some(String(buf.to_string())))
      }
      _ => Ok(None)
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
      _ => Ok(None)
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
          return Ok(None)
        }
        if start < 0 {
          return Ok(None)
        }
        let chars = string_to_chars(s)
        let n = chars.length()
        if start >= n {
          return Ok(Some(String("")))
        }
        let end = if len < 0 || start + len > n { n } else { start + len }
        Ok(Some(String(chars_to_string(chars[start:end]))))
      }
      _ => Ok(None)
    }
  })
  add_fn(list, "indexof", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(sub)) => {
        let idx = indexof_chars(string_to_chars(s), string_to_chars(sub), 0)
        Ok(Some(@value.Value::int(idx)))
      }
      _ => Ok(None)
    }
  })
  add_fn(list, "indexof_n", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(s), String(sub)) => {
        let hay = string_to_chars(s)
        let needle = string_to_chars(sub)
        let out : Array[@value.Value] = []
        if needle.is_empty() {
          for i in 0..<=hay.length() {
            out.push(@value.Value::int(i))
          }
        } else {
          let mut pos = 0
          while pos <= hay.length() - needle.length() {
            let found = indexof_chars(hay, needle, pos)
            if found < 0 {
              break
            }
            out.push(@value.Value::int(found))
            pos = found + needle.length()
          }
        }
        Ok(Some(@value.Value::array(out)))
      }
      _ => Ok(None)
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
      _ => Ok(None)
    }
  })
  add_fn(list, "strings.reverse", 1, (args, _) => {
    guard args[0] is String(s) else { return Ok(None) }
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
        guard (n.floor().to_bigint(), b.to_int()) is (Some(bi), Some(base)) else {
          return Ok(None)
        }
        if base != 2 && base != 8 && base != 10 && base != 16 {
          return Ok(None)
        }
        Ok(Some(String(format_bigint_base(bi, base))))
      }
      _ => Ok(None)
    }
  })
  add_fn(list, "sprintf", 2, (args, _) => {
    match (args[0], args[1]) {
      (String(fmt), Array(vals)) =>
        match eval_sprintf(fmt, vals) {
          Some(s) => Ok(Some(String(s)))
          None => Ok(None)
        }
      _ => Ok(None)
    }
  })

  // --- Graph & Traversal ---
  add_fn(list, "walk", 1, (args, _) => {
    Ok(Some(@value.Value::Array(walk_pairs(args[0]))))
  })
  add_fn(list, "graph.reachable", 2, (args, _) => {
    guard args[0] is Object(graph) else { return Ok(None) }
    guard collection_values(args[1]) is Some(initial) else { return Ok(None) }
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
    guard args[0] is Object(graph) else { return Ok(None) }
    guard collection_values(args[1]) is Some(initial) else { return Ok(None) }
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
      if nexts.is_empty() {
        paths.push(@value.Value::array(path))
        return
      }
      let mut extended = false
      for nb in nexts {
        if !path.contains(nb) {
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
  add_fn(list, "json.unmarshal", 1, (args, _) => {
    guard args[0] is String(s) else { return Ok(None) }
    let v = @value.Value::from_json_string(s) catch { _ => return Ok(None) }
    Ok(Some(v))
  })
  add_fn(list, "json.is_valid", 1, (args, _) => {
    guard args[0] is String(s) else { return Ok(Some(Bool(false))) }
    let ok = try {
      let _ = @value.Value::from_json_string(s)
      true
    } catch {
      _ => false
    }
    Ok(Some(Bool(ok)))
  })
  add_fn(list, "json.remove", 2, (args, _) => {
    guard collection_values(args[1]) is Some(paths) else { return Ok(None) }
    let mut cur = args[0]
    for p in paths {
      guard parse_json_pointer_path(p) is Some(segs) else { return Ok(None) }
      cur = json_remove_path(cur, segs)
    }
    Ok(Some(cur))
  })
  add_fn(list, "json.filter", 2, (args, _) => {
    guard args[0] is Object(_) else { return Ok(None) }
    guard collection_values(args[1]) is Some(paths) else { return Ok(None) }
    let mut acc = @value.RegoObject::empty()
    for p in paths {
      guard parse_json_pointer_path(p) is Some(segs) else { return Ok(None) }
      if json_filter_path(args[0], segs) is Some(Object(part)) {
        acc = object_merge_deep(acc, part)
      }
    }
    Ok(Some(Object(acc)))
  })
  add_fn(list, "yaml.marshal", 1, (args, _) => {
    Ok(Some(String(args[0].to_yaml_string())))
  })
  add_fn(list, "yaml.unmarshal", 1, (args, _) => {
    guard args[0] is String(s) else { return Ok(None) }
    let v = @value.Value::from_yaml_string(s) catch { _ => return Ok(None) }
    Ok(Some(v))
  })
  add_fn(list, "yaml.is_valid", 1, (args, _) => {
    guard args[0] is String(s) else { return Ok(Some(Bool(false))) }
    let ok = try {
      let _ = @value.Value::from_yaml_string(s)
      true
    } catch {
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
