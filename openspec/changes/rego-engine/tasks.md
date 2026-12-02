# Tasks

## 1. Exact arbitrary-precision Value model (`pkgs/rego/value`)

- [x] 1.1 Create `pkgs/rego/value` with smart-constructed `Decimal` (`BigInt` normalized coefficient and scale, exact `+`/`-`/`*`/`/`/`%`, exact `1 == 1.0 == 1e0` normalization) and verify arithmetic, precision (`0.1 + 0.2 == 0.3`, >53-bit integers) and error boundaries in unit tests on all four targets (`wasm`, `wasm-gc`, `js`, `native`).
- [x] 1.2 Implement immutable `Value` (`Null`, `Bool`, `Number`, `String`, `Array`, `Object` with arbitrary keys, `Set`), OPA `v1.23.0` total deterministic ordering (`Null < Bool < Number < String < Array < Object < Set`), hashing, OPA template string formatting, and JSON/YAML codecs; verify unit tests cover mixed-type sorting, set deduplication and JSON/YAML round-trips on all four targets.

## 2. Built-in registry and Tier-1 pure built-ins (`pkgs/rego/builtins`)

- [x] 2.1 Create `pkgs/rego/builtins` with smart-constructed `BuiltinName`, `BuiltinSignature`, immutable `BuiltinRegistry` (`tier1()`, `with_builtin()`), and typed `BuiltinError`; verify custom built-in registration and immutability in unit tests on all four targets.
- [x] 2.2 Implement Tier-1 pure built-ins: aggregates (`count`, `sum`, `product`, `min`, `max`, `all`, `any`, `sort`), numbers/arithmetic/bitwise (`numbers.range`, `numbers.range_step`, `abs`, `round`, `ceil`, `floor`, `bits.*`, `to_number`), types (`is_*`, `type_name`), sets (`union`, `intersection`), arrays (`array.*`) and objects (`object.*`); verify unit tests cover valid inputs and soft-undefined type mismatches on all four targets.
- [x] 2.3 Implement Tier-1 string, graph, traversal, codec and metadata built-ins (`concat`, `contains`, `startswith`, `endswith`, `lower`, `upper`, `replace`, `replace_n`, `split`, `trim*`, `substring`, `indexof*`, `sprintf`, `format_int`, `strings.*`, `walk`, `graph.reachable`, `graph.reachable_paths`, `json.*`, `yaml.*`, `rego.metadata.rule`, `rego.metadata.chain`); verify unit tests pass on all four targets.

## 3. Rego v1 compiler, safety checker, scheduler and HIR (`pkgs/rego/compile`)

- [x] 3.1 Create `pkgs/rego/compile` with multi-module namespace resolution (`data.<pkg>`), `import` rewriting (`as` aliases, `input.*`, sibling rules), general ref-head tree expansion (`a.b[c].d`), and duplicate/conflict checks; verify multi-module compilation and typed `CompileError` diagnostics in unit tests on all four targets.
- [x] 3.2 Implement AST desugaring (`some ... in`, `every`, comprehensions, `else` chains, implicit `true` rules, nested calls, template strings), variable safety analysis, dependency-based body scheduling (reordering `x == 2; x = y; y = 2`), stratified negation checks, and rule cycle detection; verify safety/cycle rejections and reordered schedules in unit tests on all four targets.
- [x] 3.3 Implement Plan IR emission lowering scheduled HIR into structured Plan VM operations (`Block`, `Scan`, `Break`, `Call`, `With`, `Unify`, `Equal`, `Assign`, `Not`, collection builders, `FormatTemplate`, `CallBuiltin`, `ResultSetAdd`) with local slot indices; verify emitted plans for rules and standalone queries in unit tests.

## 4. Structured Plan VM (`pkgs/rego/vm`) and root facade (`pkgs/rego`)

- [ ] 4.1 Create `pkgs/rego/vm` with smart-constructed `StepBudget` (rejecting non-positive limits via `EngineError::InvalidBudget`), explicit-stack Plan VM dispatch, structural unification (`=`), backtracking `Scan` loops, `Not`, `ElseChain`, comprehensions, template string `<undefined>` rendering, and `EvalError::BudgetExceeded`; verify unit tests cover backtracking, unification and budget termination on all four targets.
- [ ] 4.2 Implement complete/partial-set/partial-object/function/`default` rule evaluation, `EvalError::Conflict` checks, unified static `data` + virtual document traversal, scoped `with` overrides (for `input`, `data`, rules, functions and built-ins), and per-`with`-scope virtual-document memoization cache; verify unit tests cover conflict detection, `with` isolation and built-in mocking on all four targets.
- [ ] 4.3 Expose `compile`, `CompiledPolicy`, `EngineOptions`, `StepBudget`, `EvalResult`, `BindingSet`, `CompileError`, `EvalError` and value/registry helpers in `pkgs/rego`, update `pkgs/rego/README.mbt.md` with executable `mbt check` evaluation examples, and verify all unit tests and doctests pass on all four targets.

## 5. OPA v1.23.0 evaluation compliance, property laws and publication

- [ ] 5.1 Extend `tests/rego-acceptance/` with Gherkin evaluation scenarios and `eval_corpus_wbtest.mbt` running all active Tier-1 suites in `tests/rego-fixtures/opa-v1/` against the Plan VM (checking `want_result` and `want_error_code`, with an explicit manifest for deferred Phase 3 and out-of-core suites); verify `moon test tests/rego-acceptance` passes on `js` and `native`.
- [ ] 5.2 Extend `tests/rego-laws/` with 4-target QuickCheck laws (explicit seeds, counts and shrinkers) verifying exact `Decimal` arithmetic invariants, total `Value` ordering (reflexivity, antisymmetry, transitivity), set/object determinism, JSON round-trips, and guaranteed `StepBudget` termination; verify `moon test tests/rego-laws` passes on `wasm`, `wasm-gc`, `js` and `native`.
- [ ] 5.3 Add `("pkgs/rego", "moonrockz/rego")` to `publish_list` in both `scripts/publish.mbtx` and `scripts/release.mbtx`, update `tests/README.md`, and run `mise run check`, `moonx scripts/test-scripts.mbtx`, and `openspec validate --all --strict` to confirm every check passes.

## Workflow follow-up

- Run the `code-review` skill against the implementation diff before archiving.
- Archive the `rego-engine` change with `openspec-archive-change` after review and merge requirements are satisfied.
