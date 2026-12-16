// Pure four-target RFC 8785 JCS subset canonical JSON serializer (`ATT-1`).
//
// Guarantees bit-exact identical output across `wasm`, `wasm-gc`, `js`, and
// `native`:
// - Lexicographically sorted object keys by UTF-16 code units (RFC 8785 §3.2.3)
// - Zero insignificant whitespace
// - Exact safe integers serialized in base 10; fractional/non-finite floats refused
// - Standard RFC 8259 / RFC 8785 minimal string escaping

///|
/// Raised when canonical JSON serialization encounters a disallowed value.
#derive(Eq, Debug)
pub(all) suberror CanonicalJsonError {
  UnsupportedFloatingPointNumber(value~ : String)
}

///|
/// Human-readable description of a `CanonicalJsonError`.
pub fn CanonicalJsonError::message(self : CanonicalJsonError) -> String {
  match self {
    UnsupportedFloatingPointNumber(value~) =>
      "canonical attestation JSON forbids floating-point or non-safe-integer number '\{value}'"
  }
}

///|
/// Compares two strings by UTF-16 code units (RFC 8785 §3.2.3).
fn compare_utf16_code_units(a : String, b : String) -> Int32 {
  let len_a = a.length()
  let len_b = b.length()
  let min_len = if len_a < len_b { len_a } else { len_b }
  for i in 0..<min_len {
    let ca = a.code_unit_at(i)
    let cb = b.code_unit_at(i)
    if ca < cb {
      return -1
    }
    if ca > cb {
      return 1
    }
  }
  if len_a < len_b {
    -1
  } else if len_a > len_b {
    1
  } else {
    0
  }
}

///|
fn write_hex_nibble(buf : StringBuilder, n : Int32) -> Unit {
  let digits = "0123456789abcdef"
  buf.write_char(digits[n & 0xf].to_int().unsafe_to_char())
}

///|
fn write_canonical_string(buf : StringBuilder, text : String) -> Unit {
  buf.write_char('"')
  for c in text {
    let code = c.to_int()
    if code == 0x22 {
      buf.write_string("\\\"")
    } else if code == 0x5c {
      buf.write_string("\\\\")
    } else if code == 0x08 {
      buf.write_string("\\b")
    } else if code == 0x0c {
      buf.write_string("\\f")
    } else if code == 0x0a {
      buf.write_string("\\n")
    } else if code == 0x0d {
      buf.write_string("\\r")
    } else if code == 0x09 {
      buf.write_string("\\t")
    } else if code < 0x20 {
      buf.write_string("\\u00")
      write_hex_nibble(buf, (code >> 4) & 0xf)
      write_hex_nibble(buf, code & 0xf)
    } else {
      buf.write_char(c)
    }
  }
  buf.write_char('"')
}

///|
fn write_canonical_json(
  buf : StringBuilder,
  json : Json,
) -> Unit raise CanonicalJsonError {
  match json {
    Null => buf.write_string("null")
    True => buf.write_string("true")
    False => buf.write_string("false")
    Number(n, repr~) => {
      if n.is_nan() ||
        n.is_inf() ||
        n.floor() != n ||
        n < -9007199254740991.0 ||
        n > 9007199254740991.0 {
        let label = match repr {
          Some(r) => r
          None => n.to_string()
        }
        raise UnsupportedFloatingPointNumber(value=label)
      }
      let i = n.to_int64()
      if i == 0L {
        buf.write_char('0')
      } else {
        buf.write_string(i.to_string())
      }
    }
    String(s) => write_canonical_string(buf, s)
    Array(items) => {
      buf.write_char('[')
      for i, item in items {
        if i > 0 {
          buf.write_char(',')
        }
        write_canonical_json(buf, item)
      }
      buf.write_char(']')
    }
    Object(map) => {
      let keys : Array[String] = []
      for k, _ in map {
        keys.push(k)
      }
      keys.sort_by(compare_utf16_code_units)
      buf.write_char('{')
      for i, k in keys {
        if i > 0 {
          buf.write_char(',')
        }
        write_canonical_string(buf, k)
        buf.write_char(':')
        match map.get(k) {
          Some(v) => write_canonical_json(buf, v)
          None => buf.write_string("null")
        }
      }
      buf.write_char('}')
    }
  }
}

///|
/// Serializes a JSON value using the RFC 8785 JCS subset (`ATT-1`).
pub fn canonical_json_stringify(json : Json) -> String raise CanonicalJsonError {
  let buf = StringBuilder()
  write_canonical_json(buf, json)
  buf.to_string()
}

///|
pub extend CanonicalJsonError with Eq::{equal, not_equal}

///|
pub extend CanonicalJsonError with @debug.Debug::{to_repr}
