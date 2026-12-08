///|

///|
/// Maximum nested expression or block depth permitted while parsing Rego source.
let max_nesting_depth : Int32 = 128

///|
priv struct Parser {
  tokens : ReadOnlyArray[SyntaxToken]
  mut pos : Int32
  mut depth : Int32
  mut depth_exceeded : Bool
  builder : CstBuilder
  diagnostics : Array[SyntaxDiagnostic]
}

///|
fn Parser::new(lexed : LexResult) -> Parser {
  let diagnostics = []
  for d in lexed.diagnostics() {
    diagnostics.push(
      SyntaxDiagnostic(
        kind=Lexical(d.kind()),
        span=d.span(),
        message=d.message(),
      ),
    )
  }
  {
    tokens: lexed.tokens(),
    pos: 0,
    depth: 0,
    depth_exceeded: false,
    builder: CstBuilder(),
    diagnostics,
  }
}

///|
fn Parser::enter_nesting(self : Parser) -> Bool {
  if self.depth_exceeded {
    return false
  }
  if self.depth >= max_nesting_depth {
    self.error_at_peek(
      InvalidExpression,
      "nesting depth exceeds limit of \{max_nesting_depth}",
    )
    self.depth_exceeded = true
    return false
  }
  self.depth += 1
  true
}

///|
fn Parser::leave_nesting(self : Parser) -> Unit {
  if self.depth > 0 {
    self.depth -= 1
  }
}

///|
fn Parser::at_end(self : Parser) -> Bool {
  self.depth_exceeded ||
  self.pos >= self.tokens.length() ||
  self.tokens[self.pos].kind() is Eof
}

///|
fn Parser::bump_raw(self : Parser) -> Unit {
  if self.pos < self.tokens.length() {
    self.builder.token(self.tokens[self.pos])
    self.pos += 1
  }
}

///|
/// Advances past horizontal whitespace and comments, stopping before newlines.
fn Parser::eat_inline_trivia(self : Parser) -> Unit {
  while self.pos < self.tokens.length() {
    match self.tokens[self.pos].kind() {
      Whitespace | Comment => self.bump_raw()
      _ => break
    }
  }
}

///|
/// Advances past all trivia (whitespace, newlines, and comments).
fn Parser::eat_all_trivia(self : Parser) -> Unit {
  while self.pos < self.tokens.length() {
    if self.tokens[self.pos].kind().is_trivia() {
      self.bump_raw()
    } else {
      break
    }
  }
}

///|
/// Index of the next non-trivia token at or after `from` (skipping newlines too).
fn Parser::next_non_trivia_idx(self : Parser, from : Int32) -> Int32 {
  let mut i = from
  while i < self.tokens.length() && self.tokens[i].kind().is_trivia() {
    i += 1
  }
  if i >= self.tokens.length() {
    self.tokens.length() - 1
  } else {
    i
  }
}

///|
/// Returns the kind of the `n`-th (0-based) non-trivia token ahead.
fn Parser::peek_nth_kind(self : Parser, n : Int32) -> TokenKind {
  if self.depth_exceeded {
    return Eof
  }
  let mut idx = self.pos
  let mut remaining = n
  while idx < self.tokens.length() {
    let k = self.tokens[idx].kind()
    if !k.is_trivia() {
      if remaining == 0 {
        return k
      }
      remaining -= 1
    }
    idx += 1
  }
  Eof
}

///|
fn Parser::peek_kind(self : Parser) -> TokenKind {
  self.peek_nth_kind(0)
}

///|
fn Parser::peek_token(self : Parser) -> SyntaxToken {
  let idx = self.next_non_trivia_idx(self.pos)
  self.tokens[idx]
}

///|
/// Whether a newline appears between `self.pos` and the next non-trivia token.
fn Parser::has_newline_ahead(self : Parser) -> Bool {
  let mut i = self.pos
  while i < self.tokens.length() {
    match self.tokens[i].kind() {
      Newline => return true
      Whitespace | Comment => i += 1
      _ => return false
    }
  }
  false
}

///|
/// Whether the next non-trivia token is a keyword immediately followed by `.`
/// with no intervening trivia (OPA `keywordrefs`: e.g. `if.foo`, `not.bar`).
fn Parser::is_keyword_ref_start(self : Parser) -> Bool {
  let idx = self.next_non_trivia_idx(self.pos)
  if idx + 1 < self.tokens.length() {
    self.tokens[idx].kind().is_keyword() && self.tokens[idx + 1].kind() is Dot
  } else {
    false
  }
}

///|
/// Whether the next non-trivia token is `set` followed immediately by `(`.
fn Parser::is_empty_set_ahead(self : Parser) -> Bool {
  let idx = self.next_non_trivia_idx(self.pos)
  if idx < self.tokens.length() &&
    self.tokens[idx].kind() is Ident &&
    self.tokens[idx].text() == "set" {
    let lparen = self.next_non_trivia_idx(idx + 1)
    if lparen < self.tokens.length() && self.tokens[lparen].kind() is LParen {
      let rparen = self.next_non_trivia_idx(lparen + 1)
      if rparen < self.tokens.length() && self.tokens[rparen].kind() is RParen {
        return true
      }
    }
  }
  false
}

///|
fn Parser::error(
  self : Parser,
  kind : SyntaxDiagnosticKind,
  span : SourceSpan,
  message : String,
) -> Unit {
  if self.depth_exceeded {
    return
  }
  self.diagnostics.push(SyntaxDiagnostic(kind~, span~, message~))
}

///|
fn Parser::error_at_peek(
  self : Parser,
  kind : SyntaxDiagnosticKind,
  message : String,
) -> Unit {
  self.error(kind, self.peek_token().span(), message)
}

///|
/// Consumes trivia (newlines allowed) then bumps the next token if it matches `kind`.
fn Parser::eat(self : Parser, kind : TokenKind) -> Bool {
  if self.peek_kind() == kind {
    self.eat_all_trivia()
    self.bump_raw()
    true
  } else {
    false
  }
}

///|
/// Consumes only inline trivia (not crossing a newline) and bumps `kind` if present.
fn Parser::eat_same_line(self : Parser, kind : TokenKind) -> Bool {
  if !self.has_newline_ahead() && self.peek_kind() == kind {
    self.eat_inline_trivia()
    self.bump_raw()
    true
  } else {
    false
  }
}

///|
fn Parser::expect(
  self : Parser,
  kind : TokenKind,
  diag_kind : SyntaxDiagnosticKind,
  message : String,
) -> Bool {
  if self.eat(kind) {
    true
  } else {
    self.error_at_peek(diag_kind, message)
    false
  }
}

///|
/// Wraps unexpected tokens in an `Error` node until a synchronization point.
/// Guarantees at least one token is consumed unless positioned at `stop_at` or `Eof`.
fn Parser::recover_to_stmt_end(self : Parser, stop_at : TokenKind) -> Unit {
  let _ = self.builder.start_node(Error)
  let mut advanced = false
  while !self.at_end() {
    let k = self.tokens[self.pos].kind()
    if k == stop_at || k is Newline || k is Semicolon || k is Eof {
      break
    }
    self.bump_raw()
    advanced = true
  }
  if !advanced && !self.at_end() {
    let k = self.tokens[self.pos].kind()
    if k != stop_at && k != Eof {
      self.bump_raw()
    }
  }
  self.builder.finish_node()
}

///|
/// Wraps unexpected top-level tokens up to the next newline or EOF.
fn Parser::recover_to_line_end(self : Parser) -> Unit {
  let _ = self.builder.start_node(Error)
  while !self.at_end() {
    match self.tokens[self.pos].kind() {
      Newline | Eof => break
      _ => self.bump_raw()
    }
  }
  self.builder.finish_node()
}

// ---------------------------------------------------------------------------
// Module & top-level declarations
// ---------------------------------------------------------------------------

///|
/// Parses a Rego v1 module into a lossless CST and diagnostics.
pub fn parse_module_cst(source : String) -> ParseResult {
  let lexed = lex(source)
  let p = Parser::new(lexed)
  let _ = p.builder.start_node(Module)
  p.eat_all_trivia()

  let mut saw_package = false
  if p.peek_kind() is Package && !p.is_keyword_ref_start() {
    p.parse_package_decl()
    saw_package = true
  } else if !p.at_end() {
    p.error_at_peek(
      MissingPackage,
      "expected `package` declaration at start of module",
    )
  }

  while !p.at_end() {
    p.eat_all_trivia()
    if p.at_end() {
      break
    }
    if p.peek_kind() is Semicolon {
      p.bump_raw()
      continue
    }
    let before = p.pos
    match p.peek_kind() {
      Package if !p.is_keyword_ref_start() =>
        if saw_package {
          p.error_at_peek(DuplicatePackage, "duplicate `package` declaration")
          p.parse_package_decl()
        } else {
          p.parse_package_decl()
          saw_package = true
        }
      Import if !p.is_keyword_ref_start() => p.parse_import_decl()
      Default if !p.is_keyword_ref_start() => p.parse_default_rule()
      _ => p.parse_rule()
    }
    if p.pos == before {
      p.error_at_peek(UnexpectedToken, "unexpected token at top level")
      p.recover_to_line_end()
    }
  }
  p.eat_all_trivia()
  while p.pos < p.tokens.length() {
    p.bump_raw()
  }
  p.builder.finish_node()
  let root = p.builder.build(SourceSpan::empty_at_start())
  ParseResult(root~, diagnostics=p.diagnostics)
}

///|
/// Parses a standalone Rego v1 query (no `package` header) into a lossless CST.
pub fn parse_query_cst(source : String) -> ParseResult {
  let lexed = lex(source)
  let p = Parser::new(lexed)
  let _ = p.builder.start_node(Query)
  p.eat_all_trivia()
  while !p.at_end() {
    p.eat_all_trivia()
    if p.at_end() {
      break
    }
    if p.peek_kind() is Semicolon {
      p.bump_raw()
      continue
    }
    if p.peek_kind() is Package && !p.is_keyword_ref_start() {
      p.error_at_peek(
        UnexpectedPackageInQuery,
        "`package` declaration is not allowed in a standalone query",
      )
      p.recover_to_stmt_end(Eof)
      continue
    }
    let before = p.pos
    p.parse_expr()
    if p.pos == before {
      p.error_at_peek(InvalidExpression, "expected expression in query")
      p.recover_to_stmt_end(Eof)
    }
    p.eat_inline_trivia()
    if p.peek_kind() is Semicolon && !p.has_newline_ahead() {
      p.bump_raw()
    }
  }
  p.eat_all_trivia()
  while p.pos < p.tokens.length() {
    p.bump_raw()
  }
  p.builder.finish_node()
  let root = p.builder.build(SourceSpan::empty_at_start())
  ParseResult(root~, diagnostics=p.diagnostics)
}

///|
/// Parses a package or import reference path (`a.b.c` or `a["b-c"].d`).
/// Accepts keywords in any dot segment and as the head.
fn Parser::parse_path_ref(self : Parser) -> Bool {
  self.eat_all_trivia()
  let k = self.peek_kind()
  if !k.is_dot_key() {
    self.error_at_peek(ExpectedToken, "expected package or import path")
    return false
  }
  let _ = self.builder.start_node(Ref)
  let _ = self.builder.start_node(Var)
  self.bump_raw()
  self.builder.finish_node()
  while !self.at_end() && !self.has_newline_ahead() {
    if self.peek_kind() is Dot {
      let _ = self.builder.start_node(RefDot)
      self.eat_inline_trivia()
      self.bump_raw() // '.'
      self.eat_inline_trivia()
      if self.peek_kind().is_dot_key() {
        self.bump_raw()
      } else {
        self.error_at_peek(ExpectedToken, "expected identifier after `.`")
      }
      self.builder.finish_node()
    } else if self.peek_kind() is LBrack {
      let _ = self.builder.start_node(RefBracket)
      self.eat_inline_trivia()
      self.bump_raw() // '['
      self.eat_all_trivia()
      let _ = self.parse_infix_term(false, true)
      let _ = self.expect(
        RBrack,
        UnclosedDelimiter,
        "expected `]` to close bracket path segment",
      )
      self.builder.finish_node()
    } else {
      break
    }
  }
  self.builder.finish_node()
  true
}

///|
fn Parser::parse_package_decl(self : Parser) -> Unit {
  let _ = self.builder.start_node(PackageDecl)
  self.eat_all_trivia()
  self.bump_raw() // 'package'
  let _ = self.parse_path_ref()
  self.builder.finish_node()
}

///|
fn Parser::parse_import_decl(self : Parser) -> Unit {
  let _ = self.builder.start_node(ImportDecl)
  self.eat_all_trivia()
  self.bump_raw() // 'import'
  let _ = self.parse_path_ref()
  if self.eat_same_line(As) {
    let _ = self.builder.start_node(ImportAlias)
    self.eat_inline_trivia()
    if self.peek_kind().is_var_ident() {
      self.bump_raw()
    } else {
      self.error_at_peek(ExpectedToken, "expected alias identifier after `as`")
    }
    self.builder.finish_node()
  }
  self.builder.finish_node()
}

///|
fn Parser::parse_default_rule(self : Parser) -> Unit {
  let _ = self.builder.start_node(DefaultRule)
  self.eat_all_trivia()
  self.bump_raw() // 'default'
  self.eat_all_trivia()
  let _ = self.parse_rule_head_ref()
  // Optional function default args: `default f(_, _) := 0`
  if !self.has_newline_ahead() && self.peek_kind() is LParen {
    self.parse_rule_args()
  }
  self.eat_all_trivia()
  if self.peek_kind() is Assign || self.peek_kind() is Unify {
    let _ = self.builder.start_node(RuleValue)
    self.bump_raw()
    self.eat_all_trivia()
    if !self.parse_infix_term(false, true) {
      self.error_at_peek(
        InvalidRuleHead,
        "expected value term in `default` rule",
      )
    }
    self.builder.finish_node()
  } else {
    self.error_at_peek(ExpectedToken, "expected `:=` or `=` in `default` rule")
  }
  self.builder.finish_node()
}

///|
/// Parses the head reference of a rule (`p`, `p.q.r`, `p.q[k]`, `if.foo`, etc.).
/// Returns whether the ref ended with a `[...]` bracket segment.
fn Parser::parse_rule_head_ref(self : Parser) -> Bool {
  self.eat_all_trivia()
  let k = self.peek_kind()
  if !k.is_var_ident() && !self.is_keyword_ref_start() {
    if k.is_keyword() {
      self.error_at_peek(
        ReservedKeywordAsVar,
        "reserved keyword cannot be used as a rule name",
      )
    } else {
      self.error_at_peek(InvalidRuleHead, "expected rule name")
    }
    return false
  }
  let _ = self.builder.start_node(RuleHeadRef)
  let _ = self.builder.start_node(Var)
  self.bump_raw()
  self.builder.finish_node()
  let mut ended_with_bracket = false
  while !self.at_end() && !self.has_newline_ahead() {
    if self.peek_kind() is Dot {
      ended_with_bracket = false
      let _ = self.builder.start_node(RefDot)
      self.eat_inline_trivia()
      self.bump_raw() // '.'
      self.eat_inline_trivia()
      if self.peek_kind().is_dot_key() {
        self.bump_raw()
      } else {
        self.error_at_peek(ExpectedToken, "expected identifier after `.`")
      }
      self.builder.finish_node()
    } else if self.peek_kind() is LBrack {
      ended_with_bracket = true
      let _ = self.builder.start_node(RefBracket)
      self.eat_inline_trivia()
      self.bump_raw() // '['
      self.eat_all_trivia()
      if !self.parse_infix_term(false, true) {
        self.error_at_peek(
          InvalidExpression,
          "expected key term inside `[...]`",
        )
      }
      let _ = self.expect(
        RBrack,
        UnclosedDelimiter,
        "expected `]` after rule head key",
      )
      self.builder.finish_node()
    } else {
      break
    }
  }
  self.builder.finish_node()
  ended_with_bracket
}

///|
fn Parser::parse_rule_args(self : Parser) -> Unit {
  let _ = self.builder.start_node(RuleArgs)
  self.eat_inline_trivia()
  self.bump_raw() // '('
  self.eat_all_trivia()
  while !self.at_end() && self.peek_kind() != RParen {
    let before = self.pos
    if !self.parse_infix_term(false, true) {
      self.error_at_peek(InvalidExpression, "expected function parameter")
      self.recover_to_stmt_end(RParen)
      break
    }
    self.eat_all_trivia()
    if self.peek_kind() is Comma {
      self.bump_raw()
      self.eat_all_trivia()
    } else {
      break
    }
    if self.pos == before {
      break
    }
  }
  let _ = self.expect(
    RParen,
    UnclosedDelimiter,
    "expected `)` after function parameters",
  )
  self.builder.finish_node()
}

///|
fn Parser::parse_rule(self : Parser) -> Unit {
  let _ = self.builder.start_node(Rule)
  let _ = self.builder.start_node(RuleHead)
  let start_pos = self.pos
  let ended_with_bracket = self.parse_rule_head_ref()
  if self.pos == start_pos {
    self.builder.finish_node() // RuleHead
    self.recover_to_line_end()
    self.builder.finish_node() // Rule
    return
  }

  // Optional function parameters: `f(x, y)`
  let mut is_fn = false
  if !self.has_newline_ahead() && self.peek_kind() is LParen {
    is_fn = true
    self.parse_rule_args()
  }

  // Head suffix: `contains <term>`, `:= <term>`, `= <term>`, or bare boolean
  let mut has_value = false
  let mut has_contains = false
  if !is_fn && !self.has_newline_ahead() && self.peek_kind() is Contains {
    has_contains = true
    let _ = self.builder.start_node(RuleContainsKey)
    self.eat_inline_trivia()
    self.bump_raw() // 'contains'
    self.eat_all_trivia()
    if !self.parse_infix_term(false, true) {
      self.error_at_peek(
        InvalidRuleHead,
        "expected element term after `contains`",
      )
    }
    self.builder.finish_node()
  } else if !self.has_newline_ahead() &&
    (self.peek_kind() is Assign || self.peek_kind() is Unify) {
    has_value = true
    let _ = self.builder.start_node(RuleValue)
    self.eat_inline_trivia()
    self.bump_raw() // ':=' or '='
    self.eat_all_trivia()
    if !self.parse_infix_term(false, true) {
      self.error_at_peek(InvalidRuleHead, "expected rule value term")
    }
    self.builder.finish_node()
  }
  self.builder.finish_node() // RuleHead

  // Optional `if` body (either `{ ... }` or single expression on same/next line)
  let mut has_body = false
  if self.eat_same_line(If) {
    has_body = true
    self.parse_if_body()
  } else if !self.has_newline_ahead() && self.peek_kind() is LBrace {
    // Strict Rego v1 rejection: v0 rule body without `if` (or partial set without `contains`)
    if ended_with_bracket && !has_value && !has_contains && !is_fn {
      self.error_at_peek(
        MissingContainsKeyword,
        "Rego v1 partial set rules require `contains` and `if` keywords",
      )
    } else {
      self.error_at_peek(
        MissingIfKeyword,
        "Rego v1 rules require `if` keyword before rule body",
      )
    }
    has_body = true
    self.parse_rule_body()
  } else if !has_value && !has_contains {
    // Bare head with neither value, `contains`, nor `if`
    self.error_at_peek(
      MissingIfKeyword,
      "expected `:=`, `=`, `contains` or `if` in rule",
    )
  }

  // Optional `else` chains (allowed on complete/function rules with a body)
  if has_body {
    while !self.at_end() {
      let next_k = self.peek_kind()
      if next_k is Else && !self.is_keyword_ref_start() {
        self.parse_else_branch()
      } else {
        break
      }
    }
  }
  self.builder.finish_node() // Rule
}

///|
/// Lookahead helper: checks whether an upcoming `{` begins a brace collection
/// or comprehension (e.g. `if {x: i | ...}`, `if {}`, `if {1, 2}`) rather than
/// a statement body `{ expr; ... }`.
fn Parser::lbrace_is_collection_or_comprehension(self : Parser) -> Bool {
  let mut idx = self.next_non_trivia_idx(self.pos)
  guard idx < self.tokens.length() && self.tokens[idx].kind() is LBrace else {
    return false
  }
  idx += 1
  let mut depth = 0
  while idx < self.tokens.length() {
    match self.tokens[idx].kind() {
      LParen | LBrack | LBrace | TemplateExprStart => depth += 1
      RParen | RBrack | TemplateExprEnd =>
        if depth == 0 {
          return false
        } else {
          depth -= 1
        }
      RBrace => if depth == 0 { return false } else { depth -= 1 }
      Colon | Or | Comma if depth == 0 => return true
      Assign | Unify | Semicolon | Newline | If | Some | Every | Not | Eof if depth ==
        0 => return false
      _ => ()
    }
    idx += 1
  }
  false
}

///|
/// Parses either a braced `{ ... }` body or a single-expression `if <expr>` body.
fn Parser::parse_if_body(self : Parser) -> Unit {
  if self.peek_kind() is LBrace && !self.lbrace_is_collection_or_comprehension() {
    self.parse_rule_body()
  } else {
    let _ = self.builder.start_node(RuleBody)
    self.eat_all_trivia()
    let before = self.pos
    self.parse_expr()
    if self.pos == before {
      self.error_at_peek(
        InvalidExpression,
        "expected expression or `{ ... }` after `if`",
      )
    }
    self.builder.finish_node()
  }
}

///|
fn Parser::parse_else_branch(self : Parser) -> Unit {
  let _ = self.builder.start_node(ElseBranch)
  self.eat_all_trivia()
  self.bump_raw() // 'else'
  let mut has_val = false
  if !self.has_newline_ahead() &&
    (self.peek_kind() is Assign || self.peek_kind() is Unify) {
    has_val = true
    let _ = self.builder.start_node(RuleValue)
    self.eat_inline_trivia()
    self.bump_raw() // ':=' or '='
    self.eat_all_trivia()
    if !self.parse_infix_term(false, true) {
      self.error_at_peek(InvalidRuleHead, "expected value term after `else`")
    }
    self.builder.finish_node()
  }
  if self.eat_same_line(If) {
    self.parse_if_body()
  } else if !self.has_newline_ahead() && self.peek_kind() is LBrace {
    self.error_at_peek(
      MissingIfKeyword,
      "Rego v1 `else` blocks require `if` keyword before `{`",
    )
    self.parse_rule_body()
  } else if !has_val {
    self.error_at_peek(ExpectedToken, "expected `:=`, `=` or `if` after `else`")
  }
  self.builder.finish_node()
}

///|
fn Parser::parse_rule_body(self : Parser) -> Unit {
  if !self.enter_nesting() {
    return
  }
  let _ = self.builder.start_node(RuleBody)
  self.eat_all_trivia()
  if !self.eat(LBrace) {
    self.error_at_peek(ExpectedToken, "expected `{` to start rule body")
    self.builder.finish_node()
    self.leave_nesting()
    return
  }
  self.parse_body_stmts(RBrace)
  let _ = self.expect(
    RBrace,
    UnclosedDelimiter,
    "expected `}` to close rule body",
  )
  self.builder.finish_node()
  self.leave_nesting()
}

///|
/// Parses a sequence of `;` or newline separated expressions up to `closing`.
fn Parser::parse_body_stmts(self : Parser, closing : TokenKind) -> Unit {
  while !self.at_end() {
    self.eat_all_trivia()
    if self.at_end() || self.peek_kind() == closing {
      break
    }
    if self.peek_kind() is Semicolon {
      self.bump_raw()
      continue
    }
    let before = self.pos
    self.parse_expr()
    if self.pos == before {
      self.error_at_peek(InvalidExpression, "expected expression in body")
      self.recover_to_stmt_end(closing)
    }
    self.eat_inline_trivia()
    if !self.has_newline_ahead() && self.peek_kind() is Semicolon {
      self.bump_raw()
    }
  }
}

// ---------------------------------------------------------------------------
// Expressions & modifiers
// ---------------------------------------------------------------------------

///|
fn Parser::parse_expr(self : Parser) -> Unit {
  self.eat_all_trivia()
  let _ = self.builder.start_node(Expr)
  let k = self.peek_kind()
  if k is Not && !self.is_keyword_ref_start() {
    self.parse_not_expr()
  } else if k is Some && !self.is_keyword_ref_start() {
    self.parse_some_expr()
  } else if k is Every && !self.is_keyword_ref_start() {
    self.parse_every_expr()
  } else {
    let cp = self.builder.checkpoint()
    if self.parse_infix_term(true, true) {
      if !self.has_newline_ahead() &&
        (self.peek_kind() is Assign || self.peek_kind() is Unify) {
        let is_assign = self.peek_kind() is Assign
        self.builder.start_node_at(
          cp,
          if is_assign {
            AssignExpr
          } else {
            UnifyExpr
          },
        )
        self.eat_inline_trivia()
        self.bump_raw() // ':=' or '='
        self.eat_all_trivia()
        if !self.parse_infix_term(true, true) {
          self.error_at_peek(
            InvalidExpression,
            if is_assign {
              "expected right-hand side after `:=`"
            } else {
              "expected right-hand side after `=`"
            },
          )
        }
        self.builder.finish_node()
      }
    }
  }
  // Trailing `with <ref> as <term>` modifiers (allowed across newlines in OPA v1)
  while !self.at_end() &&
        self.peek_kind() is With &&
        !self.is_keyword_ref_start() {
    self.parse_with_modifier()
  }
  self.builder.finish_node()
}

///|
fn Parser::parse_not_expr(self : Parser) -> Unit {
  let _ = self.builder.start_node(NotExpr)
  self.eat_all_trivia()
  self.bump_raw() // 'not'
  self.eat_all_trivia()
  let cp = self.builder.checkpoint()
  if self.parse_infix_term(true, true) {
    if !self.has_newline_ahead() &&
      (self.peek_kind() is Assign || self.peek_kind() is Unify) {
      let is_assign = self.peek_kind() is Assign
      self.builder.start_node_at(
        cp,
        if is_assign {
          AssignExpr
        } else {
          UnifyExpr
        },
      )
      self.eat_inline_trivia()
      self.bump_raw()
      self.eat_all_trivia()
      if !self.parse_infix_term(true, true) {
        self.error_at_peek(
          InvalidExpression,
          "expected right-hand side in negated expression",
        )
      }
      self.builder.finish_node()
    }
  } else {
    self.error_at_peek(InvalidExpression, "expected expression after `not`")
  }
  self.builder.finish_node()
}

///|
/// Lookahead helper: determines whether `some ...` uses `in` (membership form)
/// before a statement boundary (`Newline`, `;`, `}`, `]`, `)`, `Eof`).
fn Parser::some_has_in_ahead(self : Parser) -> Bool {
  let mut idx = self.next_non_trivia_idx(self.pos)
  // Skip `some`
  idx += 1
  let mut depth = 0
  while idx < self.tokens.length() {
    match self.tokens[idx].kind() {
      LParen | LBrack | LBrace | TemplateExprStart => depth += 1
      RParen | RBrack | RBrace | TemplateExprEnd =>
        if depth == 0 {
          return false
        } else {
          depth -= 1
        }
      In if depth == 0 => return true
      Newline | Semicolon | Eof if depth == 0 => return false
      _ => ()
    }
    idx += 1
  }
  false
}

///|
fn Parser::parse_some_expr(self : Parser) -> Unit {
  if !self.enter_nesting() {
    return
  }
  if self.some_has_in_ahead() {
    let _ = self.builder.start_node(SomeIn)
    self.eat_all_trivia()
    self.bump_raw() // 'some'
    self.eat_all_trivia()
    if !self.parse_term_relation(true) {
      self.error_at_peek(
        InvalidExpression,
        "expected variable or term after `some`",
      )
    }
    if self.eat(Comma) {
      self.eat_all_trivia()
      if !self.parse_term_relation(true) {
        self.error_at_peek(InvalidExpression, "expected value term after `,`")
      }
    }
    let _ = self.expect(In, ExpectedToken, "expected `in` in `some ... in`")
    self.eat_all_trivia()
    if !self.parse_infix_term(false, true) {
      self.error_at_peek(
        InvalidExpression,
        "expected collection term after `in`",
      )
    }
    self.builder.finish_node()
  } else {
    let _ = self.builder.start_node(SomeDecl)
    self.eat_all_trivia()
    self.bump_raw() // 'some'
    self.eat_all_trivia()
    let mut parsed_any = false
    while !self.at_end() {
      if self.peek_kind().is_var_ident() {
        let _ = self.builder.start_node(Var)
        self.eat_all_trivia()
        self.bump_raw()
        self.builder.finish_node()
        parsed_any = true
      } else {
        self.error_at_peek(
          ExpectedToken,
          "expected variable identifier in `some` declaration",
        )
        break
      }
      if self.eat_same_line(Comma) {
        self.eat_all_trivia()
      } else {
        break
      }
    }
    if !parsed_any {
      self.error_at_peek(
        ExpectedToken,
        "expected at least one variable in `some` declaration",
      )
    }
    self.builder.finish_node()
  }
  self.leave_nesting()
}

///|
fn Parser::parse_every_expr(self : Parser) -> Unit {
  let _ = self.builder.start_node(EveryExpr)
  self.eat_all_trivia()
  self.bump_raw() // 'every'
  self.eat_all_trivia()
  if self.peek_kind().is_var_ident() {
    let _ = self.builder.start_node(Var)
    self.bump_raw()
    self.builder.finish_node()
  } else {
    self.error_at_peek(ExpectedToken, "expected variable after `every`")
  }
  if self.eat(Comma) {
    self.eat_all_trivia()
    if self.peek_kind().is_var_ident() {
      let _ = self.builder.start_node(Var)
      self.bump_raw()
      self.builder.finish_node()
    } else {
      self.error_at_peek(
        ExpectedToken,
        "expected value variable after `,` in `every`",
      )
    }
  }
  let _ = self.expect(In, ExpectedToken, "expected `in` in `every` expression")
  self.eat_all_trivia()
  if !self.parse_infix_term(false, true) {
    self.error_at_peek(
      InvalidExpression,
      "expected domain term after `in` in `every`",
    )
  }
  self.parse_rule_body()
  self.builder.finish_node()
}

///|
fn Parser::parse_with_modifier(self : Parser) -> Unit {
  let _ = self.builder.start_node(WithModifier)
  self.eat_all_trivia()
  self.bump_raw() // 'with'
  self.eat_all_trivia()
  let _ = self.parse_path_ref()
  let _ = self.expect(As, ExpectedToken, "expected `as` in `with` modifier")
  self.eat_all_trivia()
  if !self.parse_infix_term(false, true) {
    self.error_at_peek(
      InvalidExpression,
      "expected replacement term after `as` in `with` modifier",
    )
  }
  self.builder.finish_node()
}

// ---------------------------------------------------------------------------
// Pratt / precedence-climbing expression & term parser
// ---------------------------------------------------------------------------

///|
/// Lookahead: checks whether `lhs , rhs in ...` appears at the current comma.
fn Parser::comma_leads_to_in(self : Parser) -> Bool {
  let mut idx = self.next_non_trivia_idx(self.pos)
  guard self.tokens[idx].kind() is Comma else { return false }
  idx += 1
  let mut depth = 0
  while idx < self.tokens.length() {
    match self.tokens[idx].kind() {
      LParen | LBrack | LBrace | TemplateExprStart => depth += 1
      RParen | RBrack | RBrace | TemplateExprEnd =>
        if depth == 0 {
          return false
        } else {
          depth -= 1
        }
      In if depth == 0 => return true
      Comma | Semicolon | Newline | Assign | Unify | Eof if depth == 0 =>
        return false
      _ => ()
    }
    idx += 1
  }
  false
}

///|
fn Parser::parse_infix_term(
  self : Parser,
  allow_kv_in : Bool,
  allow_union : Bool,
) -> Bool {
  if !self.enter_nesting() {
    return false
  }
  let ok = self.parse_term_in(allow_kv_in, allow_union)
  self.leave_nesting()
  ok
}

///|
/// Level 2: `lhs in rhs` and (when `allow_kv_in`) `k, v in rhs`.
fn Parser::parse_term_in(
  self : Parser,
  allow_kv_in : Bool,
  allow_union : Bool,
) -> Bool {
  self.eat_all_trivia()
  let cp = self.builder.checkpoint()
  if !self.parse_term_relation(allow_union) {
    return false
  }
  if allow_kv_in &&
    !self.has_newline_ahead() &&
    self.peek_kind() is Comma &&
    self.comma_leads_to_in() {
    self.builder.start_node_at(cp, InExpr)
    self.eat_inline_trivia()
    self.bump_raw() // ','
    self.eat_all_trivia()
    if !self.parse_term_relation(allow_union) {
      self.error_at_peek(
        InvalidExpression,
        "expected second operand before `in`",
      )
    }
    let _ = self.expect(In, ExpectedToken, "expected `in`")
    self.eat_all_trivia()
    if !self.parse_term_relation(true) {
      self.error_at_peek(
        InvalidExpression,
        "expected collection operand after `in`",
      )
    }
    self.builder.finish_node()
  }
  while !self.has_newline_ahead() &&
        self.peek_kind() is In &&
        !self.is_keyword_ref_start() {
    self.builder.start_node_at(cp, InExpr)
    self.eat_inline_trivia()
    self.bump_raw() // 'in'
    self.eat_all_trivia()
    if !self.parse_term_relation(true) {
      self.error_at_peek(
        InvalidExpression,
        "expected collection operand after `in`",
      )
    }
    self.builder.finish_node()
  }
  true
}

///|
/// Level 3: `==`, `!=`, `<`, `>`, `<=`, `>=`.
fn Parser::parse_term_relation(self : Parser, allow_union : Bool) -> Bool {
  let cp = self.builder.checkpoint()
  if !self.parse_term_or(allow_union) {
    return false
  }
  while !self.has_newline_ahead() {
    match self.peek_kind() {
      Equal | Neq | Lt | Gt | Lte | Gte => {
        self.builder.start_node_at(cp, BinaryExpr)
        self.eat_inline_trivia()
        self.bump_raw()
        self.eat_all_trivia()
        if !self.parse_term_or(allow_union) {
          self.error_at_peek(
            InvalidExpression,
            "expected right-hand operand after comparison operator",
          )
        }
        self.builder.finish_node()
      }
      _ => break
    }
  }
  true
}

///|
/// Level 4: `|` (set union), disabled in comprehension head positions.
fn Parser::parse_term_or(self : Parser, allow_union : Bool) -> Bool {
  let cp = self.builder.checkpoint()
  if !self.parse_term_and() {
    return false
  }
  if !allow_union {
    return true
  }
  while !self.has_newline_ahead() && self.peek_kind() is Or {
    self.builder.start_node_at(cp, BinaryExpr)
    self.eat_inline_trivia()
    self.bump_raw() // '|'
    self.eat_all_trivia()
    if !self.parse_term_and() {
      self.error_at_peek(
        InvalidExpression,
        "expected right-hand operand after `|`",
      )
    }
    self.builder.finish_node()
  }
  true
}

///|
/// Level 5: `&` (set intersection).
fn Parser::parse_term_and(self : Parser) -> Bool {
  let cp = self.builder.checkpoint()
  if !self.parse_term_add() {
    return false
  }
  while !self.has_newline_ahead() && self.peek_kind() is And {
    self.builder.start_node_at(cp, BinaryExpr)
    self.eat_inline_trivia()
    self.bump_raw() // '&'
    self.eat_all_trivia()
    if !self.parse_term_add() {
      self.error_at_peek(
        InvalidExpression,
        "expected right-hand operand after `&`",
      )
    }
    self.builder.finish_node()
  }
  true
}

///|
/// Level 6: `+`, `-`.
fn Parser::parse_term_add(self : Parser) -> Bool {
  let cp = self.builder.checkpoint()
  if !self.parse_term_mul() {
    return false
  }
  while !self.has_newline_ahead() {
    match self.peek_kind() {
      Add | Sub => {
        self.builder.start_node_at(cp, BinaryExpr)
        self.eat_inline_trivia()
        self.bump_raw()
        self.eat_all_trivia()
        if !self.parse_term_mul() {
          self.error_at_peek(
            InvalidExpression,
            "expected right-hand operand after `+` or `-`",
          )
        }
        self.builder.finish_node()
      }
      _ => break
    }
  }
  true
}

///|
/// Level 7: `*`, `/`, `%`.
fn Parser::parse_term_mul(self : Parser) -> Bool {
  let cp = self.builder.checkpoint()
  if !self.parse_term_unary() {
    return false
  }
  while !self.has_newline_ahead() {
    match self.peek_kind() {
      Mul | Quo | Rem => {
        self.builder.start_node_at(cp, BinaryExpr)
        self.eat_inline_trivia()
        self.bump_raw()
        self.eat_all_trivia()
        if !self.parse_term_unary() {
          self.error_at_peek(
            InvalidExpression,
            "expected right-hand operand after `*`, `/` or `%`",
          )
        }
        self.builder.finish_node()
      }
      _ => break
    }
  }
  true
}

///|
/// Level 8: unary `-` and primary + postfix reference/call chains.
fn Parser::parse_term_unary(self : Parser) -> Bool {
  self.eat_all_trivia()
  if self.peek_kind() is Sub {
    if !self.enter_nesting() {
      return false
    }
    let _ = self.builder.start_node(UnaryExpr)
    self.bump_raw() // '-'
    self.eat_inline_trivia()
    if !self.parse_term_unary() {
      self.error_at_peek(InvalidExpression, "expected term after unary `-`")
    }
    self.builder.finish_node()
    self.leave_nesting()
    return true
  }
  self.parse_term_postfix()
}

///|
fn Parser::parse_term_postfix(self : Parser) -> Bool {
  self.eat_all_trivia()
  let cp = self.builder.checkpoint()
  if !self.parse_primary_term() {
    return false
  }
  // Postfix chain: `.dot_key`, `[term]`, `(args)` on the same line
  let mut in_ref = false
  while !self.at_end() && !self.has_newline_ahead() {
    match self.peek_kind() {
      Dot => {
        if !in_ref {
          self.builder.start_node_at(cp, Ref)
          in_ref = true
        }
        let _ = self.builder.start_node(RefDot)
        self.eat_inline_trivia()
        self.bump_raw() // '.'
        self.eat_inline_trivia()
        if self.peek_kind().is_dot_key() {
          self.bump_raw()
        } else {
          self.error_at_peek(ExpectedToken, "expected identifier after `.`")
        }
        self.builder.finish_node()
      }
      LBrack => {
        if !in_ref {
          self.builder.start_node_at(cp, Ref)
          in_ref = true
        }
        let _ = self.builder.start_node(RefBracket)
        self.eat_inline_trivia()
        self.bump_raw() // '['
        self.eat_all_trivia()
        if !self.parse_infix_term(false, true) {
          self.error_at_peek(
            InvalidExpression,
            "expected index term inside `[...]`",
          )
        }
        let _ = self.expect(
          RBrack,
          UnclosedDelimiter,
          "expected `]` to close index",
        )
        self.builder.finish_node()
      }
      LParen => {
        if in_ref {
          self.builder.finish_node() // close Ref before wrapping CallExpr
          in_ref = false
        }
        self.builder.start_node_at(cp, CallExpr)
        self.parse_arg_list()
        self.builder.finish_node()
      }
      _ => break
    }
  }
  if in_ref {
    self.builder.finish_node()
  }
  true
}

///|
fn Parser::parse_arg_list(self : Parser) -> Unit {
  let _ = self.builder.start_node(ArgList)
  self.eat_inline_trivia()
  self.bump_raw() // '('
  self.eat_all_trivia()
  while !self.at_end() && self.peek_kind() != RParen {
    let before = self.pos
    if !self.parse_infix_term(false, true) {
      self.error_at_peek(InvalidExpression, "expected call argument")
      self.recover_to_stmt_end(RParen)
      break
    }
    self.eat_all_trivia()
    if self.peek_kind() is Comma {
      self.bump_raw()
      self.eat_all_trivia()
    } else {
      break
    }
    if self.pos == before {
      break
    }
  }
  let _ = self.expect(
    RParen,
    UnclosedDelimiter,
    "expected `)` after call arguments",
  )
  self.builder.finish_node()
}

///|
fn Parser::parse_primary_term(self : Parser) -> Bool {
  self.eat_all_trivia()
  let k = self.peek_kind()
  if self.is_empty_set_ahead() {
    let _ = self.builder.start_node(EmptySet)
    self.bump_raw() // 'set'
    self.eat_all_trivia()
    self.bump_raw() // '('
    self.eat_all_trivia()
    self.bump_raw() // ')'
    self.builder.finish_node()
    return true
  }
  if self.is_keyword_ref_start() {
    let _ = self.builder.start_node(Var)
    self.bump_raw()
    self.builder.finish_node()
    return true
  }
  match k {
    Null | True | False | Number | String | RawString => {
      let _ = self.builder.start_node(Literal)
      self.bump_raw()
      self.builder.finish_node()
      true
    }
    Ident | Contains => {
      let _ = self.builder.start_node(Var)
      self.bump_raw()
      self.builder.finish_node()
      true
    }
    TemplateStringStart | RawTemplateStringStart => {
      self.parse_template_string()
      true
    }
    LParen => {
      let _ = self.builder.start_node(ParenTerm)
      self.bump_raw() // '('
      self.eat_all_trivia()
      if !self.parse_infix_term(true, true) {
        self.error_at_peek(
          InvalidExpression,
          "expected expression inside parentheses",
        )
      }
      let _ = self.expect(
        RParen,
        UnclosedDelimiter,
        "expected `)` to close parenthesized term",
      )
      self.builder.finish_node()
      true
    }
    LBrack => {
      self.parse_array_or_comprehension()
      true
    }
    LBrace => {
      self.parse_brace_collection_or_comprehension()
      true
    }
    If | In | Every => {
      self.error_at_peek(
        ReservedKeywordAsVar,
        "reserved keyword cannot be used as a variable name",
      )
      let _ = self.builder.start_node(Error)
      self.bump_raw()
      self.builder.finish_node()
      true
    }
    Illegal => {
      // Lexer already recorded the lexical diagnostic; wrap token cleanly.
      let _ = self.builder.start_node(Error)
      self.bump_raw()
      self.builder.finish_node()
      true
    }
    _ => false
  }
}

///|
fn Parser::parse_template_string(self : Parser) -> Unit {
  if !self.enter_nesting() {
    return
  }
  let _ = self.builder.start_node(TemplateString)
  let is_raw = self.peek_kind() is RawTemplateStringStart
  self.bump_raw() // '$"' or '$`'
  while !self.at_end() {
    match self.tokens[self.pos].kind() {
      TemplateStringEnd if !is_raw => {
        self.bump_raw()
        break
      }
      RawTemplateStringEnd if is_raw => {
        self.bump_raw()
        break
      }
      TemplateStringText => {
        let _ = self.builder.start_node(TemplatePartText)
        self.bump_raw()
        self.builder.finish_node()
      }
      TemplateExprStart => {
        let _ = self.builder.start_node(TemplatePartExpr)
        self.bump_raw() // '{'
        self.eat_all_trivia()
        if self.peek_kind() != TemplateExprEnd && !self.at_end() {
          let before = self.pos
          self.parse_expr()
          if self.pos == before {
            self.error_at_peek(
              InvalidExpression,
              "expected expression inside template string `{...}`",
            )
          }
          self.eat_all_trivia()
        } else {
          self.error_at_peek(
            InvalidExpression,
            "empty interpolation `{}` in template string",
          )
        }
        if !self.at_end() && self.tokens[self.pos].kind() is TemplateExprEnd {
          self.bump_raw()
        } else {
          self.error_at_peek(
            UnclosedDelimiter,
            "expected `}` to close template string expression",
          )
        }
        self.builder.finish_node()
      }
      _ => break
    }
  }
  self.builder.finish_node()
  self.leave_nesting()
}

///|
/// Lookahead helper: checks whether `|` appears at depth 0 right after the
/// first term of `[...]` or `{...}` (indicating a comprehension).
fn Parser::parse_array_or_comprehension(self : Parser) -> Unit {
  let cp = self.builder.checkpoint()
  let _ = self.builder.start_node(ArrayLiteral)
  self.bump_raw() // '['
  self.eat_all_trivia()
  if self.eat(RBrack) {
    self.builder.finish_node()
    return
  }
  // Parse first term with union `|` disabled so `[x | body]` is unambiguous.
  if !self.parse_infix_term(false, false) {
    self.error_at_peek(InvalidExpression, "expected term in array")
    self.recover_to_stmt_end(RBrack)
    let _ = self.eat(RBrack)
    self.builder.finish_node()
    return
  }
  self.eat_all_trivia()
  if self.peek_kind() is Or {
    // Convert ArrayLiteral -> ArrayComprehension by replacing the start kind!
    self.replace_node_kind(cp, ArrayComprehension)
    self.bump_raw() // '|'
    let _ = self.builder.start_node(RuleBody)
    self.parse_body_stmts(RBrack)
    self.builder.finish_node()
    let _ = self.expect(
      RBrack,
      UnclosedDelimiter,
      "expected `]` to close array comprehension",
    )
    self.builder.finish_node()
    return
  }
  while self.eat(Comma) {
    self.eat_all_trivia()
    if self.peek_kind() is RBrack {
      break
    }
    let before = self.pos
    if !self.parse_infix_term(false, true) {
      self.error_at_peek(InvalidExpression, "expected array element")
      self.recover_to_stmt_end(RBrack)
      break
    }
    self.eat_all_trivia()
    if self.pos == before {
      break
    }
  }
  let _ = self.expect(
    RBrack,
    UnclosedDelimiter,
    "expected `]` to close array literal",
  )
  self.builder.finish_node()
}

///|
fn Parser::replace_node_kind(
  self : Parser,
  cp : Checkpoint,
  new_kind : SyntaxKind,
) -> Unit {
  let event_idx = cp.index
  if event_idx >= 0 && event_idx < self.builder.events.length() {
    match self.builder.events[event_idx] {
      StartNode(_, fp) =>
        self.builder.events[event_idx] = StartNode(new_kind, fp)
      _ => ()
    }
  }
}

///|
fn Parser::parse_brace_collection_or_comprehension(self : Parser) -> Unit {
  let cp = self.builder.checkpoint()
  let _ = self.builder.start_node(ObjectLiteral)
  self.bump_raw() // '{'
  self.eat_all_trivia()
  if self.eat(RBrace) {
    // `{}` is an empty object literal in Rego
    self.builder.finish_node()
    return
  }
  let entry_cp = self.builder.checkpoint()
  // Parse first term with union `|` disabled so `{x | body}` is unambiguous.
  if !self.parse_infix_term(false, false) {
    self.error_at_peek(InvalidExpression, "expected term in `{...}`")
    self.recover_to_stmt_end(RBrace)
    let _ = self.eat(RBrace)
    self.builder.finish_node()
    return
  }
  self.eat_all_trivia()
  if self.peek_kind() is Colon {
    // Object literal or Object comprehension
    self.builder.start_node_at(entry_cp, ObjectEntry)
    self.bump_raw() // ':'
    self.eat_all_trivia()
    if !self.parse_infix_term(false, false) {
      self.error_at_peek(InvalidExpression, "expected value after `:`")
    }
    self.builder.finish_node() // ObjectEntry
    self.eat_all_trivia()
    if self.peek_kind() is Or {
      self.replace_node_kind(cp, ObjectComprehension)
      self.bump_raw() // '|'
      let _ = self.builder.start_node(RuleBody)
      self.parse_body_stmts(RBrace)
      self.builder.finish_node()
      let _ = self.expect(
        RBrace,
        UnclosedDelimiter,
        "expected `}` to close object comprehension",
      )
      self.builder.finish_node()
      return
    }
    while self.eat(Comma) {
      self.eat_all_trivia()
      if self.peek_kind() is RBrace {
        break
      }
      let before = self.pos
      let _ = self.builder.start_node(ObjectEntry)
      if !self.parse_infix_term(false, true) {
        self.error_at_peek(InvalidExpression, "expected object key")
        self.builder.finish_node()
        self.recover_to_stmt_end(RBrace)
        break
      }
      let _ = self.expect(Colon, ExpectedToken, "expected `:` after object key")
      self.eat_all_trivia()
      if !self.parse_infix_term(false, true) {
        self.error_at_peek(InvalidExpression, "expected object value")
      }
      self.builder.finish_node()
      self.eat_all_trivia()
      if self.pos == before {
        break
      }
    }
    let _ = self.expect(
      RBrace,
      UnclosedDelimiter,
      "expected `}` to close object literal",
    )
    self.builder.finish_node()
    return
  }
  if self.peek_kind() is Or {
    // Set comprehension: `{ x | body }`
    self.replace_node_kind(cp, SetComprehension)
    self.bump_raw() // '|'
    let _ = self.builder.start_node(RuleBody)
    self.parse_body_stmts(RBrace)
    self.builder.finish_node()
    let _ = self.expect(
      RBrace,
      UnclosedDelimiter,
      "expected `}` to close set comprehension",
    )
    self.builder.finish_node()
    return
  }
  // Set literal: `{ a, b, ... }`
  self.replace_node_kind(cp, SetLiteral)
  while self.eat(Comma) {
    self.eat_all_trivia()
    if self.peek_kind() is RBrace {
      break
    }
    let before = self.pos
    if !self.parse_infix_term(false, true) {
      self.error_at_peek(InvalidExpression, "expected set element")
      self.recover_to_stmt_end(RBrace)
      break
    }
    self.eat_all_trivia()
    if self.pos == before {
      break
    }
  }
  let _ = self.expect(
    RBrace,
    UnclosedDelimiter,
    "expected `}` to close set literal",
  )
  self.builder.finish_node()
}
