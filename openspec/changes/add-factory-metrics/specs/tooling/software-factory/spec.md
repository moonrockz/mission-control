# Spec Delta

## Purpose

Give people and agents one map of the guidance, the skills, the agents and the automation of the repository, one source of truth for the delivery flows, and measured facts about the load on CI. The selection of a delivery flow then does not depend on an estimate.

A delivery flow is the path of the work from a branch to `main`. The standard flow has one pull request for one change. The campaign flow delivers a group of related changes in one requirements pull request, one integration pull request for each landing wave, and one release pull request. The guide is `SOFTWARE_FACTORY.md`, and the metrics script is `scripts/factory-metrics.mbtx`.

## ADDED Requirements

### Requirement: Software factory guide
The repository SHALL have one guide, `SOFTWARE_FACTORY.md`, that lists the parts of the software factory with the file that owns the rules of each part, and that is the single source of truth for the delivery flows. The agent instructions in `AGENTS.md` SHALL send an agent to the guide for the plan of a campaign and for the selection of a delivery flow.

#### Scenario: Agent finds the guide
- **WHEN** an agent plans a campaign of more than one change and reads the table `Read on demand` in `AGENTS.md`
- **THEN** the table has a link to `SOFTWARE_FACTORY.md`, and the file exists

#### Scenario: Part with its own source of truth
- **WHEN** a reader looks in the guide for the rules of the code review
- **THEN** the guide names the file that owns these rules

### Requirement: Delivery flows
The guide SHALL define the standard flow, with one pull request for one change, as the default flow. The guide SHALL define the campaign flow, which delivers a group of related changes in one requirements pull request, one integration pull request for each landing wave, and one release pull request. The guide SHALL state that the integration branch of a wave passes the `Strict` gate before its pull request opens.

#### Scenario: Single fix
- **WHEN** an agent has one fix that is not a part of a campaign
- **THEN** the guide gives the standard flow for it

#### Scenario: Campaign with one wave
- **WHEN** an agent reads the campaign flow for a campaign with one wave
- **THEN** it finds three pull requests: the OpenSpec changes, the code with the archive of each complete change, and the release with the document updates and the remaining archives

#### Scenario: Campaign with two waves
- **WHEN** a campaign has two landing waves
- **THEN** the guide gives one integration pull request for each wave, and the second wave starts from `main` after the first wave merges

### Requirement: Wave plan
WHEN a user selects the campaign flow, the guide SHALL tell the agent to propose a wave plan from the dependencies between the changes and their size, to get the approval of the owner, and to record the plan in the issue that tracks the campaign. The guide SHALL tell the agent to use one wave unless other changes need a change on `main` early or the diff of one wave is too large for one review.

#### Scenario: Base change needed early
- **WHEN** two changes of a campaign build on a third change
- **THEN** the agent proposes a first wave with the third change and a second wave with the two other changes

#### Scenario: Small campaign
- **WHEN** a campaign has two small changes with no dependency between them
- **THEN** the agent proposes one wave

#### Scenario: Plan changes during the campaign
- **WHEN** the agent finds that the approved wave plan no longer fits the work
- **THEN** the agent asks the owner again and updates the record in the issue of the campaign

### Requirement: Question at the start of a campaign
The guide SHALL tell an agent to ask the user, at the start of a campaign, if the campaign uses the campaign flow, and to record the answer in the issue that tracks the campaign. The guide SHALL tell an agent not to select the campaign flow before the user answers.

#### Scenario: Campaign with a user
- **WHEN** an agent starts work that has three changes, and a user is available
- **THEN** the agent asks the question of the guide before the first task, and does not select the campaign flow before the answer

#### Scenario: Record of the answer
- **WHEN** the user answers that the campaign uses the campaign flow
- **THEN** the issue that tracks the campaign has the answer and its date

### Requirement: Flow for an agent without a user
The guide SHALL tell an agent that works without a user to select the flow with the measurements of the metrics script. IF the guide has no threshold for the measurements, THEN the guide SHALL tell an agent that works without a user to use the standard flow, unless the owner already selected the campaign flow for the campaign.

#### Scenario: Agent alone and no thresholds
- **WHEN** an agent starts a campaign without a user, the owner selected no flow, and the guide has no thresholds
- **THEN** the agent uses the standard flow and records the report of the metrics script in the issue that tracks the campaign

#### Scenario: Owner selected the flow before
- **WHEN** the issue of a campaign records that the owner selected the campaign flow, and an agent continues the campaign without a user
- **THEN** the agent uses the campaign flow

### Requirement: Runs on other systems
The guide SHALL state that, in the campaign flow, a run of a check on a system of a user is an option and not a gate, unless the user asks for strict checks on each system. The guide SHALL state that such a run does not replace a CI job. The repository SHALL NOT name the machine of one user in a guide, a requirement or a script.

#### Scenario: Long queue for macOS
- **WHEN** the queue for a macOS machine is long, and a user has a macOS machine in a shared environment for agents
- **THEN** the agent can run the steps of `.github/workflows/smoke-tests.yml` on that machine, and says in the pull request which system and which commit it used

#### Scenario: Evidence and not a gate
- **WHEN** such a run passes on a macOS machine of a user
- **THEN** `ci-ok` is still the gate for the merge, and the macOS smoke tests of CI are still the gate for the release

#### Scenario: No name of a machine
- **WHEN** a contributor adds a system of one user to the guide
- **THEN** the text names the system, such as macOS, and not the machine

### Requirement: Metrics script
The repository SHALL provide one task script, `scripts/factory-metrics.mbtx`, declared as the mise task `factory:metrics`, that reads the runs of the CI workflow and the open pull requests of this repository from GitHub and reports the measurements for a window of days. The metrics script SHALL use a window of 14 days when the caller gives no number of days. The metrics script SHALL change no file of the repository and nothing on GitHub.

#### Scenario: Default window
- **WHEN** a person runs `mise run factory:metrics`
- **THEN** the script reports the measurements for the runs that GitHub made in the last 14 days

#### Scenario: Selected window
- **WHEN** a person runs `mise run factory:metrics -- --days 7`
- **THEN** the script reports the measurements for the runs of the last 7 days

#### Scenario: Read only
- **WHEN** the script ends
- **THEN** `git status --porcelain` shows the same files as before the run, and the script sent only read requests to GitHub

### Requirement: Wait of a job for a machine
The metrics script SHALL report the time from the moment a job was ready to the moment it started, for the jobs that got a machine, for all these jobs together and for each system of a runner. The metrics script SHALL report the jobs that got no machine before they were cancelled, with the time that they waited, for each system of a runner. The metrics script SHALL NOT include a skipped job in these measurements.

#### Scenario: macOS job that waits
- **WHEN** a job with the runner label `macos-latest` is ready at 18:44:25 and starts at 18:55:28
- **THEN** its wait is 663 seconds, and the wait is in the measurements for all jobs and for macOS

#### Scenario: Job that gets no machine
- **WHEN** a job with the runner label `macos-latest` is ready at 18:37:11, gets no machine, and is cancelled at 18:42:57
- **THEN** the job is not in the waits of the jobs that got a machine, and the report counts it for macOS as a job without a machine that waited 346 seconds

#### Scenario: Skipped job
- **WHEN** a job has the conclusion `skipped`
- **THEN** the job adds nothing to the waits and nothing to the jobs without a machine

### Requirement: Time of a run
The metrics script SHALL report the time from the moment GitHub queued a run to the start of its first job. The metrics script SHALL report, for each completed run that was not cancelled, the time from the moment GitHub queued the run to its end. The metrics script SHALL report the time of the light runs and of the full runs apart, where a light run is a run in which more than half of the jobs were skipped.

#### Scenario: Full run
- **WHEN** GitHub queues a run at 18:42:56, its first job starts at 18:43:21, the run ends at 19:04:06, and none of its 25 jobs is skipped
- **THEN** the wait of the run is 25 seconds, and its time of 1270 seconds is in the measurements for the full runs

#### Scenario: Light run
- **WHEN** GitHub queues a run at 02:35:42, the run ends at 02:36:38, and 14 of its 16 jobs are skipped
- **THEN** its time of 56 seconds is in the measurements for the light runs

#### Scenario: Cancelled run
- **WHEN** a new push to a pull request cancels a run
- **THEN** the run adds no time to the full runs and to the light runs, and the report counts it as a cancelled run

### Requirement: Runs and pull requests
The metrics script SHALL report the number of runs that each pull request had in the window, the number of runs of the window, the number of cancelled runs, and the number of runs that are queued or in progress. The metrics script SHALL report the number of open pull requests and the number of drafts among them.

#### Scenario: Three pushes to one pull request
- **WHEN** one pull request has three runs in the window, and later pushes cancelled two of them
- **THEN** the pull request adds the value 3 to the runs for each pull request, and the two runs are in the number of cancelled runs

#### Scenario: Run for main
- **WHEN** a run comes from a push to `main`
- **THEN** the run is in the number of runs, and it adds nothing to the runs for each pull request

#### Scenario: Open pull requests
- **WHEN** the repository has four open pull requests, and one of them is a draft
- **THEN** the report gives four open pull requests and one draft

### Requirement: Summary values
The metrics script SHALL give each group of times or counts as the number of its values, the median and the 90th percentile, both by the nearest-rank method, and the largest value, with each time in full seconds. IF a group has no value, THEN the metrics script SHALL give the number 0 for the group and no other value.

#### Scenario: Five waits
- **WHEN** a group has the waits 10, 20, 30, 40 and 100 seconds
- **THEN** the report gives 5 values, a median of 30, a 90th percentile of 100 and a largest value of 100

#### Scenario: Four values
- **WHEN** a group has the values 10, 20, 30 and 40
- **THEN** the report gives a median of 20 and a 90th percentile of 40

#### Scenario: Group without a value
- **WHEN** no job of the window ran on Windows
- **THEN** the report gives 0 values for the wait on Windows, and no median, percentile or largest value

### Requirement: Report forms
The metrics script SHALL print a text report for a person when the caller does not ask for JSON. WHERE the caller gives the argument `--json`, the metrics script SHALL print one JSON document on standard output, with a format number, the repository, the window and each measurement under a stable name, and SHALL print no other text there. The metrics script SHALL NOT put the author of a run or of a pull request, the name of a branch or the title of a pull request in a report.

#### Scenario: JSON for an agent
- **WHEN** an agent runs `mise run factory:metrics -- --json`
- **THEN** standard output is one JSON document with `"format": 1`, and each measurement has the same name as in the text report

#### Scenario: Numbers only
- **WHEN** a pull request of the window comes from a branch whose name has the name of a person
- **THEN** the text report and the JSON document have the number of pull requests, and they do not have the name of the branch or the author

### Requirement: Failed reads of the metrics script
IF `gh` cannot start, has no login for GitHub, or a read from GitHub fails, THEN the metrics script SHALL print the reason on standard error, SHALL print no report, and SHALL end with the exit code 1. IF the window has more runs than GitHub returns, THEN the metrics script SHALL print no report, SHALL tell the caller to select fewer days, and SHALL end with the exit code 1.

#### Scenario: No network
- **WHEN** a person runs the script on a machine without a network connection
- **THEN** standard error has the command that failed and its reason, standard output is empty, and the exit code is 1

#### Scenario: No login
- **WHEN** a person runs the script, and `gh` has no login for GitHub
- **THEN** standard error tells the person to log in with `gh`, standard output is empty, and the exit code is 1

#### Scenario: Window that is too large
- **WHEN** GitHub reports 1400 runs for the window and returns 1000 of them
- **THEN** the script prints no report, tells the caller to select fewer days, and ends with the exit code 1

### Requirement: Usage errors of the metrics script
IF an argument is unknown, or the number of days is not a full number from 1 to 90, THEN the metrics script SHALL print its usage on standard error, SHALL read nothing from GitHub, and SHALL end with the exit code 2.

#### Scenario: Unknown argument
- **WHEN** a person runs the script with `--verbose`
- **THEN** the script prints its usage and ends with the exit code 2

#### Scenario: Number of days out of range
- **WHEN** a person runs the script with `--days 0`, `--days 91` or `--days week`
- **THEN** the script prints its usage and ends with the exit code 2

### Requirement: Guide and script agree
IF `AGENTS.md` has no link to `SOFTWARE_FACTORY.md`, or the file of the link does not exist, THEN the tests of the task scripts SHALL fail. IF the guide does not name the task `factory:metrics`, or does not name a measurement that the metrics script reports, THEN the tests of the task scripts SHALL fail and SHALL name the missing text.

#### Scenario: New measurement without a line in the guide
- **WHEN** a contributor adds a measurement to the script and does not name it in the `Metrics` section of the guide
- **THEN** `mise run test:scripts` fails and names the measurement

#### Scenario: Link removed
- **WHEN** a contributor removes the link to `SOFTWARE_FACTORY.md` from `AGENTS.md`
- **THEN** `mise run test:scripts` fails and names the link
