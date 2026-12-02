///|
test "TextPosition rejects line or column below 1" {
  let valid = @syntax.TextPosition(line=1, column=1)
  assert_eq(valid.line(), 1)
  assert_eq(valid.column(), 1)
  assert_eq(valid.to_string(), "1:1")

  let mut failed_line = false
  try {
    let _ = @syntax.TextPosition(line=0, column=1)
  } catch {
    @syntax.InvalidPosition(line=0, column=1) => failed_line = true
    _ => fail("unexpected error")
  }
  assert_true(failed_line)

  let mut failed_col = false
  try {
    let _ = @syntax.TextPosition(line=1, column=0)
  } catch {
    @syntax.InvalidPosition(line=1, column=0) => failed_col = true
    _ => fail("unexpected error")
  }
  assert_true(failed_col)
}

///|
test "SourceSpan enforces ordering and non-negative offsets" {
  let p1 = @syntax.TextPosition(line=1, column=1)
  let p2 = @syntax.TextPosition(line=1, column=5)
  let span = @syntax.SourceSpan(start=p1, end=p2, start_offset=0, end_offset=4)
  assert_eq(span.len(), 4)
  assert_eq(span.to_string(), "1:1..1:5")
  assert_true(span.contains(span))

  let mut rejected_order = false
  try {
    let _ = @syntax.SourceSpan(start=p2, end=p1, start_offset=0, end_offset=4)
  } catch {
    @syntax.StartAfterEnd(..) => rejected_order = true
    _ => fail("unexpected error")
  }
  assert_true(rejected_order)

  let mut rejected_neg = false
  try {
    let _ = @syntax.SourceSpan(start=p1, end=p2, start_offset=-1, end_offset=4)
  } catch {
    @syntax.InvalidOffsets(..) => rejected_neg = true
    _ => fail("unexpected error")
  }
  assert_true(rejected_neg)

  let mut rejected_inv = false
  try {
    let _ = @syntax.SourceSpan(start=p1, end=p2, start_offset=5, end_offset=4)
  } catch {
    @syntax.InvalidOffsets(..) => rejected_inv = true
    _ => fail("unexpected error")
  }
  assert_true(rejected_inv)
}

///|
test "SyntaxToken enforces text length matching span and empty Eof" {
  let p1 = @syntax.TextPosition(line=1, column=1)
  let p2 = @syntax.TextPosition(line=1, column=5)
  let span = @syntax.SourceSpan(start=p1, end=p2, start_offset=0, end_offset=4)
  let tok = @syntax.SyntaxToken(kind=@syntax.Ident, text="demo", span~)
  assert_eq(tok.kind(), @syntax.Ident)
  assert_eq(tok.text(), "demo")
  assert_eq(tok.span(), span)

  let mut mismatch = false
  try {
    let _ = @syntax.SyntaxToken(kind=@syntax.Ident, text="ab", span~)
  } catch {
    @syntax.SpanTextLengthMismatch(span_len=4, text_len=2) => mismatch = true
    _ => fail("unexpected error")
  }
  assert_true(mismatch)

  let mut non_empty_eof = false
  try {
    let _ = @syntax.SyntaxToken(
      kind=@syntax.Eof,
      text="x",
      span=@syntax.SourceSpan(
        start=p1,
        end=@syntax.TextPosition(line=1, column=2),
        start_offset=0,
        end_offset=1,
      ),
    )
  } catch {
    @syntax.NonEmptyEof(text="x") => non_empty_eof = true
    _ => fail("unexpected error")
  }
  assert_true(non_empty_eof)
}

///|
test "TokenKind classifies keywords, dot keys and contextual contains" {
  assert_true(@syntax.TokenKind::If.is_keyword())
  assert_true(@syntax.TokenKind::Contains.is_keyword())
  assert_true(@syntax.TokenKind::Contains.is_var_ident())
  assert_true(@syntax.TokenKind::Ident.is_var_ident())
  assert_false(@syntax.TokenKind::If.is_var_ident())
  assert_false(@syntax.TokenKind::In.is_var_ident())
  assert_false(@syntax.TokenKind::Every.is_var_ident())
  assert_true(@syntax.TokenKind::Default.is_dot_key())
  assert_true(@syntax.TokenKind::Whitespace.is_trivia())
  assert_true(@syntax.TokenKind::Newline.is_trivia())
  assert_true(@syntax.TokenKind::Comment.is_trivia())
  assert_false(@syntax.TokenKind::Ident.is_trivia())
}
