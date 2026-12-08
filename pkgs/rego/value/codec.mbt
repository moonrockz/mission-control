///|
/// Converts a MoonBit `Json` value into an immutable Rego `Value`, preserving
/// exact arbitrary-precision decimals when `Json::Number` retains its `repr`.
pub fn Value::from_json(json : Json) -> Value raise ValueError {
  match json {
    Null => Null
    True => Bool(true)
    False => Bool(false)
    Number(n, repr~) => {
      let d = match repr {
        Some(raw) => Decimal(raw) catch { err => raise InvalidNumber(err) }
        None =>
          Decimal::from_double(n) catch {
            err => raise InvalidNumber(err)
          }
      }
      Number(d)
    }
    String(s) => String(s)
    Array(items) => {
      let out : Array[Value] = []
      for item in items {
        out.push(Value::from_json(item))
      }
      Array(ReadOnlyArray::from_array(out))
    }
    Object(fields) => {
      let pairs : Array[(Value, Value)] = []
      for k, v in fields {
        pairs.push((String(k), Value::from_json(v)))
      }
      Object(RegoObject::of(pairs))
    }
  }
}

///|
fn parse_hex4(s : String, start : Int32) -> Int32? {
  if start + 4 > s.length() {
    return None
  }
  let mut v = 0
  for i in 0..<4 {
    let c = s.code_unit_at(start + i).to_int()
    let d = if c >= 0x30 && c <= 0x39 {
      c - 0x30
    } else if c >= 0x41 && c <= 0x46 {
      c - 0x41 + 10
    } else if c >= 0x61 && c <= 0x66 {
      c - 0x61 + 10
    } else {
      return None
    }
    v = (v << 4) | d
  }
  Some(v)
}

///|
/// Replaces unpaired UTF-16 surrogate `\uXXXX` escapes inside JSON string
/// literals with `\uFFFD`, matching Go `encoding/json` and OPA `v1.23.0`.
fn sanitize_json_lone_surrogates(text : String) -> String {
  if !text.contains("\\u") {
    return text
  }
  let buf = StringBuilder()
  let n = text.length()
  let mut i = 0
  let mut in_str = false
  while i < n {
    let c = text.code_unit_at(i).to_int()
    if !in_str {
      if c == 0x22 {
        in_str = true
      }
      i += write_char_at(buf, text, i)
      continue
    }
    if c == 0x22 {
      in_str = false
      buf.write_char('"')
      i += 1
      continue
    }
    if c == 0x5C && i + 1 < n {
      let nxt = text.code_unit_at(i + 1).to_int()
      if nxt == 0x75 && parse_hex4(text, i + 2) is Some(u1) {
        if u1 >= 0xD800 && u1 <= 0xDBFF {
          // High surrogate: keep pair iff followed by low surrogate `\uDC00..\uDFFF`.
          if i + 12 <= n &&
            text.code_unit_at(i + 6).to_int() == 0x5C &&
            text.code_unit_at(i + 7).to_int() == 0x75 &&
            parse_hex4(text, i + 8) is Some(u2) &&
            u2 >= 0xDC00 &&
            u2 <= 0xDFFF {
            buf.write_string(text[i:i + 12].to_owned())
            i += 12
          } else {
            buf.write_string("\\uFFFD")
            i += 6
          }
          continue
        } else if u1 >= 0xDC00 && u1 <= 0xDFFF {
          // Unpaired low surrogate.
          buf.write_string("\\uFFFD")
          i += 6
          continue
        }
      }
      buf.write_string(text[i:i + 2].to_owned())
      i += 2
      continue
    }
    i += write_char_at(buf, text, i)
  }
  buf.to_string()
}

///|
/// Parses a JSON string into an immutable Rego `Value`.
pub fn Value::from_json_string(text : String) -> Value raise ValueError {
  let clean = sanitize_json_lone_surrogates(text)
  let parsed = @json.parse(clean[:], preserve_number_repr=true) catch {
    err => raise InvalidJson(message="\{err}")
  }
  Value::from_json(parsed)
}

///|
fn Value::write_json(self : Value, buf : StringBuilder) -> Unit {
  match self {
    Null => buf.write_string("null")
    Bool(true) => buf.write_string("true")
    Bool(false) => buf.write_string("false")
    Number(d) => buf.write_string(d.to_string())
    String(s) => write_json_escaped(buf, s)
    Array(items) => {
      buf.write_char('[')
      for i in 0..<items.length() {
        if i > 0 {
          buf.write_char(',')
        }
        items[i].write_json(buf)
      }
      buf.write_char(']')
    }
    Set(set) => {
      // OPA marshals sets to JSON as sorted arrays.
      let items = set.items()
      buf.write_char('[')
      for i in 0..<items.length() {
        if i > 0 {
          buf.write_char(',')
        }
        items[i].write_json(buf)
      }
      buf.write_char(']')
    }
    Object(obj) => {
      let entries = obj.entries()
      buf.write_char('{')
      for i in 0..<entries.length() {
        if i > 0 {
          buf.write_char(',')
        }
        match entries[i].0 {
          String(s) => write_json_escaped(buf, s)
          other => write_json_escaped(buf, other.format_rego())
        }
        buf.write_char(':')
        entries[i].1.write_json(buf)
      }
      buf.write_char('}')
    }
  }
}

///|
/// Serializes a Rego `Value` to compact JSON matching OPA `json.marshal`.
pub fn Value::to_json_string(self : Value) -> String {
  let buf = StringBuilder()
  self.write_json(buf)
  buf.to_string()
}

///|
/// Converts a `@yaml.Yaml` value into an immutable Rego `Value`, preserving
/// exact decimal representation on `Real(_, repr~)` when available.
pub fn Value::from_yaml(yaml : @yaml.Yaml) -> Value raise ValueError {
  match yaml {
    Null | BadValue => Null
    Boolean(b) => Bool(b)
    Integer(i) => Number(Decimal::from_int64(i))
    Real(f, repr~) => {
      let d = if !repr.is_empty() {
        Decimal(repr) catch {
          DecimalError::TooManyDigits(..) as err => raise InvalidNumber(err)
          _ => Decimal::from_double(f) catch { err => raise InvalidNumber(err) }
        }
      } else {
        Decimal::from_double(f) catch {
          err => raise InvalidNumber(err)
        }
      }
      Number(d)
    }
    String(s) => String(s)
    Array(items) => {
      let out : Array[Value] = []
      for item in items {
        out.push(Value::from_yaml(item))
      }
      Array(ReadOnlyArray::from_array(out))
    }
    Map(fields) => {
      let pairs : Array[(Value, Value)] = []
      for k, v in fields {
        pairs.push((String(k), Value::from_yaml(v)))
      }
      Object(RegoObject::of(pairs))
    }
  }
}

///|
/// Parses a single-document YAML string into an immutable Rego `Value`.
pub fn Value::from_yaml_string(text : String) -> Value raise ValueError {
  let docs = @yaml.Yaml::load_from_string(text[:]) catch {
    @yaml.YamlError(info~, ..) => raise InvalidYaml(message=info)
  }
  match docs {
    [] => Null
    [one] => Value::from_yaml(one)
    _ => raise MultipleYamlDocuments(count=docs.length())
  }
}

///|
/// Serializes a Rego `Value` to YAML text (valid YAML 1.2 superset of JSON).
pub fn Value::to_yaml_string(self : Value) -> String {
  self.to_json_string()
}
