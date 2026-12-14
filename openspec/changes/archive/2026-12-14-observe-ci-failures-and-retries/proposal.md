# Proposal

## Why

`mise run factory:metrics` (`scripts/factory-metrics.mbtx`) currently inspects only the last attempt of each CI workflow run and drops multi-attempt runs from duration summaries, reporting only a bare `runs.rerun` integer. When transient failures or flaky jobs—such as Maven Central HTTP 429 in `Test Rego policy modules` or a WebKit flake in `Test browser` during PR #224—force 30+ minute retry cycles, the metrics report hides which jobs failed, whether retries recovered them, and how much elapsed time was lost before the final attempt started.

## What Changes

- Extend `scripts/factory-metrics.mbtx` to read attempt metadata and paginated jobs for earlier attempts (`1 .. run_attempt - 1`) of multi-attempt runs in the window (adding zero extra GitHub API calls for single-attempt runs), preserving independent per-attempt completeness validation, latest-attempt `job_wait`/`jobs` semantics, and strict report privacy.
- Map job names through a closed allowlist of canonical CI job labels (falling back to `"other"`) so no raw GitHub job name, author, branch, or pull request title can leak into text or JSON reports.
- Add three additive top-level measurements to both text and JSON (`"format": 1`) output of `mise run factory:metrics`:
  - `run_failures`: outcome counts for runs in the window: `passed_first_attempt`, `retry_recovered` (multi-attempt runs that had a prior failure or starvation and succeeded on the final attempt), `rerun_without_failure` (multi-attempt runs with no prior failure or starvation, such as coverage expansion via `ci:macos`), `failed_terminal` (completed runs whose final conclusion is failure or timed out), and `runner_starved_runs` (independent overlapping count of runs—including cancelled runs—with at least one fresh `WithoutMachine` job in any read attempt).
  - `retry_cost`: `Summary` (`count`, `median`, `p90`, `max` when non-empty; `count: 0` only when empty) of elapsed seconds from initial run creation (`created_at`) to latest attempt start (`run_started_at`) across multi-attempt runs that experienced a prior failure or runner starvation.
  - `failed_jobs`: deterministic breakdown per canonical job label (`job`, `total_failures`, `retry_recovered`, `terminal_failures`, `unresolved_failures`, `runner_starved`) ordered by `total_failures` descending then `job` ascending, excluding aggregate `ci-ok` when a concrete job failed or starved in the same attempt and excluding carried-over jobs from fresh failure counts.
- Update `SOFTWARE_FACTORY.md` (`Metrics` table and guidance) and add concise operational pointers in `.agents/skills/delivery-manager/SKILL.md` and `.agents/skills/test-director/SKILL.md` rather than creating a standalone agent/skill (evaluated in `design.md`).
- Extend `MetricsWorld` in `scripts/factory-metrics.mbtx` to be attempt-aware, add request-planner tests, and add Gherkin scenarios in `scripts/features/factory_metrics.feature`.

### Out of Scope

- Creating a new standalone CI-reliability agent, skill, and per-tool agent wrappers (evaluated and deferred in `design.md`).
- Downloading and regex-parsing raw GitHub Actions job log archives (keeps `factory:metrics` fast, deterministic, and within GitHub API limits).
- Modifying `pkgs/factory` (the per-change situation ledger) or writing to GitHub.

## Capabilities

### New Capabilities

_(None.)_

### Modified Capabilities

- `tooling/software-factory`: Scope existing job-class totals explicitly to latest-attempt jobs, extend `factory:metrics` to read prior attempts of multi-attempt runs, report `run_failures`, `retry_cost`, and `failed_jobs` with canonical privacy-safe job labels, and update software-factory guidance.

## Tracking

- Campaign tracking issue: [#226](https://github.com/moonrockz/mission-control/issues/226)
- Observed incidents: workflow runs `49350527336`, `48369779354`, `49121702234`, and `47402576247`

## Impact

- **Published modules affected:** None.
- **Files affected:** `scripts/factory-metrics.mbtx`, `scripts/features/factory_metrics.feature`, `SOFTWARE_FACTORY.md`, `.agents/skills/delivery-manager/SKILL.md`, `.agents/skills/test-director/SKILL.md`.
