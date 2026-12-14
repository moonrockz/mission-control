# Tasks

## 1. Extend `factory-metrics.mbtx` and synchronize `SOFTWARE_FACTORY.md`

Tracking: [#226](https://github.com/moonrockz/mission-control/issues/226)

- [ ] 1.1 Add `CanonicalJobLabel` (closed allowlist of `.github/workflows/ci.yml` jobs + `Other` fallback), `AttemptRecord`, `RunFailures`, `FailedJobEntry`, optional `name` parsing on `WorkflowJob`, and a pure testable `plan_prior_attempt_requests` planner in `scripts/factory-metrics.mbtx`. Update the GitHub fetch shell to read prior-attempt start times (`attempts/<a>`) and paginated jobs (`attempts/<a>/jobs`) with independent `complete_jobs` validation only for runs with `run_attempt > 1`.
- [ ] 1.2 Implement pure calculation and text/JSON (`"format": 1`) rendering for `run_failures`, `retry_cost` (standard `Summary`, `{"count": 0}` when empty), and `failed_jobs` (using each attempt's own `started_at`, excluding `CarriedOver` and concrete-failure `ci-ok`, and sorting deterministically), while keeping latest-attempt `jobs` and `job_wait` invariants unchanged. Synchronize the `Metrics` table in `SOFTWARE_FACTORY.md` and negative guide-agreement test fixtures in the same step so `mise run test:scripts` stays green.
- [ ] 1.3 Upgrade `MetricsWorld` in `scripts/factory-metrics.mbtx` to be attempt-aware (`(run_id, attempt)` + attempt `started_at`) and add blocking Gherkin scenarios in `scripts/features/factory_metrics.feature` and unit tests covering: (a) incident `49350527336` (`1881` s elapsed, `ci-ok` excluded, 30 read records retaining `jobs.total = 15`), (b) coverage-expansion `success -> success` rerun (`rerun_without_failure = 1`, empty `retry_cost = {"count": 0}`), (c) mixed recovery + terminal failure (`48369779354`), (d) prior failure -> cancelled retry (`49121702234`, `unresolved_failures = 1`), (e) prior-attempt `WithoutMachine` using attempt 1's start time (`47402576247`) plus cancelled-run starvation and invalid/negative-duration exclusion, (f) privacy redaction of sensitive raw job names to `other`, (g) request planner & incomplete/failed prior-attempt read exiting 1 with empty stdout, and (h) deterministic `failed_jobs` ordering. Verify with `mise exec -- moon test scripts/factory-metrics.mbtx` and `mise run test:scripts`.

## 2. Update existing factory skill guidance and record live baseline

Tracking: [#226](https://github.com/moonrockz/mission-control/issues/226)

- [ ] 2.1 Add concise operational pointers for reviewing `run_failures`, `retry_cost`, and `failed_jobs` in `SOFTWARE_FACTORY.md`, `.agents/skills/delivery-manager/SKILL.md`, and `.agents/skills/test-director/SKILL.md` (syncing `apps/tools/factory_bundle` and fixtures via `mise run tools:bundles` / `mise run factory:bundle:install` if required by `mise run validate`).
- [ ] 2.2 Run `mise run test:scripts`, `mise run validate`, and a live read-only check of `mise run factory:metrics -- --days 7` (recording the baseline output in issue #226).

## Workflow follow-up

- Follow AGENTS.md for code review, squash wave gate, Strict gate, archive wave, and final pull request.
