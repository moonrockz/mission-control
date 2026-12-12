# moonrockz/rego

Pure MoonBit Open Policy Agent (OPA) Rego v1 policy engine: lexer, lossless error-recovering CST, immutable `SyntaxCursor`, `# METADATA` annotation parser, smart-constructed AST, exact arbitrary-precision `Value` model, extensible `BuiltinRegistry` with Tier-1 and Tier-2 pure standard library built-ins (`regex.*`, `glob.*`, `semver.*`, `units.*`, `time.*`, `base64.*`, `base64url.*`, `hex.*`, `urlquery.*`, `uri.*`, `uuid.*`, `rand.intn`, `strings.render_template`, `rego.parse_module`), HIR compiler with dependency scheduler and cycle/safety checks, explicit-stack Plan VM with deterministic `StepBudget`, `Clock` and `RandomSeed` injection, and a pure `run_tests` unit test runner. Zero I/O; builds and tests on `wasm`, `wasm-gc`, `js` and `native`.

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
        Number(d) => {
          let doubled = d.mul(@value.Decimal::from_int(2)) catch {
            _ => return Ok(None)
          }
          Ok(Some(Number(doubled)))
        }
        _ => Ok(None)
      }
    },
  )
  let policy = @rego.compile_sources(
    ["package demo\nans := custom.double(21)\n"],
    builtins=custom_reg,
  )
  let opts = @rego.default_options().with_step_budget(@rego.step_budget(1_000))
  let ans = @rego.eval_rule(policy, ["demo", "ans"], options=opts)
  assert_eq(ans, Some(@value.Value::int(42)))
}
```

The compiled policy keeps the registry that `compile_sources` gets, and each evaluation uses it. `EngineOptions::with_builtins` does not change it.

## Prepare a policy with entrypoints and host builtins

The package `moonrockz/rego/policy` compiles a policy one time for many evaluations. Each entrypoint is a path with `/`, such as `demo/allow` for `data.demo.allow`, and gets an ID in the order of the list. A host builtin is a function of your program that the policy can call. When it returns `None` or fails, the call is undefined in the policy. A host builtin with the name of a standard builtin takes its place.

```mbt check
///|
test "prepare a policy and evaluate two inputs" {
  let lookup = @policy.HostBuiltin(
    @policy.HostSignature(
      @builtins.BuiltinName("team.of"),
      @policy.HostArity(1),
    ),
    args => if args[0] is String("alice") { Some(String("core")) } else { None },
  )
  let policy = @policy.PreparedPolicy(
    sources=[
      "package demo\ndefault allow := false\nallow if team.of(input.user) == \"core\"\n",
    ],
    entrypoints=[@policy.Entrypoint("demo/allow")],
    host_builtins=[lookup],
    step_budget=@rego.step_budget(1_000),
  )
  guard policy.entrypoint_id(@policy.Entrypoint("demo/allow")) is Some(allow) else {
    fail("no entrypoint")
  }
  let alice = @value.Value::from_json_string("{\"user\": \"alice\"}")
  let bob = @value.Value::from_json_string("{\"user\": \"bob\"}")
  assert_eq(policy.evaluate(allow, input=alice), Some(Bool(true)))
  assert_eq(policy.evaluate(allow, input=bob), Some(Bool(false)))
}
```

## Bounded linear-time glob and RE2 pattern engine (`moonrockz/rego/pattern`)

The package `moonrockz/rego/pattern` exposes the shared pure linear-time `GlobPattern` and `RegexPattern` NFA compiler used by Rego `glob.*` / `regex.*` built-ins and downstream policy matchers, enforcing hard pure-core `PatternLimits::default()` (`256` bytes, nesting depth `16`, and `2048` NFA instructions) across all four targets.

```mbt check
///|
test "compile and match a bounded glob and RE2 pattern" {
  let glob = @pattern.GlobPattern::compile("claude-{sonnet,opus}-4.*")
  assert_true(glob.matches("claude-sonnet-4.6"))
  assert_false(glob.matches("claude-haiku-4.5"))

  let re = @pattern.RegexPattern::compile("^ADR-[0-9]{4}$")
  assert_true(re.is_match("ADR-0042"))
}
```

## Make a `policy.wasm` for OPA hosts

`@bundle.bundle` puts a policy and the engine into one WebAssembly module with the
ABI of `opa build -t wasm`. The OPA SDKs for npm and Java run it. The guide
[Run Rego policies in OPA Wasm hosts](../../docs/guides/rego-wasm.md) has the complete
steps.

## Run pure Rego `test_*` suites with Tier-2 built-ins and injected `Clock`

```mbt check
///|
test "run pure Rego policy tests with Tier-2 built-ins and deterministic Clock" {
  let src =
    #|package okf.checks_test
    #|
    #|test_tier2_helpers if {
    #|  semver.compare("1.10.0", "1.2.0") > 0
    #|  regex.match(`^ADR-[0-9]{4}$`, "ADR-0042")
    #|  glob.match("docs/**/*.{md,yaml}", ["/"], "docs/adr/0042.md")
    #|  units.parse_bytes("2KiB") == 2048
    #|  time.now_ns() == 1700000000000000000
    #|}
    #|
    #|todo_test_future_rule if {
    #|  false
    #|}
    #|
  let policy = @rego.compile_sources([src])
  let opts = @rego.default_options().with_clock(
    @builtins.Clock::from_unix_nanos(1700000000000000000L),
  )
  let report = @rego.run_tests(policy, options=opts)
  assert_true(report.all_passed())
  assert_eq(report.passed_count(), 1)
  assert_eq(report.skipped_count(), 1)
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

## Pass a `moonrockz/numerics` decimal into a Rego policy with no conversion

```mbt check
///|
test "pass a moonrockz/numerics Decimal directly into a Rego Number" {
  let mean = @numerics.Decimal("287").div_round(
    @numerics.Decimal("3"),
    places=2,
  )
  let input = @value.Value::string_object([("score", Number(mean))])
  let policy = @rego.compile_sources([
    "package gate\npass if { input.score == 95.67 }\n",
  ])
  let res = @rego.eval_rule(policy, ["gate", "pass"], input=Some(input))
  assert_eq(res, Some(@value.Value::Bool(true)))
}
```
