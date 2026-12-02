# Proposal

## Why

`moonrockz/rego` now parses and evaluates strict OPA Rego v1 policies against all 1,501 active Tier-1 OPA `v1.23.0` compliance cases, but real-world policies and OKF validation rules rely on Tier-2 standard library built-ins (`regex.*`, `glob.*`, `semver.*`, `units.*`, `time.*`, `base64.*`, `base64url.*`, `hex.*`, `urlquery.*`, `uri.*`, `uuid.*`, `rand.intn`, `strings.render_template`, `rego.parse_module`) and a pure `test_*` policy test runner. Implementing these pure built-ins with explicit clock and seed injection keeps `moonrockz/rego` zero-I/O across all four targets (`wasm`, `wasm-gc`, `js`, `native`) and unlocks all 403 remaining deferred Phase 3 OPA `v1.23.0` compliance cases plus 15 previously deferred Tier-1 cases.

```rego
package okf.decisions_test

import data.okf.decisions

test_semver_and_regex if {
  semver.is_valid("1.2.3-rc.1")
  regex.match(`^ADR-[0-9]{4}$`, "ADR-0042")
  glob.match("docs/**/*.md", ["/"], "docs/adr/0042.md")
}
```

## What Changes

- **Tier-2 pure standard library built-ins in `moonrockz/rego`**:
  - **Encodings and URIs**: `base64.encode`, `base64.decode`, `base64.is_valid`, `base64url.encode`, `base64url.encode_no_pad`, `base64url.decode`, `hex.encode`, `hex.decode`, `urlquery.encode`, `urlquery.encode_object`, `urlquery.decode`, `urlquery.decode_object`, `uri.parse`, `uri.is_valid`.
  - **Semver and units**: `semver.is_valid`, `semver.compare`, `units.parse`, `units.parse_bytes`.
  - **Pure linear-time RE2-compatible regular expressions and globs**: `regex.is_valid`, `regex.match`, `regex.find_n`, `regex.find_all_string_submatch_n`, `regex.replace`, `regex.split`, `regex.template_match`, `regex.globs_match`, `glob.match`, `glob.quote_meta`.
  - **Pure time, deterministic randomness, UUIDs, template rendering and AST reflection**:
    - Explicit pure `Clock` (`UnixNanos` smart-constructed value) and `RandomSeed` passed through `EngineOptions` and `BuiltinContext` (zero ambient wall clock or host RNG reads).
    - `time.now_ns`, `time.parse_ns`, `time.parse_rfc3339_ns`, `time.parse_duration_ns`, `time.date`, `time.clock`, `time.weekday`, `time.add_date`, `time.diff`, `time.format`.
    - `rand.intn`, `uuid.parse`, `uuid.rfc4122` (deterministic per-key memoized evaluation under `RandomSeed`).
    - `strings.render_template` and `rego.parse_module`.
  - Add `BuiltinRegistry::standard()` (Tier-1 + Tier-2) while keeping `BuiltinRegistry::tier1()` intact for minimal profiles; make `EngineOptions::default()` and `compile` default to `BuiltinRegistry::standard()`.
- **Pure Rego `test_*` unit test runner (`pkgs/rego/testing`)**:
  - Discovers `test_*` and `todo_test_*` rules in a `CompiledPolicy`, evaluates each test under its own `StepBudget` and `EngineOptions`, supports package/rule prefix filters, and returns an immutable `TestReport` (`Pass`, `Fail`, `Skip`, `Error`).
- **OPA `v1.23.0` evaluation compliance expansion and 4-target property laws**:
  - Activate all 23 Phase 3 OPA `v1.23.0` suites (403 cases) and the 15 Phase-3-blocked Tier-1 cases in `tests/rego-acceptance/eval_corpus_wbtest.mbt`.
  - Add Gherkin scenarios for Tier-2 built-ins and the `test_*` runner in `tests/rego-acceptance/`, plus 4-target QuickCheck laws in `tests/rego-laws/` (base64/base64url/hex/urlquery round-trips, semver total-order transitivity, deterministic `Clock`/`RandomSeed` replay, and linear-time regex safety).

### Out of Scope

- Host I/O, network, cryptographic, JWT, GraphQL, JSON Schema, and AWS provider built-ins (`http.send`, `crypto.*`, `io.jwt.*`, `net.*`, `graphql.*`, `json.match_schema`, `providers.aws.*`, `opa.runtime`).
- OKF rule-pack and CLI integration (`okf-rego-validation`, Phase 4).
- Rego v0 legacy syntax and Rego v2 preview operators (`and`, `or`, `not { ... }`).

## Capabilities

### New Capabilities

- `rego/stdlib`: Tier-2 pure standard library built-ins (`base64.*`, `base64url.*`, `hex.*`, `urlquery.*`, `uri.*`, `semver.*`, `units.*`, `regex.*`, `glob.*`, `time.*` via injected `Clock`, deterministic `rand.intn`/`uuid.*` via injected `RandomSeed`, `strings.render_template`, `rego.parse_module`) and the pure Rego `test_*` unit test runner.

### Modified Capabilities

- None. All existing `rego/syntax` and `rego/engine` contracts stay backward compatible (`BuiltinRegistry::tier1()` remains unchanged).

## Tracking

- Tracked under OpenSpec change `rego-stdlib` as Phase 3 of the four-phase Rego v1 roadmap (`rego-syntax` -> `rego-engine` -> `rego-stdlib` -> `okf-rego-validation`).

## Impact

- **Affected published modules**: `moonrockz/rego` (`pkgs/rego`). No other published module is modified.
- **Unpublished test module**: `moonrockz/mission-control-tests` (`tests/rego-acceptance`, `tests/rego-laws`, `tests/README.md`).
- **Dependencies**: Zero new external dependencies required; all Tier-2 built-ins and the RE2-subset NFA regex engine are pure MoonBit across `wasm`, `wasm-gc`, `js`, and `native`.
