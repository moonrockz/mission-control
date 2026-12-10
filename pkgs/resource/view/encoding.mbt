// Percent encoding and decoding helpers for mechanical view IRIs.

///|
fn is_unreserved_byte(code : Int32) -> Bool {
  (code >= 'a'.to_int() && code <= 'z'.to_int()) ||
  (code >= 'A'.to_int() && code <= 'Z'.to_int()) ||
  (code >= '0'.to_int() && code <= '9'.to_int()) ||
  code == '-'.to_int() ||
  code == '.'.to_int() ||
  code == '_'.to_int() ||
  code == '~'.to_int()
}

///|
fn is_pchar_byte(code : Int32) -> Bool {
  is_unreserved_byte(code) ||
  code == '!'.to_int() ||
  code == '$'.to_int() ||
  code == '&'.to_int() ||
  code == '\''.to_int() ||
  code == '('.to_int() ||
  code == ')'.to_int() ||
  code == '*'.to_int() ||
  code == '+'.to_int() ||
  code == ','.to_int() ||
  code == ';'.to_int() ||
  code == '='.to_int() ||
  code == ':'.to_int() ||
  code == '@'.to_int()
}

///|
let hex_digits : FixedArray[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'A', 'B', 'C', 'D', 'E', 'F',
]

///|
/// The UTF-8 bytes of a text. A surrogate that is not in a pair has the bytes
/// of U+FFFD, which is what the encoder of the js target writes. The encoder
/// of each other target stops the program for such a text, and the title of
/// a part and the value of a fact can have one.
fn utf8_bytes(text : String) -> Bytes {
  let buf = StringBuilder()
  for ch in text {
    let code = ch.to_int()
    if code >= 0xD800 && code <= 0xDFFF {
      buf.write_char('\u{FFFD}')
    } else {
      buf.write_char(ch)
    }
  }
  @utf8.encode(buf.to_string())
}

///|
/// Encodes a single URN component (fact key, type name, or bundle label) using
/// RFC 3986 unreserved characters only, percent-encoding all other UTF-8 bytes
/// (including spaces and `/`).
fn percent_encode_component(text : String) -> String {
  let out = StringBuilder()
  for byte in utf8_bytes(text) {
    let code = byte.to_int()
    if code < 0x80 && is_unreserved_byte(code) {
      out.write_char(code.unsafe_to_char())
    } else {
      out.write_char('%')
      out.write_char(hex_digits[code / 16])
      out.write_char(hex_digits[code % 16])
    }
  }
  out.to_string()
}

///|
/// Encodes one workspace path segment for an unbound subject IRI, matching
/// the RFC 3986 `pchar` segment rule used for workspace file IRIs.
fn percent_encode_segment(segment : String) -> String {
  let out = StringBuilder()
  for byte in utf8_bytes(segment) {
    let code = byte.to_int()
    if code < 0x80 && is_pchar_byte(code) {
      out.write_char(code.unsafe_to_char())
    } else {
      out.write_char('%')
      out.write_char(hex_digits[code / 16])
      out.write_char(hex_digits[code % 16])
    }
  }
  out.to_string()
}

///|
fn hex_value(unit : UInt16) -> Int32? {
  if unit >= '0' && unit <= '9' {
    Some(unit.to_int() - '0'.to_int())
  } else if unit >= 'A' && unit <= 'F' {
    Some(unit.to_int() - 'A'.to_int() + 10)
  } else if unit >= 'a' && unit <= 'f' {
    Some(unit.to_int() - 'a'.to_int() + 10)
  } else {
    None
  }
}

///|
/// Decodes a percent-encoded UTF-8 string produced by `percent_encode_component`.
fn percent_decode(text : String) -> String? {
  let bytes : Array[Byte] = []
  let len = text.length()
  let mut i = 0
  while i < len {
    let u = text.code_unit_at(i)
    if u == '%' {
      if i + 2 >= len {
        return None
      }
      guard hex_value(text.code_unit_at(i + 1)) is Some(hi) &&
        hex_value(text.code_unit_at(i + 2)) is Some(lo) else {
        return None
      }
      bytes.push((hi * 16 + lo).to_byte())
      i += 3
    } else if u < 128 {
      bytes.push(u.to_int().to_byte())
      i += 1
    } else {
      return None
    }
  }
  Some(@utf8.decode(Bytes::from_array(bytes[:])) catch { _ => return None })
}

///|
fn ascii_lower(text : String) -> String {
  let out = StringBuilder()
  for ch in text {
    if ch >= 'A' && ch <= 'Z' {
      out.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      out.write_char(ch)
    }
  }
  out.to_string()
}

///|
fn make_iri(text : String) -> @rdf.Iri {
  @rdf.Iri(text) catch {
    _ => abort("mechanical view IRI must be valid: \{text}")
  }
}
