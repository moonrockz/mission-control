///|
fn non_trivia_kinds(result : @syntax.LexResult) -> Array[@syntax.TokenKind] {
  let out = []
  for tok in result.tokens() {
    if !tok.kind().is_trivia() && tok.kind() != @syntax.Eof {
      out.push(tok.kind())
    }
  }
  out
}

///|
fn assert_contiguous_roundtrip(
  src : String,
  result : @syntax.LexResult,
) -> Unit raise {
  assert_eq(result.to_source(), src)
  let mut offset = 0
  for tok in result.tokens() {
    assert_eq(tok.span().start_offset(), offset)
    assert_eq(tok.span().len(), tok.text().length())
    offset = tok.span().end_offset()
  }
  assert_eq(offset, src.length())
}

///|
test "lexes standard Rego v1 module with trivia and exact UTF-16 spans" {
  let src = "package demo\n# note\nallow := true\n"
  let res = @syntax.lex(src)
  assert_false(res.has_errors())
  assert_contiguous_roundtrip(src, res)
  assert_eq(non_trivia_kinds(res), [
    @syntax.Package,
    @syntax.Ident,
    @syntax.Ident,
    @syntax.Assign,
    @syntax.True,
  ])
  let mut allow_tok : @syntax.SyntaxToken? = None
  for tok in res.tokens() {
    if tok.text() == "allow" {
      allow_tok = Some(tok)
    }
  }
  guard allow_tok is Some(tok) else { fail("missing allow") }
  assert_eq(tok.span().start().line(), 3)
  assert_eq(tok.span().start().column(), 1)
  assert_eq(tok.span().end().column(), 6)
}

///|
test "lexes Rego v2 and/or as normal identifiers in v1" {
  let src = "q := or if { or := and }"
  let res = @syntax.lex(src)
  assert_false(res.has_errors())
  assert_contiguous_roundtrip(src, res)
  assert_eq(non_trivia_kinds(res), [
    @syntax.Ident,
    @syntax.Assign,
    @syntax.Ident,
    @syntax.If,
    @syntax.LBrace,
    @syntax.Ident,
    @syntax.Assign,
    @syntax.Ident,
    @syntax.RBrace,
  ])
}

///|
test "lexes all Rego v1 keywords, operators and punctuation" {
  let src = "package import as default else not some with null true false every contains if in []{}(),:.;+-*/%&|===:=!=><>=<="
  let res = @syntax.lex(src)
  assert_false(res.has_errors())
  assert_contiguous_roundtrip(src, res)
  assert_eq(non_trivia_kinds(res), [
    @syntax.Package,
    @syntax.Import,
    @syntax.As,
    @syntax.Default,
    @syntax.Else,
    @syntax.Not,
    @syntax.Some,
    @syntax.With,
    @syntax.Null,
    @syntax.True,
    @syntax.False,
    @syntax.Every,
    @syntax.Contains,
    @syntax.If,
    @syntax.In,
    @syntax.LBrack,
    @syntax.RBrack,
    @syntax.LBrace,
    @syntax.RBrace,
    @syntax.LParen,
    @syntax.RParen,
    @syntax.Comma,
    @syntax.Colon,
    @syntax.Dot,
    @syntax.Semicolon,
    @syntax.Add,
    @syntax.Sub,
    @syntax.Mul,
    @syntax.Quo,
    @syntax.Rem,
    @syntax.And,
    @syntax.Or,
    @syntax.Equal,
    @syntax.Unify,
    @syntax.Assign,
    @syntax.Neq,
    @syntax.Gt,
    @syntax.Lt,
    @syntax.Gte,
    @syntax.Lte,
  ])
}

///|
test "lexes numbers, raw strings and string escapes" {
  let src = "`a\\nb\nline2` \"hi\\n\\u0041\" 0 42 13.37 1e-5 2E+10"
  let res = @syntax.lex(src)
  assert_false(res.has_errors())
  assert_contiguous_roundtrip(src, res)
  assert_eq(non_trivia_kinds(res), [
    @syntax.RawString,
    @syntax.String,
    @syntax.Number,
    @syntax.Number,
    @syntax.Number,
    @syntax.Number,
    @syntax.Number,
  ])
}

///|
test "lexes template strings with escaped braces, nested collections and raw templates" {
  let src = "a := $\"\\{42} and {{42}} and {[x | some x in xs]}\"\nb := $`raw \\{x}\n{y}`"
  let res = @syntax.lex(src)
  assert_false(res.has_errors())
  assert_contiguous_roundtrip(src, res)
  assert_eq(non_trivia_kinds(res), [
    @syntax.Ident,
    @syntax.Assign,
    @syntax.TemplateStringStart,
    @syntax.TemplateStringText,
    @syntax.TemplateExprStart,
    @syntax.LBrace,
    @syntax.Number,
    @syntax.RBrace,
    @syntax.TemplateExprEnd,
    @syntax.TemplateStringText,
    @syntax.TemplateExprStart,
    @syntax.LBrack,
    @syntax.Ident,
    @syntax.Or,
    @syntax.Some,
    @syntax.Ident,
    @syntax.In,
    @syntax.Ident,
    @syntax.RBrack,
    @syntax.TemplateExprEnd,
    @syntax.TemplateStringEnd,
    @syntax.Ident,
    @syntax.Assign,
    @syntax.RawTemplateStringStart,
    @syntax.TemplateStringText,
    @syntax.TemplateExprStart,
    @syntax.Ident,
    @syntax.TemplateExprEnd,
    @syntax.RawTemplateStringEnd,
  ])
}

///|
test "lexes nested template strings cleanly" {
  let src = "p := $\"outer {$\"inner {x}\"}\""
  let res = @syntax.lex(src)
  assert_false(res.has_errors())
  assert_contiguous_roundtrip(src, res)
  assert_eq(non_trivia_kinds(res), [
    @syntax.Ident,
    @syntax.Assign,
    @syntax.TemplateStringStart,
    @syntax.TemplateStringText,
    @syntax.TemplateExprStart,
    @syntax.TemplateStringStart,
    @syntax.TemplateStringText,
    @syntax.TemplateExprStart,
    @syntax.Ident,
    @syntax.TemplateExprEnd,
    @syntax.TemplateStringEnd,
    @syntax.TemplateExprEnd,
    @syntax.TemplateStringEnd,
  ])
}

///|
test "reports lexical diagnostics while preserving lossless round-trip" {
  let bad_cases : Array[(String, @syntax.LexErrorKind)] = [
    ("p := 01", @syntax.LeadingZeroNumber),
    ("p := \"unterminated", @syntax.UnterminatedString),
    ("p := `unterminated", @syntax.UnterminatedRawString),
    ("p := $\"unterminated", @syntax.UnterminatedTemplateString),
    ("p := $\"hello {name", @syntax.UnterminatedTemplateString),
    ("p := \"\\q\"", @syntax.InvalidEscape),
    ("p := 1e+", @syntax.InvalidNumber),
    ("p := $x", @syntax.UnexpectedCharacter),
  ]
  for pair in bad_cases {
    let (src, expected_kind) = pair
    let res = @syntax.lex(src)
    assert_contiguous_roundtrip(src, res)
    assert_true(res.has_errors(), msg=src)
    assert_eq(res.diagnostics()[0].kind(), expected_kind, msg=src)
  }
}
