///|
/// Pure SplitMix64 mixing step for deterministic keyed derivation from
/// `RandomSeed` (zero host entropy, identical across all four targets).
fn splitmix64(x_in : UInt64) -> UInt64 {
  let mut z = x_in + 0x9E3779B97F4A7C15UL
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
/// Pure FNV-1a 64-bit keyed hash over `(seed, domain_tag, key_str)` mixed with
/// SplitMix64 for high-quality uniform deterministic bits.
fn keyed_hash64(seed : UInt64, domain : String, key : String) -> UInt64 {
  let mut h : UInt64 = 0xCBF29CE484222325UL ^ seed
  for b in string_to_utf8_bytes(domain) {
    h = (h ^ b.to_uint64()) * 0x100000001B3UL
  }
  h = (h ^ 0xFFUL) * 0x100000001B3UL
  for b in string_to_utf8_bytes(key) {
    h = (h ^ b.to_uint64()) * 0x100000001B3UL
  }
  splitmix64(h)
}

///|
fn format_hex_byte_lower(b : Int32) -> String {
  let hi = hex_lower_chars.code_unit_at((b >> 4) & 0x0F).to_int()
  let lo = hex_lower_chars.code_unit_at(b & 0x0F).to_int()
  let buf = StringBuilder()
  buf.write_char(Int32::unsafe_to_char(hi))
  buf.write_char(Int32::unsafe_to_char(lo))
  buf.to_string()
}

///|
fn derive_deterministic_uuid_v4(seed : RandomSeed, key : String) -> String {
  let h1 = keyed_hash64(seed.to_u64(), "uuid.rfc4122:hi", key)
  let h2 = splitmix64(keyed_hash64(seed.to_u64(), "uuid.rfc4122:lo", key))
  let bytes : Array[Int32] = Array::make(16, 0)
  for i in 0..<8 {
    bytes[i] = ((h1 >> ((7 - i) * 8)) & 0xFFUL).to_int()
  }
  for i in 0..<8 {
    bytes[8 + i] = ((h2 >> ((7 - i) * 8)) & 0xFFUL).to_int()
  }
  // Set RFC 4122 version 4 and variant bits.
  bytes[6] = (bytes[6] & 0x0F) | 0x40
  bytes[8] = (bytes[8] & 0x3F) | 0x80
  let buf = StringBuilder()
  for i in 0..<16 {
    if i == 4 || i == 6 || i == 8 || i == 10 {
      buf.write_char('-')
    }
    buf.write_string(format_hex_byte_lower(bytes[i]))
  }
  buf.to_string()
}

///|
/// Parses UUID strings matching `github.com/google/uuid.Parse`:
/// - 36-char canonical `8-4-4-4-12`
/// - 38-char Microsoft form (any 1 leading + 1 trailing wrapper char around canonical 36)
/// - 45-char `urn:uuid:...` (case-insensitive prefix)
/// - 32-char raw hex without dashes
fn parse_uuid_bytes(raw : String) -> Array[Int32]? {
  let n = raw.length()
  let hex_str = if n == 32 {
    raw
  } else if n == 36 || n == 38 || n == 45 {
    let body = if n == 36 {
      raw
    } else if n == 38 {
      raw.unsafe_substring(start=1, end=37)
    } else {
      let prefix = raw.unsafe_substring(start=0, end=9).to_lower()
      if prefix != "urn:uuid:" {
        return None
      }
      raw.unsafe_substring(start=9, end=45)
    }
    if body.code_unit_at(8).to_int() != 0x2D ||
      body.code_unit_at(13).to_int() != 0x2D ||
      body.code_unit_at(18).to_int() != 0x2D ||
      body.code_unit_at(23).to_int() != 0x2D {
      return None
    }
    body.unsafe_substring(start=0, end=8) +
    body.unsafe_substring(start=9, end=13) +
    body.unsafe_substring(start=14, end=18) +
    body.unsafe_substring(start=19, end=23) +
    body.unsafe_substring(start=24, end=36)
  } else {
    return None
  }
  let bytes : Array[Int32] = []
  for i in 0..<16 {
    let hi = hex_nibble(hex_str.code_unit_at(i * 2).to_int())
    let lo = hex_nibble(hex_str.code_unit_at(i * 2 + 1).to_int())
    if hi < 0 || lo < 0 {
      return None
    }
    bytes.push((hi << 4) | lo)
  }
  Some(bytes)
}

///|
fn uuid_bytes_to_opa_object(bytes : Array[Int32]) -> @value.Value {
  let b8 = bytes[8]
  let variant = if (b8 & 0x80) == 0x00 {
    "NCS"
  } else if (b8 & 0xC0) == 0x80 {
    "RFC4122"
  } else if (b8 & 0xE0) == 0xC0 {
    "Microsoft"
  } else {
    "Future"
  }
  let version = (bytes[6] >> 4) & 0x0F
  let fields : Array[(String, @value.Value)] = [
    ("variant", @value.Value::String(variant)),
    ("version", @value.Value::int(version)),
  ]
  if variant == "RFC4122" && (version == 1 || version == 2) {
    let clock_seq = ((bytes[8] & 0x3F) << 8) | bytes[9]
    fields.push(("clocksequence", @value.Value::int(clock_seq)))
    let node_buf = StringBuilder()
    for i in 10..<16 {
      if i > 10 {
        node_buf.write_char('-')
      }
      node_buf.write_string(format_hex_byte_lower(bytes[i]))
    }
    fields.push(("nodeid", @value.Value::String(node_buf.to_string())))
    let scope_str = if (bytes[10] & 0x02) != 0 { "local" } else { "global" }
    let cast_str = if (bytes[10] & 0x01) != 0 { "multicast" } else { "unicast" }
    fields.push(
      ("macvariables", @value.Value::String("\{scope_str}:\{cast_str}")),
    )
    let time_hi : Int64 = (((bytes[6] & 0x0F) << 8) | bytes[7]).to_int64()
    let time_mid : Int64 = ((bytes[4] << 8) | bytes[5]).to_int64()
    let time_low : Int64 = (bytes[0].to_int64() << 24) |
      (bytes[1].to_int64() << 16) |
      (bytes[2].to_int64() << 8) |
      bytes[3].to_int64()
    let ticks_100ns : Int64 = (time_hi << 48) | (time_mid << 32) | time_low
    // Gregorian epoch (1582-10-15) to Unix epoch (1970-01-01) in 100ns ticks.
    let gsec_100ns = @bigint.BigInt::from_int64(122192928000000000L)
    let unix_ns = (@bigint.BigInt::from_int64(ticks_100ns) - gsec_100ns) *
      @bigint.BigInt::from_int(100)
    // `ticks_100ns` is a 60-bit count, so `unix_ns` has at most 20 digits and
    // always fits within `max_digits`.
    let time_dec = @value.Decimal::from_bigint(unix_ns) catch {
      _ => @value.Decimal::zero()
    }
    fields.push(("time", @value.Value::Number(time_dec)))
    if version == 2 {
      let id_val : Int64 = (bytes[0].to_int64() << 24) |
        (bytes[1].to_int64() << 16) |
        (bytes[2].to_int64() << 8) |
        bytes[3].to_int64()
      fields.push(
        ("id", @value.Value::Number(@value.Decimal::from_int64(id_val))),
      )
      let dom = match bytes[9] {
        0 => "Person"
        1 => "Group"
        2 => "Org"
        other => "Domain(\{other})"
      }
      fields.push(("domain", @value.Value::String(dom)))
    }
  }
  @value.Value::string_object(fields)
}

///|
// ---- Pure Go text/template subset for strings.render_template ----

priv enum TmplNode {
  Text(String)
  Action(String) // expression text inside {{ ... }}
  If(String, Array[TmplNode], Array[TmplNode])
  With(String, Array[TmplNode], Array[TmplNode])
  Range(String?, String?, String, Array[TmplNode], Array[TmplNode])
}

///|
priv struct TmplTok {
  is_action : Bool
  content : String
}

///|
fn tokenize_go_template(tmpl : String) -> Result[Array[TmplTok], String] {
  let raw : Array[(Bool, String, Bool, Bool)] = [] // (is_action, content, trim_left, trim_right)
  let mut pos = 0
  let n = tmpl.length()
  while pos < n {
    let rest = tmpl.unsafe_substring(start=pos, end=n)
    match rest.find("{{") {
      None => {
        raw.push((false, rest, false, false))
        break
      }
      Some(rel_open) => {
        if rel_open > 0 {
          raw.push(
            (
              false,
              tmpl.unsafe_substring(start=pos, end=pos + rel_open),
              false,
              false,
            ),
          )
        }
        let body_start = pos + rel_open + 2
        let after_open = tmpl.unsafe_substring(start=body_start, end=n)
        match after_open.find("}}") {
          None => return Err("unclosed template action '{{'")
          Some(rel_close) => {
            let mut inner = after_open.unsafe_substring(start=0, end=rel_close)
            let mut trim_l = false
            let mut trim_r = false
            if inner.has_prefix("- ") || inner == "-" {
              trim_l = true
              inner = inner.unsafe_substring(start=1, end=inner.length())
            }
            if inner.has_suffix(" -") || inner == "-" {
              trim_r = true
              inner = inner.unsafe_substring(start=0, end=inner.length() - 1)
            }
            let trimmed = inner.trim().to_owned()
            // Skip comments /* ... */
            if !(trimmed.has_prefix("/*") && trimmed.has_suffix("*/")) {
              raw.push((true, trimmed, trim_l, trim_r))
            }
            pos = body_start + rel_close + 2
          }
        }
      }
    }
  }
  // Apply whitespace trimming to adjacent literal text tokens.
  let out : Array[TmplTok] = []
  for i in 0..<raw.length() {
    let (is_act, content, _, _) = raw[i]
    if is_act {
      out.push({ is_action: true, content, })
    } else {
      let mut s = content
      if i > 0 && raw[i - 1].3 {
        s = s.trim_start().to_owned()
      }
      if i + 1 < raw.length() && raw[i + 1].2 {
        s = s.trim_end().to_owned()
      }
      if !s.is_empty() {
        out.push({ is_action: false, content: s, })
      }
    }
  }
  Ok(out)
}

///|
fn parse_tmpl_block(
  toks : Array[TmplTok],
  idx : Ref[Int32],
  stop_on_else : Bool,
) -> Result[(Array[TmplNode], String?), String] {
  let nodes : Array[TmplNode] = []
  while idx.val < toks.length() {
    let tok = toks[idx.val]
    if !tok.is_action {
      nodes.push(Text(tok.content))
      idx.val += 1
      continue
    }
    let c = tok.content
    if c == "end" {
      if stop_on_else {
        idx.val += 1
        return Ok((nodes, Some("end")))
      }
      return Err("unexpected {{end}}")
    }
    if c == "else" || c.has_prefix("else ") {
      if stop_on_else {
        idx.val += 1
        return Ok((nodes, Some(c)))
      }
      return Err("unexpected {{else}}")
    }
    if c.has_prefix("if ") {
      let cond = c.unsafe_substring(start=3, end=c.length()).trim().to_owned()
      idx.val += 1
      let (then_nodes, stopper) = match parse_tmpl_block(toks, idx, true) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let else_nodes : Array[TmplNode] = match stopper {
        Some("end") => []
        Some("else") => {
          let (en, s2) = match parse_tmpl_block(toks, idx, true) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if s2 != Some("end") {
            return Err("expected {{end}} after {{else}}")
          }
          en
        }
        Some(other) if other.has_prefix("else if ") => {
          let cond2 = other
            .unsafe_substring(start=8, end=other.length())
            .trim()
            .to_owned()
          let (t2, s2) = match parse_tmpl_block(toks, idx, true) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          let e2 = match s2 {
            Some("end") => []
            Some("else") => {
              let (en, s3) = match parse_tmpl_block(toks, idx, true) {
                Ok(v) => v
                Err(e) => return Err(e)
              }
              if s3 != Some("end") {
                return Err("expected {{end}}")
              }
              en
            }
            _ => return Err("unclosed {{else if}}")
          }
          [If(cond2, t2, e2)]
        }
        _ => return Err("unclosed {{if}}")
      }
      nodes.push(If(cond, then_nodes, else_nodes))
    } else if c.has_prefix("with ") {
      let expr = c.unsafe_substring(start=5, end=c.length()).trim().to_owned()
      idx.val += 1
      let (body_nodes, stopper) = match parse_tmpl_block(toks, idx, true) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let else_nodes : Array[TmplNode] = match stopper {
        Some("end") => []
        Some("else") => {
          let (en, s2) = match parse_tmpl_block(toks, idx, true) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if s2 != Some("end") {
            return Err("expected {{end}} after {{else}}")
          }
          en
        }
        _ => return Err("unclosed {{with}}")
      }
      nodes.push(With(expr, body_nodes, else_nodes))
    } else if c.has_prefix("range ") {
      let spec = c.unsafe_substring(start=6, end=c.length()).trim().to_owned()
      let (k_var, v_var, expr) : (String?, String?, String) = match
        spec.find(":=") {
        Some(assign_idx) => {
          let lhs = spec
            .unsafe_substring(start=0, end=assign_idx)
            .trim()
            .to_owned()
          let rhs = spec
            .unsafe_substring(start=assign_idx + 2, end=spec.length())
            .trim()
            .to_owned()
          match lhs.find(",") {
            Some(comma) =>
              (
                Some(lhs.unsafe_substring(start=0, end=comma).trim().to_owned()),
                Some(
                  lhs
                  .unsafe_substring(start=comma + 1, end=lhs.length())
                  .trim()
                  .to_owned(),
                ),
                rhs,
              )
            None => (None, Some(lhs), rhs)
          }
        }
        None => (None, None, spec)
      }
      idx.val += 1
      let (body_nodes, stopper) = match parse_tmpl_block(toks, idx, true) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let else_nodes : Array[TmplNode] = match stopper {
        Some("end") => []
        Some("else") => {
          let (en, s2) = match parse_tmpl_block(toks, idx, true) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if s2 != Some("end") {
            return Err("expected {{end}} after {{else}}")
          }
          en
        }
        _ => return Err("unclosed {{range}}")
      }
      nodes.push(Range(k_var, v_var, expr, body_nodes, else_nodes))
    } else {
      nodes.push(Action(c))
      idx.val += 1
    }
  }
  if stop_on_else {
    return Err("unexpected end of template before {{end}}")
  }
  Ok((nodes, None))
}

///|
fn eval_tmpl_expr(
  expr : String,
  dot : @value.Value?,
  root : @value.Value,
  vars : Map[String, @value.Value],
) -> @value.Value? raise BuiltinError {
  let e = expr.trim().to_owned()
  if e == "." {
    return dot
  }
  if e == "$" {
    return Some(root)
  }
  if e.has_prefix("$") {
    match e.find(".") {
      None => return vars.get(e)
      Some(dot_idx) => {
        let base_name = e.unsafe_substring(start=0, end=dot_idx)
        let mut cur = match vars.get(base_name) {
          Some(v) => v
          None => return None
        }
        let path_part = e.unsafe_substring(start=dot_idx + 1, end=e.length())
        for seg in path_part.split(".") {
          let key = seg.to_owned()
          match cur {
            Object(obj) =>
              match obj.get_string(key) {
                Some(nv) => cur = nv
                None => return None
              }
            _ => return None
          }
        }
        return Some(cur)
      }
    }
  }
  if e.has_prefix(".") {
    let mut cur = match dot {
      Some(v) => v
      None => return None
    }
    let path_part = e.unsafe_substring(start=1, end=e.length())
    for seg in path_part.split(".") {
      let key = seg.to_owned()
      if key.is_empty() {
        continue
      }
      match cur {
        Object(obj) =>
          match obj.get_string(key) {
            Some(nv) => cur = nv
            None => return None
          }
        _ => return None
      }
    }
    return Some(cur)
  }
  if e == "true" {
    return Some(@value.Value::Bool(true))
  }
  if e == "false" {
    return Some(@value.Value::Bool(false))
  }
  if e.length() >= 2 && e.has_prefix("\"") && e.has_suffix("\"") {
    return Some(
      @value.Value::String(e.unsafe_substring(start=1, end=e.length() - 1)),
    )
  }
  Some(@value.Value::Number(@value.Decimal(e))) catch {
    @value.DecimalError::TooManyDigits(digits~) =>
      raise DecimalLimit(name="strings.render_template", digits~)
    _ => None
  }
}

///|
fn tmpl_is_truthy(val : @value.Value?) -> Bool {
  match val {
    None => false
    Some(Null) => false
    Some(Bool(b)) => b
    Some(Number(d)) => !d.is_zero()
    Some(String(s)) => !s.is_empty()
    Some(Array(items)) => !items.is_empty()
    Some(Set(s)) => !s.is_empty()
    Some(Object(o)) => !o.is_empty()
  }
}

///|
fn format_tmpl_value(val : @value.Value?) -> String {
  match val {
    None | Some(Null) => "<undefined>"
    Some(String(s)) => s
    Some(Bool(true)) => "true"
    Some(Bool(false)) => "false"
    Some(Number(d)) => d.to_string()
    Some(other) => other.to_json_string()
  }
}

///|
fn render_tmpl_nodes(
  nodes : Array[TmplNode],
  dot : @value.Value?,
  root : @value.Value,
  vars : Map[String, @value.Value],
  out : StringBuilder,
) -> Unit raise BuiltinError {
  for node in nodes {
    match node {
      Text(t) => out.write_string(t)
      Action(expr) =>
        out.write_string(
          format_tmpl_value(eval_tmpl_expr(expr, dot, root, vars)),
        )
      If(cond, then_b, else_b) =>
        if tmpl_is_truthy(eval_tmpl_expr(cond, dot, root, vars)) {
          render_tmpl_nodes(then_b, dot, root, vars, out)
        } else {
          render_tmpl_nodes(else_b, dot, root, vars, out)
        }
      With(expr, body, else_b) => {
        let v = eval_tmpl_expr(expr, dot, root, vars)
        if tmpl_is_truthy(v) {
          render_tmpl_nodes(body, v, root, vars, out)
        } else {
          render_tmpl_nodes(else_b, dot, root, vars, out)
        }
      }
      Range(k_var, v_var, expr, body, else_b) => {
        let pairs : Array[(@value.Value, @value.Value)] = match
          eval_tmpl_expr(expr, dot, root, vars) {
          Some(Array(items)) => {
            let ps : Array[(@value.Value, @value.Value)] = []
            for i in 0..<items.length() {
              ps.push((@value.Value::int(i), items[i]))
            }
            ps
          }
          Some(Set(s)) => {
            let ps : Array[(@value.Value, @value.Value)] = []
            for item in s.items() {
              ps.push((item, item))
            }
            ps
          }
          Some(Object(o)) => {
            let ps : Array[(@value.Value, @value.Value)] = []
            for entry in o.entries() {
              ps.push(entry)
            }
            ps
          }
          _ => []
        }
        if pairs.is_empty() {
          render_tmpl_nodes(else_b, dot, root, vars, out)
        } else {
          for pair in pairs {
            let child_vars : Map[String, @value.Value] = Map([])
            for kv in vars {
              child_vars.set(kv.0, kv.1)
            }
            if k_var is Some(kn) {
              child_vars.set(kn, pair.0)
            }
            if v_var is Some(vn) {
              child_vars.set(vn, pair.1)
            }
            render_tmpl_nodes(body, Some(pair.1), root, child_vars, out)
          }
        }
      }
    }
  }
}

///|
fn render_go_template(
  tmpl : String,
  vars_val : @value.Value,
) -> String raise BuiltinError {
  let toks = match tokenize_go_template(tmpl) {
    Ok(t) => t
    Err(e) => raise EvalFailure(name="strings.render_template", message=e)
  }
  let idx : Ref[Int32] = { val: 0, }
  let (nodes, _) = match parse_tmpl_block(toks, idx, false) {
    Ok(v) => v
    Err(e) => raise EvalFailure(name="strings.render_template", message=e)
  }
  let buf = StringBuilder()
  let vars : Map[String, @value.Value] = Map([])
  render_tmpl_nodes(nodes, Some(vars_val), vars_val, vars, buf)
  buf.to_string()
}

///|
/// Serializes an AST term into the OPA Rego AST JSON format (`{"type": ...,
/// "value": ...}`) required by `rego.parse_module`. External format: OPA Rego
/// AST JSON.
fn ast_term_to_json_value(term : @ast.Term) -> @value.Value raise BuiltinError {
  match term.kind() {
    Null =>
      @value.Value::string_object([
        ("type", @value.Value::String("null")),
        ("value", @value.Value::Null),
      ])
    Bool(b) =>
      @value.Value::string_object([
        ("type", @value.Value::String("boolean")),
        ("value", @value.Value::Bool(b)),
      ])
    Number(nl) => {
      let num_v = @value.Value::Number(@value.Decimal(nl.raw())) catch {
        @value.DecimalError::TooManyDigits(digits~) =>
          raise DecimalLimit(name="rego.parse_module", digits~)
        _ => @value.Value::String(nl.raw())
      }
      @value.Value::string_object([
        ("type", @value.Value::String("number")),
        ("value", num_v),
      ])
    }
    String(s) =>
      @value.Value::string_object([
        ("type", @value.Value::String("string")),
        ("value", @value.Value::String(s)),
      ])
    Var(id) =>
      @value.Value::string_object([
        ("type", @value.Value::String("var")),
        ("value", @value.Value::String(id.to_string())),
      ])
    Ref(r) =>
      @value.Value::string_object([
        ("type", @value.Value::String("ref")),
        ("value", ast_ref_to_value_array(r)),
      ])
    Array(items) => {
      let out : Array[@value.Value] = []
      for it in items {
        out.push(ast_term_to_json_value(it))
      }
      @value.Value::string_object([
        ("type", @value.Value::String("array")),
        ("value", @value.Value::array(out)),
      ])
    }
    Set(items) => {
      let out : Array[@value.Value] = []
      for it in items {
        out.push(ast_term_to_json_value(it))
      }
      @value.Value::string_object([
        ("type", @value.Value::String("set")),
        ("value", @value.Value::array(out)),
      ])
    }
    Object(pairs) => {
      let out : Array[@value.Value] = []
      for p in pairs {
        out.push(
          @value.Value::array([
            ast_term_to_json_value(p.0),
            ast_term_to_json_value(p.1),
          ]),
        )
      }
      @value.Value::string_object([
        ("type", @value.Value::String("object")),
        ("value", @value.Value::array(out)),
      ])
    }
    Call(callee~, args~) => {
      let out : Array[@value.Value] = [ast_term_to_json_value(callee)]
      for a in args {
        out.push(ast_term_to_json_value(a))
      }
      @value.Value::string_object([
        ("type", @value.Value::String("call")),
        ("value", @value.Value::array(out)),
      ])
    }
    _ =>
      @value.Value::string_object([
        ("type", @value.Value::String("term")),
        ("value", @value.Value::Null),
      ])
  }
}

///|
fn ast_ref_to_value_array(r : @ast.Ref) -> @value.Value raise BuiltinError {
  let out : Array[@value.Value] = [ast_term_to_json_value(r.base())]
  for seg in r.segments() {
    match seg {
      Dot(dk) =>
        out.push(
          @value.Value::string_object([
            ("type", @value.Value::String("string")),
            ("value", @value.Value::String(dk.to_string())),
          ]),
        )
      Bracket(t) => out.push(ast_term_to_json_value(t))
    }
  }
  @value.Value::array(out)
}

///|
fn ast_module_to_opa_json(m : @ast.Module) -> @value.Value raise BuiltinError {
  let pkg_path : Array[@value.Value] = [
    @value.Value::string_object([
      ("type", @value.Value::String("var")),
      ("value", @value.Value::String("data")),
    ]),
  ]
  for seg in m.package_path().segments() {
    match seg {
      Dot(dk) =>
        pkg_path.push(
          @value.Value::string_object([
            ("type", @value.Value::String("string")),
            ("value", @value.Value::String(dk.to_string())),
          ]),
        )
      Bracket(t) => pkg_path.push(ast_term_to_json_value(t))
    }
  }
  let imports_out : Array[@value.Value] = []
  for imp in m.imports() {
    let imp_fields : Array[(String, @value.Value)] = [
      (
        "path",
        @value.Value::string_object([
          ("type", @value.Value::String("ref")),
          ("value", ast_ref_to_value_array(imp.path())),
        ]),
      ),
    ]
    if imp.alias_name() is Some(a) {
      imp_fields.push(("alias", @value.Value::String(a.to_string())))
    }
    imports_out.push(@value.Value::string_object(imp_fields))
  }
  let rules_out : Array[@value.Value] = []
  for rule in m.rules() {
    let head_fields : Array[(String, @value.Value)] = []
    match rule.head() {
      Complete(ref_head~, assigned~) => {
        head_fields.push(("ref", ast_ref_to_value_array(ref_head)))
        if assigned is Some(av) {
          head_fields.push(("value", ast_term_to_json_value(av.value())))
        }
      }
      PartialSet(ref_head~, key~) => {
        head_fields.push(("ref", ast_ref_to_value_array(ref_head)))
        head_fields.push(("key", ast_term_to_json_value(key)))
      }
      PartialObject(ref_head~, key~, assigned~) => {
        head_fields.push(("ref", ast_ref_to_value_array(ref_head)))
        head_fields.push(("key", ast_term_to_json_value(key)))
        head_fields.push(("value", ast_term_to_json_value(assigned.value())))
      }
      Function(ref_head~, args~, assigned~) => {
        head_fields.push(("ref", ast_ref_to_value_array(ref_head)))
        let arg_vals : Array[@value.Value] = []
        for a in args {
          arg_vals.push(ast_term_to_json_value(a))
        }
        head_fields.push(("args", @value.Value::array(arg_vals)))
        if assigned is Some(av) {
          head_fields.push(("value", ast_term_to_json_value(av.value())))
        }
      }
      Default(ref_head~, args~, assigned~) => {
        head_fields.push(("ref", ast_ref_to_value_array(ref_head)))
        if !args.is_empty() {
          let arg_vals : Array[@value.Value] = []
          for a in args {
            arg_vals.push(ast_term_to_json_value(a))
          }
          head_fields.push(("args", @value.Value::array(arg_vals)))
        }
        head_fields.push(("value", ast_term_to_json_value(assigned.value())))
      }
    }
    let rule_fields : Array[(String, @value.Value)] = [
      ("head", @value.Value::string_object(head_fields)),
    ]
    if rule.head() is Default(..) {
      rule_fields.push(("default", @value.Value::Bool(true)))
    }
    rules_out.push(@value.Value::string_object(rule_fields))
  }
  let top_fields : Array[(String, @value.Value)] = [
    (
      "package",
      @value.Value::string_object([("path", @value.Value::array(pkg_path))]),
    ),
  ]
  if !imports_out.is_empty() {
    top_fields.push(("imports", @value.Value::array(imports_out)))
  }
  if !rules_out.is_empty() {
    top_fields.push(("rules", @value.Value::array(rules_out)))
  }
  @value.Value::string_object(top_fields)
}

///|
fn register_rand_uuid_template_ast_builtins(
  list : Array[(String, BuiltinEntry)],
) -> Unit {
  add_fn(list, "rand.intn", 2, fn(args, ctx) {
    guard args[0] is String(key) else {
      return Err(
        EvalFailure(name="rand.intn", message="operand 1 must be string"),
      )
    }
    guard args[1] is Number(n_dec) && n_dec.to_int64() is Some(n_raw) else {
      return Err(
        EvalFailure(name="rand.intn", message="operand 2 must be integer"),
      )
    }
    if n_raw == 0L {
      return Ok(Some(@value.Value::int(0)))
    }
    let bound = if n_raw < 0L {
      (-n_raw).reinterpret_as_uint64()
    } else {
      n_raw.reinterpret_as_uint64()
    }
    let h = keyed_hash64(ctx.random_seed().to_u64(), "rand.intn:\{n_raw}", key)
    let result = (h % bound).reinterpret_as_int64()
    Ok(Some(@value.Value::Number(@value.Decimal::from_int64(result))))
  })

  add_fn(list, "uuid.rfc4122", 1, fn(args, ctx) {
    guard args[0] is String(key) else {
      return Err(
        EvalFailure(name="uuid.rfc4122", message="operand 1 must be string"),
      )
    }
    Ok(
      Some(
        @value.Value::String(
          derive_deterministic_uuid_v4(ctx.random_seed(), key),
        ),
      ),
    )
  })

  add_fn(list, "uuid.parse", 1, fn(args, _) {
    guard args[0] is String(raw) else {
      return Err(
        EvalFailure(name="uuid.parse", message="operand 1 must be string"),
      )
    }
    guard parse_uuid_bytes(raw) is Some(bytes) else {
      return Err(EvalFailure(name="uuid.parse", message="invalid UUID length"))
    }
    Ok(Some(uuid_bytes_to_opa_object(bytes)))
  })

  add_fn(list, "strings.render_template", 2, fn(args, _) {
    guard args[0] is String(tmpl) else {
      return Err(
        EvalFailure(
          name="strings.render_template",
          message="operand 1 must be string",
        ),
      )
    }
    let rendered = render_go_template(tmpl, args[1]) catch {
      err => return Err(err)
    }
    Ok(Some(@value.Value::String(rendered)))
  })

  add_fn(list, "rego.parse_module", 2, fn(args, _) {
    guard args[0] is String(_filename) else {
      return Err(
        EvalFailure(
          name="rego.parse_module",
          message="operand 1 must be string",
        ),
      )
    }
    guard args[1] is String(source) else {
      return Err(
        EvalFailure(
          name="rego.parse_module",
          message="operand 2 must be string",
        ),
      )
    }
    let cst = @syntax.parse_module_cst(source)
    let lowered = @ast.lower_module(cst) catch {
      err =>
        return Err(
          EvalFailure(
            name="rego.parse_module",
            message="rego_parse_error: \{err}",
          ),
        )
    }
    let opa_json = ast_module_to_opa_json(lowered) catch {
      err => return Err(err)
    }
    Ok(Some(opa_json))
  })
}
