// JSON values for the JSON-LD reader. The parser keeps the order of the
// keys and the 1-based line of each value, so that errors can name a line.

///|
/// A JSON value. Objects keep the order of their keys.
priv enum JVal {
  JNull
  JBool(Bool)
  JNum(Double)
  JStr(String)
  JArr(Array[JVal])
  JObj(JMap)
}

///|
/// A JSON object. `lines` has the line of the value of each key. `line` is
/// the line of the `{`. Values that the algorithms make have line 1.
priv struct JMap {
  entries : Map[String, JVal]
  lines : Map[String, Int32]
  line : Int32
}

///|
/// Makes an empty object at `line`.
fn JMap::JMap(line~ : Int32 = 1) -> JMap {
  { entries: Map([]), lines: Map([]), line, }
}

///|
fn JMap::get(self : JMap, key : String) -> JVal? {
  self.entries.get(key)
}

///|
fn JMap::contains(self : JMap, key : String) -> Bool {
  self.entries.contains(key)
}

///|
fn JMap::set(self : JMap, key : String, value : JVal) -> Unit {
  self.entries[key] = value
}

///|
fn JMap::remove(self : JMap, key : String) -> Unit {
  self.entries.remove(key)
  self.lines.remove(key)
}

///|
fn JMap::size(self : JMap) -> Int32 {
  self.entries.length()
}

///|
/// The keys in their order.
fn JMap::keys(self : JMap) -> Array[String] {
  self.entries.keys().collect()
}

///|
/// The line of the value of `key`, or the line of the object.
fn JMap::line_of(self : JMap, key : String) -> Int32 {
  match self.lines.get(key) {
    Some(line) => line
    None => self.line
  }
}

///|
/// A shallow copy: a new key table with the same values.
fn JMap::copy(self : JMap) -> JMap {
  let entries : Map[String, JVal] = Map([])
  for k, v in self.entries {
    entries[k] = v
  }
  let lines : Map[String, Int32] = Map([])
  for k, v in self.lines {
    lines[k] = v
  }
  { entries, lines, line: self.line, }
}

///|
/// Makes an object from pairs, in their order.
fn jobj(pairs : Array[(String, JVal)]) -> JVal {
  let m = JMap()
  for pair in pairs {
    m.set(pair.0, pair.1)
  }
  JObj(m)
}

///|
/// Compares two strings by UTF-16 code units, as JSON-LD and RFC 8785 sort
/// keys.
fn code_unit_compare(a : String, b : String) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i in 0..<n {
    let x = a.code_unit_at(i).to_int()
    let y = b.code_unit_at(i).to_int()
    if x != y {
      return if x < y { -1 } else { 1 }
    }
  }
  a.length().compare(b.length())
}

///|
/// The strings, sorted by code units.
fn sorted_strings(items : Array[String]) -> Array[String] {
  let out = items.copy()
  out.sort_by(code_unit_compare)
  out
}

///|
/// Deep equality of two JSON values. Key order does not count.
fn JVal::same(self : JVal, other : JVal) -> Bool {
  match (self, other) {
    (JNull, JNull) => true
    (JBool(a), JBool(b)) => a == b
    (JNum(a), JNum(b)) => a == b
    (JStr(a), JStr(b)) => a == b
    (JArr(a), JArr(b)) => {
      if a.length() != b.length() {
        return false
      }
      for i in 0..<a.length() {
        if !a[i].same(b[i]) {
          return false
        }
      }
      true
    }
    (JObj(a), JObj(b)) => {
      if a.size() != b.size() {
        return false
      }
      for k, v in a.entries {
        match b.get(k) {
          Some(w) => if !v.same(w) { return false }
          None => return false
        }
      }
      true
    }
    _ => false
  }
}

///|
/// The deepest nesting of arrays and objects that the parser accepts.
let max_json_depth : Int32 = 512

///|
/// Parser state over the code points of one JSON text.
priv struct JsonParser {
  chars : Array[Char]
  mut pos : Int32
  mut line : Int32
}

///|
fn JsonParser::peek(self : JsonParser) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn JsonParser::fail(self : JsonParser, detail : String) -> JsonLdParseError {
  InvalidJson(line=self.line, detail~)
}

///|
/// Skips JSON white space and counts line ends: `\n`, and `\r` with no `\n`
/// after it.
fn JsonParser::skip_space(self : JsonParser) -> Unit {
  while self.peek() is Some(ch) {
    if ch == '\n' {
      self.line += 1
    } else if ch == '\r' {
      if !(self.pos + 1 < self.chars.length() &&
        self.chars[self.pos + 1] == '\n') {
        self.line += 1
      }
    } else if ch != ' ' && ch != '\t' {
      break
    }
    self.pos += 1
  }
}

///|
fn JsonParser::expect_word(
  self : JsonParser,
  word : String,
  value : JVal,
) -> JVal raise JsonLdParseError {
  for ch in word {
    guard self.peek() is Some(c) && c == ch else {
      raise self.fail("invalid literal, expected \{word}")
    }
    self.pos += 1
  }
  value
}

///|
fn JsonParser::value(
  self : JsonParser,
  depth : Int32,
) -> JVal raise JsonLdParseError {
  self.skip_space()
  guard self.peek() is Some(ch) else {
    raise self.fail("unexpected end of the text")
  }
  match ch {
    '{' => self.object(depth + 1)
    '[' => self.array(depth + 1)
    '"' => JStr(self.string())
    't' => self.expect_word("true", JBool(true))
    'f' => self.expect_word("false", JBool(false))
    'n' => self.expect_word("null", JNull)
    '-' | '0'..<='9' => self.number()
    _ => raise self.fail("unexpected character '\{ch}'")
  }
}

///|
fn JsonParser::object(
  self : JsonParser,
  depth : Int32,
) -> JVal raise JsonLdParseError {
  if depth > max_json_depth {
    raise self.fail("the nesting is deeper than \{max_json_depth}")
  }
  let m = JMap(line=self.line)
  self.pos += 1
  self.skip_space()
  if self.peek() == Some('}') {
    self.pos += 1
    return JObj(m)
  }
  while true {
    self.skip_space()
    guard self.peek() == Some('"') else {
      raise self.fail("an object key must be a string")
    }
    let key = self.string()
    self.skip_space()
    guard self.peek() == Some(':') else {
      raise self.fail("':' must follow an object key")
    }
    self.pos += 1
    self.skip_space()
    let line = self.line
    let v = self.value(depth)
    m.set(key, v)
    m.lines[key] = line
    self.skip_space()
    match self.peek() {
      Some(',') => self.pos += 1
      Some('}') => {
        self.pos += 1
        break
      }
      Some(c) => raise self.fail("unexpected character '\{c}' in an object")
      None => raise self.fail("unexpected end of the text in an object")
    }
  }
  JObj(m)
}

///|
fn JsonParser::array(
  self : JsonParser,
  depth : Int32,
) -> JVal raise JsonLdParseError {
  if depth > max_json_depth {
    raise self.fail("the nesting is deeper than \{max_json_depth}")
  }
  let items : Array[JVal] = []
  self.pos += 1
  self.skip_space()
  if self.peek() == Some(']') {
    self.pos += 1
    return JArr(items)
  }
  while true {
    items.push(self.value(depth))
    self.skip_space()
    match self.peek() {
      Some(',') => self.pos += 1
      Some(']') => {
        self.pos += 1
        break
      }
      Some(c) => raise self.fail("unexpected character '\{c}' in an array")
      None => raise self.fail("unexpected end of the text in an array")
    }
  }
  JArr(items)
}

///|
fn JsonParser::hex4(self : JsonParser) -> Int32 raise JsonLdParseError {
  let mut code = 0
  for _ in 0..<4 {
    guard self.peek() is Some(ch) else {
      raise self.fail("unexpected end of the text in a \\u escape")
    }
    let nibble = if ch >= '0' && ch <= '9' {
      ch.to_int() - '0'.to_int()
    } else if ch >= 'a' && ch <= 'f' {
      10 + ch.to_int() - 'a'.to_int()
    } else if ch >= 'A' && ch <= 'F' {
      10 + ch.to_int() - 'A'.to_int()
    } else {
      raise self.fail("invalid hex digit '\{ch}' in a \\u escape")
    }
    code = code * 16 + nibble
    self.pos += 1
  }
  code
}

///|
/// Reads a string. A lone surrogate escape becomes U+FFFD.
fn JsonParser::string(self : JsonParser) -> String raise JsonLdParseError {
  self.pos += 1
  let buf = StringBuilder()
  while true {
    guard self.peek() is Some(ch) else {
      raise self.fail("unexpected end of the text in a string")
    }
    self.pos += 1
    if ch == '"' {
      break
    } else if ch == '\\' {
      guard self.peek() is Some(esc) else {
        raise self.fail("unexpected end of the text in a string")
      }
      self.pos += 1
      match esc {
        '"' => buf.write_char('"')
        '\\' => buf.write_char('\\')
        '/' => buf.write_char('/')
        'b' => buf.write_char('\u{08}')
        'f' => buf.write_char('\u{0C}')
        'n' => buf.write_char('\n')
        'r' => buf.write_char('\r')
        't' => buf.write_char('\t')
        'u' => {
          let code = self.hex4()
          if code >= 0xD800 && code <= 0xDBFF {
            if self.pos + 1 < self.chars.length() &&
              self.chars[self.pos] == '\\' &&
              self.chars[self.pos + 1] == 'u' {
              let saved = self.pos
              self.pos += 2
              let low = self.hex4()
              if low >= 0xDC00 && low <= 0xDFFF {
                let cp = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                buf.write_char(cp.unsafe_to_char())
              } else {
                buf.write_char('\u{FFFD}')
                self.pos = saved
              }
            } else {
              buf.write_char('\u{FFFD}')
            }
          } else if code >= 0xDC00 && code <= 0xDFFF {
            buf.write_char('\u{FFFD}')
          } else {
            buf.write_char(code.unsafe_to_char())
          }
        }
        _ => raise self.fail("invalid escape \\\{esc} in a string")
      }
    } else if ch.to_int() < 0x20 {
      raise self.fail("a control character must be escaped in a string")
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
fn JsonParser::digits(self : JsonParser, buf : StringBuilder) -> Int32 {
  let mut count = 0
  while self.peek() is Some(ch) && ch >= '0' && ch <= '9' {
    buf.write_char(ch)
    self.pos += 1
    count += 1
  }
  count
}

///|
/// Reads a number with the strict JSON grammar.
fn JsonParser::number(self : JsonParser) -> JVal raise JsonLdParseError {
  let buf = StringBuilder()
  if self.peek() == Some('-') {
    buf.write_char('-')
    self.pos += 1
  }
  if self.peek() == Some('0') {
    buf.write_char('0')
    self.pos += 1
  } else if self.digits(buf) == 0 {
    raise self.fail("a digit must follow '-'")
  }
  if self.peek() == Some('.') {
    buf.write_char('.')
    self.pos += 1
    if self.digits(buf) == 0 {
      raise self.fail("a digit must follow '.'")
    }
  }
  if self.peek() is Some('e' | 'E') {
    buf.write_char('e')
    self.pos += 1
    if self.peek() is Some('+' | '-' as sign) {
      buf.write_char(sign)
      self.pos += 1
    }
    if self.digits(buf) == 0 {
      raise self.fail("a digit must follow the exponent mark")
    }
  }
  let text = buf.to_string()
  let value = @string.parse_double(text) catch {
    _ => raise self.fail("invalid number \{text}")
  }
  JNum(value)
}

///|
/// Parses a JSON text. One leading U+FEFF is removed. Text after the value
/// is an error.
fn parse_json_text(text : String) -> JVal raise JsonLdParseError {
  let chars : Array[Char] = []
  let mut first = true
  for ch in text {
    if !(first && ch == '\u{FEFF}') {
      chars.push(ch)
    }
    first = false
  }
  let parser : JsonParser = { chars, pos: 0, line: 1, }
  let value = parser.value(0)
  parser.skip_space()
  if parser.peek() is Some(ch) {
    raise parser.fail("unexpected character '\{ch}' after the JSON value")
  }
  value
}
