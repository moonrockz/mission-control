---
name: delivery-auditor
description: Audit and improve delivery pipeline health and GitHub Actions maintainability, including embedded scripts, release MTTR, runner starvation, recurring flakes, redundant jobs and timing gates. Supports audit-only and audit-and-fix modes.
---

# Delivery auditor (`delivery-auditor`)

Use this skill to review GitHub Actions maintainability and improve the delivery pipeline. Measure and grade release MTTR, runner availability, recurring flakes, workflow redundancy and timing gates across tests and CI.

This file is the single source of truth for every agent tool. Per-tool `delivery-auditor` agent wrappers and per-tool skill wrappers only point here; change rules only under `.agents/skills/delivery-auditor/`.

## Role boundary

- **`delivery-auditor` (this skill):** Diagnoses, measures, grades, and fixes systemic delivery-pipeline drag (release MTTR, scarce-runner starvation, recurring flakes, redundant serial jobs, and flaky wall-clock timing gates in tests). Supports both **audit-only mode** (read-only measurement, diagnosis, and scorecard) and **audit-and-fix mode** (diagnose, implement principle-preserving workflow/test/check fixes, and verify before/after deltas).
- **`delivery-manager` ([../delivery-manager/SKILL.md](../delivery-manager/SKILL.md)):** Per-branch/checkpoint convergence gate that runs `mission-control-tools factory converge` and issues one verdict (`continue`, `cut`, or `ask`). Do not replace `delivery-manager` at delivery checkpoints.
- **`performance-auditor` ([../performance-auditor/SKILL.md](../performance-auditor/SKILL.md)):** Audits and tunes runtime/product/library performance (algorithms, memory, I/O, bundles). Hand off product runtime bottlenecks there; keep CI/release/test pipeline health here.
- **`code-review` ([../code-review/SKILL.md](../code-review/SKILL.md)):** Enforces coding standards, domain types, purity, and test rules on diffs.
- **`adversarial-review` ([../adversarial-review/SKILL.md](../adversarial-review/SKILL.md)):** Tries to prove proposals, security boundaries (such as admin attestation guards and artifact-reuse provenance), or workflow claims wrong with evidence.

## Operating modes

Select the mode that matches the caller's request:

1. **Audit-only mode (read-only):** Collect live metrics with `mise run factory:metrics -- --days <N> --json`, inspect `.github/workflows/*.yml`, `checks/`, and test suites for wall-clock timing gates, score all five dimensions on the `0`–`100` (`A`–`F`) rubric, and report prioritized findings (`P0`–`P3`) with concrete remediation steps. Do not edit tracked files.
2. **Audit-and-fix mode:** Complete the baseline audit first, apply the highest-leverage principle-preserving fixes (removing wall-clock timing gates, eliminating redundant serial checks, tightening scarce-runner concurrency, adding resumability/audit guards), verify via the standard checks (`format`, `lint`, `validate`, `test:scripts`, affected tests, and `checks/drafts/no-timing-gates`), and report before/after scores and concrete deltas.

## Audit workflow

```mermaid
flowchart LR
  Metrics["1. Collect factory:metrics & workflow DAGs"] --> Flakes["2. Inspect failed_jobs, retries & timing gates"]
  Flakes --> Redundancy["3. Measure release MTTR & pipeline redundancy"]
  Redundancy --> Grade["4. Grade 5 dimensions (0-100, A-F)"]
  Grade --> Fix["5. Apply fixes (audit-and-fix mode)"]
  Fix --> Verify["6. Verify checks, runner budget & reviews"]
```

1. **Collect live CI and release telemetry.**
   - Run `mise run factory:metrics -- --days 14 --json` (or a wider window up to `--days 90` for release cadence) to gather objective counts for `run_wait`, `run_time`, `job_wait` (`linux`, `windows`, `macos`), `jobs_without_machine`, `run_failures` (`passed_first_attempt`, `retry_recovered`, `failed_terminal`, `runner_starved_runs`), `retry_cost`, and `failed_jobs`.
   - If GitHub API access is unavailable in the environment, proceed with verified static workflow and test-suite inspection, explicitly mark `Coverage: Partial (static-only)`, and note the missing telemetry under `queue-and-runner-health` rather than inventing numbers.
2. **Audit scarce-runner budgets and workflow DAGs.**
   - Inspect `.github/workflows/` and the composite actions under `.github/actions/` against [the workflow and script boundary](../../../CODING_STANDARDS.md#github-actions). Trace `run:` and `actions/github-script` steps to the commands they invoke. Check whether a contributor can run and test the logic locally without extracting code from YAML.
   - Report embedded programs by file and step, including duplicated logic across jobs. Name the task to reuse or extract and the direct test that would verify it. In audit-and-fix mode, preserve permissions, trusted revisions, inputs, outputs and failure behavior when extracting a script.
   - Run `mise run validate:factory` (`checks/baseline/ci-runner-budget/`) to verify no `pull_request` trigger on release workflows, no ungated scarce runners in `ci.yml`, at most one concurrent `macos-latest` runner in any workflow DAG, and consolidated `smoke-tests.yml`.
   - Inspect `.github/workflows/release.yml`, `.github/workflows/release-tools.yml`, `.github/workflows/ci.yml`, and `.github/workflows/nightly-smoke.yml` for:
     - Wave 2 built-artifact verification vs. full source rebuilds on scarce runners,
     - Serial duplication of checks already qualified by `ci-ok`,
     - Resumability (`reuse_run_id`) and recovery blast radius when one runner or job fails,
     - Admin-audited override safety (triggering actor `admin` check, mandatory single-line `attestation_reason`, fail-closed provenance verification).
3. **Audit recurring flake signatures and timing-gate hygiene.**
   - Cross-reference top entries in `failed_jobs` and `retry_recovered` against test logs and test source files.
   - Run `mise run checks -- draft no-timing-gates` (or inspect `tests/` and `*_wbtest.mbt`) to detect forbidden wall-clock pass/fail timing assertions (`elapsed < ...`, `elapsed_ms < ...`, `max_*_ms <= ...`, tight `@async.now() - start < <30s`).
   - Verify functional, acceptance, and smoke tests assert deterministic structural invariants (non-blocking interleaving, bounded pools, explicit timeout error variants, non-disconnect) and record wall-clock latency only as informational telemetry or generous deadlock guards (`>= 30s`).
4. **Grade delivery health on the `0`–`100` (`A`–`F`) rubric.**
   - Use exact half-open Mission Control grade bands:
     - `A`: `>= 90`
     - `B`: `[80, 90)`
     - `C`: `[70, 80)`
     - `D`: `[60, 70)`
     - `F`: `< 60`
   - Keep any unresolved `P0` blocking disposition (for example: unverified override bypass, cross-repo artifact reuse hole, or release-blocking flake killing >20% of releases) distinct from the numeric letter grade.

### Five scored dimensions

Each applicable dimension starts at `100` and deducts by degree (`P0` severe: `-25..-40`, `P1` high: `-15..-24`, `P2` medium: `-7..-14`, `P3` low: `-2..-6`, clamped to `0`). Exclude genuinely non-applicable dimensions from the composite mean (report `Unscored` if zero dimensions apply).

| Dimension | What it evaluates |
| --- | --- |
| `release-mttr` | End-to-end release critical-path duration, Wave 2 artifact-only speed (~90s/OS target), resumable artifact reuse (`reuse_run_id`) recovery time, and retry blast radius |
| `queue-and-runner-health` | `job_wait` and `jobs_without_machine` by runner OS, `runner_starved_runs`, adherence to `ci-runner-budget` (zero concurrent `macos-latest`), and avoidance of scarce-runner waste |
| `flake-and-retry-hygiene` | First-attempt pass rate, `retry_recovered` ratio, `retry_cost` p90/max, and absence of recurring `failed_jobs` hotspots masked by blind retries |
| `pipeline-redundancy` | Avoidance of redundant serial checks already qualified by `ci-ok` on the exact candidate tree, clean slice caching, and elimination of duplicate source builds in Wave 2 |
| `timing-gate-discipline` | Zero wall-clock pass/fail latency thresholds in functional, acceptance, and smoke CI tests; informational telemetry printing only; generous deadlock guards (`>= 30s`) or deterministic timeout checks |

## Audit report format

Emit a concise structured report containing:

1. **Header:** Mode (`audit-only` or `audit-and-fix`), scope, metrics window, coverage tier (`Full` or `Partial (static-only)`), composite score (`0–100`), letter grade (`A–F`), lowest-scoring dimension, and `P0` blocking disposition (`None` or named blockers).
2. **Dimension scorecard table:** One row per dimension with score, grade, key measured metric(s), and top finding.
3. **Prioritized findings (`P0`–`P3`):** For each finding, cite concrete evidence (`path:line` or `factory:metrics` output), the impact on delivery or maintainability, a recommended fix and a verification check. Report maintainability findings separately when they do not affect a scored dimension.
4. **Before/after delta (audit-and-fix mode only):** Concrete diff in scores, workflow structure, timing gates removed, and verification commands run.
