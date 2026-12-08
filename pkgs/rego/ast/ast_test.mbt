///|
test "Ident and NumberLiteral smart constructors enforce boundaries" {
  let ok_id = @ast.Ident("contains")
  assert_eq(ok_id.to_string(), "contains")
  let ok_or = @ast.Ident("or")
  assert_eq(ok_or.to_string(), "or")
  let ok_wild = @ast.Ident("_")
  assert_eq(ok_wild.to_string(), "_")

  let mut empty_err = false
  try {
    let _ = @ast.Ident("")
  } catch {
    @ast.InvalidIdent(text="") => empty_err = true
    _ => fail("unexpected error")
  }
  assert_true(empty_err)

  let mut kw_err = false
  try {
    let _ = @ast.Ident("if")
  } catch {
    @ast.ReservedKeyword(text="if") => kw_err = true
    _ => fail("unexpected error")
  }
  assert_true(kw_err)

  let n = @ast.NumberLiteral("13.37e-2")
  assert_eq(n.raw(), "13.37e-2")
  let mut bad_num = false
  try {
    let _ = @ast.NumberLiteral("01")
  } catch {
    @ast.InvalidNumberLiteral(text="01") => bad_num = true
    _ => fail("unexpected error")
  }
  assert_true(bad_num)

  let mut empty_pkg = false
  try {
    let _ = @ast.PackagePath(
      segments=[],
      span=@syntax.SourceSpan::empty_at_start(),
    )
  } catch {
    @ast.EmptyPackagePath => empty_pkg = true
    _ => fail("unexpected error")
  }
  assert_true(empty_pkg)

  let dk = @ast.DotKey("if")
  assert_eq(dk.to_string(), "if")
  let mut bad_dk = false
  try {
    let _ = @ast.DotKey("bad key")
  } catch {
    @ast.InvalidIdent(text="bad key") => bad_dk = true
    _ => fail("unexpected error")
  }
  assert_true(bad_dk)
}

///|
test "lowers worked example module with METADATA and template string" {
  let src =
    #|# METADATA
    #|# description: Policy suite for decisions
    #|package okf.decisions
    #|
    #|# METADATA
    #|# title: Decision needs owner
    #|# authors:
    #|#   - The OPA contributors
    #|#   - Jane Doe <jane@example.com>
    #|# related_resources:
    #|#   - https://example.com/spec
    #|# custom:
    #|#   rule: decision-needs-owner
    #|#   severity: error
    #|deny contains msg if {
    #|  some doc in input.documents
    #|  doc.type == "Decision"
    #|  not doc.fields.owner
    #|  msg := $"decision {doc.path} has no owner"
    #|}
    #|
  let parsed = @syntax.parse_module_cst(src)
  let mod = @ast.lower_module(parsed)
  assert_eq(mod.package_path().to_string(), "okf.decisions")
  assert_eq(mod.package_annotations().length(), 1)
  assert_eq(mod.package_annotations()[0].scope(), @ast.Package)
  assert_eq(
    mod.package_annotations()[0].description(),
    Some("Policy suite for decisions"),
  )

  assert_eq(mod.rules().length(), 1)
  let rule = mod.rules()[0]
  assert_eq(rule.annotations().length(), 1)
  let ann = rule.annotations()[0]
  assert_eq(ann.scope(), @ast.Rule)
  assert_eq(ann.title(), Some("Decision needs owner"))
  assert_eq(ann.authors().length(), 2)
  assert_eq(ann.authors()[0].name(), "The OPA contributors")
  assert_eq(ann.authors()[1].name(), "Jane Doe")
  assert_eq(ann.authors()[1].email(), Some("jane@example.com"))
  assert_eq(ann.related_resources().length(), 1)
  assert_eq(ann.related_resources()[0].ref_uri(), "https://example.com/spec")
  assert_true(ann.custom() is Some(@ast.Mapping(_)))

  guard rule.head() is @ast.PartialSet(key~, ..) else {
    fail("expected PartialSet")
  }
  guard key.kind() is @ast.Var(k) else { fail("expected Var key") }
  assert_eq(k.to_string(), "msg")
  guard rule.body() is Some(body) else { fail("expected rule body") }
  assert_eq(body.exprs().length(), 4)
  guard body.exprs()[3].kind() is @ast.Assign(_, rhs) else {
    fail("expected assign")
  }
  guard rhs.kind() is @ast.TemplateString(raw=false, parts~) else {
    fail("expected template string")
  }
  assert_eq(parts.length(), 3)
  assert_eq(parts[0], @ast.Literal("decision "))
  assert_eq(parts[2], @ast.Literal(" has no owner"))
}

///|
test "decodes template string escapes and raw template strings accurately" {
  let src =
    #|package interp
    #|a := $"\{42}"
    #|b := $"\{{42}"
    #|c := $`raw \{x}\n{y}`
    #|
  let mod = @ast.lower_module(@syntax.parse_module_cst(src))
  assert_eq(mod.rules().length(), 3)

  guard mod.rules()[0].head() is @ast.Complete(assigned=Some(av0), ..) else {
    fail("expected rule a")
  }
  guard av0.value().kind() is @ast.TemplateString(raw=false, parts=p0) else {
    fail("expected template a")
  }
  assert_eq(p0.length(), 1)
  assert_eq(p0[0], @ast.Literal("{42}"))

  guard mod.rules()[1].head() is @ast.Complete(assigned=Some(av1), ..) else {
    fail("expected rule b")
  }
  guard av1.value().kind() is @ast.TemplateString(raw=false, parts=p1) else {
    fail("expected template b")
  }
  assert_eq(p1.length(), 2)
  assert_eq(p1[0], @ast.Literal("{"))

  guard mod.rules()[2].head() is @ast.Complete(assigned=Some(av2), ..) else {
    fail("expected rule c")
  }
  guard av2.value().kind() is @ast.TemplateString(raw=true, parts=p2) else {
    fail("expected raw template c")
  }
  assert_eq(p2.length(), 2)
  assert_eq(p2[0], @ast.Literal("raw {x}\\n"))
}

///|
test "lowers malformed METADATA YAML and CST errors as typed LowerError" {
  let bad_scope =
    #|package demo
    #|# METADATA
    #|# scope: bogus
    #|allow := true
    #|
  let mut caught_scope = false
  try {
    let _ = @ast.lower_module(@syntax.parse_module_cst(bad_scope))
  } catch {
    @ast.AnnotationFailure(@ast.InvalidScope(value="bogus", ..)) =>
      caught_scope = true
    _ => fail("unexpected error")
  }
  assert_true(caught_scope)

  let bad_syntax = "package demo\nallow { true }\n"
  let mut caught_syntax = false
  try {
    let _ = @ast.lower_module(@syntax.parse_module_cst(bad_syntax))
  } catch {
    @ast.SyntaxErrors(diags) => {
      assert_false(diags.is_empty())
      caught_syntax = true
    }
    _ => fail("unexpected error")
  }
  assert_true(caught_syntax)
}

///|
test "lowers standalone queries and checks operator precedence grouping" {
  let q = @ast.lower_query(
    @syntax.parse_query_cst("x := a + b * c == d | e & f"),
  )
  assert_eq(q.exprs().length(), 1)
  guard q.exprs()[0].kind() is @ast.Assign(_, rhs) else {
    fail("expected assign")
  }
  guard rhs.kind() is @ast.Binary(@ast.Equal, lhs_eq, rhs_eq) else {
    fail("expected ==")
  }
  guard lhs_eq.kind() is @ast.Binary(@ast.Add, _, mul_node) else {
    fail("expected +")
  }
  guard mul_node.kind() is @ast.Binary(@ast.Mul, _, _) else {
    fail("expected *")
  }
  guard rhs_eq.kind() is @ast.Binary(@ast.Or, _, and_node) else {
    fail("expected |")
  }
  guard and_node.kind() is @ast.Binary(@ast.And, _, _) else {
    fail("expected &")
  }
}

///|
test "METADATA YAML rejects aliases and enforces exact nesting depth 64 vs 65" {
  // 1. YAML alias inside # METADATA raises AnnotationFailure(InvalidYaml).
  let alias_src =
    #|package p
    #|# METADATA
    #|# custom:
    #|#   a: &a [1, 2]
    #|#   b: *a
    #|r := 1
    #|
  let alias_res : Result[@ast.Module, @ast.LowerError] = Ok(
    @ast.lower_module(@syntax.parse_module_cst(alias_src)),
  ) catch {
    e => Err(e)
  }
  guard alias_res is Err(@ast.AnnotationFailure(@ast.InvalidYaml(message~, ..))) else {
    fail("expected InvalidYaml for METADATA alias")
  }
  assert_true(message.contains("alias"))

  // 2. Depth 64 (outer mapping + custom mapping + 62 nested sequences = 64) passes.
  let make_nested_meta = (seq_depth : Int32) => {
    let buf = StringBuilder(capacity=seq_depth * 2 + 80)
    buf.write_string("package p\n# METADATA\n# custom:\n#   a: ")
    for _ in 0..<seq_depth {
      buf.write_char('[')
    }
    buf.write_char('1')
    for _ in 0..<seq_depth {
      buf.write_char(']')
    }
    buf.write_string("\nr := 1\n")
    buf.to_string()
  }
  let ok_64 = @ast.lower_module(@syntax.parse_module_cst(make_nested_meta(62)))
  assert_eq(ok_64.rules().length(), 1)

  // 3. Depth 65 (outer mapping + custom mapping + 63 nested sequences = 65) fails.
  let over_65 : Result[@ast.Module, @ast.LowerError] = Ok(
    @ast.lower_module(@syntax.parse_module_cst(make_nested_meta(63))),
  ) catch {
    e => Err(e)
  }
  guard over_65
    is Err(@ast.AnnotationFailure(@ast.InvalidYaml(message=msg65, ..))) else {
    fail("expected InvalidYaml for METADATA depth 65")
  }
  assert_true(msg65.contains("nesting depth"))
}
