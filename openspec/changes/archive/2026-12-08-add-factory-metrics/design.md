# Design

## Context

See [proposal.md](proposal.md) for the motivation and the scope. The requirements are in [specs/tooling/software-factory/spec.md](specs/tooling/software-factory/spec.md).

Observed in the repository on 2026-12-07:

- `SOFTWARE_FACTORY.md` and the `Software factory` section of `AGENTS.md` exist. The `Metrics` section of the guide says that the script is not in the repository. Section 6 of `.agents/skills/test-director/references/non-negotiables.md` has the exception for the campaign flow.
- `.github/workflows/ci.yml` runs for a pull request to `main`, for a push to `main`, for the merge queue and for a start by hand. A new push to a pull request cancels the older run of that pull request. Only a run of a pull request looks for an earlier run that passed with the same code (`.github/actions/scope`).
- Each job of `ci.yml`, except `lint` and `ci-ok`, has a condition on one of the two scopes that the `lint` job gives. A job is also skipped when a job that it needs failed. A run that passed has no failed job, so each skipped job of such a run comes from a condition.
- The scope of a run is an output of the `lint` job. The GitHub API does not give it. Only the log of the job has it.
- mise does not pin `gh`. `scripts/release.mbtx` and `scripts/release-tools.mbtx` start it and read its JSON. `@async.all` of the pinned `moonbitlang/async` 0.22.10 runs tasks with a limit (`max_concurrent`).
- `scripts/test-scripts.mbtx` tests a script when it declares tests or when `scripts/features/<stem>.feature` exists. One of its tests fails when a script has no equal copy of the `ExitCode` block. The tests of a script run in the folder `scripts/`, so `scripts/ci-scope.mbtx` reads `../.github/workflows/`.
- No script reads the clock. `@env.now()` of `moonbitlang/core/env` gives the time, and `pkgs/server/serve.mbt` uses it.

Observed on GitHub on 2026-12-07 with `gh` 2.106.1, for the 14 days that end at 19:10 UTC. The adversarial review found the facts that name a run or a job, and a trial with a scratch program read each run and each job of the window again:

- The window has 158 runs of `ci.yml` with 3194 jobs. 112 runs come from pull requests and 46 from pushes to `main`. 20 runs were cancelled. A run has at most 25 jobs.
- A run with one attempt has equal `created_at` and `run_started_at`. Six runs have more than one attempt. For run `47402576247`, `created_at` is 18:53:52 and `run_started_at` is 21:27:01, the start of attempt 2.
- A job that did not run again in a later attempt gets a new `created_at` and keeps `started_at`, `completed_at` and the runner of the earlier attempt. In attempt 2 of that run, the lint job has `created_at` 21:27:04 and `started_at` 18:53:54. The window has 108 such jobs, and each of them has a `started_at` before the `run_started_at` of its run.
- A job gets its `created_at` when the jobs that it needs are complete.
- 29 cancelled jobs have the `runner_id` 0, an empty `runner_name` and no step: 15 on Linux, 2 on Windows and 12 on macOS. Two macOS jobs of run `47892527156` have this form, with 346 seconds from `created_at` to `completed_at`.
- 73 cancelled jobs have no `runner_id` (`null`) and no step, and at most one second from `created_at` to `completed_at`. Job `146891157427` has a `completed_at` one second before its `created_at`.
- A skipped job has the conclusion `skipped` and no `runner_id`. Some skipped jobs have no label.
- A run that passed has 0 or 1 skipped jobs (98 runs), or it has 10 of 15, 12 of 14 or 14 of 16 skipped jobs (12 runs). Six runs failed with more than half of their jobs skipped. Run `47780469834` is one of them: its log gives the scope `full`, its lint job failed after 62 seconds, and 14 of its 16 jobs were skipped.
- The field `pull_requests` of a run was empty for each of the 112 runs, because each pull request was closed.
- `gh pr list` returns 30 pull requests when the caller gives no limit. The list of the jobs of a run returns 30 jobs when the caller gives no `per_page`.
- 158 reads of jobs, one after the other, took 377 seconds. With 8 reads at the same time, they took 29 seconds. The trial used a shell and not the script.

From the documentation of GitHub and from the review, not tested again here: a list of runs with a `created` filter returns at most 1000 runs. Its `total_count` can be a limited number: for a different repository, GitHub gave 2500 for an interval and for each of its two halves. A page after the last page has no rows.

The worked example: an agent starts a campaign of three changes at night. No user is available. It runs `mise run factory:metrics -- --json`, reads the numbers, and records them in the issue of the campaign.

## Goals / Non-Goals

**Goals:**

- Each measurement has one definition, in pure code that a test can run without GitHub.
- No measurement gets a value that the record of GitHub cannot support. A run or a job with an unclear record has a count of its own.
- An agent reads the report without a parser for text.
- A report never comes from a part of the runs, the jobs or the open pull requests.
- The guide and the script cannot name different measurements: a test compares the two lists of names in both directions.

**Non-Goals:**

- The proposal lists the scope. This design adds two limits: the script keeps no state between two runs, and it reads no log of a job.

## Decisions

### FLOW-1. The requirements describe the guide, and the guide keeps the rules

`SOFTWARE_FACTORY.md` is the source of truth for the delivery flows. The requirements of `tooling/software-factory` say what the guide must contain, in the style of `tooling/ui-design-agent`. They do not copy the details of a flow. Some requirements and scenarios still state a rule, such as the push that has the ticks of the tasks. A change to such a rule changes the guide and the requirement in the same pull request, and the guide says so in `Changes to the factory`. A change to a detail that no requirement states changes only the guide.

A review checks most of these requirements. One test checks the points that drift without a signal (DOC-1).

Alternative: all rules of the flows as requirements. Each rule then has two copies, and the guide is no longer the source of truth.

### FLOW-2. Without thresholds, an agent without a user stays on the standard flow

This change gives numbers and no thresholds. An agent without a user thus has no rule that turns the numbers into a selection. Until the guide has thresholds, the agent uses the standard flow. The exception is a campaign for which the owner already selected the campaign flow, with the answer in the issue of the campaign.

The agent still runs the script and records the report in the issue of the campaign. These reports are the baseline for the thresholds.

In the worked example, the agent uses the standard flow for the three changes and adds the report to the issue.

Alternative: the agent decides from the numbers by its own judgment. Two agents then decide differently from the same numbers.

### FLOW-3. One exception in the testing skill, and the cost from the rules of CI

The owner decided on 2026-12-07 that, in the campaign flow, a merge of a working branch into the integration branch of its wave is not the merge that needs `Strict`. The rule is in section 6 of `.agents/skills/test-director/references/non-negotiables.md`, which is the source of truth for testing. The other files of the skill and the `Checks` part of the guide point to it. A push of a working branch still runs the pre-push hook of `lefthook.yml`.

The guide gives the cost of a pull request from the requirements of `tooling/ci`: the runs for its pushes, and one run for the push to `main` after its merge. A wave with code thus has a minimum of two full runs.

The guide, the `Software factory` section of `AGENTS.md` and the exception of the testing skill land with the requirements pull request of this campaign. This is the plan of the coordinator of the campaign. These files are code for CI, so that pull request gets a full run, and its merge gets a full run for `main`.

A task must not need text in the description of a pull request, because the first push of that pull request already has the ticks. The baseline of [tasks.md](tasks.md) thus goes into the issue of the campaign.

### MET-1. One read-only script that uses `gh`

`scripts/factory-metrics.mbtx` follows section 4 of `CODING_STANDARDS.md`. The mise task is `factory:metrics`, and task arguments go after `--`.

The script reads GitHub only through `gh`, as the release scripts do. It needs no token of its own, and a person who can run `gh` can run the script. The reads are:

1. The repository: `git remote get-url origin`, with `GIT_CONFIG_NOSYSTEM=1` and `GIT_CONFIG_GLOBAL` set to an empty file, so no setting of the user or the system rewrites the URL (section 6 of `CODING_STANDARDS.md`). A pure function takes the owner and the name from an `https://github.com/<owner>/<name>[.git]` or a `git@github.com:<owner>/<name>[.git]` URL. Then `gh repo view <owner>/<name> --json nameWithOwner` gives the name that GitHub uses now, for example after a rename. Each later read uses this owner and name in its path, not `{owner}` and `{repo}` of `gh api`.
2. The runs of the workflow `ci.yml`: `gh api` on `actions/workflows/ci.yml/runs` with `created=<from>..<last>`, `per_page=100` and the number of the page. `<from>` is the first second of the window, and `<last>` is `to_exclusive` minus one second (MET-3).
3. The jobs of each run of the window, also of a run that is queued or in progress: `gh api` on `actions/runs/<id>/attempts/<attempt>/jobs` with `per_page=100` and the number of the page. The attempt is the `run_attempt` that the list of the runs gave.
4. The pull requests: `gh api graphql`, with a cursor for each page of 100. Both lists are in the order of creation, the newest first, with their `totalCount`. One list has the open pull requests, for the gauge of open pull requests and drafts; the report takes these two numbers from this list only. One list has the pull requests of all states, for the pull request of a run. The script reads each list to its last page.

Each pull request of the second list gives its number, `createdAt`, `closedAt`, the name of its base branch, the name of its head branch, its head repository, and its changes of the base: `timelineItems(itemTypes: [BASE_REF_CHANGED_EVENT], first: 20)` with `createdAt`, `previousRefName`, `currentRefName` and `filteredCount` (GitHub's `PullRequestTimelineItemsConnection.totalCount` counts all timeline item types regardless of `itemTypes`, whereas `filteredCount` counts only `BASE_REF_CHANGED_EVENT` items). The head repository can be `null` in GraphQL, for example after a fork was removed, so the script parses it as optional. The trial on 2026-12-07 read the fields except the changes of the base with one query. The round 3 review read the fields of `BaseRefChangedEvent` from the schema, and implementation verification against live PR 94 confirmed `filteredCount` vs `totalCount`.

The creation time of a pull request does not change, so a change to a pull request during the read does not move it to a different page. A cursor of GitHub points after one row, so a pull request made during the read is newer than the cursor and is not on a later page. The script counts only the rows that are not newer than the first row of the first page, and needs exactly the `totalCount` of the first page (MET-3). It ignores each pull request made in the second of the start of the script or later. An order by the last change does not have this property: in the review, a pull request that changed between two pages moved in front of the cursor, and the list then ended without it.

The script does at most 8 reads of step 3 at the same time. It sends no write request and writes no file.

Alternative: the closed pull requests with the newest change first, read until a change before the window. It reads fewer pages, but a change between two pages can hide a pull request (see above).

Alternative: `gh pr list` and the default page of the jobs. Each of them returns 30 rows, so the number of open pull requests stops at 30 when the queue grows.

Alternative: a workflow that stores the measurements of each run. It needs a store and a change to CI, and both are out of scope.

#### Data flow of a report

```mermaid
flowchart LR
  A["Arguments"] --> W["Window: days, now"]
  G["gh: runs, jobs, pull requests"] --> P["Parse JSON text into typed pages"]
  P --> C["Complete lists, or a typed error"]
  W --> M["Measure"]
  C --> M
  M --> R["Report value"]
  R --> T["Text report"]
  R --> J["JSON document"]
```

The shell part of the script is the two boxes `Arguments` and `gh`, and the print of the result. Each other box is pure code ([MET-6](#met-6-a-pure-core-and-tests-that-start-no-tool)).

### MET-2. Each measurement has one definition

A run is a run of the workflow `ci.yml`, from each event. The moment GitHub queued a run is its `run_started_at`. A run passed when its conclusion is `success`.

**Attempts.** The script measures the last attempt of a run. A run with more than one attempt gives no `run_wait` and no `run_time`, because its last attempt can run only a part of the jobs. Its jobs that ran in the last attempt still give a wait.

**Class of a job.** Each job has exactly one class. It is a closed `enum`, and the first rule that applies gives the class:

| Class | Rule | In the report |
| --- | --- | --- |
| Skipped | The conclusion is `skipped` | `jobs.skipped` |
| Result of an earlier attempt | `started_at` is before the `run_started_at` of the run | `jobs.carried_over` |
| Started | `runner_id` is larger than 0, and `created_at` is not after `started_at` | One value of `job_wait` |
| Without a machine | The conclusion is `cancelled`, `runner_id` is 0, the job has no step, and `created_at` is not after `completed_at` | One value of `jobs_without_machine` |
| Waits | The status is not `completed` | `jobs.waiting` |
| Not measured | Each other job | `jobs.not_measured` |

A cancelled job with no `runner_id` is thus not measured. GitHub cancelled it before it waited for a runner, and its record cannot show a wait.

**Kind of a run.** A completed run with one attempt that was not cancelled has one kind:

- Full: at most half of its jobs are skipped.
- Light with the macOS smoke tests: more than half of its jobs are skipped, the run passed, and a job of the class Started has the system `macos`. CI keeps a separate record for the macOS smoke tests, so a light run can also run them. Run `47451590127` passed in 355 seconds with 10 of 15 jobs skipped, and two of the jobs that ran were macOS smoke tests.
- Light: more than half of its jobs are skipped, the run passed, and no job of the class Started has the system `macos`. This is the time of a run of lint and validate, which an agent compares with a full run. A skipped macOS job does not count: run `47599030270` has the job `Smoke tests (macOS)` with the conclusion `skipped`, only lint and `ci-ok` started, and its 56 seconds are in `light`.
- Unknown scope: more than half of its jobs are skipped, and the run did not pass. A failure of the first job skips the other jobs, so the jobs cannot show the scope. The run gives no `run_time`, but its wait before the first job is a fact, so it gives a `run_wait`. Run `47780469834` was queued at 08:27:09, its lint job started at 08:27:11, and it failed after 62 seconds: a `run_wait` of 2 seconds and no `run_time`.

The rule uses no name of a job, so a new job in `ci.yml` needs no change to the script. The owner decided on 2026-12-07 that a light run with the macOS smoke tests has its own group, `run_time.light_with_macos`.

**Pull request of a run.** Only a run of the event `pull_request` gets a pull request. A run of a different event, for example a run by hand on the branch of a pull request, is in no measure of pull requests. One decision in two steps gives each run of the event exactly one result, a pull request or none:

1. The field `pull_requests` of the run. When it names exactly one pull request, the run belongs to it, also when no pull request that the script read has the head branch of the run. In the trial, this field was empty for each of the 112 runs, because each pull request was closed at the time of the read. A fixture tests the step.
2. Else the candidates: each pull request with the head repository and the head branch of the run, whose `createdAt` is not after the `created_at` of the run, whose `closedAt` is not before it, and whose base was `main` at the time of the run. An open pull request has no `closedAt`. A pull request with no head repository is never a candidate. The run belongs to the one candidate. With no candidate or more than one, the run belongs to no pull request and is in `runs_without_pull_request`.

The base at the time of the run comes from the changes of the base. The script starts with the current base and goes back through the changes, the newest first. Each change after the run gives its `previousRefName`. The base at the time of the run is not known when the pull request has more changes than the script read, or when a change has the same second as the run. A pull request with a base that is not known is then not a candidate, and the run belongs to no pull request when it has no other answer. Example: pull requests 52 and 53 have one head branch. At the time of a run, 52 has the base `main` and 53 the base `release/0.9`. Later, 52 moves to `release/1.0` and 53 to `main`. The current base gives 53; the base at the time of the run gives 52, which is correct.

The base branch is `main` because `ci.yml` runs only for a pull request to `main`. A test of the script reads `../.github/workflows/ci.yml` and fails when the branches of the `pull_request` event are not `[main]`.

A run that belongs to a pull request counts for the number of that pull request. In the trial, each of the 112 runs got exactly one of 47 pull requests.

`runs_per_pull_request` has one value for each pull request with at least one run in the window. The owner decided on 2026-12-07 that a pull request with no run in the window is not in this measure, and does not count as 0 runs. In the review, pull request 49 was open on 2026-12-04 and had no run that day. Its `count` is thus the number of pull requests with at least one run. The report does not show the number of pull requests that it left out.

| Name in the report | Definition | Runs and jobs that count |
| --- | --- | --- |
| `runs` | `total`, `cancelled`, `active` for the status that is not `completed`, `rerun` for more than one attempt, and `scope_unknown` | All runs of the window |
| `run_wait` | The earliest `started_at` of its started jobs minus the moment GitHub queued the run | Runs with one attempt and a started job |
| `run_time` | `updated_at` minus the moment GitHub queued the run, for `full`, `light` and `light_with_macos` | Runs of these three kinds. A run with an unknown scope has no value here, and still has its `run_wait` |
| `job_wait` | `started_at` minus `created_at`, for `all` and for each system | Started jobs |
| `jobs_without_machine` | `completed_at` minus `created_at`, for each system | Jobs without a machine |
| `jobs` | `total`, `skipped`, `carried_over`, `waiting` and `not_measured` | All jobs that the script read |
| `runs_per_pull_request` | The number of runs of each pull request number | Pull requests with at least one run of the event `pull_request` that belongs to them |
| `runs_without_pull_request` | The number of these runs | Runs of the event `pull_request` that belong to no pull request |
| `open_pull_requests` | `total` and `draft` | Open pull requests at the time of the read |

- The system of a runner comes from the first label of the job: `ubuntu` gives `linux`, `windows` gives `windows`, `macos` gives `macos`, and each other label, or no label, gives `other`. It is a closed `enum`.
- A wait of a job without a machine is a lower limit. The job did not start, so its real wait is unknown.
- No time is below 0, because each rule compares the two moments before it subtracts them.

Three sums hold for each report, and each has a test: the classes of the jobs add up to `jobs.total`; the full runs, the two groups of light runs and `runs.scope_unknown` add up to the completed runs with one attempt that were not cancelled; the runs of all pull requests and `runs_without_pull_request` add up to the runs of the event `pull_request`.

In the worked example, the report shows a `job_wait` for `macos` that is much larger than for `linux`, and some `jobs_without_machine` for `macos`. These are the two numbers that the campaign flow is for.

Alternative for the kind of a run: the scope from the log of the lint job. It needs one more read of a large text for each run, the text of a log is not a contract, and GitHub removes old logs.

Alternative for the pull request of a run: the head repository and the head branch only. Two pull requests from one branch then count as one, and the median and the largest value are wrong.

Alternative for a run with more attempts: the time of its last attempt. A rerun of the failed jobs only is shorter than a full run, and it has no skipped job that shows this.

### MET-3. A window of days, and no report from a part of a list

`--days <n>` selects the window, from 1 to 90. The default is 14 days. GitHub gives each time in full seconds, and a `created` filter includes both of its limits. The window is thus a set of full UTC seconds: it ends at the start of the second in which the script started, and does not include that second. The read of the runs gives the first second of the window and the second before its end as the two limits. A run that GitHub makes in the second of the start, or later, is not in the list. In the review, a filter with the same second at both limits returned the run of that second. The pure code gets the start of the script as a value.

A list is complete when the script has exactly as many different identifiers as the first page of the list gives:

- Runs: the `total_count` of the first page. A number larger than 1000 stops the script before the next page, because GitHub returns at most 1000 runs for this filter. The script tells the caller to select fewer days.
- Jobs of a run: the `total_count` of the first page.
- Open pull requests and pull requests of all states: the `totalCount` of the first page. The script counts only the rows that are not newer than the first row of the first page, so a pull request made during the read cannot cover a row that is missing. Example: the first page gives 4 pull requests and has A and B; a later page has D and a new E, and no C. E is newer than A and does not count, so the script has 3 of 4 and prints no report.

The script uses the number of the first page only. A later page can give the number 0 with no rows. When a list is not complete, or a read fails, the script prints no report and ends with the exit code 1. A report from a part of a list gives wrong medians, and a reader cannot see that.

The owner decided on 2026-12-07 that a report stops at one failed read, with no second try. The person or the agent runs the script again. A report of the default window has about 165 reads, so one failed read stops it.

The cost is one read for each run, for a run with at most 100 jobs, and one read for each 100 pull requests of the repository. For the 158 runs of the default window, the trial took 29 seconds with 8 reads at the same time. The list of all pull requests grows with the history of the repository; at about 90 pull requests on 2026-12-07, it is one page.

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
  "window": { "days": 14, "from": "2026-11-23T19:10:00Z", "to_exclusive": "2026-12-07T19:10:00Z" },
  "runs": { "total": 158, "cancelled": 20, "active": 0, "rerun": 6, "scope_unknown": 6 },
  "run_wait": { "count": 151, "median": 2, "p90": 25, "max": 338 },
  "run_time": {
    "full": { "count": 114, "median": 854, "p90": 1270, "max": 1613 },
    "light": { "count": 11, "median": 61, "p90": 118, "max": 157 },
    "light_with_macos": { "count": 1, "median": 355, "p90": 355, "max": 355 }
  },
  "job_wait": {
    "all": { "count": 2721, "median": 2, "p90": 191, "max": 855 },
    "linux": { "count": 2226, "median": 2, "p90": 179, "max": 855 },
    "windows": { "count": 313, "median": 4, "p90": 189, "max": 751 },
    "macos": { "count": 182, "median": 54, "p90": 332, "max": 844 },
    "other": { "count": 0 }
  },
  "jobs_without_machine": {
    "linux": { "count": 15, "median": 286, "p90": 416, "max": 416 },
    "windows": { "count": 2, "median": 286, "p90": 416, "max": 416 },
    "macos": { "count": 12, "median": 901, "p90": 957, "max": 1033 },
    "other": { "count": 0 }
  },
  "jobs": { "total": 3194, "skipped": 263, "carried_over": 108, "waiting": 0, "not_measured": 73 },
  "runs_per_pull_request": { "count": 47, "median": 2, "p90": 4, "max": 9 },
  "runs_without_pull_request": 0,
  "open_pull_requests": { "total": 0, "draft": 0 }
}
```

The values of this example come from the trial of 2026-12-07, with a scratch program that is not in the repository and with the definitions of MET-2. They show the form and the size of the numbers. They are not the baseline, because the script did not make them.

- `window.from` is the first second of the window, and `window.to_exclusive` is the first second after it. The read of the runs uses `to_exclusive` minus one second as its upper limit, because a `created` filter includes its limits.
- `format` is 1. A change that removes or renames a field gives a new number. A new field does not.
- The text report has the same names, one line for each group.
- A report has no author, no name of a branch, no number and no title of a pull request. The script does not ask GitHub for an author. It reads the head branch and the number of a pull request only to count the runs.
- The report has the name of the repository. A person can thus see which repository the remote `origin` selected. For a fork, this name contains the login of its owner. That is the one name of a person that a report can have, and the proposal says so.
- With `--json`, standard output has the document and nothing else. Each message for a person goes to standard error.

Alternative: a list of the pull requests with their runs. It adds names of branches to the report, and the selection of a flow does not need them.

### MET-6. A pure core, and tests that start no tool

The script parses each input one time into a typed value: the arguments into a window and a form, each GitHub time into an instant, each JSON text into a page of runs, jobs or pull requests. A text that has not the UTC form `YYYY-MM-DDTHH:MM:SSZ`, or a JSON object without a field that a measurement needs, gives a typed error that names the field. A `runner_id` has three typed cases: no value, 0, and a number larger than 0. The exit codes come from the shared `ExitCode` block.

`scripts/features/factory_metrics.feature` has the scenarios of the specification, with the JSON of GitHub as text in the feature file. Each fixture keeps only the fields that the script reads. Each counterexample of the adversarial review is a fixture:

| Fixture | From | It shows |
| --- | --- | --- |
| Attempt 2 with a carried lint job and a macOS job that ran again | Run `47402576247` | No wait below 0, `jobs.carried_over`, a wait of 305 seconds, `runs.rerun` |
| macOS job with the runner number 0 | Run `47892527156` | 346 seconds in `jobs_without_machine` for `macos` |
| Linux job with no runner number and an end before its creation | Job `146891157427` | `jobs.not_measured`, and no value for `linux` |
| Failed run with 14 of 16 jobs skipped | Run `47780469834` | `runs.scope_unknown`, and no value of 62 seconds in `light` |
| Two pull requests from one branch, one run each | Made for the test | The values 1 and 1 |
| Run of a pull request event with no pull request | Made for the test | `runs_without_pull_request` |
| Run in progress: lint complete, a test in progress, a macOS job queued | Made for the test | Two values of `job_wait`, `jobs.waiting`, a `run_wait`, no `run_time` |
| Second page of open pull requests with the one draft | Made for the test | `draft` is 1 |
| Second page of jobs with the one macOS job | Made for the test | A value of `job_wait` for `macos` |
| First page with the number 1400; first page with the number 2500 | Made for the test | No report, and the text about fewer days |
| First page with 158 and 100 rows, second page with 0 and no rows | Made for the test | No report |
| Two pages with one run two times | Made for the test | No report |
| Light run that passed in 355 seconds with 10 of 15 jobs skipped and two macOS smoke jobs | Run `47451590127` | A value of 355 in `run_time.light_with_macos`, and none in `run_time.light` |
| Run in the second of the start of the script | Made for the test | The run is not in the window |
| A pull request that changes between the first and the second page of pull requests | Made for the test | The pull request gets its runs |
| An open draft pull request with `"headRepository": null` | Made for the test | It is in `open_pull_requests.total` and `draft`, and the script does not stop |
| A run that names one pull request in `pull_requests`, and a second pull request with the same head branch | Made for the test | The run belongs to the named pull request |
| Two open pull requests with one head branch, to `main` and to `release/0.9` | Made for the test | The run belongs to the pull request to `main` |
| Pull request 49, open on 2026-12-04 with no run that day | Review of round 2 | No value in `runs_per_pull_request` |
| Pull requests 52 and 53 with one head branch, whose bases changed after the run | Review of round 3 | The run belongs to 52 |
| A candidate with more changes of its base than the script read | Made for the test | `runs_without_pull_request` |
| A run that names pull request 60, with no pull request on its head branch | Made for the test | The run belongs to 60 |
| A run by hand on the head branch of an open pull request | Made for the test | No value in a measure of pull requests |
| No open pull request, and a closed pull request with `"headRepository": null` | Made for the test | `open_pull_requests.total` and `draft` are 0 |
| First page with 4 pull requests and A and B; a later page with D and a new E | Review of round 3 | No report |
| Run `47780469834`, queued 08:27:09, lint started 08:27:11 | Review of round 3 | A `run_wait` of 2 seconds, no `run_time` |
| Run `47599030270` with a skipped `Smoke tests (macOS)` job, 56 seconds | Review of round 3 | A value of 56 in `run_time.light` |
| URLs of `origin`: HTTPS with and without `.git`, SSH, a host that is not `github.com`, no remote | Made for the test | The owner and the name, or the failure with the exit code 1 |

`mise run test:scripts` finds the feature file by the name of the script, and then runs `moon test` on the script. That runs only the tests that the script declares. The review showed that a script with a feature file and no test that runs it passes with 0 tests (issue `moonbase-uyx` tracks this fault of the runner). The script thus has a named test, `factory metrics feature`, that runs `features/factory_metrics.feature` with `@moonspec.run_or_fail`, as `scripts/ci-scope.mbtx` does. Task 2.1 proves that this test runs: in a local copy, one expected exit code of a scenario is inverted, and the test must fail.

No test starts `gh` or reads the network, so a setting of the machine cannot change a result. The tests are in `scripts/features/` and not in `tests/<area>-acceptance/`, because a `.mbtx` script is not a package and `moon test` of the workspace does not include it.

The shell part has no test of its own. A task runs the script one time against GitHub on the system of the developer ([tasks.md](tasks.md)).

### DOC-1. A test keeps the guide and the script in agreement

The names of the first column of the last table in [MET-2](#met-2-each-measurement-has-one-definition) are one list in the script. The JSON document, the text report and one test use that list.

The test reads `../AGENTS.md` and `../SOFTWARE_FACTORY.md`, and it looks only in the part that must have the text:

- In `AGENTS.md`: the rows of the table below the heading that starts with `## Read on demand`, to the next heading of level 2. One row must have a link to `SOFTWARE_FACTORY.md`, and the file must exist.
- In the guide: the text from the heading `## Metrics` to the next heading of level 2. It must have the text `factory:metrics` and one table of the measurements. The first column of that table has each name in backticks. The test compares the names of that column with the list of the script in both directions, and names each missing and each extra name.

The failure names the missing text, or the missing heading. One pure function finds a part of a text, and its tests use text that the test makes: a table without the row while a different section has the link, a guide with a name only in a different section, and a guide with an extra name that the script does not report. Each of them must fail.

`scripts/ci-scope.mbtx` has the precedent: its tests read `ci.yml` to check the list of `ci-ok`.

Alternative: a search in the full files. `AGENTS.md` has a second link to the guide in its section `Software factory`, so the test passes when the row of the table is missing.

Alternative: a check of the full text of the guide. Each edit of the guide then breaks a test.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| GitHub changes or removes a field | The parser gives a typed error that names the field, and the script ends with the exit code 1. The feature file has the JSON form that the script expects. |
| GitHub gives a job a form that no rule knows | The job is not measured and has a count. A large `jobs.not_measured` shows that the rules need a new class. |
| The rule for a light run gives a wrong kind after a change to `ci.yml` | The rule is one pure function. A run that did not pass never becomes light. A workflow in which a full run skips more than half of its jobs needs a new rule. |
| Two open pull requests to `main` have the same head branch | A run of that branch has two candidates. It shows in `runs_without_pull_request`, and no pull request gets a wrong number of runs. |
| The base branch of a pull request changed after its runs | The script uses the base at the time of the run, from the changes of the base. When the script cannot know that base, the run shows in `runs_without_pull_request`. |
| The default repository of the GitHub CLI is a different remote | The script takes the repository from `origin` and gives it to each read. In the round 3 review, `gh repo view` without a name gave `cli/cli` after `gh repo set-default cli/cli`. |
| The list of all pull requests grows | One more read for each 100 pull requests. |
| A period with few runs gives numbers that mean little | Each group has its `count`. The later thresholds must give a minimum count. |
| One of about 165 reads fails | The script prints the failed command and no report. The caller starts it again or selects fewer days. |
| GitHub limits the rate of the reads | 8 reads at the same time, and one read for each run. The limit of a login is 5000 reads in an hour, and a report of the default window uses about 165. |
| A window of many days has more than 1000 runs | The script stops and tells the caller to select fewer days. At the rate of 158 runs in 14 days, a window of 90 days has about 1000 runs. |
| A person runs the script in a fork | The report has the name of the repository of `origin`. `GH_REPO` and the default of the GitHub CLI do not change it. |

## Open Questions

- Which measurements get a threshold, and which values. A later change decides this from the reports in the issues of the first campaigns.
- If the thresholds need a minimum number of runs in the window. The same later change decides this.
