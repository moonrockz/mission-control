# Design

## Context

`scripts/factory-metrics.mbtx` (`mise run factory:metrics`) reads workflow runs and jobs for `.github/workflows/ci.yml` plus pull requests via `gh`, validates completeness on every paginated list, and renders a deterministic text or JSON (`"format": 1`) report. Its measurement keys are mechanically checked against the `Metrics` table in `SOFTWARE_FACTORY.md` by `mise run test:scripts`.

Currently, `factory-metrics.mbtx` reads only the last attempt of each run (`.../runs/<id>/attempts/<run_attempt>/jobs`), ignores job names, and discards multi-attempt runs from duration summaries. Live GitHub Actions history from this repository highlights four real edge cases that must be modeled cleanly:
- Run `49350527336`: attempt 1 failed in `Test Rego policy modules` and `Test browser (chromium, webkit, firefox)` (+ `ci-ok`); attempt 2 succeeded, with `1881` seconds elapsed from `created_at` (`17:40:02Z`) to attempt 2 `run_started_at` (`18:11:23Z`).
- Coverage-expansion reruns (`ci:macos` added after a passing Linux run -> **Re-run all jobs**): attempt 1 succeeded with zero failures and attempt 2 succeeded; this is intentional coverage expansion, not a failure recovery.
- Run `48369779354`: attempt 1 failed a Linux job and starved a macOS job; attempt 2 recovered the Linux job while starving the macOS job again and ending in `failure`.
- Run `49121702234`: attempt 1 failed `Test browser`, and attempt 2 ended `cancelled`.
- Run `47402576247`: attempt 1 had two `WithoutMachine` macOS jobs at `18:54:29Z`, while the latest attempt started at `21:27:01Z`—proving each prior attempt needs its own `run_started_at` so attempt 1's jobs are not misclassified as `CarriedOver`.

## Goals / Non-Goals

**Goals:**
- Surface unambiguous failure classifications (`run_failures`), elapsed failure-retry cost (`retry_cost`), and per-job failure/starvation counts (`failed_jobs`) in `mise run factory:metrics`.
- Fetch prior-attempt metadata and jobs only for multi-attempt runs (`run_attempt > 1`), preserving independent per-attempt completeness validation and zero extra requests for single-attempt runs.
- Enforce report privacy mechanically via a closed allowlist of canonical CI job labels (with fallback `"other"`), guaranteeing no author, branch, or PR title can leak through a GitHub job name.
- Keep `"format": 1` backwards-compatible via strictly additive top-level measurement keys, keeping `retry_cost` as a standard `Summary` (`{"count": 0}` when empty) and scoping legacy `jobs` / `job_wait` totals explicitly to latest-attempt jobs.
- Decide explicitly whether CI failure observability warrants a dedicated factory agent/skill or belongs in existing skills and guidance.

**Non-Goals:**
- Downloading or regex-scraping unstructured GitHub Actions job logs.
- Introducing a new standalone agent or per-tool agent wrapper files.
- Changing `pkgs/factory` (the event-sourced per-change situation ledger).

## Decisions

### OBS-1. Attempt-aware model, prior-attempt metadata reads, and canonical job labels

- **Attempt-aware representation:** Store each prior attempt as `AttemptRecord { attempt : AttemptNumber, started_at : UtcInstant, jobs : ReadOnlyArray[WorkflowJob] }`. For every run with `run_attempt > 1`, a pure request planner `plan_prior_attempt_requests(runs)` plans reads of `GET /actions/runs/<id>/attempts/<a>` (to get exact `run_started_at`) and paginated `GET /actions/runs/<id>/attempts/<a>/jobs` (validated independently with `complete_jobs`) for every `a` in `1 .. (run_attempt - 1)`. Single-attempt runs (`run_attempt == 1`) produce zero prior-attempt requests.
- **Separation from legacy metrics:** Existing `job_wait`, `jobs_without_machine`, and `jobs` totals remain strictly scoped to the **latest attempt's** jobs (matching `SOFTWARE_FACTORY.md` updated to state "latest-attempt jobs"), preserving `started + without_machine + skipped + carried_over + waiting + not_measured == jobs.total`.
- **Privacy-safe canonical job labels (`CanonicalJobLabel`):** Parse optional `"name"` on each job (retaining backwards compatibility with minimal test fixtures that omit `"name"`) and map it immediately into a closed enum `CanonicalJobLabel` covering the repository's `.github/workflows/ci.yml` jobs (requiring an exact match for direct jobs, and normalizing `<caller> / <callee>` suffixes only for the five reusable-workflow caller jobs `Binaries`, `Smoke tests (Linux)`, `Smoke tests (Windows)`, `Smoke tests (macOS)`, and `Site`):
  - `Lint and validate`, `Build (native)`, `Build (portable)`, `Test (native)`, `Test (portable)`, `Binaries`, `Cross-build release outputs`, `Test task scripts`, `Test browser (chromium, webkit, firefox)`, `Test Rego policy modules`, `Smoke tests (Linux)`, `Smoke tests (Windows)`, `Smoke tests (macOS)`, `Site`, `ci-ok`, and `Other` (rendered `"other"`).
  - Raw job names are never stored in `Report` or rendered in text/JSON output, mechanically guaranteeing the "Numbers only" privacy contract even when GitHub workflow expressions appear in job names.

### OBS-2. Exhaustive per-attempt failure attribution and elapsed retry cost

- **Per-attempt fresh classification:** For every attempt `a` (prior attempts `1 .. run_attempt - 1` using `attempt.started_at`, plus latest attempt `run_attempt` using `run.run_started_at`), classify each job with the existing `classify_job(job, attempt_started_at)` rule:
  - Skip any job classified as `CarriedOver` (`started_at < attempt_started_at`) or `Skipped` so carried-over results from an earlier attempt are never double-counted.
  - A fresh job is a **starvation** iff `classify_job` returns `WithoutMachine(_)` (preserving the full predicate: `conclusion == Cancelled`, `runner_id == Zero`, `!has_steps`, and `completed_at >= created_at`).
  - A fresh job is a **failure** iff `conclusion is Some(Failure | TimedOut)`.
  - Exclude `ci-ok` from an attempt's failure list whenever any non-`ci-ok` job on that attempt ended `failure`, `timed_out`, or `cancelled` (fresh or carried over, including `WithoutMachine` starvation), because `.github/workflows/ci.yml` runs `ci-ok` with `if: always()` and fails it whenever any selected upstream job has `result != "success"` (verified on live cancelled runs `49368002993` and `49367698979`). Preserve `ci-ok` when every non-`ci-ok` job succeeded or was skipped and `ci-ok` itself failed.
- **Per-job outcome classification (exhaustive, mutually exclusive per fresh event):**
  - Every fresh `WithoutMachine` event increments `runner_starved` for its `CanonicalJobLabel`.
  - Every fresh `Failure | TimedOut` event of label `L` in attempt `a`:
    1. If any later attempt `a' > a` of the same run has a fresh job with label `L` and `conclusion == Success`, increment `retry_recovered`.
    2. Else if `a == run.run_attempt` or `run.conclusion is Some(Failure | TimedOut)`, increment `terminal_failures`.
    3. Else (the run ended `Cancelled` or is still `Active` with no later recovery for `L`), increment `unresolved_failures`.
  - `total_failures = retry_recovered + terminal_failures + unresolved_failures + runner_starved`.
  - Sort `failed_jobs` deterministically by `total_failures` descending, then canonical label name ascending.
- **Run-level failure classification (`run_failures`):**
  - Define `had_prior_problem(run)` as true iff any prior attempt `1 .. run_attempt - 1` had at least one fresh job failure or fresh `WithoutMachine` starvation.
  - `passed_first_attempt`: completed run with `run_attempt == 1` and `conclusion == Success`.
  - `retry_recovered`: completed run with `run_attempt > 1`, `conclusion == Success`, and `had_prior_problem(run) == true`.
  - `rerun_without_failure`: completed run with `run_attempt > 1`, `conclusion == Success`, and `had_prior_problem(run) == false` (e.g. label-driven coverage expansion via `ci:macos`).
  - `failed_terminal`: completed run whose final `conclusion` is `Failure` or `TimedOut`.
  - `runner_starved_runs`: independent overlapping count across **all** runs in the window (explicitly including cancelled runs) that had at least one fresh `WithoutMachine` job in any read attempt.
- **`retry_cost`:** Standard `Summary` (`Empty` -> `{"count": 0}` / `count=0`; `NonEmpty` -> `count`, `median`, `p90`, `max`) of elapsed seconds `run.run_started_at.elapsed_since(run.created_at)` across runs with `run_attempt > 1` where `had_prior_problem(run) == true`. Document explicitly in `SOFTWARE_FACTORY.md` that this measures total elapsed seconds from initial run creation to latest attempt start (covering prior attempt execution plus inter-attempt wait).

### OBS-3. Update existing factory skills and guidance rather than adding a dedicated agent/skill

We evaluated creating a dedicated CI-reliability/observability agent and skill versus updating existing skills and guidance:

- **Cost of a dedicated agent/skill:** Adding a new agent in Mission Control creates a permanent maintenance footprint across `.agents/skills/<name>/SKILL.md`, 8 per-tool agent wrappers (`.claude/`, `.codex/`, `.cursor/`, `.github/`, `.gemini/`, `.grok/`, `.opencode/`), `apps/tools/factory_bundle/files/` and its fixture lock, `AGENTS.md`, `SOFTWARE_FACTORY.md`, and `checks/baseline/agent-routing/`.
- **Functional overlap:** CI failure observability is a deterministic read-only measurement (`mise run factory:metrics`) rather than an independent review gate. Existing skills already own acting on those facts:
  - `delivery-manager` checks delivery facts at checkpoints and can surface recurring `retry_recovered`, `retry_cost`, or `runner_starved_runs` drag.
  - `test-director` owns verification discipline and flake/timeout triage and can use `failed_jobs` to target root-cause stabilization instead of blind retries.
- **Decision:** Do **not** add a dedicated agent/skill now. Document the new measurements in `SOFTWARE_FACTORY.md` (`Metrics`) and add concise pointers in `.agents/skills/delivery-manager/SKILL.md` and `.agents/skills/test-director/SKILL.md`. Revisit only if future multi-repo log mining or automated flake-quarantine gates require an independent review role.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Extra GitHub API calls when a window contains many multi-attempt runs | Only fetch prior attempt metadata and jobs when `run_attempt > 1`; single-attempt runs make zero extra requests. |
| New job added to `.github/workflows/ci.yml` not yet in `CanonicalJobLabel` | Falls back safely to `"other"` without failing or leaking raw text; unit test checks `CanonicalJobLabel` covers every job in `ci.yml`. |
| `created_at` to `run_started_at` includes prior attempt runtime as well as inter-attempt wait | Clearly documented in `SOFTWARE_FACTORY.md` as elapsed seconds from initial run creation to latest attempt start (capturing total delivery time lost before the retry starts). |
| Guide-agreement test fails if measurement keys and `SOFTWARE_FACTORY.md` are updated separately | Update `all_measurement_keys`, `SOFTWARE_FACTORY.md`, and negative guide-agreement fixtures together in Task 1.2. |
