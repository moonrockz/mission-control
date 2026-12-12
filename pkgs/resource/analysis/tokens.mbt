///|
priv struct Token {
  value : String
  start : Int32
  end : Int32
  row : Int32
  column : Int32
}

///|
fn word(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_' ||
  ch == '$' ||
  ch.to_int() >= 128
}

///|
/// Every position is a Unicode code point offset. Keep literals intact so
/// comment syntax, braces and whitespace inside strings remain significant.
fn tokenize(text : String) -> Array[Token] raise Problem {
  let chars = text.to_array()
  let size = chars.length()
  let result : Array[Token] = []
  let mut i = 0
  let mut line = 0
  let mut row = 0
  while i < size {
    let start = i
    let ch = chars[i]
    let next = if i + 1 < size { chars[i + 1] } else { '\u{0}' }
    i += 1
    let mut keep = true
    if ch == '\n' || ch == ' ' || ch == '\t' || ch == '\r' {
      keep = false
    } else if (ch == '/' && next == '/') ||
      ((ch == '#' || ch == '$') && next == '|') {
      keep = ch != '/'
      while i < size && chars[i] != '\n' {
        i += 1
      }
    } else if ch == '/' && next == '*' {
      keep = false
      let mut depth = 1
      i += 1
      while i + 1 < size && depth > 0 {
        if chars[i] == '/' && chars[i + 1] == '*' {
          depth += 1
          i += 2
        } else if chars[i] == '*' && chars[i + 1] == '/' {
          depth -= 1
          i += 2
        } else {
          i += 1
        }
      }
      guard depth == 0 else { raise Invalid("unterminated comment") }
    } else if ch == '"' || ch == '\'' || ch == '\u{60}' {
      let triple = ch == '"' &&
        i + 1 < size &&
        chars[i] == ch &&
        chars[i + 1] == ch
      if triple {
        i += 2
      }
      let mut closed = false
      while i < size {
        if !triple && chars[i] == '\\' && i + 1 < size {
          i += 2
        } else if chars[i] == ch &&
          (
            !triple ||
            (i + 2 < size && chars[i + 1] == ch && chars[i + 2] == ch)
          ) {
          i += if triple { 3 } else { 1 }
          closed = true
          break
        } else {
          i += 1
        }
      }
      guard closed else { raise Invalid("unterminated literal") }
    } else if word(ch) {
      while i < size && word(chars[i]) {
        i += 1
      }
    }
    if keep {
      guard result.length() < 131072 else { raise Invalid("token limit") }
      result.push({
        value: String::from_array(chars[start:i]),
        start,
        end: i,
        row,
        column: start - line,
      })
    }
    for j in start..<i {
      if chars[j] == '\n' {
        row += 1
        line = j + 1
      }
    }
  }
  result
}

///|
fn operator(value : String) -> Bool {
  value.length() == 1 && "!#%&*+-/:<=>?@\\^|~".contains(value)
}

///|
/// Prefix lengths preserve token boundaries ("a b" differs from "ab").
fn token_key(text : String, scala~ : Bool) -> (String, Int32) raise Problem {
  let tokens = tokenize(text)
  let key = StringBuilder()
  for i, t in tokens {
    if i > 0 {
      let last = tokens[i - 1]
      if scala && t.row > last.row {
        // A change of indentation in Scala 3 can change the expression.
        key.write_string("L\{t.column}:")
      } else if t.start == last.end && operator(last.value) && operator(t.value) {
        key.write_string("J")
      }
    }
    key.write_string("\{t.value.length()}:\{t.value}")
  }
  (key.to_string(), tokens.length())
}
