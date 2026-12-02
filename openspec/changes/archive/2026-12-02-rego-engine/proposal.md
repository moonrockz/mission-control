# Proposal

## Why

Phase 1 (`rego-syntax`) gave `moonrockz/rego` a strict Rego v1 parser, lossless CST, `# METADATA` extractor and immutable AST verified against OPA `v1.23.0`. Today callers can parse Rego v1 policies into an AST, but cannot compile or evaluate them.

This change implements Phase 2 of the four-phase Rego plan: a pure, deterministic Rego v1 compiler (HIR), structured Plan VM, exact-decimal `Value` model, Tier-1 pure built-in library with caller-extensible registry, and evaluation conformance testing against the already-vendored OPA `v1.23.0` compliance corpus. Once `moonrockz/rego` compiles and evaluates policies across all four targets (`wasm`, `wasm-gc`, `js` and `native`), this change also adds `moonrockz/rego` to the workspace publish list.

For example, a caller can compile a Rego v1 module, supply immutable `Value` data and input, and evaluate a query with a deterministic step budget:

```moonbit
let policy = @rego.compile([src])
let result = policy.eval_query(
  "data.okf.decisions.deny",
  input=doc_input,
  budget=@rego.StepBudget(10_000),
)
```

## What Changes

- **Exact-decimal `Value` model (`moonrockz/rego/value`).** Adds an immutable Rego runtime value type (`Null`, `Bool`, `Number`, `String`, `Array`, `Object`, `Set`) backed by `BigInt` arbitrary-precision decimals so `0.1 + 0.2 == 0.3` and 64-bit integer IDs stay exact on every target. Implements OPA's total deterministic ordering (`Null < Bool < Number < String < Array < Object < Set`), JSON/YAML conversion, and exact value hashing for sets and object keys.
- **Compiler and scheduled HIR (`moonrockz/rego/compile`).** Resolves multi-module `package` namespaces, `import` aliases, and rule/function references across `data.*`; performs variable safety analysis (grounding head variables and negated/comprehension references), stratified negation checks, and cycle detection; reorders expressions in each rule body by variable-binding dependencies; and lowers AST into scheduled High-Level IR (HIR) ready for the Plan VM.
- **Structured Plan VM (`moonrockz/rego/vm`).** Compiles HIR into OPA-style structured plan operations (`Block`, `Scan`, `Break`, `Call`, `With`, `Unify`, `Equal`, `Assign`, `BuildArray`, `BuildSet`, `BuildObject`, `Not`, `BuiltinCall`, `ResultSetAdd`) and executes them in an explicit frame-stack VM with zero host recursion blowup. Supports complete rules (with `eval_conflict_error` detection), partial set rules (`contains`), partial object rules, general ref heads, functions, `default` rules, `else` chains, `some ... in`, `every`, comprehensions, template string `<undefined>` interpolation, `with` scoped overrides (for `input`, `data`, rules and built-ins), virtual-document memoization cache, and deterministic `StepBudget` limits.
- **Tier-1 pure built-ins and extensible registry (`moonrockz/rego/builtins`).** Ships deterministic pure built-ins covering aggregates (`count`, `sum`, `product`, `min`, `max`, `all`, `any`, `sort`), numbers/arithmetic/bitwise, strings (`concat`, `contains`, `startswith`, `endswith`, `lower`, `upper`, `replace`, `replace_n`, `split`, `trim`, `trim_left`, `trim_right`, `trim_prefix`, `trim_suffix`, `trim_space`, `substring`, `indexof`, `indexof_n`, `sprintf`, `format_int`, `strings.count`, `strings.reverse`, `strings.any_prefix_match`, `strings.any_suffix_match`), arrays (`array.concat`, `array.slice`, `array.reverse`), objects (`object.get`, `object.keys`, `object.union`, `object.union_n`, `object.remove`, `object.filter`, `object.subset`), sets (`union`, `intersection`, `and`, `or`), types (`is_number`, `is_string`, `is_boolean`, `is_array`, `is_set`, `is_object`, `is_null`, `type_name`), `walk`, `graph.reachable`, `graph.reachable_paths`, `json.marshal`, `json.unmarshal`, `json.is_valid`, `json.filter`, `json.remove`, `yaml.marshal`, `yaml.unmarshal`, `yaml.is_valid`, and `rego.metadata.rule` / `rego.metadata.chain`. Exposes a pure `BuiltinRegistry` so callers can register custom deterministic built-ins.
- **High-level facade (`moonrockz/rego`).** Adds `CompiledPolicy`, `EngineOptions`, `StepBudget`, `EvalResult`, `BindingSet`, `CompileError` and `EvalError` to the root package facade alongside the Phase 1 syntax APIs.
- **OPA `v1.23.0` evaluation compliance suite and laws.** Extends `tests/rego-acceptance/` to run the vendored `tests/rego-fixtures/opa-v1/` evaluation cases against the VM (comparing `want_result` and `want_error_code`), backed by an explicit tracked manifest separating Tier-1 active suites (must pass 100%) from deferred Phase 3 / out-of-core suites (`regex`, `glob`, `semver`, `time`, `crypto`, `jwt`, `net`, `http`, `graphql`, `uuid`, `units`, `base64`, `hex`, `url`, `uri`, `jsonschema`, `rand`, `providers-aws`, `logic_operators`). Adds 4-target property laws in `tests/rego-laws/` for exact decimal arithmetic, total value ordering, set/object determinism, and step-budget termination.
- **Workspace publication.** Adds `("pkgs/rego", "moonrockz/rego")` to `publish_list` in `scripts/publish.mbtx` and `scripts/release.mbtx`.

### Out of Scope

- Tier-2 pure built-ins (`regex.*`, `glob.*`, `semver.*`, `time.*` via a `Clock` trait, `base64.*`, `base64url.*`, `hex.*`, `urlquery.*`, `units.*`, `strings.render_template`) and the built-in `test_*` policy test runner (Phase 3: `rego-stdlib`).
- Cryptographic, JWT, network, GraphQL, JSON Schema, AWS, and I/O built-ins (`crypto.*`, `io.jwt.*`, `net.*`, `http.send`, `opa.runtime`, `graphql.*`, `json.match_schema`, `rand.*`, `uuid.*`). Callers can supply host-specific built-ins through `BuiltinRegistry` without adding I/O to `pkgs/rego`.
- Partial evaluation (`opa eval --partial`), Wasm bytecode emission, or JIT compilation.
- OKF `ValidationContext` projection, standalone `.rego` `RuleSource`, YAML rule pack `rego:` checks, and `apps/cli` commands (Phase 4: `okf-rego-validation`).

## Capabilities

### New Capabilities

- `rego/engine`: Exact-decimal `Value` model, Rego v1 HIR compiler (resolution, safety, stratification, scheduling), structured Plan VM with `with` scoping and `StepBudget`, Tier-1 pure built-ins with extensible `BuiltinRegistry`, and OPA `v1.23.0` evaluation compliance verification.

### Modified Capabilities

None.

## Tracking

Beads issues will be created when implementation begins; `tasks.md` groups the work into story-sized units ready for Beads tracking.

## Impact

- **Affected published modules:**
  - `moonrockz/rego`: new `value`, `compile`, `builtins` and `vm` packages plus root evaluation facade; added to `publish_list` in `scripts/publish.mbtx` and `scripts/release.mbtx`.
- **Unchanged published modules:** `moonrockz/mission-control-contracts`, `moonrockz/mdc`, `moonrockz/ears`, `moonrockz/okf`, `moonrockz/mission-control-cli`, `moonrockz/mission-control-web`, `moonrockz/mission-control-desktop`, `moonrockz/openspec-ext`, and `moonrockz/mission-control-tools`.
- **Dependencies:** `pkgs/rego` uses `moonbitlang/core` (including `bigint` and `json`) and `moonbit-community/yaml` (already in `pkgs/rego/moon.mod`). No new external dependencies.
- **Tests:** Extended `tests/rego-acceptance/` (OPA `v1.23.0` evaluation compliance runner + manifest) and `tests/rego-laws/` (4-target value, arithmetic, ordering, and VM budget laws).
