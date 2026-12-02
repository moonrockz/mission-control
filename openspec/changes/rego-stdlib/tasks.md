# Tasks

## 1. Deterministic Clock, RandomSeed and standard registry profile (`pkgs/rego/builtins`, `pkgs/rego/vm`, `pkgs/rego`)

- [x] 1.1 Add immutable `UnixNanos`, `Clock`, and `RandomSeed` domain types with smart constructors (`Clock::from_unix_nanos`, `Clock::epoch`, `RandomSeed::from_u64`, `RandomSeed::default`) to `pkgs/rego/builtins`, extend `BuiltinContext` with clock/seed/eval-scope memoization slots, and expose `BuiltinRegistry::standard()` alongside unchanged `BuiltinRegistry::tier1()`; verify unit tests cover domain invariants and registry isolation on all four targets (`wasm`, `wasm-gc`, `js`, `native`).
- [x] 1.2 Thread `Clock` and `RandomSeed` through `EngineOptions` in `pkgs/rego/vm` and `pkgs/rego`, switch `EngineOptions::default()` and `compile` to default to `BuiltinRegistry::standard()`, and preserve per-evaluation memoization for `rand.intn` and `uuid.rfc4122`; verify unit tests confirm deterministic replay and zero host clock/entropy access on all four targets.

## 2. Encodings, URIs, semantic versioning and units (`pkgs/rego/builtins`)

- [x] 2.1 Implement pure `base64.encode`, `base64.decode`, `base64.is_valid`, `base64url.encode`, `base64url.encode_no_pad`, `base64url.decode`, `hex.encode`, `hex.decode`, `urlquery.encode`, `urlquery.encode_object`, `urlquery.decode`, `urlquery.decode_object`, `uri.parse`, and `uri.is_valid` matching OPA `v1.23.0`; verify unit tests cover valid inputs, padding edge cases, percent-encoding, and soft-undefined/strict errors on all four targets.
- [x] 2.2 Implement pure `semver.is_valid`, `semver.compare`, `units.parse`, and `units.parse_bytes` using exact `BigInt`/`Decimal` arithmetic (including SI decimal and IEC binary suffixes, fractional values, and prerelease/build-metadata precedence) matching OPA `v1.23.0`; verify unit tests pass on all four targets.

## 3. Pure linear-time RE2 regex engine and glob matcher (`pkgs/rego/builtins`)

- [x] 3.1 Implement a pure linear-time PikeVM/Thompson NFA regular expression engine supporting the RE2 syntax subset used by OPA `v1.23.0` (character classes, POSIX classes, Unicode categories, inline flags `(?imsU)`, non-greedy quantifiers, capture groups, anchors, word boundaries, escape sequences) and wire `regex.is_valid`, `regex.match`, `regex.find_n`, `regex.find_all_string_submatch_n`, `regex.replace`, `regex.split`, `regex.template_match`, and `regex.globs_match`; verify unit tests cover captures, replacement `$1`/`${name}` expansion, invalid syntax, and linear-time adversarial patterns (`a?^n a^n`) on all four targets.
- [x] 3.2 Implement pure `glob.match` and `glob.quote_meta` matching OPA `v1.23.0` (`gobwas/glob` semantics: custom delimiter lists, single-segment `*`, recursive `**`, `?`, character classes `[...]`/`[!...]`, `{a,b}` nested alternatives, and metacharacter escaping); verify unit tests pass on all four targets.

## 4. Pure time, deterministic randomness, UUIDs, template rendering and AST reflection (`pkgs/rego/builtins`)

- [ ] 4.1 Implement pure `time.now_ns`, `time.parse_ns`, `time.parse_rfc3339_ns`, `time.parse_duration_ns`, `time.date`, `time.clock`, `time.weekday`, `time.add_date`, `time.diff`, and `time.format` over exact `BigInt` Unix nanoseconds, proleptic Gregorian calendar arithmetic, Go reference-time layout formatting/parsing, and fixed-offset/UTC/named-zone handling matching OPA `v1.23.0`; verify unit tests cover leap years, negative timestamps, duration units, and calendar normalization on all four targets.
- [ ] 4.2 Implement deterministic `rand.intn`, `uuid.parse`, `uuid.rfc4122` (pure keyed derivation from `RandomSeed` with per-evaluation memoization), `strings.render_template` (Go `text/template` subset used by OPA), and `rego.parse_module` (delegating to `pkgs/rego/syntax` and `pkgs/rego/ast` to produce OPA's JSON AST representation); verify unit tests pass on all four targets.

## 5. Pure Rego `test_*` unit test runner (`pkgs/rego/testing`) and root facade (`pkgs/rego`)

- [ ] 5.1 Create `pkgs/rego/testing` with immutable `TestFilter`, `TestStatus` (`Pass`, `Fail`, `Skip`, `Error`), `TestCaseResult`, `TestReport`, and pure `run_tests(policy, data, options, filter)` discovering `test_*` and `todo_test_*` rules in deterministic sorted order and running each test under an isolated `StepBudget`; verify unit tests cover passing, failing, skipped, budgeted, filtered, and `with`-mocked Rego tests on all four targets.
- [ ] 5.2 Re-export `Clock`, `UnixNanos`, `RandomSeed`, `BuiltinRegistry::standard`, `TestFilter`, `TestStatus`, `TestCaseResult`, `TestReport`, and `run_tests` from `pkgs/rego`, add executable `mbt check` examples to `pkgs/rego/README.mbt.md`, and verify `moon info`, `moon test`, and `moon check --deny-warn` pass on all four targets.

## 6. OPA `v1.23.0` Tier-2 compliance, four-target property laws and verification

- [ ] 6.1 Activate all 23 Phase 3 OPA `v1.23.0` suites (403 cases) and the 15 Phase-3-blocked Tier-1 cases in `tests/rego-acceptance/eval_corpus_wbtest.mbt` and add Gherkin scenarios for Tier-2 built-ins and `run_tests` in `tests/rego-acceptance/`; verify `moon test tests/rego-acceptance` passes on `js` and `native`.
- [ ] 6.2 Add 4-target QuickCheck laws in `tests/rego-laws/` (explicit seeds, counts, and shrinkers) for `base64`/`base64url`/`hex`/`urlquery` round-trips, `semver.compare` total-order transitivity/antisymmetry, deterministic `Clock`/`RandomSeed` replay, and linear-time regex safety; verify `moon test tests/rego-laws` passes on `wasm`, `wasm-gc`, `js`, and `native`.
- [ ] 6.3 Update `tests/README.md` with the activated Phase 3 coverage and run `mise run check`, `moonx scripts/test-scripts.mbtx`, and `openspec validate --all --strict` to confirm every check passes.

## Workflow follow-up

- Run the `code-review` skill against the implementation diff before archiving.
- Archive the `rego-stdlib` change with `openspec-archive-change` after review and merge requirements are satisfied.
