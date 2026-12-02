# Tasks

## 1. Wire `moonrockz/rego` into `moonrockz/okf` and project `ValidationContext` (`pkgs/okf/packs`)

- [ ] 1.1 Add `"moonrockz/rego@0.3.0"` to `pkgs/okf/moon.mod` and import `moonrockz/rego` packages in `pkgs/okf/packs/moon.pkg`; verify `mise run validate:versions` and `moon check --deny-warn` pass on all four targets (`wasm`, `wasm-gc`, `js`, `native`).
- [ ] 1.2 Implement pure deterministic `ValidationContext`-to-Rego `input` projection (`documents`, `bundles`, `links`, plus per-document `document`/`bundle`), `Instant`-to-`@rego.Clock` conversion, and shared Rego finding-to-`@okf.Issue` decoding with `EvalError` containment in `pkgs/okf/packs/rego_input.mbt`; verify unit tests cover metadata, headings, links, bundle scoping, `time.now_ns()`, and `BudgetExceeded` containment on all four targets.

## 2. Embedded YAML `rego:` check in `RulePack` (`pkgs/okf/packs`)

- [ ] 2.1 Add opaque immutable `RegoCheck`, `Check::Rego(RegoCheck)`, and `PackProblem::InvalidRego` to `pkgs/okf/packs`, parsing both inline string shorthand (`rego: | ...`) and structured mapping form (`rego: { module, rule?, budget? }`) with compile-time validation inside `RulePack::RulePack`; verify unit tests cover valid checks, string/object/boolean findings, syntax/compile/missing-rule/bad-budget errors, and `SeveralChecks` rejection on all four targets.
- [ ] 2.2 Update `pkgs/okf/packs/README.mbt.md` with an executable `mbt check` example for an embedded YAML `rego:` check and verify `moon test pkgs/okf/packs` passes on all four targets.

## 3. Standalone `.rego` `RuleSource` via `# METADATA` and layer merge (`pkgs/okf/packs`)

- [ ] 3.1 Implement opaque immutable `RegoPolicy`, `RegoExportedRule`, and `RegoPolicyLoad` in `pkgs/okf/packs/rego_policy.mbt`, discovering rules from rule-scope `# METADATA` (`custom.okf.rule`, `severity`, `overridable`, `replaces`, `budget`, `title`/`description`) and vocabulary from package-scope `custom.okf.vocabulary`; verify unit tests cover valid policies, duplicate rule names, invalid severities, and policies with zero exported rules on all four targets.
- [ ] 3.2 Add `RuleSource::RegoSource(RegoPolicyLoad)` and integrate it into `RulePlan::merge` (stricter-only severity/disable enforcement, `replaces`, `overridable`, bundle scoping, and invalid-policy `rule-pack-invalid` isolation); verify unit tests and `moon info` pass on all four targets.

## 4. CLI integration for `.rego` rule sources and `kb rules` commands (`apps/cli`)

- [ ] 4.1 Extend `apps/cli/command/validate.mbt` to load `.rego` files from `--use`, `kb.use`, and bundle `x-mission-control.use` as `RuleSource::RegoSource` (exit code 2 on missing `--use` file; `rule-pack-invalid` on invalid config/bundle `.rego` file); verify unit tests in `apps/cli/command/validate_test.mbt` pass on all four targets.
- [ ] 4.2 Extend `apps/cli/command/rules.mbt` so `kb rules list`, `kb rules show`, `kb rules check` (reporting `.rego` parse/compile/metadata diagnostics with line numbers), and `kb rules test` (running both YAML `rego:` fixtures and standalone `.rego` + adjacent `*_test.rego` suites via `@rego.run_tests`) work in text and JSONL; verify unit tests in `apps/cli/command/rules_test.mbt` pass on all four targets.

## 5. Acceptance scenarios, property laws and end-to-end verification (`tests/`)

- [ ] 5.1 Add Gherkin acceptance scenarios in `tests/okf-acceptance/` (embedded YAML `rego:` checks, standalone `.rego` `# METADATA` policies, stricter-only layer merge, `replaces`, and `StepBudget` containment) and `tests/cli-acceptance/` (`kb validate --use *.rego`, `kb rules check *.rego`, `kb rules test *.rego`); verify `moon test tests/okf-acceptance tests/cli-acceptance` passes on `js` and `native`.
- [ ] 5.2 Add 4-target QuickCheck laws in `tests/okf-laws/` verifying deterministic `RulePlan::merge` with `RuleSource::RegoSource` (stricter-only invariants and replay determinism); update `tests/README.md` and run `mise run check`, `moonx scripts/test-scripts.mbtx`, and `openspec validate --all --strict` to confirm every check passes.

## Workflow follow-up

- Run the `code-review` skill against the implementation diff before archiving.
- Archive the `okf-rego-validation` change with `openspec-archive-change` after review and merge requirements are satisfied.
