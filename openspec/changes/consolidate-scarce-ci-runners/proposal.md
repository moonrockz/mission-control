# Proposal

## Why

GitHub-hosted `macos-latest` runners have low availability and cancel jobs that wait 15 minutes without acquiring a machine. During the v0.14.0 release (Release workflow run `48604471623` and CI run `48604471413`), the CI and Release workflows fired at the same second and queued 7 `macos-latest` and 9 `windows-latest` jobs at once, forcing 6 attempts and 2 hours 26 minutes to publish the release.

Ordinary pull requests also fan out across up to 16 non-Linux runner acquisitions because `ci.yml` runs 3 macOS and 4 Windows jobs and `release.yml` runs a full pull-request dry run on almost every code change. Making default CI runs Linux-only, gating scarce-runner checks behind explicit pull request labels, consolidating runner acquisitions inside workflows, giving administrators an explicit audited smoke-override path for releases, and guarding the runner budget with an executable factory check removes self-inflicted runner starvation while keeping Linux verification fast and mandatory.

## What Changes

- **Linux-only default CI on pull requests and `main`:** Unlabeled pull requests and pushes to `main` in `.github/workflows/ci.yml` run only the Linux jobs (lint, build, portable build, test, portable test, native zig test, script tests, browser tests, Rego Wasm tests, Linux smoke tests, and docs site). `binaries`, `cross-build`, Windows smoke tests, and macOS smoke tests do not run by default.
- **Label-gated non-Linux CI on pull requests:** Add four additive pull request labels (`ci:windows`, `ci:macos`, `ci:binaries`, `ci:full`), live pull request label lookup in `scripts/ci-scope.mbtx` (so toggling a label and selecting "Re-run all jobs" re-plans without a new commit or a `pull_request_target` workflow), separate caller jobs (`smoke-tests-linux`, `smoke-tests-windows`, `smoke-tests-macos`), and per-slice cache records (`ci-linux`, `ci-windows`, `ci-macos`, `ci-binaries`) saved by `ci-ok`. `ci-ok` gates on every slice selected for the run and refuses an unexpected skip of any selected slice.
- **Remove the pull request trigger from `release.yml`:** Drop `on.pull_request`, the `release-dry-run` scope lookup, and `dry-run-ok` from `.github/workflows/release.yml`, matching `.github/workflows/release-tools.yml`. Branch release dry runs use `workflow_dispatch` with `dry_run: true`. This resolves bead `moonbase-cot`.
- **Consolidate smoke-test and release runner acquisitions:**
  - Collapse `.github/workflows/smoke-tests.yml` from 3 jobs per OS to 1 job per OS via a shared `.github/actions/smoke-tests` composite action (with checkout performed by the caller, explicit `shell:` per step, and `github-token` passed as an input).
  - In `.github/workflows/release.yml`, run only builds in Wave 1 (`1x macos-latest` for `build-desktop`, `2x windows-latest` for `binaries` and `build-desktop`) and combine archive smoke, desktop smoke, and `smoke-tests` into 1 clean post-build verification job per OS in Wave 2 (`verify-macos`, `verify-windows`), running archive and desktop smoke first before repo checkout. Split `smoke-darwin-x64` and `smoke-windows-arm64` into static per-platform jobs so skip flags can skip them cleanly. Peak simultaneous `macos-latest` demand during a release drops from 7 to 1.
  - In `.github/workflows/release-tools.yml`, split `smoke` into static per-OS jobs (`smoke-linux`, `smoke-macos`, `smoke-windows`) and combine `darwin-arm64` and Rosetta 2 `darwin-x64` smoke checks into one `macos-latest` job (`smoke-macos`).
- **Admin smoke-override guard and explicit release gate:** Add `skip_macos_smoke` and `skip_windows_smoke` boolean inputs to `workflow_dispatch` on `.github/workflows/release.yml` and `.github/workflows/release-tools.yml`, checked as an audited workflow guard against the triggering actor's GitHub repository `admin` role in `scripts/release.mbtx` and `scripts/release-tools.mbtx`. Add explicit `release-ok` and `release-tools-ok` gate jobs (`if: always()`) that allow `skipped` only for jobs explicitly skipped by `plan` outputs and fail on any `failure`, `cancelled`, or unexpected `skipped`, with `publish` and `release` depending on the gate via plain `success()`.
- **Guidance, testing/review guardrails, and automated budget check:** Add an executable factory check (`ci-runner-budget`, trialed under `checks/drafts/` and promoted to `checks/baseline/` so `mise run validate` blocks regressions using DAG concurrency analysis), add scarce-runner hygiene and `ci:*` label guidance to `test-director` and `code-review`, and update `AGENTS.md`, `SOFTWARE_FACTORY.md`, and the tooling specs in the same change.

### Out of scope

- Automatic re-triggering on label events via `pull_request_target` (blocked by default on public repositories since December 2, 2026 without an external GitHub Actions event policy; toggling a `ci:*` label and clicking "Re-run all jobs" avoids that privileged surface).
- Moving `MOONCAKES_USER_TOKEN` into a protected GitHub Environment (the admin skip check in this change is an audited workflow guard, not a branch-isolation boundary against a `write` collaborator dispatching from an unmerged branch).
- Replacing `macos-15-intel` with Rosetta 2 in `.github/workflows/release.yml`.
- Cross-run artifact reuse (`reuse_run_id`) during an admin override release.
- Scheduled nightly cross-platform runs on `main`.
- Schema or format changes to `scripts/factory-metrics.mbtx` (`format: 1` stays unchanged).
- Changes to published MoonBit library or CLI runtime behavior.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling/ci`: Default pull requests and pushes to `main` are Linux-only; additive `ci:*` labels select Windows, macOS, and binary cross-build slices on pull requests with live label lookup on re-runs, separate per-OS smoke caller jobs, per-slice cache reuse, and strict `ci-ok` gating; `release.yml` no longer runs on pull requests; releases allow an audited administrator `workflow_dispatch` smoke override; an executable factory check (`ci-runner-budget`) enforces the scarce-runner budget during `mise run validate`.
- `tooling/release`: `release.yml` drops pull request dry runs, consolidates Wave 2 post-build verification on clean runners, splits scarce smoke rows into static jobs, adds an audited admin smoke-override guard (`skip_macos_smoke`, `skip_windows_smoke`) in `scripts/release.mbtx`, and gates `publish` and `release` through `release-ok`.
- `tooling/software-factory`: Update the delivery-flow guidance and CI cost rules in `SOFTWARE_FACTORY.md` to match Linux-only default CI, label-gated scarce-runner slices, per-slice cache records, and admin release overrides; enforce scarce-runner hygiene and minimal `ci:*` label guidance in `test-director` and `code-review`.
- `tools/distribution`: Consolidate macOS `darwin-arm64` and Rosetta 2 `darwin-x64` smoke checks into one `macos-latest` job (`smoke-macos`) in `release-tools.yml`, add audited admin-checked `skip_macos_smoke` and `skip_windows_smoke` `workflow_dispatch` inputs in `scripts/release-tools.mbtx`, and gate `release` through `release-tools-ok`.

## Tracking

- Resolves existing bead `moonbase-cot` (*Decide one build for CI and the Release dry run*).
- No new beads issue IDs exist yet; create tracking beads when implementation starts.

## Impact

- **Published modules affected:** None. This change affects no published module.
- **Workflows and actions:** `.github/workflows/ci.yml`, `.github/workflows/smoke-tests.yml`, `.github/workflows/release.yml`, `.github/workflows/release-tools.yml`, `.github/actions/scope/action.yml`, `.github/actions/smoke-tests/action.yml` (new).
- **Task scripts and tests:** `scripts/ci-scope.mbtx`, `scripts/release.mbtx`, `scripts/release-tools.mbtx`, `scripts/features/ci_scope.feature`, and script tests.
- **Factory checks and skills:** `checks/baseline/ci-runner-budget/` (new executable check with `check.mbtx`, `README.md`, and `fixtures/`), `.agents/skills/test-director/references/non-negotiables.md`, `.agents/skills/test-director/references/strict-mode.md`, `.agents/skills/test-director/references/test-catalog-and-commands.md`, `.agents/skills/code-review/SKILL.md`.
- **Repository configuration:** Create the four GitHub labels `ci:windows`, `ci:macos`, `ci:binaries`, and `ci:full`.
- **Documentation:** `AGENTS.md`, `SOFTWARE_FACTORY.md`.
