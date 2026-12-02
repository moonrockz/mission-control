///|
/// Decodes UTF-8 bytes into a MoonBit `String`, replacing any invalid byte
/// sequence with U+FFFD (matching Go's `string([]byte)` semantics used by OPA).
fn utf8_bytes_to_string(bytes : Array[Int32]) -> String {
  let buf = StringBuilder()
  let n = bytes.length()
  let mut i = 0
  while i < n {
    let b0 = bytes[i] & 0xFF
    if b0 < 0x80 {
      buf.write_char(Int32::unsafe_to_char(b0))
      i += 1
    } else if b0 >= 0xC2 && b0 <= 0xDF {
      if i + 1 < n {
        let b1 = bytes[i + 1] & 0xFF
        if (b1 & 0xC0) == 0x80 {
          let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
          buf.write_char(Int32::unsafe_to_char(cp))
          i += 2
          continue
        }
      }
      buf.write_char('\u{FFFD}')
      i += 1
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      if i + 2 < n {
        let b1 = bytes[i + 1] & 0xFF
        let b2 = bytes[i + 2] & 0xFF
        let ok1 = if b0 == 0xE0 {
          b1 >= 0xA0 && b1 <= 0xBF
        } else if b0 == 0xED {
          b1 >= 0x80 && b1 <= 0x9F
        } else {
          b1 >= 0x80 && b1 <= 0xBF
        }
        if ok1 && (b2 & 0xC0) == 0x80 {
          let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
          buf.write_char(Int32::unsafe_to_char(cp))
          i += 3
          continue
        }
      }
      buf.write_char('\u{FFFD}')
      i += 1
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      if i + 3 < n {
        let b1 = bytes[i + 1] & 0xFF
        let b2 = bytes[i + 2] & 0xFF
        let b3 = bytes[i + 3] & 0xFF
        let ok1 = if b0 == 0xF0 {
          b1 >= 0x90 && b1 <= 0xBF
        } else if b0 == 0xF4 {
          b1 >= 0x80 && b1 <= 0x8F
        } else {
          b1 >= 0x80 && b1 <= 0xBF
        }
        if ok1 && (b2 & 0xC0) == 0x80 && (b3 & 0xC0) == 0x80 {
          let cp = ((b0 & 0x07) << 18) |
            ((b1 & 0x3F) << 12) |
            ((b2 & 0x3F) << 6) |
            (b3 & 0x3F)
          buf.write_char(Int32::unsafe_to_char(cp))
          i += 4
          continue
        }
      }
      buf.write_char('\u{FFFD}')
      i += 1
    } else {
      buf.write_char('\u{FFFD}')
      i += 1
    }
  }
  buf.to_string()
}

///|
let b64_std_chars : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

///|
let b64_url_chars : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

///|
fn base64_encode_bytes(
  bytes : Array[Int32],
  alphabet : String,
  padded : Bool,
) -> String {
  let buf = StringBuilder()
  let n = bytes.length()
  let mut i = 0
  while i < n {
    let b0 = bytes[i] & 0xFF
    let rem = n - i
    if rem >= 3 {
      let b1 = bytes[i + 1] & 0xFF
      let b2 = bytes[i + 2] & 0xFF
      let triple = (b0 << 16) | (b1 << 8) | b2
      buf.write_char(
        Int32::unsafe_to_char(
          alphabet.code_unit_at((triple >> 18) & 0x3F).to_int(),
        ),
      )
      buf.write_char(
        Int32::unsafe_to_char(
          alphabet.code_unit_at((triple >> 12) & 0x3F).to_int(),
        ),
      )
      buf.write_char(
        Int32::unsafe_to_char(
          alphabet.code_unit_at((triple >> 6) & 0x3F).to_int(),
        ),
      )
      buf.write_char(
        Int32::unsafe_to_char(alphabet.code_unit_at(triple & 0x3F).to_int()),
      )
      i += 3
    } else if rem == 2 {
      let b1 = bytes[i + 1] & 0xFF
      let triple = (b0 << 16) | (b1 << 8)
      buf.write_char(
        Int32::unsafe_to_char(
          alphabet.code_unit_at((triple >> 18) & 0x3F).to_int(),
        ),
      )
      buf.write_char(
        Int32::unsafe_to_char(
          alphabet.code_unit_at((triple >> 12) & 0x3F).to_int(),
        ),
      )
      buf.write_char(
        Int32::unsafe_to_char(
          alphabet.code_unit_at((triple >> 6) & 0x3F).to_int(),
        ),
      )
      if padded {
        buf.write_char('=')
      }
      i += 2
    } else {
      let triple = b0 << 16
      buf.write_char(
        Int32::unsafe_to_char(
          alphabet.code_unit_at((triple >> 18) & 0x3F).to_int(),
        ),
      )
      buf.write_char(
        Int32::unsafe_to_char(
          alphabet.code_unit_at((triple >> 12) & 0x3F).to_int(),
        ),
      )
      if padded {
        buf.write_char('=')
        buf.write_char('=')
      }
      i += 1
    }
  }
  buf.to_string()
}

///|
fn b64_digit(c : Int32, url : Bool) -> Int32 {
  if c >= 0x41 && c <= 0x5A {
    c - 0x41
  } else if c >= 0x61 && c <= 0x7A {
    c - 0x61 + 26
  } else if c >= 0x30 && c <= 0x39 {
    c - 0x30 + 52
  } else if !url && c == 0x2B {
    62
  } else if !url && c == 0x2F {
    63
  } else if url && c == 0x2D {
    62
  } else if url && c == 0x5F {
    63
  } else {
    -1
  }
}

///|
fn base64_decode_bytes(
  s : String,
  url : Bool,
  allow_unpadded : Bool,
) -> Array[Int32]? {
  // Strip CR and LF just like Go's encoding/base64.
  let clean : Array[Int32] = []
  for ch in s {
    let cp = ch.to_int()
    if cp == 0x0A || cp == 0x0D {
      continue
    }
    if cp > 0x7F {
      return None
    }
    clean.push(cp)
  }
  let n = clean.length()
  if n == 0 {
    return Some([])
  }
  if !allow_unpadded && n % 4 != 0 {
    return None
  }
  if allow_unpadded && n % 4 == 1 {
    return None
  }
  let out : Array[Int32] = []
  let mut i = 0
  while i < n {
    let rem = n - i
    if rem >= 4 {
      let c0 = clean[i]
      let c1 = clean[i + 1]
      let c2 = clean[i + 2]
      let c3 = clean[i + 3]
      let d0 = b64_digit(c0, url)
      let d1 = b64_digit(c1, url)
      if d0 < 0 || d1 < 0 {
        return None
      }
      if c2 == 0x3D {
        // Must be last quartet and followed by '='.
        if c3 != 0x3D || i + 4 != n {
          return None
        }
        out.push((d0 << 2) | (d1 >> 4))
      } else if c3 == 0x3D {
        if i + 4 != n {
          return None
        }
        let d2 = b64_digit(c2, url)
        if d2 < 0 {
          return None
        }
        out.push((d0 << 2) | (d1 >> 4))
        out.push(((d1 & 0x0F) << 4) | (d2 >> 2))
      } else {
        let d2 = b64_digit(c2, url)
        let d3 = b64_digit(c3, url)
        if d2 < 0 || d3 < 0 {
          return None
        }
        out.push((d0 << 2) | (d1 >> 4))
        out.push(((d1 & 0x0F) << 4) | (d2 >> 2))
        out.push(((d2 & 0x03) << 6) | d3)
      }
      i += 4
    } else if rem == 2 {
      let d0 = b64_digit(clean[i], url)
      let d1 = b64_digit(clean[i + 1], url)
      if d0 < 0 || d1 < 0 {
        return None
      }
      out.push((d0 << 2) | (d1 >> 4))
      i += 2
    } else if rem == 3 {
      let d0 = b64_digit(clean[i], url)
      let d1 = b64_digit(clean[i + 1], url)
      let d2 = b64_digit(clean[i + 2], url)
      if d0 < 0 || d1 < 0 || d2 < 0 {
        return None
      }
      out.push((d0 << 2) | (d1 >> 4))
      out.push(((d1 & 0x0F) << 4) | (d2 >> 2))
      i += 3
    } else {
      return None
    }
  }
  Some(out)
}

///|
fn hex_nibble(c : Int32) -> Int32 {
  if c >= 0x30 && c <= 0x39 {
    c - 0x30
  } else if c >= 0x61 && c <= 0x66 {
    c - 0x61 + 10
  } else if c >= 0x41 && c <= 0x46 {
    c - 0x41 + 10
  } else {
    -1
  }
}

///|
let hex_lower_chars : String = "0123456789abcdef"

///|
let hex_upper_chars : String = "0123456789ABCDEF"

///|
fn hex_encode_str(s : String) -> String {
  let bytes = string_to_utf8_bytes(s)
  let buf = StringBuilder()
  for b in bytes {
    buf.write_char(
      Int32::unsafe_to_char(
        hex_lower_chars.code_unit_at((b >> 4) & 0x0F).to_int(),
      ),
    )
    buf.write_char(
      Int32::unsafe_to_char(hex_lower_chars.code_unit_at(b & 0x0F).to_int()),
    )
  }
  buf.to_string()
}

///|
fn hex_decode_str(s : String) -> Result[String, String] {
  let bytes = string_to_utf8_bytes(s)
  let n = bytes.length()
  let out : Array[Int32] = []
  let mut i = 0
  while i + 1 < n {
    let hi = hex_nibble(bytes[i])
    if hi < 0 {
      return Err("invalid byte: \{bytes[i]}")
    }
    let lo = hex_nibble(bytes[i + 1])
    if lo < 0 {
      return Err("invalid byte: \{bytes[i + 1]}")
    }
    out.push((hi << 4) | lo)
    i += 2
  }
  if n % 2 != 0 {
    let bad = hex_nibble(bytes[n - 1])
    if bad < 0 {
      return Err("invalid byte: \{bytes[n - 1]}")
    }
    return Err("encoding/hex: odd length hex string")
  }
  Ok(utf8_bytes_to_string(out))
}

///|
fn is_unreserved_byte(b : Int32) -> Bool {
  (b >= 0x41 && b <= 0x5A) ||
  (b >= 0x61 && b <= 0x7A) ||
  (b >= 0x30 && b <= 0x39) ||
  b == 0x2D ||
  b == 0x5F ||
  b == 0x2E ||
  b == 0x7E
}

///|
fn write_pct_byte(buf : StringBuilder, b : Int32) -> Unit {
  buf.write_char('%')
  buf.write_char(
    Int32::unsafe_to_char(
      hex_upper_chars.code_unit_at((b >> 4) & 0x0F).to_int(),
    ),
  )
  buf.write_char(
    Int32::unsafe_to_char(hex_upper_chars.code_unit_at(b & 0x0F).to_int()),
  )
}

///|
fn url_query_escape(s : String) -> String {
  let bytes = string_to_utf8_bytes(s)
  let buf = StringBuilder()
  for b in bytes {
    if is_unreserved_byte(b) {
      buf.write_char(Int32::unsafe_to_char(b))
    } else if b == 0x20 {
      buf.write_char('+')
    } else {
      write_pct_byte(buf, b)
    }
  }
  buf.to_string()
}

///|
fn url_unescape_bytes(
  bytes : Array[Int32],
  plus_as_space : Bool,
) -> Result[Array[Int32], String] {
  let out : Array[Int32] = []
  let n = bytes.length()
  let mut i = 0
  while i < n {
    let b = bytes[i]
    if b == 0x25 {
      if i + 2 >= n {
        return Err("invalid URL escape")
      }
      let hi = hex_nibble(bytes[i + 1])
      let lo = hex_nibble(bytes[i + 2])
      if hi < 0 || lo < 0 {
        return Err("invalid URL escape")
      }
      out.push((hi << 4) | lo)
      i += 3
    } else if plus_as_space && b == 0x2B {
      out.push(0x20)
      i += 1
    } else {
      out.push(b)
      i += 1
    }
  }
  Ok(out)
}

///|
fn url_query_unescape(s : String) -> Result[String, String] {
  match url_unescape_bytes(string_to_utf8_bytes(s), true) {
    Ok(bytes) => Ok(utf8_bytes_to_string(bytes))
    Err(msg) => Err(msg)
  }
}

///|
/// Go `net/url` default path escaping (`shouldEscape(c, encodePath)`).
fn go_should_escape_path(b : Int32) -> Bool {
  if is_unreserved_byte(b) {
    return false
  }
  match b {
    0x24 | 0x26 | 0x2B | 0x2C | 0x2F | 0x3A | 0x3B | 0x3D | 0x40 => false
    _ => true
  }
}

///|
fn go_escape_path(s : String) -> String {
  let bytes = string_to_utf8_bytes(s)
  let buf = StringBuilder()
  for b in bytes {
    if go_should_escape_path(b) {
      write_pct_byte(buf, b)
    } else {
      buf.write_char(Int32::unsafe_to_char(b))
    }
  }
  buf.to_string()
}

///|
fn is_valid_uri_userinfo(userinfo : String) -> Bool {
  let bytes = string_to_utf8_bytes(userinfo)
  let n = bytes.length()
  let mut i = 0
  while i < n {
    let b = bytes[i]
    if b == 0x25 {
      if i + 2 >= n ||
        hex_nibble(bytes[i + 1]) < 0 ||
        hex_nibble(bytes[i + 2]) < 0 {
        return false
      }
      i += 3
      continue
    }
    let ok = is_unreserved_byte(b) ||
      b == 0x21 || // !
      b == 0x24 || // $
      b == 0x26 || // &
      b == 0x27 || // '
      b == 0x28 || // (
      b == 0x29 || // )
      b == 0x2A || // *
      b == 0x2B || // +
      b == 0x2C || // ,
      b == 0x3B || // ;
      b == 0x3D || // =
      b == 0x3A // :
    if !ok {
      return false
    }
    i += 1
  }
  true
}

///|
fn is_valid_uri_port(port : String) -> Bool {
  for ch in port {
    let cp = ch.to_int()
    if cp < 0x30 || cp > 0x39 {
      return false
    }
  }
  true
}

///|
fn parse_uri_host(raw_host : String) -> Result[(String, String), String] {
  // Returns (hostname_without_brackets, port) matching Go's u.Hostname() and u.Port().
  let bytes = string_to_utf8_bytes(raw_host)
  let n = bytes.length()
  if n == 0 {
    return Ok(("", ""))
  }
  if bytes[0] == 0x5B {
    // IP-literal: must contain matching ']'
    let mut close_idx = -1
    for i in 1..<n {
      if bytes[i] == 0x5D {
        close_idx = i
        break
      }
    }
    if close_idx < 0 {
      return Err("missing ']' in host")
    }
    // Validate zone escape if present (%25 followed by valid non-ASCII/zone).
    let inner : Array[Int32] = []
    let mut i = 1
    while i < close_idx {
      let b = bytes[i]
      if b == 0x25 {
        if i + 2 >= close_idx {
          return Err("invalid URL escape in host")
        }
        let hi = hex_nibble(bytes[i + 1])
        let lo = hex_nibble(bytes[i + 2])
        if hi < 0 || lo < 0 {
          return Err("invalid URL escape in host")
        }
        let val = (hi << 4) | lo
        if val < 0x80 && val != 0x25 {
          return Err("invalid URL escape in host")
        }
        inner.push(val)
        i += 3
      } else {
        inner.push(b)
        i += 1
      }
    }
    let hostname = utf8_bytes_to_string(inner)
    if close_idx + 1 == n {
      return Ok((hostname, ""))
    }
    if bytes[close_idx + 1] != 0x3A {
      return Err("invalid port after host")
    }
    let port_bytes : Array[Int32] = []
    for j in (close_idx + 2)..<n {
      port_bytes.push(bytes[j])
    }
    let port = utf8_bytes_to_string(port_bytes)
    if !is_valid_uri_port(port) {
      return Err("invalid port \":\{port}\" after host")
    }
    return Ok((hostname, port))
  }
  // Regular host[:port]: find last ':'
  let mut colon_idx = -1
  for i in 0..<n {
    if bytes[i] == 0x3A {
      colon_idx = i
    }
  }
  let host_end = if colon_idx >= 0 { colon_idx } else { n }
  let port = if colon_idx >= 0 {
    let pb : Array[Int32] = []
    for j in (colon_idx + 1)..<n {
      pb.push(bytes[j])
    }
    let p = utf8_bytes_to_string(pb)
    if !is_valid_uri_port(p) {
      return Err("invalid port \":\{p}\" after host")
    }
    p
  } else {
    ""
  }
  // Validate host percent-escapes per Go net/url: only non-ASCII bytes (>= 0x80)
  // are allowed to be percent-encoded in a reg-name host.
  let out_host : Array[Int32] = []
  let mut i = 0
  while i < host_end {
    let b = bytes[i]
    if b == 0x25 {
      if i + 2 >= host_end {
        return Err("invalid URL escape")
      }
      let hi = hex_nibble(bytes[i + 1])
      let lo = hex_nibble(bytes[i + 2])
      if hi < 0 || lo < 0 {
        return Err("invalid URL escape")
      }
      let val = (hi << 4) | lo
      if val < 0x80 {
        return Err("invalid URL escape")
      }
      out_host.push(val)
      i += 3
    } else if b == 0x20 ||
      b == 0x3C ||
      b == 0x3E ||
      b == 0x22 ||
      b == 0x7B ||
      b == 0x7D ||
      b == 0x7C ||
      b == 0x5C ||
      b == 0x5E ||
      b == 0x60 {
      return Err("invalid character in host name")
    } else {
      out_host.push(b)
      i += 1
    }
  }
  Ok((utf8_bytes_to_string(out_host), port))
}

///|
fn parse_go_uri(raw : String) -> Result[@value.Value, String] {
  // Reject ASCII control characters.
  for ch in raw {
    let cp = ch.to_int()
    if cp < 0x20 || cp == 0x7F {
      return Err("net/url: invalid control character in URL")
    }
  }
  if raw.is_empty() {
    return Ok(@value.Value::string_object([]))
  }
  let mut rest = raw
  // Split fragment (#...)
  let mut fragment = ""
  match rest.find("#") {
    Some(idx) => {
      fragment = rest.unsafe_substring(start=idx + 1, end=rest.length())
      rest = rest.unsafe_substring(start=0, end=idx)
    }
    None => ()
  }
  // Parse optional scheme before ':'
  let mut scheme = ""
  let mut scheme_colon = -1
  for i in 0..<rest.length() {
    let c = rest.code_unit_at(i).to_int()
    if (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) {
      continue
    } else if i > 0 &&
      ((c >= 0x30 && c <= 0x39) || c == 0x2B || c == 0x2D || c == 0x2E) {
      continue
    } else if c == 0x3A {
      if i == 0 {
        return Err("missing protocol scheme")
      }
      scheme_colon = i
      break
    } else {
      break
    }
  }
  if scheme_colon >= 0 {
    scheme = rest.unsafe_substring(start=0, end=scheme_colon).to_lower()
    rest = rest.unsafe_substring(start=scheme_colon + 1, end=rest.length())
  }
  // Split query (?...)
  let mut raw_query = ""
  match rest.find("?") {
    Some(idx) => {
      raw_query = rest.unsafe_substring(start=idx + 1, end=rest.length())
      rest = rest.unsafe_substring(start=0, end=idx)
    }
    None => ()
  }
  let mut hostname = ""
  let mut port = ""
  let mut path = ""
  let mut raw_path = ""
  if !scheme.is_empty() && !rest.has_prefix("/") {
    // Opaque URI such as `mailto:user@example.com`: OPA emits only scheme/query/fragment.
    ()
  } else {
    if rest.has_prefix("//") {
      let after = rest.unsafe_substring(start=2, end=rest.length())
      let authority : String = match after.find("/") {
        Some(idx) => {
          rest = after.unsafe_substring(start=idx, end=after.length())
          after.unsafe_substring(start=0, end=idx)
        }
        None => {
          rest = ""
          after
        }
      }
      // Split optional userinfo@host
      let host_part : String = match authority.rev_find("@") {
        Some(at_idx) => {
          let userinfo = authority.unsafe_substring(start=0, end=at_idx)
          if !is_valid_uri_userinfo(userinfo) {
            return Err("net/url: invalid userinfo")
          }
          authority.unsafe_substring(start=at_idx + 1, end=authority.length())
        }
        None => authority
      }
      match parse_uri_host(host_part) {
        Ok((h, p)) => {
          hostname = h
          port = p
        }
        Err(e) => return Err(e)
      }
    }
    if !rest.is_empty() {
      match url_unescape_bytes(string_to_utf8_bytes(rest), false) {
        Ok(dec_bytes) => {
          path = utf8_bytes_to_string(dec_bytes)
          let default_escaped = go_escape_path(path)
          raw_path = if default_escaped == rest { path } else { rest }
        }
        Err(e) => return Err(e)
      }
    }
  }
  // Decode fragment if valid percent-encoding; Go url.Parse decodes fragment.
  if !fragment.is_empty() {
    match url_unescape_bytes(string_to_utf8_bytes(fragment), false) {
      Ok(fb) => fragment = utf8_bytes_to_string(fb)
      Err(e) => return Err(e)
    }
  }
  let fields : Array[(String, @value.Value)] = []
  if !scheme.is_empty() {
    fields.push(("scheme", @value.Value::String(scheme)))
  }
  if !hostname.is_empty() {
    fields.push(("hostname", @value.Value::String(hostname)))
  }
  if !port.is_empty() {
    fields.push(("port", @value.Value::String(port)))
  }
  if !path.is_empty() {
    fields.push(("path", @value.Value::String(path)))
  }
  if !raw_path.is_empty() {
    fields.push(("raw_path", @value.Value::String(raw_path)))
  }
  if !raw_query.is_empty() {
    fields.push(("raw_query", @value.Value::String(raw_query)))
  }
  if !fragment.is_empty() {
    fields.push(("fragment", @value.Value::String(fragment)))
  }
  Ok(@value.Value::string_object(fields))
}

///|
fn register_encoding_uri_builtins(list : Array[(String, BuiltinEntry)]) -> Unit {
  add_fn(list, "base64.encode", 1, fn(args, _) {
    match args[0] {
      String(s) =>
        Ok(
          Some(
            @value.Value::String(
              base64_encode_bytes(string_to_utf8_bytes(s), b64_std_chars, true),
            ),
          ),
        )
      _ =>
        Err(
          EvalFailure(name="base64.encode", message="operand 1 must be string"),
        )
    }
  })

  add_fn(list, "base64.decode", 1, fn(args, _) {
    match args[0] {
      String(s) =>
        match base64_decode_bytes(s, false, false) {
          Some(bytes) =>
            Ok(Some(@value.Value::String(utf8_bytes_to_string(bytes))))
          None =>
            Err(
              EvalFailure(name="base64.decode", message="illegal base64 data"),
            )
        }
      _ =>
        Err(
          EvalFailure(name="base64.decode", message="operand 1 must be string"),
        )
    }
  })

  add_fn(list, "base64.is_valid", 1, fn(args, _) {
    match args[0] {
      String(s) =>
        Ok(
          Some(
            @value.Value::Bool(base64_decode_bytes(s, false, false) is Some(_)),
          ),
        )
      _ => Ok(Some(@value.Value::Bool(false)))
    }
  })

  add_fn(list, "base64url.encode", 1, fn(args, _) {
    match args[0] {
      String(s) =>
        Ok(
          Some(
            @value.Value::String(
              base64_encode_bytes(string_to_utf8_bytes(s), b64_url_chars, true),
            ),
          ),
        )
      _ =>
        Err(
          EvalFailure(
            name="base64url.encode",
            message="operand 1 must be string",
          ),
        )
    }
  })

  add_fn(list, "base64url.encode_no_pad", 1, fn(args, _) {
    match args[0] {
      String(s) =>
        Ok(
          Some(
            @value.Value::String(
              base64_encode_bytes(string_to_utf8_bytes(s), b64_url_chars, false),
            ),
          ),
        )
      _ =>
        Err(
          EvalFailure(
            name="base64url.encode_no_pad",
            message="operand 1 must be string",
          ),
        )
    }
  })

  add_fn(list, "base64url.decode", 1, fn(args, _) {
    match args[0] {
      String(s) =>
        match base64_decode_bytes(s, true, true) {
          Some(bytes) =>
            Ok(Some(@value.Value::String(utf8_bytes_to_string(bytes))))
          None =>
            Err(
              EvalFailure(
                name="base64url.decode",
                message="illegal base64url data",
              ),
            )
        }
      _ =>
        Err(
          EvalFailure(
            name="base64url.decode",
            message="operand 1 must be string",
          ),
        )
    }
  })

  add_fn(list, "hex.encode", 1, fn(args, _) {
    match args[0] {
      String(s) => Ok(Some(@value.Value::String(hex_encode_str(s))))
      _ =>
        Err(EvalFailure(name="hex.encode", message="operand 1 must be string"))
    }
  })

  add_fn(list, "hex.decode", 1, fn(args, _) {
    match args[0] {
      String(s) =>
        match hex_decode_str(s) {
          Ok(decoded) => Ok(Some(@value.Value::String(decoded)))
          Err(msg) => Err(EvalFailure(name="hex.decode", message=msg))
        }
      _ =>
        Err(EvalFailure(name="hex.decode", message="operand 1 must be string"))
    }
  })

  add_fn(list, "urlquery.encode", 1, fn(args, _) {
    match args[0] {
      String(s) => Ok(Some(@value.Value::String(url_query_escape(s))))
      _ =>
        Err(
          EvalFailure(
            name="urlquery.encode",
            message="operand 1 must be string",
          ),
        )
    }
  })

  add_fn(list, "urlquery.decode", 1, fn(args, _) {
    match args[0] {
      String(s) =>
        match url_query_unescape(s) {
          Ok(decoded) => Ok(Some(@value.Value::String(decoded)))
          Err(msg) => Err(EvalFailure(name="urlquery.decode", message=msg))
        }
      _ =>
        Err(
          EvalFailure(
            name="urlquery.decode",
            message="operand 1 must be string",
          ),
        )
    }
  })

  add_fn(list, "urlquery.encode_object", 1, fn(args, _) {
    match args[0] {
      Object(obj) => {
        let pairs : Array[(String, Array[String])] = []
        for entry in obj.entries() {
          guard entry.0 is String(k) else {
            return Err(
              EvalFailure(
                name="urlquery.encode_object",
                message="object keys must be strings",
              ),
            )
          }
          let vals : Array[String] = []
          match entry.1 {
            String(v) => vals.push(v)
            Array(items) =>
              for it in items {
                guard it is String(sv) else {
                  return Err(
                    EvalFailure(
                      name="urlquery.encode_object",
                      message="array elements must be strings",
                    ),
                  )
                }
                vals.push(sv)
              }
            Set(s) =>
              for it in s.items() {
                guard it is String(sv) else {
                  return Err(
                    EvalFailure(
                      name="urlquery.encode_object",
                      message="set elements must be strings",
                    ),
                  )
                }
                vals.push(sv)
              }
            _ =>
              return Err(
                EvalFailure(
                  name="urlquery.encode_object",
                  message="object values must be string, array of strings, or set of strings",
                ),
              )
          }
          pairs.push((k, vals))
        }
        pairs.sort_by((a, b) => a.0.lexical_compare(b.0))
        let buf = StringBuilder()
        let mut first = true
        for p in pairs {
          let ek = url_query_escape(p.0)
          for v in p.1 {
            if !first {
              buf.write_char('&')
            }
            first = false
            buf.write_string(ek)
            buf.write_char('=')
            buf.write_string(url_query_escape(v))
          }
        }
        Ok(Some(@value.Value::String(buf.to_string())))
      }
      _ =>
        Err(
          EvalFailure(
            name="urlquery.encode_object",
            message="operand 1 must be object",
          ),
        )
    }
  })

  add_fn(list, "urlquery.decode_object", 1, fn(args, _) {
    match args[0] {
      String(s) => {
        if s.is_empty() {
          return Ok(Some(@value.Value::string_object([])))
        }
        let acc : Map[String, Array[@value.Value]] = Map([])
        let keys_order : Array[String] = []
        for part_view in s.split("&") {
          let part = part_view.to_owned()
          if part.is_empty() {
            continue
          }
          let (raw_k, raw_v) = match part.find("=") {
            Some(eq) =>
              (
                part.unsafe_substring(start=0, end=eq),
                part.unsafe_substring(start=eq + 1, end=part.length()),
              )
            None => (part, "")
          }
          let k = match url_query_unescape(raw_k) {
            Ok(v) => v
            Err(msg) =>
              return Err(
                EvalFailure(name="urlquery.decode_object", message=msg),
              )
          }
          let v = match url_query_unescape(raw_v) {
            Ok(val) => val
            Err(msg) =>
              return Err(
                EvalFailure(name="urlquery.decode_object", message=msg),
              )
          }
          match acc.get(k) {
            Some(arr) => arr.push(@value.Value::String(v))
            None => {
              keys_order.push(k)
              acc.set(k, [@value.Value::String(v)])
            }
          }
        }
        let out : Array[(String, @value.Value)] = []
        for k in keys_order {
          if acc.get(k) is Some(arr) {
            out.push((k, @value.Value::array(arr)))
          }
        }
        Ok(Some(@value.Value::string_object(out)))
      }
      _ =>
        Err(
          EvalFailure(
            name="urlquery.decode_object",
            message="operand 1 must be string",
          ),
        )
    }
  })

  add_fn(list, "uri.parse", 1, fn(args, _) {
    match args[0] {
      String(s) =>
        match parse_go_uri(s) {
          Ok(v) => Ok(Some(v))
          Err(msg) => Err(EvalFailure(name="uri.parse", message=msg))
        }
      _ =>
        Err(EvalFailure(name="uri.parse", message="operand 1 must be string"))
    }
  })

  add_fn(list, "uri.is_valid", 1, fn(args, _) {
    match args[0] {
      String(s) => {
        if s.is_empty() {
          return Ok(Some(@value.Value::Bool(false)))
        }
        Ok(Some(@value.Value::Bool(parse_go_uri(s) is Ok(_))))
      }
      _ => Ok(Some(@value.Value::Bool(false)))
    }
  })
}
