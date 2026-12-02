///|
/// The result of lexing Rego v1 source text: all tokens (including trivia and
/// trailing `Eof`) and any lexical diagnostics.
#derive(Eq, Debug)
struct LexResult {
  tokens : ReadOnlyArray[SyntaxToken]
  diagnostics : ReadOnlyArray[LexDiagnostic]
}

///|
pub fn LexResult::tokens(self : LexResult) -> ReadOnlyArray[SyntaxToken] {
  self.tokens
}

///|
pub fn LexResult::diagnostics(self : LexResult) -> ReadOnlyArray[LexDiagnostic] {
  self.diagnostics
}

///|
pub fn LexResult::has_errors(self : LexResult) -> Bool {
  !self.diagnostics.is_empty()
}

///|
/// Reconstructs the exact source text by concatenating all token texts.
pub fn LexResult::to_source(self : LexResult) -> String {
  let buf = StringBuilder()
  for tok in self.tokens {
    buf.write_string(tok.text())
  }
  buf.to_string()
}

///|
priv struct TemplateMode {
  raw : Bool
  mut brace_depth : Int32
  mut in_expr : Bool
}

///|
priv struct Lexer {
  src : String
  len : Int32
  mut pos : Int32
  mut line : Int32
  mut col : Int32
  template_stack : Array[TemplateMode]
  tokens : Array[SyntaxToken]
  diagnostics : Array[LexDiagnostic]
}

///|
fn Lexer::new(src : String) -> Lexer {
  {
    src,
    len: src.length(),
    pos: 0,
    line: 1,
    col: 1,
    template_stack: [],
    tokens: [],
    diagnostics: [],
  }
}

///|
fn Lexer::is_eof(self : Lexer) -> Bool {
  self.pos >= self.len
}

///|
fn Lexer::peek(self : Lexer) -> Int32 {
  if self.pos < self.len {
    self.src.code_unit_at(self.pos).to_int()
  } else {
    -1
  }
}

///|
fn Lexer::peek_at(self : Lexer, delta : Int32) -> Int32 {
  let idx = self.pos + delta
  if idx >= 0 && idx < self.len {
    self.src.code_unit_at(idx).to_int()
  } else {
    -1
  }
}

///|
fn Lexer::cur_pos(self : Lexer) -> TextPosition {
  { line: self.line, column: self.col, }
}

///|
fn Lexer::bump(self : Lexer) -> Int32 {
  let c = self.peek()
  if c >= 0 {
    self.pos += 1
    self.col += 1
  }
  c
}

///|
/// Advances past a single newline (`\r\n`, `\n`, or `\r`), updating line/col.
fn Lexer::bump_newline(self : Lexer) -> Unit {
  let c = self.peek()
  if c == 0x0D {
    self.pos += 1
    if self.peek() == 0x0A {
      self.pos += 1
    }
    self.line += 1
    self.col = 1
  } else if c == 0x0A {
    self.pos += 1
    self.line += 1
    self.col = 1
  }
}

///|
fn Lexer::emit(
  self : Lexer,
  kind : TokenKind,
  start_offset : Int32,
  start_pos : TextPosition,
) -> Unit {
  let end_offset = self.pos
  let end_pos = self.cur_pos()
  let text = self.src[start_offset:end_offset].to_owned()
  let span = SourceSpan::unchecked(start_pos, end_pos, start_offset, end_offset)
  self.tokens.push(SyntaxToken::unchecked(kind, text, span))
}

///|
fn Lexer::diag(
  self : Lexer,
  kind : LexErrorKind,
  start_offset : Int32,
  start_pos : TextPosition,
  message : String,
) -> Unit {
  let span = SourceSpan::unchecked(
    start_pos,
    self.cur_pos(),
    start_offset,
    self.pos,
  )
  self.diagnostics.push(LexDiagnostic(kind~, span~, message~))
}

///|
fn is_ascii_alpha(c : Int32) -> Bool {
  (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)
}

///|
fn is_ascii_digit(c : Int32) -> Bool {
  c >= 0x30 && c <= 0x39
}

///|
fn is_hex_digit(c : Int32) -> Bool {
  is_ascii_digit(c) || (c >= 0x41 && c <= 0x46) || (c >= 0x61 && c <= 0x66)
}

///|
fn is_ident_start(c : Int32) -> Bool {
  is_ascii_alpha(c) || c == 0x5F
}

///|
fn is_ident_continue(c : Int32) -> Bool {
  is_ascii_alpha(c) || is_ascii_digit(c) || c == 0x5F
}

///|
fn is_horiz_space(c : Int32) -> Bool {
  c == 0x20 || c == 0x09 || c == 0x0C || c == 0x0B || c == 0xFEFF
}

///|
fn keyword_or_ident(text : String) -> TokenKind {
  match text {
    "package" => Package
    "import" => Import
    "as" => As
    "default" => Default
    "else" => Else
    "not" => Not
    "some" => Some
    "with" => With
    "null" => Null
    "true" => True
    "false" => False
    "every" => Every
    "contains" => Contains
    "if" => If
    "in" => In
    _ => Ident
  }
}

///|
fn Lexer::lex_escape(self : Lexer, allow_lbrace : Bool) -> Unit {
  let esc_offset = self.pos
  let esc_pos = self.cur_pos()
  let _ = self.bump() // '\'
  let c = self.peek()
  if c < 0 || c == 0x0A || c == 0x0D {
    self.diag(
      InvalidEscape,
      esc_offset,
      esc_pos,
      "unterminated escape sequence",
    )
    return
  }
  match c {
    0x22 | 0x5C | 0x2F | 0x62 | 0x66 | 0x6E | 0x72 | 0x74 => {
      let _ = self.bump()
    }
    0x7B if allow_lbrace => {
      let _ = self.bump()
    }
    0x75 => {
      let _ = self.bump() // 'u'
      let mut ok = true
      for _ in 0..<4 {
        if is_hex_digit(self.peek()) {
          let _ = self.bump()
        } else {
          ok = false
          break
        }
      }
      if !ok {
        self.diag(
          InvalidEscape,
          esc_offset,
          esc_pos,
          "expected four hex digits after `\\u`",
        )
      }
    }
    _ => {
      let _ = self.bump()
      self.diag(
        InvalidEscape,
        esc_offset,
        esc_pos,
        "invalid escape sequence in string literal",
      )
    }
  }
}

///|
fn Lexer::lex_string(self : Lexer) -> Unit {
  let start_offset = self.pos
  let start_pos = self.cur_pos()
  let _ = self.bump() // '"'
  while !self.is_eof() {
    let c = self.peek()
    if c == 0x22 {
      let _ = self.bump()
      self.emit(String, start_offset, start_pos)
      return
    }
    if c == 0x0A || c == 0x0D {
      self.diag(
        UnterminatedString,
        start_offset,
        start_pos,
        "unterminated string literal",
      )
      self.emit(Illegal, start_offset, start_pos)
      return
    }
    if c == 0x5C {
      self.lex_escape(false)
    } else {
      let _ = self.bump()
    }
  }
  self.diag(
    UnterminatedString,
    start_offset,
    start_pos,
    "unterminated string literal",
  )
  self.emit(Illegal, start_offset, start_pos)
}

///|
fn Lexer::lex_raw_string(self : Lexer) -> Unit {
  let start_offset = self.pos
  let start_pos = self.cur_pos()
  let _ = self.bump() // '`'
  while !self.is_eof() {
    let c = self.peek()
    if c == 0x60 {
      let _ = self.bump()
      self.emit(RawString, start_offset, start_pos)
      return
    }
    if c == 0x0A || c == 0x0D {
      self.bump_newline()
    } else {
      let _ = self.bump()
    }
  }
  self.diag(
    UnterminatedRawString,
    start_offset,
    start_pos,
    "unterminated raw string literal",
  )
  self.emit(Illegal, start_offset, start_pos)
}

///|
fn Lexer::lex_template_text(self : Lexer) -> Unit {
  let top = self.template_stack[self.template_stack.length() - 1]
  let start_offset = self.pos
  let start_pos = self.cur_pos()
  if self.is_eof() {
    self.diag(
      UnterminatedTemplateString,
      start_offset,
      start_pos,
      "unterminated template string",
    )
    let _ = self.template_stack.pop()
    return
  }
  let c = self.peek()
  if !top.raw && c == 0x22 {
    let _ = self.bump()
    let _ = self.template_stack.pop()
    self.emit(TemplateStringEnd, start_offset, start_pos)
    return
  }
  if top.raw && c == 0x60 {
    let _ = self.bump()
    let _ = self.template_stack.pop()
    self.emit(RawTemplateStringEnd, start_offset, start_pos)
    return
  }
  if c == 0x7B {
    let _ = self.bump()
    top.in_expr = true
    top.brace_depth = 0
    self.emit(TemplateExprStart, start_offset, start_pos)
    return
  }
  if !top.raw && (c == 0x0A || c == 0x0D) {
    self.diag(
      UnterminatedTemplateString,
      start_offset,
      start_pos,
      "unterminated template string before newline",
    )
    let _ = self.template_stack.pop()
    return
  }
  // Scan literal text segment up to `{`, closing quote, newline (if non-raw), or EOF
  while !self.is_eof() {
    let ch = self.peek()
    if ch == 0x7B {
      break
    }
    if !top.raw && (ch == 0x22 || ch == 0x0A || ch == 0x0D) {
      break
    }
    if top.raw && ch == 0x60 {
      break
    }
    if ch == 0x5C {
      if top.raw {
        // Inside raw template strings, only `\{` is an escape.
        let _ = self.bump()
        if self.peek() == 0x7B {
          let _ = self.bump()
        }
      } else {
        self.lex_escape(true)
      }
    } else if ch == 0x0A || ch == 0x0D {
      self.bump_newline()
    } else {
      let _ = self.bump()
    }
  }
  self.emit(TemplateStringText, start_offset, start_pos)
}

///|
fn Lexer::lex_number(self : Lexer) -> Unit {
  let start_offset = self.pos
  let start_pos = self.cur_pos()
  let mut bad = false
  let first = self.bump()
  if first == 0x2E {
    // Leading-dot fraction literal (e.g. `.0`, `.5`, `.1e-2`)
    while is_ascii_digit(self.peek()) {
      let _ = self.bump()
    }
  } else {
    if first == 0x30 && is_ascii_digit(self.peek()) {
      bad = true
      while is_ascii_digit(self.peek()) {
        let _ = self.bump()
      }
      self.diag(
        LeadingZeroNumber,
        start_offset,
        start_pos,
        "expected number without leading zero",
      )
    } else {
      while is_ascii_digit(self.peek()) {
        let _ = self.bump()
      }
    }
    // Fractional part
    if self.peek() == 0x2E {
      if is_ascii_digit(self.peek_at(1)) {
        let _ = self.bump() // '.'
        while is_ascii_digit(self.peek()) {
          let _ = self.bump()
        }
      } else if !is_ident_start(self.peek_at(1)) {
        let _ = self.bump() // '.'
        bad = true
        self.diag(
          InvalidNumber,
          start_offset,
          start_pos,
          "expected digit after decimal point",
        )
      }
    }
  }
  // Exponent part
  let exp = self.peek()
  if exp == 0x65 || exp == 0x45 {
    let _ = self.bump()
    if self.peek() == 0x2B || self.peek() == 0x2D {
      let _ = self.bump()
    }
    if is_ascii_digit(self.peek()) {
      while is_ascii_digit(self.peek()) {
        let _ = self.bump()
      }
    } else {
      bad = true
      self.diag(
        InvalidNumber,
        start_offset,
        start_pos,
        "expected exponent digits",
      )
    }
  }
  self.emit(if bad { Illegal } else { Number }, start_offset, start_pos)
}

///|
fn Lexer::lex_normal(self : Lexer) -> Unit {
  let start_offset = self.pos
  let start_pos = self.cur_pos()
  let c = self.peek()
  if is_horiz_space(c) {
    while is_horiz_space(self.peek()) {
      let _ = self.bump()
    }
    self.emit(Whitespace, start_offset, start_pos)
    return
  }
  if c == 0x0A || c == 0x0D {
    self.bump_newline()
    self.emit(Newline, start_offset, start_pos)
    return
  }
  if c == 0x23 {
    // Comment '#' to end of line
    while !self.is_eof() && self.peek() != 0x0A && self.peek() != 0x0D {
      let _ = self.bump()
    }
    self.emit(Comment, start_offset, start_pos)
    return
  }
  if is_ident_start(c) {
    while is_ident_continue(self.peek()) {
      let _ = self.bump()
    }
    let text = self.src[start_offset:self.pos].to_owned()
    self.emit(keyword_or_ident(text), start_offset, start_pos)
    return
  }
  if is_ascii_digit(c) || (c == 0x2E && is_ascii_digit(self.peek_at(1))) {
    self.lex_number()
    return
  }
  if c == 0x22 {
    self.lex_string()
    return
  }
  if c == 0x60 {
    self.lex_raw_string()
    return
  }
  if c == 0x24 {
    // '$'
    let next = self.peek_at(1)
    if next == 0x22 {
      let _ = self.bump()
      let _ = self.bump()
      self.template_stack.push({ raw: false, brace_depth: 0, in_expr: false, })
      self.emit(TemplateStringStart, start_offset, start_pos)
      return
    }
    if next == 0x60 {
      let _ = self.bump()
      let _ = self.bump()
      self.template_stack.push({ raw: true, brace_depth: 0, in_expr: false, })
      self.emit(RawTemplateStringStart, start_offset, start_pos)
      return
    }
    let _ = self.bump()
    self.diag(
      UnexpectedCharacter,
      start_offset,
      start_pos,
      "unexpected `$` outside template string",
    )
    self.emit(Illegal, start_offset, start_pos)
    return
  }
  // Punctuation and operators
  match c {
    0x5B => {
      let _ = self.bump()
      self.emit(LBrack, start_offset, start_pos)
    }
    0x5D => {
      let _ = self.bump()
      self.emit(RBrack, start_offset, start_pos)
    }
    0x7B => {
      let _ = self.bump()
      if !self.template_stack.is_empty() {
        let top = self.template_stack[self.template_stack.length() - 1]
        if top.in_expr {
          top.brace_depth += 1
        }
      }
      self.emit(LBrace, start_offset, start_pos)
    }
    0x7D => {
      let _ = self.bump()
      if !self.template_stack.is_empty() {
        let top = self.template_stack[self.template_stack.length() - 1]
        if top.in_expr {
          if top.brace_depth == 0 {
            top.in_expr = false
            self.emit(TemplateExprEnd, start_offset, start_pos)
            return
          } else {
            top.brace_depth -= 1
          }
        }
      }
      self.emit(RBrace, start_offset, start_pos)
    }
    0x28 => {
      let _ = self.bump()
      self.emit(LParen, start_offset, start_pos)
    }
    0x29 => {
      let _ = self.bump()
      self.emit(RParen, start_offset, start_pos)
    }
    0x2C => {
      let _ = self.bump()
      self.emit(Comma, start_offset, start_pos)
    }
    0x3A => {
      let _ = self.bump()
      if self.peek() == 0x3D {
        let _ = self.bump()
        self.emit(Assign, start_offset, start_pos)
      } else {
        self.emit(Colon, start_offset, start_pos)
      }
    }
    0x2E => {
      let _ = self.bump()
      self.emit(Dot, start_offset, start_pos)
    }
    0x3B => {
      let _ = self.bump()
      self.emit(Semicolon, start_offset, start_pos)
    }
    0x2B => {
      let _ = self.bump()
      self.emit(Add, start_offset, start_pos)
    }
    0x2D => {
      let _ = self.bump()
      self.emit(Sub, start_offset, start_pos)
    }
    0x2A => {
      let _ = self.bump()
      self.emit(Mul, start_offset, start_pos)
    }
    0x2F => {
      let _ = self.bump()
      self.emit(Quo, start_offset, start_pos)
    }
    0x25 => {
      let _ = self.bump()
      self.emit(Rem, start_offset, start_pos)
    }
    0x26 => {
      let _ = self.bump()
      self.emit(And, start_offset, start_pos)
    }
    0x7C => {
      let _ = self.bump()
      self.emit(Or, start_offset, start_pos)
    }
    0x3D => {
      let _ = self.bump()
      if self.peek() == 0x3D {
        let _ = self.bump()
        self.emit(Equal, start_offset, start_pos)
      } else {
        self.emit(Unify, start_offset, start_pos)
      }
    }
    0x21 => {
      let _ = self.bump()
      if self.peek() == 0x3D {
        let _ = self.bump()
        self.emit(Neq, start_offset, start_pos)
      } else {
        self.diag(
          UnexpectedCharacter,
          start_offset,
          start_pos,
          "unexpected `!`; use `!=` or `not`",
        )
        self.emit(Illegal, start_offset, start_pos)
      }
    }
    0x3E => {
      let _ = self.bump()
      if self.peek() == 0x3D {
        let _ = self.bump()
        self.emit(Gte, start_offset, start_pos)
      } else {
        self.emit(Gt, start_offset, start_pos)
      }
    }
    0x3C => {
      let _ = self.bump()
      if self.peek() == 0x3D {
        let _ = self.bump()
        self.emit(Lte, start_offset, start_pos)
      } else {
        self.emit(Lt, start_offset, start_pos)
      }
    }
    _ => {
      let _ = self.bump()
      self.diag(
        UnexpectedCharacter,
        start_offset,
        start_pos,
        "unexpected character",
      )
      self.emit(Illegal, start_offset, start_pos)
    }
  }
}

///|
/// Tokenizes Rego v1 source text into a lossless stream of UTF-16 spanned
/// tokens (including trivia and a final `Eof` token) and lexical diagnostics.
pub fn lex(source : String) -> LexResult {
  let lexer = Lexer::new(source)
  while !lexer.is_eof() {
    if !lexer.template_stack.is_empty() &&
      !lexer.template_stack[lexer.template_stack.length() - 1].in_expr {
      lexer.lex_template_text()
    } else {
      lexer.lex_normal()
    }
  }
  while !lexer.template_stack.is_empty() {
    let _ = lexer.template_stack.pop()
    lexer.diag(
      UnterminatedTemplateString,
      lexer.pos,
      lexer.cur_pos(),
      "unterminated template string",
    )
  }
  let eof_pos = lexer.cur_pos()
  let eof_span = SourceSpan::unchecked(eof_pos, eof_pos, lexer.pos, lexer.pos)
  lexer.tokens.push(SyntaxToken::unchecked(Eof, "", eof_span))
  {
    tokens: ReadOnlyArray::from_array(lexer.tokens),
    diagnostics: ReadOnlyArray::from_array(lexer.diagnostics),
  }
}
