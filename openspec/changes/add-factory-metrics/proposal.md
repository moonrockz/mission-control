# Proposal

## Why

When many agents each open a pull request, the pull requests wait for CI and for each other. `SOFTWARE_FACTORY.md` gives a campaign flow for that case, and it tells an agent that works without a user to select a delivery flow from facts. No requirement holds these rules, and no tool gives the facts. An agent must estimate the load on CI, or read the pages of the runs one by one.

Example: an agent starts three related changes at night and cannot ask the owner. It does not know if CI has a queue. A count by hand with `gh` on 2026-12-07 shows 158 runs of the CI workflow in 14 days, and 20 of them were cancelled. In one of these runs, two macOS jobs waited 346 seconds, got no machine, and were cancelled by the next push. The agent needs such numbers from one command, with one definition for each number.

## What Changes

- A new capability, `tooling/software-factory`, has the requirements for the guide of the software factory and for its delivery flows. `SOFTWARE_FACTORY.md`, the `Software factory` section of `AGENTS.md`, and the exception for the campaign flow in the testing skill (`.agents/skills/test-director/`) exist before this change. The requirements record what a review or a test can check in them: the flows, the wave plan, the checks of a working branch and of an integration branch, the evidence of a task, and the cost of a pull request in CI.
- A new task script, `scripts/factory-metrics.mbtx`, with the mise task `factory:metrics`, reads the runs and the jobs of the CI workflow and the pull requests from GitHub and reports measurements for a window of days. It changes nothing in the repository and on GitHub.
- The measurements are: the wait of a run before its first job starts, the time of a full run, of a light run, and of a light run with the macOS smoke tests, the wait of a job for a machine for each system of a runner, the jobs that got no machine, the number of runs for each pull request by its number, the cancelled runs, the runs that are queued or in progress, and the open pull requests.
- A run or a job whose record cannot support a time has a count of its own, and no time: a run with more than one attempt, a failed run whose scope the jobs do not show, a job with the result of an earlier attempt, a job that GitHub cancelled before it waited, and a run of a pull request event that the script cannot give to one pull request.
- The script takes the repository from the remote `origin` of the checkout. The default repository of the GitHub CLI and `GH_REPO` do not change it.
- The script reads each page of each list. It reads the pull requests of all states in the order of their creation, so a change during the read cannot hide one, and a new pull request cannot cover a missing one. A run gets a pull request by the base that the pull request had at the time of the run. It prints no report when a list is not complete.
- The script prints a text report for a person and, with `--json`, one JSON document for an agent. A report has numbers and the name of the repository. It has no author of a run or of a pull request, no name of a branch, and no number or title of a pull request. The name of the repository can contain a login: for a fork that a person owns, it is `<login>/<name>`.
- A test of the script reads the table `Read on demand` of `AGENTS.md` and the `Metrics` section of `SOFTWARE_FACTORY.md`. It fails when the link to the guide is missing there, when the section does not name the task, or when the table of measurements in the section and the script do not have the same names.
- The `Metrics` section of `SOFTWARE_FACTORY.md` changes: it names the task and each measurement. It keeps the rule for an agent without a user while the guide has no thresholds.

Out of scope:

- Thresholds for the measurements, a recommendation of a flow, and an automatic selection of a flow. The script reports numbers and makes no decision. The thresholds come in a later change, after the first reports give a baseline.
- A dashboard, a stored history of reports, and a scheduled run of the script.
- Runners that the project owns, and each change to `.github/workflows/ci.yml` or to the list of `ci-ok`.
- A change to a requirement of `tooling/ci` or `tooling/release`.
- Measurements of the Release, Site and other workflows.
- Measurements of the cost in tokens of an agent.
- A second try after a failed read from GitHub.
- A read of the log of a job. The scope of a failed run in which more than half of the jobs were skipped is only there, so such a run has a count and no time. A failed run with at most half of its jobs skipped is a full run and has its time.
- A change to the pre-push hook of `lefthook.yml`.

## Capabilities

### New Capabilities

- `tooling/software-factory`: The guide of the software factory, the delivery flows, and the measurements of the CI load that an agent uses to select a flow.

### Modified Capabilities

None.

## Tracking

Beads issue `moonbase-1g5.6` tracks the planning artifacts of this change. Its epic is `moonbase-1g5`, the campaign for the resource read model, classification and scoring. The task groups get their own issues when the tasks are approved.

## Impact

- No published module changes. The change adds no package and no dependency to a module.
- New files: `scripts/factory-metrics.mbtx` and `scripts/features/factory_metrics.feature`.
- `.config/mise/config.toml`: the new task `factory:metrics`.
- `SOFTWARE_FACTORY.md`: the `Metrics` section. `AGENTS.md` and the testing skill do not change in this change. Their text for the campaign flow lands with the requirements pull request of the campaign.
- The script needs the GitHub CLI `gh` with a login that can read the repository. mise does not pin `gh`. `scripts/release.mbtx` and `scripts/release-tools.mbtx` already use it in the same way.
- CI: no new job. The job `test-scripts` runs `mise run test:scripts`, which finds the tests of the new script by its name. No job runs the script against GitHub.
- A report of the default window needs about 165 reads from GitHub. A trial on 2026-12-07 took 29 seconds for the reads of the jobs, with 8 reads at the same time.
- The new files are code files for the scope of a CI run, so a pull request with them gets a full run.
- No breaking change.
