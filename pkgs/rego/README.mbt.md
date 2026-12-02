# moonrockz/rego

Pure MoonBit Open Policy Agent (OPA) Rego v1 policy engine: lexer, lossless error-recovering CST, immutable `SyntaxCursor`, `# METADATA` annotation parser, smart-constructed AST, exact arbitrary-precision `Value` model, extensible `BuiltinRegistry` with Tier-1 pure built-ins, HIR compiler with dependency scheduler and cycle/safety checks, and an explicit-stack Plan VM with deterministic `StepBudget` limits. Zero I/O; builds and tests on `wasm`, `wasm-gc`, `js` and `native`.

## Compile and evaluate a Rego v1 policy

```mbt check
///|
test "compile and evaluate a Rego v1 policy with template strings" {
  let src =
    #|package okf.decisions
    #|
    #|# METADATA
    #|# title: Decision needs owner
    #|deny contains msg if {
    #|  some doc in input.documents
    #|  doc.type == "Decision"
    #|  not doc.fields.owner
    #|  msg := $"decision {doc.path} has no owner"
    #|}
    #|
  let policy = @rego.compile_sources([src])
  let input = @value.Value::from_json_string(
    "{\"documents\": [{\"path\": \"docs/adr-1.md\", \"type\": \"Decision\", \"fields\": {}}]}",
  )
  let res = @rego.eval_query_source(
    policy,
    "data.okf.decisions.deny",
    input=Some(input),
  )
  assert_eq(
    res.first_value(),
    Some(
      @value.Value::set([
        @value.Value::String("decision docs/adr-1.md has no owner"),
      ]),
    ),
  )
}
```

## Register a custom pure built-in and enforce a `StepBudget`

```mbt check
///|
test "register a custom built-in and evaluate with StepBudget" {
  let custom_reg = @rego.tier1_builtins().with_builtin(
    @builtins.BuiltinName("custom.double"),
    @builtins.BuiltinArity::fixed(1),
    (args, _) => {
      match args[0] {
        Number(d) => Ok(Some(Number(d.mul(@value.Decimal::from_int(2)))))
        _ => Ok(None)
      }
    },
  )
  let policy = @rego.compile_sources(
    ["package demo\nans := custom.double(21)\n"],
    builtins=custom_reg,
  )
  let opts = @rego.default_options()
    .with_builtins(custom_reg)
    .with_step_budget(@rego.step_budget(1_000))
  let ans = @rego.eval_rule(policy, ["demo", "ans"], options=opts)
  assert_eq(ans, Some(@value.Value::int(42)))
}
```

## Parse a Rego v1 module and inspect `# METADATA`

```mbt check
///|
test "parse a Rego v1 module with METADATA and lossless CST" {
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
