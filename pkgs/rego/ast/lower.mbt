///|
fn hex_val(c : Int32) -> Int32? {
  if c >= 0x30 && c <= 0x39 {
    Some(c - 0x30)
  } else if c >= 0x41 && c <= 0x46 {
    Some(c - 0x41 + 10)
  } else if c >= 0x61 && c <= 0x66 {
    Some(c - 0x61 + 10)
  } else {
    None
  }
}

///|
fn parse_hex4(text : String, start : Int32) -> Int32? {
  if start + 4 > text.length() {
    return None
  }
  let mut acc = 0
  for i in 0..<4 {
    match hex_val(text.code_unit_at(start + i).to_int()) {
      Some(d) => acc = (acc << 4) | d
      None => return None
    }
  }
  Some(acc)
}

///|
fn decode_escaped_text(inner : String, allow_lbrace : Bool) -> String {
  let buf = StringBuilder()
  let len = inner.length()
  let mut i = 0
  while i < len {
    let c = inner.code_unit_at(i).to_int()
    if c == 0x5C && i + 1 < len {
      let next = inner.code_unit_at(i + 1).to_int()
      match next {
        0x22 => {
          buf.write_char('"')
          i += 2
        }
        0x5C => {
          buf.write_char('\\')
          i += 2
        }
        0x2F => {
          buf.write_char('/')
          i += 2
        }
        0x62 => {
          buf.write_char('\b')
          i += 2
        }
        0x66 => {
          buf.write_char('\u000C')
          i += 2
        }
        0x6E => {
          buf.write_char('\n')
          i += 2
        }
        0x72 => {
          buf.write_char('\r')
          i += 2
        }
        0x74 => {
          buf.write_char('\t')
          i += 2
        }
        0x7B if allow_lbrace => {
          buf.write_char('{')
          i += 2
        }
        0x75 =>
          match parse_hex4(inner, i + 2) {
            Some(hi) => {
              i += 6
              if hi >= 0xD800 &&
                hi <= 0xDBFF &&
                i + 6 <= len &&
                inner.code_unit_at(i).to_int() == 0x5C &&
                inner.code_unit_at(i + 1).to_int() == 0x75 {
                match parse_hex4(inner, i + 2) {
                  Some(lo) if lo >= 0xDC00 && lo <= 0xDFFF => {
                    let cp = 0x10000 + ((hi - 0xD800) << 10) + (lo - 0xDC00)
                    buf.write_char(cp.unsafe_to_char())
                    i += 6
                  }
                  _ => buf.write_char('\u{FFFD}')
                }
              } else if hi >= 0xD800 && hi <= 0xDFFF {
                buf.write_char('\u{FFFD}')
              } else {
                buf.write_char(hi.unsafe_to_char())
              }
            }
            None => {
              buf.write_char('\\')
              i += 1
            }
          }
        _ => {
          buf.write_char('\\')
          i += 1
        }
      }
    } else {
      // Preserve full UTF-16 code units (including surrogate pairs) via slice.
      let start = i
      i += 1
      while i < len && inner.code_unit_at(i).to_int() != 0x5C {
        i += 1
      }
      buf.write_string(inner[start:i].to_owned())
    }
  }
  buf.to_string()
}

///|
fn decode_raw_template_text(inner : String) -> String {
  let buf = StringBuilder()
  let len = inner.length()
  let mut i = 0
  while i < len {
    if inner.code_unit_at(i).to_int() == 0x5C &&
      i + 1 < len &&
      inner.code_unit_at(i + 1).to_int() == 0x7B {
      buf.write_char('{')
      i += 2
    } else {
      let start = i
      i += 1
      while i < len &&
            !(inner.code_unit_at(i).to_int() == 0x5C &&
            i + 1 < len &&
            inner.code_unit_at(i + 1).to_int() == 0x7B) {
        i += 1
      }
      buf.write_string(inner[start:i].to_owned())
    }
  }
  buf.to_string()
}

///|
fn decode_string_token(tok : @syntax.SyntaxToken) -> String {
  let raw = tok.text()
  if raw.length() < 2 {
    return raw
  }
  let inner = raw[1:raw.length() - 1].to_owned()
  match tok.kind() {
    @syntax.RawString => inner
    _ => decode_escaped_text(inner, false)
  }
}

///|
fn lower_ident(
  text : String,
  span : @syntax.SourceSpan,
  allow_keyword_ref_head : Bool,
) -> Ident raise LowerError {
  if allow_keyword_ref_head && is_reserved_v1_var(text) {
    return Ident::ref_head_unchecked(text)
  }
  Ident(text) catch {
    InvalidIdent(text~) =>
      raise InvalidTree(span~, message="invalid identifier `\{text}`")
    ReservedKeyword(text~) =>
      raise InvalidTree(span~, message="reserved keyword `\{text}`")
    _ => raise InvalidTree(span~, message="invalid identifier `\{text}`")
  }
}

///|
fn lower_number(
  text : String,
  span : @syntax.SourceSpan,
) -> NumberLiteral raise LowerError {
  NumberLiteral(text) catch {
    _ => raise InvalidTree(span~, message="invalid number literal `\{text}`")
  }
}

///|
fn lower_binary_op(tok : @syntax.SyntaxToken) -> BinaryOp raise LowerError {
  match tok.kind() {
    @syntax.Equal => Equal
    @syntax.Neq => Neq
    @syntax.Lt => Lt
    @syntax.Gt => Gt
    @syntax.Lte => Lte
    @syntax.Gte => Gte
    @syntax.Or => Or
    @syntax.And => And
    @syntax.Add => Add
    @syntax.Sub => Sub
    @syntax.Mul => Mul
    @syntax.Quo => Quo
    @syntax.Rem => Rem
    _ =>
      raise InvalidTree(
        span=tok.span(),
        message="expected binary operator, found `\{tok.text()}`",
      )
  }
}

///|
fn lower_assign_op(tok : @syntax.SyntaxToken) -> AssignOp raise LowerError {
  match tok.kind() {
    @syntax.Assign => Assign
    @syntax.Unify => Unify
    _ =>
      raise InvalidTree(
        span=tok.span(),
        message="expected `:=` or `=`, found `\{tok.text()}`",
      )
  }
}

///|
fn lower_ref_node(node : @syntax.SyntaxNode) -> Ref raise LowerError {
  let kids = node.child_nodes()
  if kids.is_empty() {
    raise InvalidTree(span=node.span(), message="empty reference node")
  }
  let base_node = kids[0]
  let base = if base_node.kind() is @syntax.Var {
    let toks = base_node.non_trivia_children()
    guard !toks.is_empty() && toks[0] is @syntax.Token(tok) else {
      raise InvalidTree(span=base_node.span(), message="empty ref base var")
    }
    let id = lower_ident(tok.text(), tok.span(), true)
    Term::Term(kind=Var(id), span=base_node.span())
  } else {
    lower_term(base_node)
  }
  let segments : Array[RefSegment] = []
  for i in 1..<kids.length() {
    let seg = kids[i]
    match seg.kind() {
      @syntax.RefDot => {
        let non_trivia = seg.non_trivia_children()
        guard non_trivia.length() >= 2 && non_trivia[1] is @syntax.Token(tok) else {
          raise InvalidTree(span=seg.span(), message="incomplete dot segment")
        }
        let key = DotKey(tok.text()) catch {
          _ =>
            raise InvalidTree(
              span=tok.span(),
              message="invalid dot key `\{tok.text()}`",
            )
        }
        segments.push(Dot(key))
      }
      @syntax.RefBracket => {
        let seg_nodes = seg.child_nodes()
        guard !seg_nodes.is_empty() else {
          raise InvalidTree(
            span=seg.span(),
            message="incomplete bracket segment",
          )
        }
        segments.push(Bracket(lower_term(seg_nodes[0])))
      }
      _ =>
        raise InvalidTree(
          span=seg.span(),
          message="unexpected node inside reference",
        )
    }
  }
  Ref::Ref(base~, segments~, span=node.span())
}

///|
fn lower_term(node : @syntax.SyntaxNode) -> Term raise LowerError {
  let span = node.span()
  match node.kind() {
    @syntax.Literal => {
      let elems = node.non_trivia_children()
      guard !elems.is_empty() && elems[0] is @syntax.Token(tok) else {
        raise InvalidTree(span~, message="empty literal node")
      }
      let kind : TermKind = match tok.kind() {
        @syntax.Null => Null
        @syntax.True => Bool(true)
        @syntax.False => Bool(false)
        @syntax.Number => Number(lower_number(tok.text(), tok.span()))
        @syntax.String | @syntax.RawString => String(decode_string_token(tok))
        _ =>
          raise InvalidTree(
            span=tok.span(),
            message="unexpected literal token `\{tok.text()}`",
          )
      }
      Term(kind~, span~)
    }
    @syntax.Var => {
      let elems = node.non_trivia_children()
      guard !elems.is_empty() && elems[0] is @syntax.Token(tok) else {
        raise InvalidTree(span~, message="empty var node")
      }
      let id = lower_ident(tok.text(), tok.span(), false)
      Term(kind=Var(id), span~)
    }
    @syntax.Ref | @syntax.RuleHeadRef =>
      Term(kind=Ref(lower_ref_node(node)), span~)
    @syntax.ParenTerm => {
      let kids = node.child_nodes()
      guard !kids.is_empty() else {
        raise InvalidTree(span~, message="empty parenthesized term")
      }
      let inner = lower_term(kids[0])
      Term(kind=inner.kind(), span~)
    }
    @syntax.UnaryExpr => {
      let kids = node.child_nodes()
      guard !kids.is_empty() else {
        raise InvalidTree(span~, message="empty unary expression")
      }
      Term(kind=UnaryNeg(lower_term(kids[0])), span~)
    }
    @syntax.BinaryExpr => {
      let elems = node.non_trivia_children()
      let terms : Array[Term] = []
      let mut op : BinaryOp? = None
      for el in elems {
        match el {
          @syntax.Node(child) => terms.push(lower_term(child))
          @syntax.Token(tok) => op = Some(lower_binary_op(tok))
        }
      }
      guard terms.length() == 2 && op is Some(bop) else {
        raise InvalidTree(span~, message="malformed binary expression")
      }
      Term(kind=Binary(bop, terms[0], terms[1]), span~)
    }
    @syntax.InExpr => {
      let kids = node.child_nodes()
      if kids.length() == 2 {
        Term(
          kind=In(
            key=None,
            value=lower_term(kids[0]),
            domain=lower_term(kids[1]),
          ),
          span~,
        )
      } else if kids.length() == 3 {
        Term(
          kind=In(
            key=Some(lower_term(kids[0])),
            value=lower_term(kids[1]),
            domain=lower_term(kids[2]),
          ),
          span~,
        )
      } else {
        raise InvalidTree(span~, message="malformed `in` expression")
      }
    }
    @syntax.CallExpr => {
      let kids = node.child_nodes()
      guard kids.length() >= 2 else {
        raise InvalidTree(span~, message="malformed call expression")
      }
      let callee = lower_term(kids[0])
      let args_node = kids[1]
      let args : Array[Term] = []
      for arg_node in args_node.child_nodes() {
        args.push(lower_term(arg_node))
      }
      Term(kind=Call(callee~, args=ReadOnlyArray::from_array(args)), span~)
    }
    @syntax.TemplateString => {
      let elems = node.non_trivia_children()
      let mut raw = false
      for el in elems {
        if el is @syntax.Token(tok) &&
          tok.kind() is @syntax.RawTemplateStringStart {
          raw = true
          break
        }
      }
      let parts : Array[TemplatePart] = []
      for child in node.child_nodes() {
        match child.kind() {
          @syntax.TemplatePartText => {
            let txt = child.to_source()
            let decoded = if raw {
              decode_raw_template_text(txt)
            } else {
              decode_escaped_text(txt, true)
            }
            parts.push(Literal(decoded))
          }
          @syntax.TemplatePartExpr => {
            let expr_kids = child.child_nodes()
            guard !expr_kids.is_empty() else {
              raise InvalidTree(
                span=child.span(),
                message="empty template expression",
              )
            }
            parts.push(Expr(lower_expr(expr_kids[0])))
          }
          _ => ()
        }
      }
      Term(
        kind=TemplateString(raw~, parts=ReadOnlyArray::from_array(parts)),
        span~,
      )
    }
    @syntax.EmptySet => Term(kind=Set(ReadOnlyArray::from_array([])), span~)
    @syntax.ArrayLiteral => {
      let items : Array[Term] = []
      for child in node.child_nodes() {
        items.push(lower_term(child))
      }
      Term(kind=Array(ReadOnlyArray::from_array(items)), span~)
    }
    @syntax.SetLiteral => {
      let items : Array[Term] = []
      for child in node.child_nodes() {
        items.push(lower_term(child))
      }
      Term(kind=Set(ReadOnlyArray::from_array(items)), span~)
    }
    @syntax.ObjectLiteral => {
      let entries : Array[(Term, Term)] = []
      for entry in node.child_nodes() {
        let pair = entry.child_nodes()
        guard pair.length() == 2 else {
          raise InvalidTree(span=entry.span(), message="malformed object entry")
        }
        entries.push((lower_term(pair[0]), lower_term(pair[1])))
      }
      Term(kind=Object(ReadOnlyArray::from_array(entries)), span~)
    }
    @syntax.ArrayComprehension => {
      let kids = node.child_nodes()
      guard kids.length() == 2 else {
        raise InvalidTree(span~, message="malformed array comprehension")
      }
      Term(
        kind=ArrayComprehension(
          term=lower_term(kids[0]),
          body=lower_body(kids[1]),
        ),
        span~,
      )
    }
    @syntax.SetComprehension => {
      let kids = node.child_nodes()
      guard kids.length() == 2 else {
        raise InvalidTree(span~, message="malformed set comprehension")
      }
      Term(
        kind=SetComprehension(
          term=lower_term(kids[0]),
          body=lower_body(kids[1]),
        ),
        span~,
      )
    }
    @syntax.ObjectComprehension => {
      let kids = node.child_nodes()
      guard kids.length() == 2 else {
        raise InvalidTree(span~, message="malformed object comprehension")
      }
      let entry_kids = kids[0].child_nodes()
      guard entry_kids.length() == 2 else {
        raise InvalidTree(
          span=kids[0].span(),
          message="malformed object comprehension entry",
        )
      }
      Term(
        kind=ObjectComprehension(
          key=lower_term(entry_kids[0]),
          value=lower_term(entry_kids[1]),
          body=lower_body(kids[1]),
        ),
        span~,
      )
    }
    _ =>
      raise InvalidTree(
        span~,
        message="unexpected CST node kind in term position",
      )
  }
}

///|
fn lower_with_modifier(
  node : @syntax.SyntaxNode,
) -> WithModifier raise LowerError {
  let kids = node.child_nodes()
  guard kids.length() == 2 else {
    raise InvalidTree(span=node.span(), message="malformed `with` modifier")
  }
  let target = lower_ref_node(kids[0])
  let value = lower_term(kids[1])
  WithModifier(target~, value~, span=node.span())
}

///|
fn lower_expr_kind(node : @syntax.SyntaxNode) -> ExprKind raise LowerError {
  match node.kind() {
    @syntax.NotExpr => {
      let kids = node.child_nodes()
      guard !kids.is_empty() else {
        raise InvalidTree(span=node.span(), message="empty `not` expression")
      }
      Not(lower_expr_kind(kids[0]))
    }
    @syntax.AssignExpr => {
      let kids = node.child_nodes()
      guard kids.length() == 2 else {
        raise InvalidTree(span=node.span(), message="malformed `:=` expression")
      }
      Assign(lower_term(kids[0]), lower_term(kids[1]))
    }
    @syntax.UnifyExpr => {
      let kids = node.child_nodes()
      guard kids.length() == 2 else {
        raise InvalidTree(span=node.span(), message="malformed `=` expression")
      }
      Unify(lower_term(kids[0]), lower_term(kids[1]))
    }
    @syntax.SomeDecl => {
      let vars : Array[Ident] = []
      for child in node.child_nodes() {
        let elems = child.non_trivia_children()
        guard !elems.is_empty() && elems[0] is @syntax.Token(tok) else {
          raise InvalidTree(span=child.span(), message="empty `some` variable")
        }
        vars.push(lower_ident(tok.text(), tok.span(), false))
      }
      guard !vars.is_empty() else {
        raise InvalidTree(
          span=node.span(),
          message="`some` declaration requires at least one variable",
        )
      }
      let first = vars[0]
      let rest : Array[Ident] = []
      for i in 1..<vars.length() {
        rest.push(vars[i])
      }
      SomeDecl(first~, rest=ReadOnlyArray::from_array(rest))
    }
    @syntax.SomeIn => {
      let kids = node.child_nodes()
      if kids.length() == 2 {
        SomeIn(key=None, value=lower_term(kids[0]), domain=lower_term(kids[1]))
      } else if kids.length() == 3 {
        SomeIn(
          key=Some(lower_term(kids[0])),
          value=lower_term(kids[1]),
          domain=lower_term(kids[2]),
        )
      } else {
        raise InvalidTree(span=node.span(), message="malformed `some ... in`")
      }
    }
    @syntax.EveryExpr => {
      let kids = node.child_nodes()
      if kids.length() == 3 {
        let val_toks = kids[0].non_trivia_children()
        guard !val_toks.is_empty() && val_toks[0] is @syntax.Token(vt) else {
          raise InvalidTree(span=kids[0].span(), message="missing `every` var")
        }
        Every(
          key=None,
          value=lower_ident(vt.text(), vt.span(), false),
          domain=lower_term(kids[1]),
          body=lower_body(kids[2]),
        )
      } else if kids.length() == 4 {
        let k_toks = kids[0].non_trivia_children()
        let v_toks = kids[1].non_trivia_children()
        guard !k_toks.is_empty() &&
          k_toks[0] is @syntax.Token(kt) &&
          !v_toks.is_empty() &&
          v_toks[0] is @syntax.Token(vt) else {
          raise InvalidTree(
            span=node.span(),
            message="missing `every` key/value vars",
          )
        }
        Every(
          key=Some(lower_ident(kt.text(), kt.span(), false)),
          value=lower_ident(vt.text(), vt.span(), false),
          domain=lower_term(kids[2]),
          body=lower_body(kids[3]),
        )
      } else {
        raise InvalidTree(span=node.span(), message="malformed `every` expr")
      }
    }
    _ => Term(lower_term(node))
  }
}

///|
fn lower_expr(node : @syntax.SyntaxNode) -> Expr raise LowerError {
  let kids = node.child_nodes()
  guard !kids.is_empty() else {
    raise InvalidTree(span=node.span(), message="empty expression node")
  }
  let kind = lower_expr_kind(kids[0])
  let withs : Array[WithModifier] = []
  for i in 1..<kids.length() {
    if kids[i].kind() is @syntax.WithModifier {
      withs.push(lower_with_modifier(kids[i]))
    }
  }
  Expr(kind~, with_modifiers=withs, span=node.span())
}

///|
fn lower_body(node : @syntax.SyntaxNode) -> RuleBody raise LowerError {
  let exprs : Array[Expr] = []
  for child in node.child_nodes() {
    if child.kind() is @syntax.Expr {
      exprs.push(lower_expr(child))
    }
  }
  RuleBody(exprs~, span=node.span())
}

///|
fn lower_rule_value(
  node : @syntax.SyntaxNode,
) -> AssignedValue raise LowerError {
  let elems = node.non_trivia_children()
  let mut op : AssignOp? = None
  let mut term : Term? = None
  for el in elems {
    match el {
      @syntax.Token(tok) => op = Some(lower_assign_op(tok))
      @syntax.Node(child) => term = Some(lower_term(child))
    }
  }
  guard op is Some(aop) && term is Some(t) else {
    raise InvalidTree(span=node.span(), message="malformed rule value")
  }
  AssignedValue(op=aop, value=t)
}

///|
fn lower_else_branch(node : @syntax.SyntaxNode) -> ElseBranch raise LowerError {
  let mut assigned : AssignedValue? = None
  let mut body : RuleBody? = None
  for child in node.child_nodes() {
    match child.kind() {
      @syntax.RuleValue => assigned = Some(lower_rule_value(child))
      @syntax.RuleBody => body = Some(lower_body(child))
      _ => ()
    }
  }
  ElseBranch(assigned~, body~, span=node.span())
}

///|
fn lower_default_rule(
  node : @syntax.SyntaxNode,
  annotations : Array[Annotation],
) -> Rule raise LowerError {
  let mut ref_head : Ref? = None
  let args : Array[Term] = []
  let mut assigned : AssignedValue? = None
  for child in node.child_nodes() {
    match child.kind() {
      @syntax.RuleHeadRef => ref_head = Some(lower_ref_node(child))
      @syntax.RuleArgs =>
        for arg in child.child_nodes() {
          args.push(lower_term(arg))
        }
      @syntax.RuleValue => assigned = Some(lower_rule_value(child))
      _ => ()
    }
  }
  guard ref_head is Some(rh) && assigned is Some(av) else {
    raise InvalidTree(span=node.span(), message="malformed default rule")
  }
  let head = RuleHead::Default(
    ref_head=rh,
    args=ReadOnlyArray::from_array(args),
    assigned=av,
  )
  Rule(head~, body=None, else_branches=[], annotations~, span=node.span())
}

///|
fn lower_rule(
  node : @syntax.SyntaxNode,
  annotations : Array[Annotation],
) -> Rule raise LowerError {
  let mut head_node : @syntax.SyntaxNode? = None
  let mut body : RuleBody? = None
  let elses : Array[ElseBranch] = []
  for child in node.child_nodes() {
    match child.kind() {
      @syntax.RuleHead => head_node = Some(child)
      @syntax.RuleBody => body = Some(lower_body(child))
      @syntax.ElseBranch => elses.push(lower_else_branch(child))
      _ => ()
    }
  }
  guard head_node is Some(hn) else {
    raise InvalidTree(span=node.span(), message="rule missing head")
  }
  let mut ref_head : Ref? = None
  let mut fn_args : ReadOnlyArray[Term]? = None
  let mut contains_key : Term? = None
  let mut assigned : AssignedValue? = None
  for child in hn.child_nodes() {
    match child.kind() {
      @syntax.RuleHeadRef => ref_head = Some(lower_ref_node(child))
      @syntax.RuleArgs => {
        let args : Array[Term] = []
        for arg in child.child_nodes() {
          args.push(lower_term(arg))
        }
        fn_args = Some(ReadOnlyArray::from_array(args))
      }
      @syntax.RuleContainsKey => {
        let ck_kids = child.child_nodes()
        guard !ck_kids.is_empty() else {
          raise InvalidTree(
            span=child.span(),
            message="missing element after `contains`",
          )
        }
        contains_key = Some(lower_term(ck_kids[0]))
      }
      @syntax.RuleValue => assigned = Some(lower_rule_value(child))
      _ => ()
    }
  }
  guard ref_head is Some(rh) else {
    raise InvalidTree(span=hn.span(), message="rule head missing reference")
  }
  let head : RuleHead = match (fn_args, contains_key, assigned) {
    (Some(args), _, av) => Function(ref_head=rh, args~, assigned=av)
    (None, Some(key), _) => PartialSet(ref_head=rh, key~)
    (None, None, Some(av)) => {
      // If the rule head ref ends in a `[key]` bracket segment, classify as PartialObject
      // with the prefix ref and trailing key split cleanly.
      let segs = rh.segments()
      let n = segs.length()
      if n > 0 && segs[n - 1] is Bracket(key) {
        let prefix : Array[RefSegment] = []
        for i in 0..<(n - 1) {
          prefix.push(segs[i])
        }
        let prefix_ref = Ref::Ref(
          base=rh.base(),
          segments=prefix,
          span=rh.span(),
        )
        PartialObject(ref_head=prefix_ref, key~, assigned=av)
      } else {
        Complete(ref_head=rh, assigned=Some(av))
      }
    }
    (None, None, None) => Complete(ref_head=rh, assigned=None)
  }
  Rule(head~, body~, else_branches=elses, annotations~, span=node.span())
}

///|
fn lower_package_path(
  pkg_node : @syntax.SyntaxNode,
) -> PackagePath raise LowerError {
  let kids = pkg_node.child_nodes()
  guard !kids.is_empty() else {
    raise InvalidTree(span=pkg_node.span(), message="missing package path")
  }
  let r = lower_ref_node(kids[0])
  let segs : Array[RefSegment] = []
  match r.base().kind() {
    Var(id) => {
      let key = DotKey(id.to_string()) catch {
        _ =>
          raise InvalidTree(
            span=r.base().span(),
            message="invalid package head `\{id}`",
          )
      }
      segs.push(Dot(key))
    }
    _ =>
      raise InvalidTree(
        span=r.base().span(),
        message="expected identifier at start of package path",
      )
  }
  for s in r.segments() {
    segs.push(s)
  }
  PackagePath(segments=segs, span=r.span()) catch {
    _ => raise InvalidTree(span=pkg_node.span(), message="empty package path")
  }
}

///|
fn lower_import_decl(node : @syntax.SyntaxNode) -> Import raise LowerError {
  let kids = node.child_nodes()
  guard !kids.is_empty() else {
    raise InvalidTree(span=node.span(), message="missing import path")
  }
  let path = lower_ref_node(kids[0])
  let mut alias_name : Ident? = None
  for i in 1..<kids.length() {
    if kids[i].kind() is @syntax.ImportAlias {
      let elems = kids[i].non_trivia_children()
      guard !elems.is_empty() && elems[0] is @syntax.Token(tok) else {
        raise InvalidTree(span=kids[i].span(), message="missing import alias")
      }
      alias_name = Some(lower_ident(tok.text(), tok.span(), false))
    }
  }
  Import(path~, alias_name~, span=node.span())
}

///|
/// Lowers a validated module `ParseResult` into an immutable Rego v1 `Module`.
/// Raises `SyntaxErrors` if the CST contains any diagnostics, or
/// `AnnotationFailure` if a `# METADATA` block is malformed.
pub fn lower_module(parsed : @syntax.ParseResult) -> Module raise LowerError {
  if parsed.has_errors() {
    raise SyntaxErrors(parsed.diagnostics())
  }
  let root = parsed.root()
  guard root.kind() is @syntax.Module else {
    raise InvalidTree(span=root.span(), message="expected CST Module root")
  }
  let children = root.children()
  let mut package_path : PackagePath? = None
  let mut package_annotations : Array[Annotation] = []
  let imports : Array[Import] = []
  let rules : Array[Rule] = []
  let mut prev_node_end = 0

  for i in 0..<children.length() {
    if children[i] is @syntax.Node(child) {
      match child.kind() {
        @syntax.PackageDecl => {
          package_annotations = extract_attached_annotations(
            children,
            prev_node_end,
            i,
            Package,
          ) catch {
            err => raise AnnotationFailure(err)
          }
          package_path = Some(lower_package_path(child))
          prev_node_end = i + 1
        }
        @syntax.ImportDecl => {
          imports.push(lower_import_decl(child))
          prev_node_end = i + 1
        }
        @syntax.DefaultRule => {
          let anns = extract_attached_annotations(
            children,
            prev_node_end,
            i,
            Rule,
          ) catch {
            err => raise AnnotationFailure(err)
          }
          rules.push(lower_default_rule(child, anns))
          prev_node_end = i + 1
        }
        @syntax.Rule => {
          let anns = extract_attached_annotations(
            children,
            prev_node_end,
            i,
            Rule,
          ) catch {
            err => raise AnnotationFailure(err)
          }
          rules.push(lower_rule(child, anns))
          prev_node_end = i + 1
        }
        _ => prev_node_end = i + 1
      }
    }
  }
  guard package_path is Some(pp) else {
    raise InvalidTree(span=root.span(), message="module has no package header")
  }
  Module(
    package_path=pp,
    package_annotations~,
    imports~,
    rules~,
    span=root.span(),
  )
}

///|
/// Lowers a validated query `ParseResult` into an immutable Rego v1 `Query`.
/// Raises `SyntaxErrors` if the CST contains any diagnostics.
pub fn lower_query(parsed : @syntax.ParseResult) -> Query raise LowerError {
  if parsed.has_errors() {
    raise SyntaxErrors(parsed.diagnostics())
  }
  let root = parsed.root()
  guard root.kind() is @syntax.Query else {
    raise InvalidTree(span=root.span(), message="expected CST Query root")
  }
  let exprs : Array[Expr] = []
  for child in root.child_nodes() {
    if child.kind() is @syntax.Expr {
      exprs.push(lower_expr(child))
    }
  }
  Query(exprs~, span=root.span())
}
