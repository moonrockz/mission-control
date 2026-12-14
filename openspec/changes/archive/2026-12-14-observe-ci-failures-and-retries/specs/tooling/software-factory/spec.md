# Spec Delta

## MODIFIED Requirements

### Requirement: Attempt of a run
The metrics script SHALL read the jobs of the last attempt of each run, and for multi-attempt runs SHALL also read each earlier attempt's start time and jobs (`1` to `run_attempt - 1`) strictly for failure and retry measurements without mixing them into latest-attempt job waits or `jobs` totals. The metrics script SHALL count multi-attempt runs without adding them to single-attempt `run_wait` or `run_time`, and SHALL count jobs started before their attempt's start as carried over.

#### Scenario: Result of an earlier attempt
- **WHEN** the second attempt of a run starts at 21:27:01, and its lint job has the creation time 21:27:04 and the start time 18:53:54
- **THEN** the job adds no wait, the report has no wait below 0 seconds, and the job is in the count of the results of an earlier attempt

#### Scenario: Job that ran again
- **WHEN** a macOS job of that attempt is ready at 21:27:04 and starts at 21:32:09
- **THEN** its wait of 305 seconds is in the measurements for all jobs and for macOS

#### Scenario: Run with two attempts
- **WHEN** a completed run has two attempts with 15 jobs in attempt 1 and 15 jobs in attempt 2
- **THEN** the run is in `runs.rerun`, adds no value to single-attempt `run_wait` or `run_time`, keeps latest-attempt `jobs.total` equal to 15, and reads attempt 1's start time and jobs for failure and retry measurements

#### Scenario: Single-attempt run needs no prior-attempt read
- **WHEN** a run in the window has `run_attempt` equal to `1`
- **THEN** the script reads only the jobs of attempt `1` and issues no extra attempt requests

### Requirement: Jobs without a machine
The metrics script SHALL report, for each system of a runner, the latest-attempt cancelled jobs that waited for a runner and got none, with the time from the moment the job was ready to its end. The metrics script SHALL count a cancelled job as `WithoutMachine` only when its record has runner number 0, no step, and a completion time at or after creation. The metrics script SHALL report each other latest-attempt job that has no wait as a count for its class, and SHALL give it no time.

#### Scenario: Job that gets no machine
- **WHEN** a job with the runner label `macos-latest` has the runner number 0 and no step, is ready at 18:37:11, and is cancelled at 18:42:57
- **THEN** the job is not in the waits of the started jobs, and the report counts it for macOS as a job without a machine that waited 346 seconds

#### Scenario: Job cancelled before it waits
- **WHEN** a cancelled job with the runner label `ubuntu-latest` has no runner number and no step, the creation time 18:42:58 and the end 18:42:57
- **THEN** the job is not a job without a machine for Linux, the report has no time of -1 second, and the job is in the count of the jobs that are not measured

#### Scenario: Each job has one class
- **WHEN** the script reads 3194 latest-attempt jobs
- **THEN** the numbers of the started jobs, the jobs without a machine, the skipped jobs, the results of an earlier attempt, the jobs that wait and the jobs that are not measured add up to 3194

### Requirement: Complete reads
The metrics script SHALL read each page of the runs, of the jobs of each fetched attempt of each run, and of the pull requests. IF the script reads a number of distinct runs, jobs for any fetched attempt, open pull requests, or pull requests that differs from the first page's `total_count`, THEN the metrics script SHALL print no report, SHALL tell the caller to start the script again, and SHALL end with exit code 1.

#### Scenario: Two pages of runs
- **WHEN** the first page of the runs gives 158 runs, and the two pages have 158 different runs
- **THEN** the script reports the measurements for 158 runs

#### Scenario: Later page without rows
- **WHEN** the first page of the runs gives 158 runs and has 100 of them, and the second page has no run and gives the number 0
- **THEN** the script compares the 100 runs that it read with the number 158 of the first page, prints no report, and ends with the exit code 1

#### Scenario: Same run on two pages
- **WHEN** the first page gives 158 runs, and the two pages have 158 rows with one run two times
- **THEN** the script has 157 different runs, prints no report, tells the caller to start the script again, and ends with the exit code 1

#### Scenario: Pull requests on three pages
- **WHEN** the repository has 230 pull requests in all states
- **THEN** the script reads three pages of pull requests, the newest first in the order of their creation, to the last page, and each pull request that was open in the window can get its runs

#### Scenario: Pull request that changes during the read
- **WHEN** the script read the first page of pull requests, and then pull request C on the second page gets a change
- **THEN** the second page still has C, and C gets its runs

#### Scenario: Pull request made during the read
- **WHEN** a new pull request opens after the script read the first page of the pull requests
- **THEN** the pages after the first page do not have it, and the script ignores it for the runs of the window

#### Scenario: Short page and a new pull request
- **WHEN** the first page gives 4 pull requests, A to D, and has A and B, and a later page has D and a new pull request E but not C
- **THEN** the script does not count E, because E is newer than the first row of the first page, so it has 3 of the 4 pull requests, prints no report, and ends with the exit code 1

#### Scenario: Incomplete prior-attempt job list
- **WHEN** a two-attempt run's attempt 1 reports `total_count` of 15 jobs but returns only 14 distinct jobs across its pages
- **THEN** the script prints no report, writes an error to standard error, and exits with code 1

## ADDED Requirements

### Requirement: Failure classification and retry cost
The metrics script SHALL report `run_failures`, `retry_cost`, and `failed_jobs` in both text and JSON (`"format": 1`) output using canonical allowlisted job labels (falling back to `other`) so no raw job name, author, branch, or pull request title appears in any report. The metrics script SHALL classify only fresh (non-carried-over) job failures and `WithoutMachine` starvations per attempt using each attempt's own start time.

#### Scenario: Retry-recovered failure run records elapsed retry cost
- **WHEN** a completed run has `run_attempt` equal to `2`, `created_at` at `17:40:02Z`, latest `run_started_at` at `18:11:23Z`, final conclusion `success`, and attempt `1` has fresh failures in `Test Rego policy modules`, `Test browser (chromium, webkit, firefox)`, and `ci-ok` that succeed on attempt `2`
- **THEN** `run_failures.retry_recovered` increments by `1`, `retry_cost` records `1881` seconds (elapsed from creation to latest attempt start), and `failed_jobs` records `retry_recovered = 1` for each of the two concrete jobs while excluding `ci-ok`

#### Scenario: Coverage-expansion rerun without prior failure is not counted as recovery
- **WHEN** a pull request run passes on attempt `1`, a maintainer adds `ci:macos` and re-runs all jobs, and attempt `2` succeeds with zero failures or starvations in attempt `1`
- **THEN** `run_failures.rerun_without_failure` increments by `1`, `run_failures.retry_recovered` stays `0`, and `retry_cost` remains empty (`{"count": 0}` in JSON and `count=0` in text)

#### Scenario: Mixed recovery and terminal failure in one run
- **WHEN** attempt `1` fails a Linux job and starves a macOS job (`WithoutMachine`), and attempt `2` passes the Linux job while starving the macOS job again and ending in `failure`
- **THEN** `run_failures.failed_terminal` increments by `1`, `run_failures.runner_starved_runs` increments by `1`, `failed_jobs` records `retry_recovered = 1` for the Linux job and `runner_starved = 2` for the macOS job, and carried-over jobs are not double-counted

#### Scenario: Prior failure followed by cancelled retry is preserved as unresolved
- **WHEN** attempt `1` fails `Test browser (chromium, webkit, firefox)` and attempt `2` is cancelled after starting with final conclusion `cancelled`
- **THEN** `failed_jobs` records `unresolved_failures = 1` for `Test browser (chromium, webkit, firefox)`

#### Scenario: Cancelled run with runner starvation counts toward starvation
- **WHEN** a cancelled single-attempt run has a fresh job with `runner_id == 0`, no steps, and `completed_at >= created_at`
- **THEN** `run_failures.runner_starved_runs` increments by `1` and `failed_jobs` records `runner_starved = 1` for its canonical job label, while a cancelled job missing `completed_at` or with `completed_at < created_at` adds `0`

#### Scenario: Unknown or sensitive raw job name is redacted to canonical fallback
- **WHEN** a failed job has the raw name `Test alice-secret-branch-name`
- **THEN** neither the text report nor the JSON report contains `alice-secret-branch-name`, and the failure is attributed under the canonical fallback label `other`

#### Scenario: Deterministic ordering of failed jobs
- **WHEN** canonical job `Site` has 3 total failures, `Build (native)` has 2 total failures, and `Test (native)` has 2 total failures
- **THEN** `failed_jobs` lists `Site`, `Build (native)`, `Test (native)` in that exact order (`total_failures` descending, then `job` ascending)

### Requirement: Factory guidance for CI failure observability
The guide `SOFTWARE_FACTORY.md` SHALL document `run_failures`, `retry_cost`, and `failed_jobs` in its `Metrics` table and describe how contributors and existing skills (`delivery-manager` and `test-director`) use `mise run factory:metrics` to spot recurring transient failures, runner starvation, and retry waste.

#### Scenario: Guide and script measurement keys match
- **WHEN** `mise run test:scripts` verifies the `Metrics` section of `SOFTWARE_FACTORY.md` against `scripts/factory-metrics.mbtx`
- **THEN** `run_failures`, `retry_cost`, and `failed_jobs` appear in both the guide table and the script's top-level measurements and the agreement test passes
