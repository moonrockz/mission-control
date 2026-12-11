# Tasks

## 1. CI Scope Planner, Label Policy, and Strict `ci-ok` (RUN-1, RUN-2, RUN-3)

- [x] 1.1 Extend `scripts/ci-scope.mbtx` with typed `CiSlice` (`Linux`, `Windows`, `MacOS`, `Binaries`), `CiLabel` parsing (`ci:windows`, `ci:macos`, `ci:binaries`, `ci:full`), `workflow_dispatch` `slices` parsing (default `linux`), Linux-only default on `pull_request`, `push`, and `merge_group`, and live pull request label lookup via `GET /repos/{owner}/{repo}/pulls/{number}`, and verify with unit tests via `mise run test:scripts`.
- [x] 1.2 Update `.github/actions/scope/action.yml` and `.github/workflows/ci.yml` to add `pull-requests: read` on `lint`, emit per-slice scope outputs (`run` / `skip`) and cache keys (`ci-linux`, `ci-windows`, `ci-macos`, `ci-binaries`), split smoke tests into `smoke-tests-linux`, `smoke-tests-windows`, and `smoke-tests-macos`, remove `macos-passed`, enforce in `ci-ok` that every job whose slice output is `run` has result `success`, and save per-slice cache records from `ci-ok`; update `scripts/features/ci_scope.feature` and verify with `mise run test:scripts` and `mise run lint`.
- [x] 1.3 Update `AGENTS.md` and `SOFTWARE_FACTORY.md` to document Linux-only default CI, `ci:*` labels with "Re-run all jobs", per-slice cache records, and admin release overrides, and verify guide/script consistency via `mise run test:scripts`.

## 2. Shared Smoke-Tests Action and Consolidated `smoke-tests.yml` (RUN-5)

- [x] 2.1 Create `.github/actions/smoke-tests/action.yml` (invoked after caller `actions/checkout@v6`, accepting `github-token` input, with explicit `shell:` on every `run:` step) containing the shared platform setup (`MOON_HOME/include` for `clang -fsyntax-only` on Linux/macOS, `windows-unzip` + `hustcer/setup-moonbit` + `jdx/mise-action` on Windows, Coursier cache) and sequential `check-desktop`, `test-extension-kits`, and `test-launch` / platform test steps, and verify YAML syntax via `mise run lint`.
- [x] 2.2 Collapse `.github/workflows/smoke-tests.yml` from three jobs per OS to one job per OS (`timeout-minutes: 45`) calling `actions/checkout@v6` then `.github/actions/smoke-tests`, update `scripts/features/ci_scope.feature` workflow assertions, and verify with `mise run test:scripts` and `mise run lint`.

## 3. Release Workflow Consolidation, PR Removal, Admin Guard, and `release-ok` Gate (RUN-4, RUN-5, RUN-6)

- [x] 3.1 Update `scripts/release.mbtx` to remove `RunTrigger::PullRequest`, add typed `SmokeOverride` (`skip_macos_smoke`, `skip_windows_smoke`) and `ActorRole` (`Admin`, `NonAdmin`) parsing, enforce the audited admin workflow guard using `GITHUB_TRIGGERING_ACTOR` (fallback `GITHUB_ACTOR`) via the collaborator permission API on `workflow_dispatch`, write `skip-macos-smoke` / `skip-windows-smoke` outputs and `GITHUB_STEP_SUMMARY` audit warning, and verify with unit and feature tests via `mise run test:scripts`.
- [x] 3.2 Update `.github/workflows/release.yml` to remove `on.pull_request`, `release-dry-run` scope lookup, and `dry-run-ok`, add `skip_macos_smoke` and `skip_windows_smoke` `workflow_dispatch` inputs, keep Wave 1 build-only (`1x macos-latest`, `2x windows-latest`), consolidate Wave 2 into clean-first `verify-macos` and `verify-windows` jobs (archive smoke + desktop smoke before `actions/checkout@v6` and `.github/actions/smoke-tests`), split `smoke-linux`, `smoke-desktop-linux`, `smoke-darwin-x64`, and `smoke-windows-arm64` into static jobs with explicit `if:` conditions, add `release-ok` (`if: always()`) gating `publish` and `release`, update `scripts/features/ci_scope.feature`, and verify with `mise run test:scripts` and `mise run lint`.

## 4. Tools Release Static Smoke Consolidation, Admin Guard, and `release-tools-ok` Gate (RUN-6, RUN-7)

- [x] 4.1 Update `scripts/release-tools.mbtx` to parse `skip_macos_smoke` and `skip_windows_smoke` with the same audited admin guard (`GITHUB_TRIGGERING_ACTOR` fallback `GITHUB_ACTOR`) and `GITHUB_STEP_SUMMARY` audit warning, and verify with unit tests via `mise run test:scripts`.
- [x] 4.2 Update `.github/workflows/release-tools.yml` to add `skip_macos_smoke` and `skip_windows_smoke` `workflow_dispatch` inputs, split `smoke` into static `smoke-linux`, `smoke-macos` (one `macos-latest` runner testing both `darwin-arm64` and Rosetta 2 `darwin-x64`), and `smoke-windows` jobs, add `release-tools-ok` (`if: always()`) gating `release`, and verify with `mise run lint` and `mise run test:scripts`.

## 5. Scarce-Runner Budget Factory Check and Testing/Review Guardrails (RUN-8)

- [x] 5.1 Author `ci-runner-budget` (`check.mbtx`, `README.md`, valid and defective workflow `fixtures/`) under `checks/drafts/ci-runner-budget/` with full `needs` DAG non-ancestor overlap detection, local `uses:` + static matrix runner resolution, and fail-closed handling on unknown runner expressions; trial with `mise run checks -- draft ci-runner-budget` (confirming valid fixtures and live workflows pass while defective fixtures for release PR triggers, ungated CI scarce jobs / `binaries.yml`, multi-job `smoke-tests.yml`, and depth-1/depth-2 overlapping `macos-latest` jobs fail), then promote to `checks/baseline/ci-runner-budget/` and verify with `mise run validate:factory` and `mise run test:scripts`.
- [x] 5.2 Update `.agents/skills/test-director/references/non-negotiables.md`, `.agents/skills/test-director/references/strict-mode.md`, `.agents/skills/test-director/references/test-catalog-and-commands.md`, and `.agents/skills/code-review/SKILL.md` with scarce-runner hygiene rules, minimal `ci:*` PR label guidance, and updated smoke-test job references, and verify routing and consistency via `mise run validate:factory` and `mise run lint`.

## 6. End-to-End Verification and Live GitHub Trial

- [x] 6.1 Run full local verification (`mise run lint`, `mise run validate`, `mise run test:scripts`) and confirm zero warnings or failures.
- [ ] 6.2 Create the four repository labels (`ci:windows`, `ci:macos`, `ci:binaries`, `ci:full`) on GitHub and verify on the implementation pull request that: (a) an unlabeled push runs Linux-only and passes `ci-ok`, (b) adding `ci:macos` and clicking "Re-run all jobs" fetches live labels, reuses the Linux cache, runs one `macos-latest` job, and passes `ci-ok`, and (c) manual `workflow_dispatch` dry runs of `release.yml` and `release-tools.yml` (normal and with `skip_macos_smoke=true`) pass with peak simultaneous `macos-latest` demand equal to 1 and prove live `GITHUB_TOKEN` collaborator-permission lookup and `release-ok` / `release-tools-ok` gate behavior.

## Workflow follow-up

- Adversarial review completed (Claude Opus 5.5, high, 2026-12-10; all P1/P2/P3 findings folded into this revision before task 1.1).
- Run the `delivery-manager` agent at the review-corrected checkpoint before task 1.1, and again before opening the pull request per `SOFTWARE_FACTORY.md`.
- Close bead `moonbase-cot` once task 3.2 merges.
- Archive `consolidate-scarce-ci-runners` after implementation merges and verify with `mise run validate:openspec`.
