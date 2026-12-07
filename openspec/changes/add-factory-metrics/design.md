# Design

## Context

See [proposal.md](proposal.md) for the motivation and the scope. The requirements are in [specs/tooling/software-factory/spec.md](specs/tooling/software-factory/spec.md).

Observed in the repository and on GitHub on 2026-12-07, with `gh` 2.106.1:

- `SOFTWARE_FACTORY.md` and the `Software factory` section of `AGENTS.md` exist. The `Metrics` section of the guide says that the script is not in the repository.
- `.github/workflows/ci.yml` runs for a pull request to `main`, for a push to `main`, for the merge queue and for a start by hand. A new push to a pull request cancels the older run of that pull request.
- A run has no wait of its own in the data of GitHub. In six of six runs, `created_at` and `run_started_at` were equal. The wait is in the jobs: a job has `created_at`, `started_at` and `completed_at`.
- A job gets its `created_at` when the jobs that it needs are complete. In one run, the lint job ended at 18:44:25 and each job that needs it had `created_at` 18:44:25.
- A job that got no machine has `runner_id` 0, no steps, and a `started_at` equal to its `created_at`. Two macOS jobs of one run had this form: ready at 18:37:11 and cancelled at 18:42:57.
- A skipped job has the conclusion `skipped` and no `runner_id`.
- A light run had 14 skipped jobs of 16. A full run had no skipped job of 25.
- The field `pull_requests` of a run was empty for each merged pull request. Only the run of the one open pull request had a number there.
- The CI workflow had 158 runs in 14 days. 112 came from pull requests and 20 were cancelled.
- mise does not pin `gh`. `scripts/release.mbtx` and `scripts/release-tools.mbtx` start it and read its JSON.
- `scripts/test-scripts.mbtx` tests a script when it declares tests or when `scripts/features/<stem>.feature` exists. One of its tests fails when a script has no equal copy of the `ExitCode` block. The tests of a script run in the folder `scripts/`, so `scripts/ci-scope.mbtx` reads `../.github/workflows/`.
- No script reads the clock. `@env.now()` of `moonbitlang/core/env` gives the time, and `pkgs/server/serve.mbt` uses it.

Assumption, from the documentation of the GitHub REST API and not tested here: a list of runs with a `created` filter returns at most 1000 runs, and its `total_count` gives the real number.

The worked example: an agent starts a campaign of three changes at night. No user is available. It runs `mise run factory:metrics -- --json`, reads the numbers, and records them in the issue of the campaign.

## Goals / Non-Goals

**Goals:**

- Each measurement has one definition, in pure code that a test can run without GitHub.
- An agent reads the report without a parser for text.
- A report never comes from a part of the runs of its window.
- The guide and the script cannot name different measurements.

**Non-Goals:**

- The proposal lists the scope. This design adds one limit: the script keeps no state between two runs.

## Decisions

### FLOW-1. The requirements describe the guide, and the guide keeps the rules

`SOFTWARE_FACTORY.md` is the source of truth for the delivery flows. The requirements of `tooling/software-factory` say what the guide must contain, in the style of `tooling/ui-design-agent`. They do not copy the rules of a flow. A change to a rule of the campaign flow thus needs no change to a requirement, unless it removes one of the points that the requirements name.

A review checks most of these requirements. One test checks the points that drift without a signal (DOC-1).

Alternative: all rules of the flows as requirements. Each rule then has two copies, and the guide is no longer the source of truth.

### FLOW-2. Without thresholds, an agent without a user stays on the standard flow

This change gives numbers and no thresholds. An agent without a user thus has no rule that turns the numbers into a selection. Until the guide has thresholds, the agent uses the standard flow. The exception is a campaign for which the owner already selected the campaign flow, with the answer in the issue of the campaign.

The agent still runs the script and records the report in the issue of the campaign. These reports are the baseline for the thresholds.

In the worked example, the agent uses the standard flow for the three changes and adds the report to the issue.

Alternative: the agent decides from the numbers by its own judgment. Two agents then decide differently from the same numbers.

### MET-1. One read-only script that uses `gh`

`scripts/factory-metrics.mbtx` follows section 4 of `CODING_STANDARDS.md`. The mise task is `factory:metrics`, and task arguments go after `--`.

The script reads GitHub only through `gh`, as the release scripts do. It needs no token of its own, and a person who can run `gh` can run the script. The reads are:

1. `gh repo view --json nameWithOwner`, for the name in the report.
2. `gh api` on the runs of the workflow `ci.yml` with a `created` filter, page by page.
3. `gh api` on the jobs of each completed run of the window.
4. `gh pr list --state open --json number,isDraft`.

The script sends no write request and writes no file.

Alternative: a workflow that stores the measurements of each run. It needs a store and a change to CI, and both are out of scope.

#### Data flow of a report

```mermaid
flowchart LR
  A["Arguments"] --> W["Window: days, now"]
  G["gh: runs, jobs, open pull requests"] --> P["Parse JSON text into typed runs and jobs"]
  W --> M["Measure"]
  P --> M
  M --> R["Report value"]
  R --> T["Text report"]
  R --> J["JSON document"]
```

The shell part of the script is the two boxes `Arguments` and `gh`, and the print of the result. Each other box is pure code ([MET-6](#met-6-a-pure-core-and-tests-that-start-no-tool)).

### MET-2. Each measurement has one definition

A run is a run of the workflow `ci.yml`, from each event. The script measures the last attempt of a run. The moment GitHub queued a run is `run_started_at`.

| Name in the report | Definition | Runs and jobs that count |
| --- | --- | --- |
| `runs` | `total`, `cancelled`, and `active` for the runs that are queued or in progress | All runs of the window |
| `run_wait` | Start of the first job minus the moment GitHub queued the run | Completed runs with a job that got a machine |
| `run_time` | End of the run (`updated_at`) minus the moment GitHub queued it, for `full` and for `light` | Completed runs that were not cancelled |
| `job_wait` | `started_at` minus `created_at`, for `all` and for each system | Jobs with a `runner_id` larger than 0 |
| `jobs_without_machine` | `completed_at` minus `created_at`, for each system | Cancelled jobs with no `runner_id` larger than 0 and no step |
| `runs_per_pull_request` | Number of runs with the same head repository and head branch | Runs of the event `pull_request` |
| `open_pull_requests` | `total` and `draft` | Open pull requests at the time of the read |

- A run is light when more than half of its jobs are skipped. The rule uses no name of a job, so a new job in `ci.yml` needs no change to the script.
- The system of a runner comes from the first label of the job: `ubuntu` gives `linux`, `windows` gives `windows`, `macos` gives `macos`, and each other label gives `other`. It is a closed `enum`.
- The key of a pull request is the head repository and the head branch, because `pull_requests` is empty for a closed pull request. Two pull requests from one branch count as one.
- A wait of a job without a machine is a lower limit. The job did not start, so its real wait is unknown.
- A skipped job is in no measurement.

In the worked example, the report shows a `job_wait` for `macos` that is much larger than for `linux`, and some `jobs_without_machine` for `macos`. These are the two numbers that the campaign flow is for.

### MET-3. A window of days, and no report from a part of the runs

`--days <n>` selects the window, from 1 to 90. The default is 14 days. The window ends at the time of the start of the script, and the pure code gets that time as a value.

The script fails with the exit code 1 and prints no report when a read fails, or when `total_count` is larger than the number of runs that it read. A report from a part of the runs gives wrong medians, and a reader cannot see that. The script does not try a failed read a second time. A person or an agent starts it again.

The cost is one read for each completed run. For the 158 runs of the default window, this is an estimate of about one minute.

Alternative: the retry of `scripts/release.mbtx`. A rule that two scripts need must be one shared block with a test of equal copies. That is more than this script needs for a read that a caller can repeat.

Alternative: a report with a mark that it is incomplete. An agent can miss the mark.

### MET-4. Four summary values for each group

Each group of times or counts becomes `count`, `median`, `p90` and `max`. The 90th percentile uses the nearest-rank method: the value at the position `ceil(0.9 * count)` of the sorted values. Times are full seconds. A group without a value has `count` 0 and no other field.

The median is the value at the position `ceil(0.5 * count)`, the same method. The script thus divides no two values, and each summary value is a value that GitHub gave.

Alternative: a mean. A few jobs that wait for 15 minutes move a mean much more than a median, and the 90th percentile already shows them.

### MET-5. Two forms of one report, with numbers only

The pure code makes one report value. Two functions print it: text by default and one JSON document with `--json`.

```json
{
  "format": 1,
  "repository": "moonrockz/mission-control",
  "window": { "days": 14, "from": "2026-11-23T19:10:00Z", "to": "2026-12-07T19:10:00Z" },
  "runs": { "total": 158, "cancelled": 20, "active": 1 },
  "run_wait": { "count": 150, "median": 25, "p90": 40, "max": 120 },
  "run_time": {
    "full": { "count": 90, "median": 900, "p90": 1270, "max": 1500 },
    "light": { "count": 40, "median": 56, "p90": 70, "max": 90 }
  },
  "job_wait": {
    "all": { "count": 2000, "median": 2, "p90": 180, "max": 900 },
    "linux": { "count": 1500, "median": 2, "p90": 150, "max": 300 },
    "windows": { "count": 250, "median": 2, "p90": 80, "max": 200 },
    "macos": { "count": 250, "median": 100, "p90": 663, "max": 900 },
    "other": { "count": 0 }
  },
  "jobs_without_machine": {
    "linux": { "count": 0 },
    "windows": { "count": 0 },
    "macos": { "count": 6, "median": 346, "p90": 900, "max": 900 },
    "other": { "count": 0 }
  },
  "runs_per_pull_request": { "count": 30, "median": 3, "p90": 8, "max": 12 },
  "open_pull_requests": { "total": 1, "draft": 0 }
}
```

The values of this example are not measurements, except `total` and `cancelled` of `runs`.

- `format` is 1. A change that removes or renames a field gives a new number. A new field does not.
- The text report has the same names, one line for each group.
- A report has no author, no name of a branch and no title of a pull request. The script does not ask GitHub for an author. It reads the head branch only to group the runs, and prints the number of groups.
- The report has the name of the repository. A person can thus see when `GH_REPO` or a remote of the checkout selects a different repository. For a fork, this name contains the login of its owner. That is the one name that the report needs.
- With `--json`, standard output has the document and nothing else. Each message for a person goes to standard error.

Alternative: a list of the pull requests with their runs. It adds names of branches to the report, and the selection of a flow does not need them.

### MET-6. A pure core, and tests that start no tool

The script parses each input one time into a typed value: the arguments into a window and a form, each GitHub time into an instant, each JSON text into runs and jobs. A text that has not the UTC form `YYYY-MM-DDTHH:MM:SSZ`, or a JSON object without a field that a measurement needs, gives a typed error that names the field. The exit codes come from the shared `ExitCode` block.

`scripts/features/factory_metrics.feature` has the scenarios of the specification, with the JSON of GitHub as text in the feature file. `mise run test:scripts` finds the file by the name of the script. No test starts `gh` or reads the network, so a setting of the machine cannot change a result. The tests are in `scripts/features/` and not in `tests/<area>-acceptance/`, because a `.mbtx` script is not a package and `moon test` of the workspace does not include it.

The shell part has no test of its own. A task runs the script one time against GitHub on the system of the developer ([tasks.md](tasks.md)).

### DOC-1. A test keeps the guide and the script in agreement

The names of the first column in [MET-2](#met-2-each-measurement-has-one-definition) are one list in the script. The JSON document, the text report and one test use that list.

The test reads `../AGENTS.md` and `../SOFTWARE_FACTORY.md`. It fails when `AGENTS.md` has no link to `SOFTWARE_FACTORY.md`, when the file is missing, when the guide does not have the text `factory:metrics`, or when the guide does not have one of the names in backticks. The failure names the missing text.

`scripts/ci-scope.mbtx` has the precedent: its tests read `ci.yml` to check the list of `ci-ok`.

Alternative: a check of the full text of the guide. Each edit of the guide then breaks a test.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| GitHub changes or removes a field | The parser gives a typed error that names the field, and the script ends with the exit code 1. The feature file has the JSON form that the script expects. |
| The assumption about `created_at` of a job is wrong for some jobs | The adversarial review checks the claims of MET-2 against more runs before the first code task. |
| The rule for a light run gives a wrong class after a change to `ci.yml` | The rule is one pure function with a scenario for a light run and for a full run. |
| One branch has two pull requests | They count as one. The number of groups is a little too small, and the runs for each group a little too large. |
| A period with few runs gives numbers that mean little | Each group has its `count`. The later thresholds must give a minimum count. |
| A read fails in a window with many runs | The script prints the failed command. The caller starts it again or selects fewer days. |
| A person runs the script in a fork | The report has the name of the repository. |

## Open Questions

- Which measurements get a threshold, and which values. A later change decides this from the reports in the issues of the first campaigns.
- If the thresholds need a minimum number of runs in the window. The same later change decides this.
