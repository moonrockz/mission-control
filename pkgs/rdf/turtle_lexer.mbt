// Shared lexer of the Turtle family: Turtle, TriG, N-Triples and N-Quads
// (RDF 1.1). The terminals follow the W3C grammars.

///|
/// Quote form of a string literal. N-Triples and N-Quads allow only
/// `ShortDouble`.
#derive(Eq)
priv enum QuoteForm {
  ShortDouble
  ShortSingle
  LongDouble
  LongSingle
}

///|
/// One terminal of the Turtle-family grammars. Text values have their
/// escapes decoded.
#derive(Eq)
priv enum TurtleToken {
  /// IRIREF, the text between `<` and `>`.
  IriRef(String)
  /// PNAME_NS, the prefix without `:`.
  PnameNs(String)
  /// PNAME_LN, the prefix without `:` and the local name.
  PnameLn(String, String)
  /// BLANK_NODE_LABEL, the label without `_:`.
  BlankLabel(String)
  /// `@` and a word: a LANGTAG, or the `@prefix` and `@base` keywords.
  AtWord(String)
  StringLit(String, QuoteForm)
  IntegerLit(String)
  DecimalLit(String)
  DoubleLit(String)
  /// A bare word: `a`, `true`, `false`, `PREFIX`, `BASE` or `GRAPH`.
  Word(String)
  Dot
  Semicolon
  Comma
  OpenBracket
  CloseBracket
  OpenParen
  CloseParen
  OpenBrace
  CloseBrace
  DoubleCaret
  /// One or more line ends. Only the N-Triples and N-Quads lexer gives it.
  LineEnd
  End
}

///|
/// A token with the 1-based line where it starts.
priv struct TurtleLexeme {
  token : TurtleToken
  line : Int32
}

///|
/// Lexer state over the code points of one document.
priv struct TurtleLexer {
  chars : Array[Char]
  line_ends : Bool
  mut pos : Int32
  mut line : Int32
}

///|
/// Makes a lexer for `input`. One leading U+FEFF is removed. When
/// `line_ends` is `true`, line ends are `LineEnd` tokens, as N-Triples and
/// N-Quads need. Otherwise line ends are white space.
fn TurtleLexer::TurtleLexer(input : String, line_ends~ : Bool) -> TurtleLexer {
  let chars : Array[Char] = []
  let mut first = true
  for ch in input {
    if !(first && ch == '\u{FEFF}') {
      chars.push(ch)
    }
    first = false
  }
  { chars, line_ends, pos: 0, line: 1, }
}

///|
fn TurtleLexer::peek(self : TurtleLexer, offset : Int32) -> Char? {
  let idx = self.pos + offset
  if idx >= 0 && idx < self.chars.length() {
    Some(self.chars[idx])
  } else {
    None
  }
}

///|
/// Moves past one character and counts line ends: `\n`, and `\r` that has no
/// `\n` after it. A `\r\n` pair is one line end.
fn TurtleLexer::bump(self : TurtleLexer) -> Unit {
  if self.pos < self.chars.length() {
    let ch = self.chars[self.pos]
    if ch == '\n' || (ch == '\r' && self.peek(1) != Some('\n')) {
      self.line += 1
    }
    self.pos += 1
  }
}

///|
fn is_line_end_char(ch : Char) -> Bool {
  ch == '\n' || ch == '\r'
}

///|
/// Skips spaces, tabs and comments. Also skips line ends when they are white
/// space.
fn TurtleLexer::skip_space(self : TurtleLexer, skip_line_ends : Bool) -> Unit {
  while self.peek(0) is Some(ch) {
    if ch == ' ' || ch == '\t' {
      self.bump()
    } else if is_line_end_char(ch) && skip_line_ends {
      self.bump()
    } else if ch == '#' {
      while self.peek(0) is Some(c) && !is_line_end_char(c) {
        self.bump()
      }
    } else {
      break
    }
  }
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_hex_digit(ch : Char) -> Bool {
  is_ascii_digit(ch) || (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F')
}

///|
/// PN_CHARS_BASE of the Turtle grammar.
fn is_pn_chars_base(ch : Char) -> Bool {
  let c = ch.to_int()
  is_ascii_letter(ch) ||
  (c >= 0xC0 && c <= 0xD6) ||
  (c >= 0xD8 && c <= 0xF6) ||
  (c >= 0xF8 && c <= 0x2FF) ||
  (c >= 0x370 && c <= 0x37D) ||
  (c >= 0x37F && c <= 0x1FFF) ||
  (c >= 0x200C && c <= 0x200D) ||
  (c >= 0x2070 && c <= 0x218F) ||
  (c >= 0x2C00 && c <= 0x2FEF) ||
  (c >= 0x3001 && c <= 0xD7FF) ||
  (c >= 0xF900 && c <= 0xFDCF) ||
  (c >= 0xFDF0 && c <= 0xFFFD) ||
  (c >= 0x10000 && c <= 0xEFFFF)
}

///|
/// PN_CHARS_U of the Turtle grammar.
fn is_pn_chars_u(ch : Char) -> Bool {
  is_pn_chars_base(ch) || ch == '_'
}

///|
/// PN_CHARS of the Turtle grammar.
fn is_pn_chars(ch : Char) -> Bool {
  let c = ch.to_int()
  is_pn_chars_u(ch) ||
  ch == '-' ||
  is_ascii_digit(ch) ||
  c == 0xB7 ||
  (c >= 0x300 && c <= 0x36F) ||
  (c >= 0x203F && c <= 0x2040)
}

///|
/// Characters that PN_LOCAL_ESC can escape.
fn is_local_escape_char(ch : Char) -> Bool {
  match ch {
    '_' | '~' | '.' | '-' | '!' | '$' | '&' | '\'' | '(' | ')' | '*' | '+' =>
      true
    ',' | ';' | '=' | '/' | '?' | '#' | '@' | '%' => true
    _ => false
  }
}

///|
/// Characters that IRIREF does not allow without an escape.
fn is_iri_forbidden(ch : Char) -> Bool {
  ch.to_int() <= 0x20 ||
  ch == '<' ||
  ch == '>' ||
  ch == '"' ||
  ch == '{' ||
  ch == '}' ||
  ch == '|' ||
  ch == '^' ||
  ch == '`' ||
  ch == '\\'
}

///|
/// Gives the next token.
fn TurtleLexer::next(self : TurtleLexer) -> TurtleLexeme raise TurtleParseError {
  self.skip_space(!self.line_ends)
  let line = self.line
  guard self.peek(0) is Some(ch) else { return { token: End, line, } }
  let token = match ch {
    '\n' | '\r' => {
      self.skip_space(true)
      LineEnd
    }
    '<' => self.read_iri_ref()
    '"' | '\'' => self.read_string(ch)
    '@' => self.read_at_word()
    '_' if self.peek(1) == Some(':') => self.read_blank_label()
    '.' if self.peek(1) is Some(d) && is_ascii_digit(d) => self.read_number()
    '+' | '-' => self.read_number()
    _ if is_ascii_digit(ch) => self.read_number()
    ':' => self.read_name()
    _ if is_pn_chars_base(ch) => self.read_name()
    '^' if self.peek(1) == Some('^') => {
      self.pos += 2
      DoubleCaret
    }
    _ => {
      let punctuation = match ch {
        '.' => Some(Dot)
        ';' => Some(Semicolon)
        ',' => Some(Comma)
        '[' => Some(OpenBracket)
        ']' => Some(CloseBracket)
        '(' => Some(OpenParen)
        ')' => Some(CloseParen)
        '{' => Some(OpenBrace)
        '}' => Some(CloseBrace)
        _ => None
      }
      guard punctuation is Some(token) else {
        raise UnexpectedToken(
          line~,
          found="'\{ch}'",
          expected="a term or a punctuation mark",
        )
      }
      self.pos += 1
      token
    }
  }
  { token, line, }
}

///|
/// Reads the hex digits of a `\u` or `\U` escape and gives the character.
fn TurtleLexer::read_hex_escape(
  self : TurtleLexer,
  digits : Int32,
) -> Char raise TurtleParseError {
  let line = self.line
  let mut code = 0
  for _ in 0..<digits {
    guard self.peek(0) is Some(ch) else {
      raise UnexpectedEnd(line~, expected="\{digits} hex digits in an escape")
    }
    let nibble = if is_ascii_digit(ch) {
      ch.to_int() - '0'.to_int()
    } else if ch >= 'a' && ch <= 'f' {
      10 + (ch.to_int() - 'a'.to_int())
    } else if ch >= 'A' && ch <= 'F' {
      10 + (ch.to_int() - 'A'.to_int())
    } else {
      raise InvalidTerm(line~, detail="invalid hex digit '\{ch}' in an escape")
    }
    code = (code << 4) | nibble
    self.pos += 1
  }
  if code < 0 || code > 0x10FFFF || (code >= 0xD800 && code <= 0xDFFF) {
    raise InvalidTerm(
      line~,
      detail="escape gives no Unicode scalar value (code \{code})",
    )
  }
  match code.to_char() {
    Some(ch) => ch
    None =>
      raise InvalidTerm(
        line~,
        detail="escape gives no Unicode scalar value (code \{code})",
      )
  }
}

///|
/// IRIREF. Only UCHAR escapes are allowed.
fn TurtleLexer::read_iri_ref(
  self : TurtleLexer,
) -> TurtleToken raise TurtleParseError {
  let line = self.line
  self.pos += 1
  let buf = StringBuilder()
  while self.peek(0) is Some(ch) {
    if ch == '>' {
      self.pos += 1
      return IriRef(buf.to_string())
    } else if ch == '\\' {
      match self.peek(1) {
        Some('u') => {
          self.pos += 2
          buf.write_char(self.read_hex_escape(4))
        }
        Some('U') => {
          self.pos += 2
          buf.write_char(self.read_hex_escape(8))
        }
        _ =>
          raise InvalidTerm(
            line~,
            detail="an IRI allows only \\u and \\U escapes",
          )
      }
    } else if is_iri_forbidden(ch) {
      raise InvalidTerm(
        line~,
        detail="an IRI does not allow the character U+\{ch.to_int()}",
      )
    } else {
      buf.write_char(ch)
      self.pos += 1
    }
  }
  raise UnexpectedEnd(line~, expected="'>' at the end of the IRI")
}

///|
/// ECHAR or UCHAR after a `\` in a string.
fn TurtleLexer::read_string_escape(
  self : TurtleLexer,
) -> Char raise TurtleParseError {
  let line = self.line
  guard self.peek(0) is Some(ch) else {
    raise UnexpectedEnd(line~, expected="an escape character")
  }
  self.pos += 1
  match ch {
    't' => '\t'
    'b' => '\u{08}'
    'n' => '\n'
    'r' => '\r'
    'f' => '\u{0C}'
    '"' => '"'
    '\'' => '\''
    '\\' => '\\'
    'u' => self.read_hex_escape(4)
    'U' => self.read_hex_escape(8)
    other => raise InvalidTerm(line~, detail="invalid string escape \\\{other}")
  }
}

///|
/// One of the four string forms. `quote` is `"` or `'`.
fn TurtleLexer::read_string(
  self : TurtleLexer,
  quote : Char,
) -> TurtleToken raise TurtleParseError {
  let start_line = self.line
  let long = self.peek(1) == Some(quote) && self.peek(2) == Some(quote)
  let form : QuoteForm = match (quote, long) {
    ('"', false) => ShortDouble
    ('"', true) => LongDouble
    (_, false) => ShortSingle
    (_, true) => LongSingle
  }
  self.pos += if long { 3 } else { 1 }
  let buf = StringBuilder()
  while self.peek(0) is Some(ch) {
    if ch == quote {
      if !long {
        self.pos += 1
        return StringLit(buf.to_string(), form)
      }
      if self.peek(1) == Some(quote) && self.peek(2) == Some(quote) {
        self.pos += 3
        return StringLit(buf.to_string(), form)
      }
      buf.write_char(ch)
      self.pos += 1
    } else if ch == '\\' {
      self.pos += 1
      buf.write_char(self.read_string_escape())
    } else if !long && is_line_end_char(ch) {
      raise UnexpectedToken(
        line=self.line,
        found="line end",
        expected="closing quote",
      )
    } else {
      buf.write_char(ch)
      self.bump()
    }
  }
  raise UnexpectedEnd(line=start_line, expected="closing quote")
}

///|
/// `@` and a word. The word follows LANGTAG: `[a-zA-Z]+ ('-' [a-zA-Z0-9]+)*`.
fn TurtleLexer::read_at_word(
  self : TurtleLexer,
) -> TurtleToken raise TurtleParseError {
  let line = self.line
  self.pos += 1
  let buf = StringBuilder()
  while self.peek(0) is Some(ch) && is_ascii_letter(ch) {
    buf.write_char(ch)
    self.pos += 1
  }
  if buf.is_empty() {
    raise InvalidTerm(line~, detail="a letter must follow '@'")
  }
  while self.peek(0) == Some('-') &&
        self.peek(1) is Some(next) &&
        (is_ascii_letter(next) || is_ascii_digit(next)) {
    buf.write_char('-')
    self.pos += 1
    while self.peek(0) is Some(ch) &&
          (is_ascii_letter(ch) || is_ascii_digit(ch)) {
      buf.write_char(ch)
      self.pos += 1
    }
  }
  AtWord(buf.to_string())
}

///|
/// BLANK_NODE_LABEL: `_:` (PN_CHARS_U | [0-9]) ((PN_CHARS | '.')* PN_CHARS)?
fn TurtleLexer::read_blank_label(
  self : TurtleLexer,
) -> TurtleToken raise TurtleParseError {
  let line = self.line
  self.pos += 2
  guard self.peek(0) is Some(first) &&
    (is_pn_chars_u(first) || is_ascii_digit(first)) else {
    raise InvalidTerm(line~, detail="a blank node label must follow '_:'")
  }
  let buf = StringBuilder()
  buf.write_char(first)
  self.pos += 1
  self.read_pn_tail(buf)
  BlankLabel(buf.to_string())
}

///|
/// Returns `true` when an EXPONENT starts at `offset`.
fn TurtleLexer::exponent_at(self : TurtleLexer, offset : Int32) -> Bool {
  guard self.peek(offset) is Some('e' | 'E') else { return false }
  match self.peek(offset + 1) {
    Some('+' | '-') => self.peek(offset + 2) is Some(d) && is_ascii_digit(d)
    Some(d) => is_ascii_digit(d)
    None => false
  }
}

///|
fn TurtleLexer::skip_digits(self : TurtleLexer) -> Int32 {
  let mut count = 0
  while self.peek(0) is Some(ch) && is_ascii_digit(ch) {
    self.pos += 1
    count += 1
  }
  count
}

///|
/// INTEGER, DECIMAL or DOUBLE.
fn TurtleLexer::read_number(
  self : TurtleLexer,
) -> TurtleToken raise TurtleParseError {
  let line = self.line
  let start = self.pos
  if self.peek(0) is Some('+' | '-') {
    self.pos += 1
  }
  let integer_digits = self.skip_digits()
  let mut fraction = false
  let mut exponent = false
  if self.peek(0) == Some('.') && self.peek(1) is Some(d) && is_ascii_digit(d) {
    self.pos += 1
    ignore(self.skip_digits())
    fraction = true
  } else if self.peek(0) == Some('.') &&
    integer_digits > 0 &&
    self.exponent_at(1) {
    // `1.e3` is a DOUBLE with an empty fraction.
    self.pos += 1
  }
  if (integer_digits > 0 || fraction) && self.exponent_at(0) {
    self.pos += 1
    if self.peek(0) is Some('+' | '-') {
      self.pos += 1
    }
    ignore(self.skip_digits())
    exponent = true
  }
  if integer_digits == 0 && !fraction {
    raise InvalidTerm(line~, detail="a digit must follow the sign")
  }
  let buf = StringBuilder()
  for i in start..<self.pos {
    buf.write_char(self.chars[i])
  }
  let text = buf.to_string()
  if exponent {
    DoubleLit(text)
  } else if fraction {
    DecimalLit(text)
  } else {
    IntegerLit(text)
  }
}

///|
/// Reads `(PN_CHARS | '.')* PN_CHARS` into `buf`: the tail of PN_PREFIX and
/// of BLANK_NODE_LABEL. Dots at the end are not part of the name, so they
/// stay for the next token.
fn TurtleLexer::read_pn_tail(self : TurtleLexer, buf : StringBuilder) -> Unit {
  let mut dots = 0
  while self.peek(0) is Some(ch) {
    if ch == '.' {
      dots += 1
    } else if is_pn_chars(ch) {
      for _ in 0..<dots {
        buf.write_char('.')
      }
      dots = 0
      buf.write_char(ch)
    } else {
      break
    }
    self.pos += 1
  }
  self.pos -= dots
}

///|
/// The part of PN_PREFIX after its first character, which the caller has
/// checked. A trailing '.' is not part of the prefix.
fn TurtleLexer::read_prefix_text(self : TurtleLexer) -> String {
  let buf = StringBuilder()
  buf.write_char(self.chars[self.pos])
  self.pos += 1
  self.read_pn_tail(buf)
  buf.to_string()
}

///|
/// PN_LOCAL, with PN_LOCAL_ESC decoded and PERCENT kept as written. Gives
/// the empty string when no local name follows.
fn TurtleLexer::read_local_name(
  self : TurtleLexer,
) -> String raise TurtleParseError {
  let line = self.line
  let buf = StringBuilder()
  let mut first = true
  let mut dots = 0
  while self.peek(0) is Some(ch) {
    if ch == '.' && !first {
      dots += 1
      self.pos += 1
      continue
    }
    let piece = if ch == '%' {
      guard self.peek(1) is Some(h1) &&
        is_hex_digit(h1) &&
        self.peek(2) is Some(h2) &&
        is_hex_digit(h2) else {
        raise InvalidTerm(line~, detail="two hex digits must follow '%'")
      }
      self.pos += 3
      "%\{h1}\{h2}"
    } else if ch == '\\' {
      guard self.peek(1) is Some(escaped) && is_local_escape_char(escaped) else {
        raise InvalidTerm(line~, detail="invalid escape in a local name")
      }
      self.pos += 2
      escaped.to_string()
    } else if ch == ':' ||
      (first && (is_pn_chars_u(ch) || is_ascii_digit(ch))) ||
      (!first && is_pn_chars(ch)) {
      self.pos += 1
      ch.to_string()
    } else {
      break
    }
    for _ in 0..<dots {
      buf.write_char('.')
    }
    dots = 0
    buf.write_string(piece)
    first = false
  }
  // A local name does not end with an unescaped '.'.
  self.pos -= dots
  buf.to_string()
}

///|
/// A prefixed name or a bare word.
fn TurtleLexer::read_name(
  self : TurtleLexer,
) -> TurtleToken raise TurtleParseError {
  let prefix = if self.peek(0) == Some(':') {
    ""
  } else {
    self.read_prefix_text()
  }
  if self.peek(0) != Some(':') {
    return Word(prefix)
  }
  self.pos += 1
  let local_name = self.read_local_name()
  if local_name.is_empty() {
    PnameNs(prefix)
  } else {
    PnameLn(prefix, local_name)
  }
}

///|
/// Short text for error messages.
fn TurtleToken::describe(self : TurtleToken) -> String {
  match self {
    IriRef(text) => "<\{text}>"
    PnameNs(prefix) => "\{prefix}:"
    PnameLn(prefix, local_name) => "\{prefix}:\{local_name}"
    BlankLabel(label) => "_:\{label}"
    AtWord(word) => "@\{word}"
    StringLit(_, _) => "a string"
    IntegerLit(text) | DecimalLit(text) | DoubleLit(text) => text
    Word(word) => word
    Dot => "'.'"
    Semicolon => "';'"
    Comma => "','"
    OpenBracket => "'['"
    CloseBracket => "']'"
    OpenParen => "'('"
    CloseParen => "')'"
    OpenBrace => "'{'"
    CloseBrace => "'}'"
    DoubleCaret => "'^^'"
    LineEnd => "line end"
    End => "end of document"
  }
}
