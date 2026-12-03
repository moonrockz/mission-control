///|
/// Raised when a syntax token breaks its invariants.
#derive(Eq, Debug)
pub(all) suberror TokenError {
  /// The token text length does not match its span length.
  SpanTextLengthMismatch(span_len~ : Int32, text_len~ : Int32)
  /// An `Eof` token carried non-empty text.
  NonEmptyEof(text~ : String)
}

///|
/// Every lexical token kind in strict Rego v1 (OPA v1.23.0).
#derive(Eq, Compare, Hash, Debug)
pub(all) enum TokenKind {
  // Trivia
  Whitespace
  Newline
  Comment
  // Strict Rego v1 keywords
  Package
  Import
  As
  Default
  Else
  Not
  Some
  With
  Null
  True
  False
  Every
  Contains
  If
  In
  // Identifiers and literals
  Ident
  Number
  String
  RawString
  // Template string tokens ($"..." and $`...`)
  TemplateStringStart
  RawTemplateStringStart
  TemplateStringText
  TemplateExprStart
  TemplateExprEnd
  TemplateStringEnd
  RawTemplateStringEnd
  // Punctuation
  LBrack
  RBrack
  LBrace
  RBrace
  LParen
  RParen
  Comma
  Colon
  Dot
  Semicolon
  // Operators
  Add
  Sub
  Mul
  Quo
  Rem
  And
  Or
  Unify
  Equal
  Assign
  Neq
  Gt
  Lt
  Gte
  Lte
  // Special
  Illegal
  Eof
}

///|
/// Whether this token kind is trivia (whitespace, newline, or comment).
pub fn TokenKind::is_trivia(self : TokenKind) -> Bool {
  match self {
    Whitespace | Newline | Comment => true
    _ => false
  }
}

///|
/// Whether this token kind is a Rego v1 keyword.
pub fn TokenKind::is_keyword(self : TokenKind) -> Bool {
  match self {
    Package
    | Import
    | As
    | Default
    | Else
    | Not
    | Some
    | With
    | Null
    | True
    | False
    | Every
    | Contains
    | If
    | In => true
    _ => false
  }
}

///|
/// Whether this token can appear as a dot-chained key after `.` (identifier or keyword).
pub fn TokenKind::is_dot_key(self : TokenKind) -> Bool {
  self is Ident || self.is_keyword()
}

///|
/// Whether this token can act as a variable identifier in Rego v1.
/// In OPA v1.23.0, `contains` is contextual and valid as a variable/ref head.
pub fn TokenKind::is_var_ident(self : TokenKind) -> Bool {
  self is Ident || self is Contains
}

///|
/// One immutable lexical token with its exact source slice and UTF-16 span.
#derive(Eq, Hash, Debug)
struct SyntaxToken {
  kind : TokenKind
  text : String
  span : SourceSpan
}

///|
/// Creates a validated syntax token.
pub fn SyntaxToken::SyntaxToken(
  kind~ : TokenKind,
  text~ : String,
  span~ : SourceSpan,
) -> SyntaxToken raise TokenError {
  if kind is Eof && !text.is_empty() {
    raise NonEmptyEof(text~)
  }
  if span.len() != text.length() {
    raise SpanTextLengthMismatch(span_len=span.len(), text_len=text.length())
  }
  { kind, text, span, }
}

///|
fn SyntaxToken::unchecked(
  kind : TokenKind,
  text : String,
  span : SourceSpan,
) -> SyntaxToken {
  { kind, text, span, }
}

///|
pub fn SyntaxToken::kind(self : SyntaxToken) -> TokenKind {
  self.kind
}

///|
pub fn SyntaxToken::text(self : SyntaxToken) -> String {
  self.text
}

///|
pub fn SyntaxToken::span(self : SyntaxToken) -> SourceSpan {
  self.span
}

///|
/// The category of a lexical error.
#derive(Eq, Hash, Debug)
pub(all) enum LexErrorKind {
  UnterminatedString
  UnterminatedRawString
  UnterminatedTemplateString
  InvalidEscape
  InvalidNumber
  LeadingZeroNumber
  UnexpectedCharacter
}

///|
/// A lexical error recorded during tokenization.
#derive(Eq, Hash, Debug)
struct LexDiagnostic {
  kind : LexErrorKind
  span : SourceSpan
  /// Human-readable diagnostic message (free text).
  message : String
}

///|
/// Creates a lexical diagnostic.
pub fn LexDiagnostic::LexDiagnostic(
  kind~ : LexErrorKind,
  span~ : SourceSpan,
  message~ : String,
) -> LexDiagnostic {
  { kind, span, message, }
}

///|
pub fn LexDiagnostic::kind(self : LexDiagnostic) -> LexErrorKind {
  self.kind
}

///|
pub fn LexDiagnostic::span(self : LexDiagnostic) -> SourceSpan {
  self.span
}

///|
pub fn LexDiagnostic::message(self : LexDiagnostic) -> String {
  self.message
}

///|
pub impl Show for LexDiagnostic with fn output(self, logger) {
  logger.write_string("\{self.span}: \{self.message}")
}
