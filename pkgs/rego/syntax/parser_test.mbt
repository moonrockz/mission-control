///|
test "parses complete worked example module with METADATA and template string" {
  let src =
    #|package okf.decisions
    #|
    #|# METADATA
    #|# title: Decision needs owner
    #|# custom:
    #|#   rule: decision-needs-owner
    #|deny contains msg if {
    #|  some doc in input.documents
    #|  doc.type == "Decision"
    #|  not doc.fields.owner
    #|  msg := $"decision {doc.path} has no owner"
    #|}
    #|
  let parsed = @syntax.parse_module_cst(src)
  assert_false(parsed.has_errors())
  assert_eq(parsed.to_source(), src)
  assert_eq(parsed.root().kind(), @syntax.Module)
  let top_nodes = parsed.root().child_nodes()
  assert_eq(top_nodes.length(), 2)
  assert_eq(top_nodes[0].kind(), @syntax.PackageDecl)
  assert_eq(top_nodes[1].kind(), @syntax.Rule)
}

///|
test "parses general ref heads, single-expr if, default, functions and else chains" {
  let src =
    #|package test.if.contains
    #|import data.foo.bar as alias_bar
    #|import rego.v1
    #|
    #|default allow := false
    #|default contains.foo(_) := 42
    #|
    #|p.q[s] := 2 if s := "s"
    #|
    #|contains.foo contains "a"
    #|
    #|f(x, y) := z if {
    #|  z := x + y
    #|} else := 0
    #|
    #|allow if {
    #|  input.a == 1
    #|} else if {
    #|  input.b == 2
    #|} else := false
    #|
  let parsed = @syntax.parse_module_cst(src)
  assert_false(parsed.has_errors())
  assert_eq(parsed.to_source(), src)
}

///|
test "parses operator precedence, in variants, every, comprehensions and with" {
  let src =
    #|package prec
    #|
    #|p if {
    #|  x := a + b * c == d | e & f
    #|  k, v in obj
    #|  arr := [a, b in obj]
    #|  comp_a := [x | some x in xs]
    #|  comp_s := {x | some x in xs}
    #|  comp_o := {k: v | some k, v in obj}
    #|  empty_s := set()
    #|  empty_o := {}
    #|  deref := f(x).items[0].default
    #|  every k, v in obj { v > 0 } with input.x as 1
    #|}
    #|
  let parsed = @syntax.parse_module_cst(src)
  assert_false(parsed.has_errors())
  assert_eq(parsed.to_source(), src)
}

///|
test "parses standalone queries and rejects package header in query mode" {
  let q = "x := data.test.p; x > 0"
  let parsed = @syntax.parse_query_cst(q)
  assert_false(parsed.has_errors())
  assert_eq(parsed.to_source(), q)
  assert_eq(parsed.root().kind(), @syntax.Query)
  assert_eq(parsed.root().child_nodes().length(), 2)

  let bad_q = "package test"
  let bad = @syntax.parse_query_cst(bad_q)
  assert_true(bad.has_errors())
  assert_eq(bad.to_source(), bad_q)
  assert_eq(bad.diagnostics()[0].kind(), @syntax.UnexpectedPackageInQuery)
}

///|
test "enforces strict Rego v1 rejections and recovers losslessly across rules" {
  let missing_if = "package test\nallow { input.admin }\nok := true\n"
  let r1 = @syntax.parse_module_cst(missing_if)
  assert_true(r1.has_errors())
  assert_eq(r1.to_source(), missing_if)
  assert_eq(r1.diagnostics()[0].kind(), @syntax.MissingIfKeyword)
  // Second rule still parsed after recovery
  assert_eq(r1.root().child_nodes().length(), 3)

  let missing_contains = "package test\ndeny[msg] { msg := \"bad\" }\n"
  let r2 = @syntax.parse_module_cst(missing_contains)
  assert_true(r2.has_errors())
  assert_eq(r2.to_source(), missing_contains)
  assert_eq(r2.diagnostics()[0].kind(), @syntax.MissingContainsKeyword)

  let kw_var = "package test\np if { if := 1 }\n"
  let r3 = @syntax.parse_module_cst(kw_var)
  assert_true(r3.has_errors())
  assert_eq(r3.to_source(), kw_var)
  assert_eq(r3.diagnostics()[0].kind(), @syntax.ReservedKeywordAsVar)
}
