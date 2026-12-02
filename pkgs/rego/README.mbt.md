# moonrockz/rego

Pure MoonBit Open Policy Agent (OPA) Rego v1 syntax library (lexer, lossless error-recovering CST, immutable `SyntaxCursor`, `# METADATA` annotation parser, and smart-constructed immutable AST). Zero I/O; builds and tests on `wasm`, `wasm-gc`, `js` and `native`.

## Parse a Rego v1 module

```mbt check
///|
test "parse a Rego v1 module with METADATA and template strings" {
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

  let mod = @rego.parse_module(src)
  assert_eq(mod.package_path().to_string(), "okf.decisions")
  assert_eq(mod.rules().length(), 1)
  assert_eq(
    mod.rules()[0].annotations()[0].title(),
    Some("Decision needs owner"),
  )
}
```

## Parse a standalone query

```mbt check
///|
test "parse a standalone Rego v1 query" {
  let q = @rego.parse_query("x := data.okf.decisions.deny; count(x) > 0")
  assert_eq(q.exprs().length(), 2)
}
```

## Navigate the lossless CST with `SyntaxCursor`

```mbt check
///|
test "walk a parsed CST with SyntaxCursor" {
  let cst = @rego.parse_module_cst("package demo\nallow := true\n")
  let root = @syntax.SyntaxCursor::root(cst.root())
  guard root.first_child() is Some(pkg) else { fail("missing package") }
  assert_eq(pkg.node().kind(), @syntax.PackageDecl)
  guard pkg.next_sibling() is Some(rule) else { fail("missing rule") }
  assert_eq(rule.node().kind(), @syntax.Rule)
}
```
