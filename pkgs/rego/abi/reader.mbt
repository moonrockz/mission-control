///|
/// The text is not a value. The caller needs no reason, because the ABI gives
/// only the address 0.
priv suberror NotAValue

///|
/// Reads the texts of `opa_value_parse`: JSON, and in addition sets, the empty
/// set `set()`, and object keys of each type.
priv struct Reader {
  text : String
  mut next : Int32
}

///|
/// The value of the text, or `None` when the text is not one value.
fn parse_value(text : String) -> @value.Value? {
  let reader = { text, next: 0, }
  try {
    let value = reader.value()
    if reader.peek() is None {
      Some(value)
    } else {
      None
    }
  } catch {
    NotAValue => None
  }
}

///|
/// The next code unit that is not a space.
fn Reader::peek(self : Reader) -> UInt16? {
  while self.next < self.text.length() {
    match self.text[self.next] {
      ' ' | '\n' | '\r' | '\t' => self.next += 1
      unit => return Some(unit)
    }
  }
  None
}

///|
/// Reads the code unit when it is the next one.
fn Reader::skip(self : Reader, unit : UInt16) -> Bool {
  let found = self.peek() == Some(unit)
  if found {
    self.next += 1
  }
  found
}

///|
fn Reader::expect(self : Reader, unit : UInt16) -> Unit raise NotAValue {
  guard self.skip(unit) else { raise NotAValue }
}

///|
fn Reader::value(self : Reader) -> @value.Value raise NotAValue {
  match self.peek() {
    None => raise NotAValue
    Some('[') => {
      self.next += 1
      @value.Value::array(
        if self.skip(']') {
          []
        } else {
          self.items(self.value(), ']')
        },
      )
    }
    Some('{') => {
      self.next += 1
      if self.skip('}') {
        return @value.Value::object([])
      }
      let first = self.value()
      if self.skip(':') {
        self.entries(first)
      } else {
        @value.Value::set(self.items(first, '}'))
      }
    }
    Some('s') => {
      guard self.text[self.next:].has_prefix("set()") else { raise NotAValue }
      self.next += "set()".length()
      @value.Value::set([])
    }
    Some('"') => self.string()
    Some(_) => self.word()
  }
}

///|
/// The rest of a list after its first item.
fn Reader::items(
  self : Reader,
  first : @value.Value,
  end : UInt16,
) -> Array[@value.Value] raise NotAValue {
  let items = [first]
  while self.skip(',') {
    items.push(self.value())
  }
  self.expect(end)
  items
}

///|
/// The rest of an object after the colon of its first key.
fn Reader::entries(
  self : Reader,
  first : @value.Value,
) -> @value.Value raise NotAValue {
  let entries = [(first, self.value())]
  while self.skip(',') {
    let key = self.value()
    self.expect(':')
    entries.push((key, self.value()))
  }
  self.expect('}')
  @value.Value::object(entries)
}

///|
fn Reader::string(self : Reader) -> @value.Value raise NotAValue {
  let start = self.next
  self.next += 1
  while self.next < self.text.length() {
    match self.text[self.next] {
      '"' => {
        self.next += 1
        return scalar(self.text[start:self.next])
      }
      '\\' => self.next += 2
      _ => self.next += 1
    }
  }
  raise NotAValue
}

///|
/// A number, `true`, `false` or `null`.
fn Reader::word(self : Reader) -> @value.Value raise NotAValue {
  let start = self.next
  while self.next < self.text.length() &&
        self.text[self.next]
        is ('0'..<='9' | 'a'..<='z' | 'E' | '+' | '-' | '.') {
    self.next += 1
  }
  scalar(self.text[start:self.next])
}

///|
fn scalar(text : StringView) -> @value.Value raise NotAValue {
  @value.Value::from_json_string(text.to_owned()) catch {
    _ => raise NotAValue
  }
}
