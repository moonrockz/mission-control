# rego/engine Specification

## Purpose

Compile strict OPA Rego v1 AST modules and queries into scheduled High-Level IR (HIR) and evaluate them on an immutable, deterministic Plan VM with exact arbitrary-precision numbers, Tier-1 pure built-ins, extensible `BuiltinRegistry`, and `StepBudget` termination guarantees, verified against the vendored OPA `v1.23.0` compliance corpus.

```rego
package okf.decisions

deny contains msg if {
  some doc in input.documents
  doc.type == "Decision"
  not doc.fields.owner
  msg := $"decision {doc.path} has no owner"
}
```

## Requirements

### Requirement: Exact arbitrary-precision Value model
The library SHALL represent Rego runtime values with an immutable `Value` type (`Null`, `Bool`, `Number`, `String`, `Array`, `Object` and `Set`) backed by `BigInt` arbitrary-precision decimal numbers. The library SHALL convert between `Value`, JSON and YAML without mutating stored collections.

#### Scenario: Exact decimal arithmetic
- **WHEN** the engine evaluates `0.1 + 0.2 == 0.3`
- **THEN** the query returns `true` with no IEEE-754 rounding error

#### Scenario: Large integer precision
- **WHEN** the engine parses and compares `9007199254740993 == 9007199254740992`
- **THEN** the query returns `false` because both integers retain full precision

### Requirement: Deterministic value ordering and equality
The library SHALL define a total deterministic order across all `Value` variants matching OPA `v1.23.0` (`Null < Bool(false < true) < Number < String < Array < Object < Set`) and SHALL treat numerically equal decimals such as `1` and `1.0` as equal values.

#### Scenario: Mixed-type sort order matches OPA v1.23.0
- **WHEN** the engine evaluates `sort([1, "a", true, null, [], {}, set()])`
- **THEN** the result is `[null, true, 1, "a", [], {}, set()]`

#### Scenario: Set deduplicates numerically equal numbers
- **WHEN** the engine evaluates `count({1, 1.0, 1e0})`
- **THEN** the result is `1`

### Requirement: Multi-module resolution and imports
The compiler SHALL merge multiple Rego v1 modules into the `data.*` package tree, resolve `import data...` and `import input...` aliases (including `as` aliases and implicit sibling references), and reject conflicting non-compatible rule definitions with typed `CompileError` diagnostics.

#### Scenario: Cross-package import with alias
- **WHEN** module `a` defines `package lib; f(x) := x + 1` and module `b` imports `data.lib as l` and calls `l.f(2)`
- **THEN** compilation succeeds and evaluating module `b` produces `3`

#### Scenario: Duplicate import alias rejected
- **WHEN** a module imports two different paths under the same alias `x`
- **THEN** the compiler raises a typed `CompileError` naming the conflicting alias and source span

### Requirement: Variable safety, stratification and cycle detection
The compiler SHALL check that every rule head variable, negated variable and comprehension variable is grounded in a positive expression, SHALL reject unstratified recursion through negation, and SHALL reject cyclic rule dependencies with typed `CompileError` diagnostics carrying source spans.

#### Scenario: Unsafe variable in rule head
- **WHEN** the compiler compiles `package test\np := x if { input.ok }\n`
- **THEN** the compiler raises a typed `CompileError::UnsafeVar` naming `x` and its span

#### Scenario: Direct recursive rule cycle
- **WHEN** the compiler compiles `package test\np if { q }\nq if { p }\n`
- **THEN** the compiler raises a typed `CompileError::CyclicRule` naming the cycle

### Requirement: HIR lowering and dependency scheduling
The compiler SHALL lower resolved AST modules and queries into scheduled High-Level IR (HIR) by reordering body expressions so variable producers run before consumers, desugaring `every`, `some ... in`, comprehensions and template strings, and resolving built-in and rule references to indexed slots.

#### Scenario: Reordered unification expressions
- **WHEN** the engine evaluates `x == 2; x = y; y = 2`
- **THEN** the compiler schedules `y = 2`, then `x = y`, then `x == 2` so evaluation succeeds with `x = 2, y = 2`

#### Scenario: Desugared every quantifier
- **WHEN** the engine evaluates `every x in [2, 4, 6] { x % 2 == 0 }`
- **THEN** the compiler lowers `every` to structured negation and iteration and evaluation succeeds

### Requirement: Structured Plan VM execution
The VM SHALL execute compiled HIR plans on an explicit frame stack using structured `Block`, `Scan`, `Break`, `Call`, `With`, `Unify`, `Equal`, `Not` and collection-builder operations, supporting backtracking iteration, structural unification (`[a, 2] = [1, b]`), comprehensions and `else` chains without recursive host stack growth.

#### Scenario: Structural unification and backtracking
- **WHEN** the engine evaluates `some x in [[1, 10], [2, 20]]; [2, v] = x`
- **THEN** the VM unifies `x` with `[2, 20]` and binds `v = 20`

#### Scenario: Comprehension inside rule body
- **WHEN** the engine evaluates `[y | some x in [1, 2, 3]; y := x * 2]`
- **THEN** the VM returns `[2, 4, 6]`

### Requirement: Rule semantics and conflict detection
The VM SHALL evaluate complete rules (raising `EvalError::Conflict` when two definitions produce distinct values), partial set rules (returning an empty set when no body matches), partial object rules (raising `EvalError::Conflict` on conflicting values for the same key), general ref heads (`a.b[c].d`), functions and `default` fallbacks, mounted alongside static `data` documents.

#### Scenario: Complete rule conflict raises eval conflict error
- **WHEN** a module defines `p := 1 if { true }` and `p := 2 if { true }`
- **THEN** evaluating `data.test.p` raises `EvalError::Conflict`

#### Scenario: Unmatched partial set returns empty set
- **WHEN** a module defines `deny contains msg if { false; msg := "bad" }`
- **THEN** evaluating `data.test.deny` returns `set()` rather than undefined

#### Scenario: General ref head merges with static data
- **WHEN** static `data` holds `{"test": {"a": {"x": 1}}}` and a rule defines `a.y := 2`
- **THEN** evaluating `data.test.a` returns `{"x": 1, "y": 2}`

### Requirement: Template string evaluation
WHEN the VM evaluates a template string (`$"..."` or `` $`...` ``), the VM SHALL format each defined expression value matching OPA `v1.23.0` string formatting and SHALL substitute `<undefined>` for any interpolation expression that evaluates to undefined without failing the enclosing expression.

#### Scenario: Undefined interpolation becomes literal placeholder
- **WHEN** the engine evaluates `msg := $"user={input.missing}"` with empty input
- **THEN** `msg` binds to `"user=<undefined>"`

#### Scenario: Collection interpolation formatting
- **WHEN** the engine evaluates `msg := $"{[1, "a", true]}"`
- **THEN** `msg` binds to `"[1, \"a\", true]"`

### Requirement: Scoped with overrides and virtual-doc caching
WHEN an expression carries `with <target> as <value>` modifiers, the VM SHALL apply scoped overlays to `input`, `data`, rules, functions or built-ins for the duration of that expression and SHALL isolate the virtual-document memoization cache so mocked values never leak outside the `with` scope.

#### Scenario: Scoped input override does not leak
- **WHEN** a rule evaluates `p` with `input.admin as true` and then evaluates `p` without `with` while `input.admin` is `false`
- **THEN** the first evaluation sees `true` and the second sees `false`

#### Scenario: Built-in function mocked with a Rego function
- **WHEN** a rule evaluates `count([1, 2]) with count as mock_count` where `mock_count(_) := 99`
- **THEN** the expression evaluates to `99`

### Requirement: Deterministic StepBudget limits
The library SHALL provide a smart-constructed `StepBudget` type requiring a positive step count and SHALL abort VM execution with `EvalError::BudgetExceeded` once the instruction step counter reaches the budget.

#### Scenario: Non-positive StepBudget rejected
- **WHEN** a caller constructs `StepBudget(0)` or `StepBudget(-5)`
- **THEN** the smart constructor raises a typed `EngineError::InvalidBudget`

#### Scenario: Exhausted budget terminates cleanly
- **WHEN** a caller evaluates a large comprehension with `StepBudget(5)`
- **THEN** evaluation halts deterministically and raises `EvalError::BudgetExceeded`

### Requirement: Tier-1 pure built-ins and custom BuiltinRegistry
The library SHALL ship deterministic Tier-1 pure built-ins (aggregates, arithmetic, bitwise, strings, arrays, objects, sets, types, `walk`, `graph.reachable`, `graph.reachable_paths`, `json.*`, `yaml.*` and `rego.metadata.rule`/`chain`) and SHALL provide an immutable `BuiltinRegistry` allowing callers to register custom pure built-ins.

#### Scenario: Built-in graph reachability and walk
- **WHEN** the engine evaluates `graph.reachable({"a": ["b"], "b": ["c"], "c": []}, {"a"})`
- **THEN** the result is `{"a", "b", "c"}`

#### Scenario: Custom caller-registered built-in
- **WHEN** a caller registers `custom.double(x)` in a `BuiltinRegistry` and compiles a policy calling `custom.double(21)`
- **THEN** evaluating the policy returns `42`

#### Scenario: Metadata built-in reads Phase 1 annotations
- **WHEN** a rule annotated with `# METADATA\n# title: Check owner` calls `rego.metadata.rule()`
- **THEN** the call returns an object containing `{"scope": "rule", "title": "Check owner"}`

### Requirement: OPA v1.23.0 evaluation compliance oracle
The acceptance suite SHALL evaluate the vendored OPA `v1.23.0` compliance cases in `tests/rego-fixtures/opa-v1/` against the VM, checking `want_result` and `want_error_code` for every active Tier-1 suite and recording deferred Phase 3 and out-of-core suites in an explicit manifest.

#### Scenario: Active Tier-1 OPA v1.23.0 corpus passes
- **WHEN** the acceptance suite executes all manifested Tier-1 OPA `v1.23.0` suites (core language, unification, comprehensions, `every`, `else`, `with`, partial/complete/default rules, ref heads, template strings, metadata, aggregates, arithmetic, arrays, objects, sets, strings, types, `walk`, `graph.reachable`, `json` and `yaml`)
- **THEN** every active case matches its expected result set or error code

### Requirement: Pure four-target publication
The `moonrockz/rego` module SHALL perform zero I/O across all packages except the package that holds the imports and exports of the policy module, SHALL pass all unit tests and property laws of the other packages on `wasm`, `wasm-gc`, `js` and `native`, and SHALL be listed in `publish_list` in both `scripts/publish.mbtx` and `scripts/release.mbtx`.

#### Scenario: Publish list consistency and four-target green check
- **WHEN** the test runner executes `mise run check` and `moonx scripts/test-scripts.mbtx`
- **THEN** `publish_list` matches between `scripts/publish.mbtx` and `scripts/release.mbtx`, and all four targets pass every test and build

#### Scenario: Package of the policy module
- **WHEN** the test runner builds the package that holds the imports and exports of the policy module
- **THEN** it builds for `wasm-gc` only, and its `moon.pkg` file gives the reason
