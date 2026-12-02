///|
test "facade parses Rego v1 module, query and CST cursor end to end" {
  let src =
    #|package okf.decisions
    #|
    #|# METADATA
    #|# title: Decision needs owner
    #|deny contains msg if {
    #|  some doc in input.documents
    #|  not doc.fields.owner
    #|  msg := $"decision {doc.path} has no owner"
    #|}
    #|
  let cst = @rego.parse_module_cst(src)
  assert_false(cst.has_errors())
  assert_eq(cst.to_source(), src)

  let root = @syntax.SyntaxCursor::root(cst.root())
  guard root.first_child() is Some(pkg) else { fail("missing package") }
  assert_eq(pkg.node().kind(), @syntax.PackageDecl)
  guard pkg.next_sibling() is Some(rule) else { fail("missing rule") }
  assert_eq(rule.node().kind(), @syntax.Rule)

  let mod = @rego.parse_module(src)
  assert_eq(mod.package_path().to_string(), "okf.decisions")
  assert_eq(mod.rules().length(), 1)
  assert_eq(
    mod.rules()[0].annotations()[0].title(),
    Some("Decision needs owner"),
  )

  let q = @rego.parse_query("x := data.okf.decisions.deny; count(x) > 0")
  assert_eq(q.exprs().length(), 2)
  assert_true(q.exprs()[0].kind() is @ast.Assign(_, _))
}
