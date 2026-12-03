# Proposal

## Why

YAML rule packs in `moonrockz/okf/packs` express five fixed checks (`require`, `one-of`, `links`, `unique`, `section`), which cannot express cross-field logic, semantic version or regex constraints, date checks, or multi-document graph policies without writing MoonBit code. With `moonrockz/rego` now shipping the full pure OPA Rego v1 syntax, engine, Tier-1 + Tier-2 standard library, and `test_*` runner across all four targets, OKF and the Mission Control CLI can let policy authors write custom validation rules in Rego—either embedded inline inside YAML rule packs or as standalone `.rego` policy files annotated with `# METADATA`—while keeping the core pure and zero-I/O across `wasm`, `wasm-gc`, `js`, and `native`.

```rego
package okf.decisions

# METADATA
# title: Accepted decision needs owner and valid semver tag
# custom:
#   okf:
#     rule: decision-owner-and-version
#     severity: error
deny contains finding if {
  some doc in input.documents
  doc.type == "Decision"
  doc.status == "accepted"
  not doc.fields.owner
  finding := {
    "bundle": doc.bundle,
    "path": doc.path,
    "message": "accepted decision has no owner",
    "hint": "Add `owner` to the frontmatter.",
  }
}
```

## What Changes

- **Pure OKF-to-Rego input projection and runtime integration in `moonrockz/okf/packs`**:
  - Project `ValidationContext` (`knowledge`, `graph`, `now`) into an immutable, deterministic Rego `Value` (`documents`, `bundles`, `links`, plus per-document `document` and `bundle` for inline pack checks) and inject `ctx.now` into `@rego.Clock` with a bounded positive `StepBudget`.
  - Report Rego runtime failures (`BudgetExceeded`, `Conflict`, `BuiltinFailure`) cleanly as `rule-pack-invalid` / rule issues on the pack or policy origin without aborting other rules.
- **Embedded YAML `rego:` check in `RulePack` (`moonrockz/okf/packs`)**:
  - Extend `Check` with `Rego(RegoCheck)` supporting both string shorthand (`rego: | ...`) and structured mapping form (`rego: { module: ..., rule: deny, budget: ... }`), mutually exclusive with existing check types.
  - Parse and compile the Rego module once during `RulePack::RulePack`, verifying the target rule exists and raising typed `PackError` diagnostics on syntax, compile, or missing-rule errors.
  - Convert Rego results (set/array of strings, set/array of `{message, line?, hint?}` objects, or boolean `true`) into `@okf.Issue` findings on each selected document.
- **Standalone `.rego` `RuleSource` via `# METADATA` (`moonrockz/okf/packs`)**:
  - Add opaque immutable `RegoPolicy` and `RegoPolicyLoad` domain types and `RuleSource::RegoSource(RegoPolicyLoad)` participating in `RulePlan::merge` with full stricter-only layer enforcement (`severity`, `overridable`, `replaces`, `disabled`, and `vocabulary`).
  - Discover exported rules from rule-scope `# METADATA` (`custom.okf.rule`, optional `severity`, `overridable`, `replaces`, `budget`, `title`/`description`) and shared vocabulary keys from package-scope `# METADATA` (`custom.okf.vocabulary`).
- **CLI integration in `moonrockz/mission-control-cli`**:
  - Support `.rego` files in `--use`, `kb.use`, and bundle `x-mission-control.use` (loading via `RegoPolicyLoad`, exiting with 2 on missing `--use` file and reporting `rule-pack-invalid` on invalid config/bundle `.rego` files).
  - Support `.rego` rules in `kb rules list`, `kb rules show`, `kb rules check` (validating `.rego` syntax, compilation, and `# METADATA` exports), and `kb rules test` (running both YAML `rego:` fixture tests and pure Rego `test_*` / `todo_test_*` suites via `@rego.run_tests`).

### Out of Scope

- Host-I/O, network, cryptographic, JWT, or external OPA bundle server features (`http.send`, `crypto.*`, `io.jwt.*`, remote policy fetching).
- Web UI (`apps/web`) and desktop shell (`apps/desktop`) policy editor UI.
- Changing existing YAML check syntax or breaking existing `RulePack` and `RulePlan` contracts.

## Capabilities

### New Capabilities

- `okf/rego-rules`: Pure OKF knowledge-graph projection to Rego `input`, embedded YAML `rego:` checks in rule packs, standalone `.rego` policy sources via `# METADATA`, deterministic `Clock`/`StepBudget` execution, and integration with `RulePlan::merge` stricter-only layers.

### Modified Capabilities

- `cli/kb-validate`: Extend `--use` and configuration/bundle rule sources to accept `.rego` policy files alongside built-in profiles and YAML rule packs.
- `cli/kb-rules`: Extend `kb rules check` to validate standalone `.rego` policy files and embedded YAML `rego:` checks, and extend `kb rules test` to run pure Rego `test_*` / `todo_test_*` unit tests alongside YAML fixture tests.

## Tracking

- Tracked under OpenSpec change `okf-rego-validation` as Phase 4 of the four-phase Rego v1 roadmap (`rego-syntax` -> `rego-engine` -> `rego-stdlib` -> `okf-rego-validation`).

## Impact

- **Affected published modules**:
  - `moonrockz/okf` (`pkgs/okf/moon.mod` adds `"moonrockz/rego@0.3.0"`; `pkgs/okf/packs/` adds pure Rego projection, embedded `rego:` check, and standalone `RegoPolicy` `RuleSource`).
  - `moonrockz/mission-control-cli` (`apps/cli/command/` loads `.rego` rule sources in `validate` and `rules`, checks `.rego` files in `kb rules check`, and runs `@rego.run_tests` in `kb rules test`).
- **Unpublished test module**: `moonrockz/mission-control-tests` (`tests/okf-acceptance`, `tests/cli-acceptance`, `tests/okf-laws`, `tests/README.md`).
- **Targets**: All library code in `moonrockz/okf/packs` remains pure and zero-I/O across `wasm`, `wasm-gc`, `js`, and `native`.
