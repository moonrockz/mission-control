# tooling/software-factory Specification

## Purpose

Give people and agents one map of the guidance, the skills, the agents and the automation of the repository, one source of truth for the delivery flows, and measured facts about the load on CI. The selection of a delivery flow then does not depend on an estimate.

A delivery flow is the path of the work from a branch to `main`. The standard flow has one pull request for one change. The campaign flow delivers a group of related changes in one requirements pull request, one integration pull request for each landing wave, and one release pull request. The guide is `SOFTWARE_FACTORY.md`, and the metrics script is `scripts/factory-metrics.mbtx`.

## Requirements

### Requirement: Software factory guide
The repository SHALL have one guide, `SOFTWARE_FACTORY.md`, that lists the parts of the software factory with the file that owns the rules of each part, and that is the single source of truth for the delivery flows. The agent instructions in `AGENTS.md` SHALL send an agent to the guide for the plan of a campaign and for the selection of a delivery flow.

#### Scenario: Agent finds the guide
- **WHEN** an agent plans a campaign of more than one change and reads the table `Read on demand` in `AGENTS.md`
- **THEN** the table has a link to `SOFTWARE_FACTORY.md`, and the file exists

#### Scenario: Part with its own source of truth
- **WHEN** a reader looks in the guide for the rules of the code review
- **THEN** the guide names the skill `code-review` and the place of the file of a skill, `.agents/skills/<name>/SKILL.md`

### Requirement: Rules in a guide and in a requirement
WHEN a requirement or a scenario of this capability states a rule of a delivery flow, the guide SHALL tell a contributor to change the requirement in the same pull request as the rule in the guide.

#### Scenario: Time of the ticks
- **WHEN** a contributor changes the push of the integration pull request that has the ticks of the tasks
- **THEN** the same pull request changes the guide and the requirement `Evidence of a task`

### Requirement: Delivery flows
The guide SHALL define the standard flow, with one pull request for one change, as the default flow. The guide SHALL define the campaign flow, which delivers a group of related changes in one requirements pull request with the OpenSpec changes of the first wave, one integration pull request for each landing wave, and one release pull request. The guide SHALL state that the integration branch of a wave passes the `Strict` gate before its pull request opens.

#### Scenario: Single fix
- **WHEN** an agent has one fix that is not a part of a campaign
- **THEN** the guide gives the standard flow for it

#### Scenario: Campaign with one wave
- **WHEN** an agent reads the campaign flow for a campaign with one wave
- **THEN** it finds three pull requests: the OpenSpec changes, the code with the archive of each complete change, and the release with the document updates and the remaining archives

#### Scenario: Campaign with two waves
- **WHEN** a campaign has two landing waves
- **THEN** the guide gives one integration pull request for each wave, the second wave starts from `main` after the first wave merges, and the integration pull request of the second wave has the OpenSpec changes of that wave

### Requirement: Wave plan
WHEN a user selects the campaign flow, the guide SHALL tell the agent to propose a wave plan from the dependencies between the changes and their size, to get the approval of the owner, and to record the plan in the issue that tracks the campaign. The guide SHALL tell the agent to use one wave unless other changes need a change on `main` early or the diff of one wave is too large for one review.

#### Scenario: Base change needed early
- **WHEN** two changes of a campaign build on a third change, and the two changes need the third change on `main` before their work starts
- **THEN** the agent proposes a first wave with the third change and a second wave with the two other changes

#### Scenario: Dependency in one wave
- **WHEN** two small changes build on a third small change, no change needs a different change on `main` early, and one review can read the diff of the three changes
- **THEN** the agent proposes one wave, and the branch of each of the two changes starts from the branch of the third change

#### Scenario: Diff too large for one review
- **WHEN** the changes of a campaign have no dependency between them, and the diff of all changes is too large for one review
- **THEN** the agent proposes more than one wave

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
- **THEN** the issue that tracks the campaign has the answer

### Requirement: Flow for an agent without a user
The guide SHALL tell an agent that works without a user to select the flow with the measurements of the metrics script. IF the guide has no threshold for the measurements, THEN the guide SHALL tell an agent that works without a user to use the standard flow, unless the owner already selected the campaign flow for the campaign.

#### Scenario: Agent alone and no thresholds
- **WHEN** an agent starts a campaign without a user, the owner selected no flow, and the guide has no thresholds
- **THEN** the agent uses the standard flow and records the report of the metrics script in the issue that tracks the campaign

#### Scenario: Owner selected the flow before
- **WHEN** the issue of a campaign records that the owner selected the campaign flow, and an agent continues the campaign without a user
- **THEN** the agent uses the campaign flow

### Requirement: Checks in the campaign flow
The guide SHALL state that, in the campaign flow, a merge of a working branch into the integration branch of its wave does not need the `Strict` gate, and that the gate applies to each later push to an integration pull request. The testing skill SHALL state the same exception. The guide SHALL state that a push of a working branch to a remote runs the pre-push hook.

#### Scenario: Merge of a working branch
- **WHEN** the user selected the campaign flow, and a working branch in `Focused` mode has a complete and reviewed change
- **THEN** the agent merges the branch into the integration branch of its wave without `mise run check`, and reports each check that it deferred

#### Scenario: Integration branch
- **WHEN** each working branch of a wave is in the integration branch
- **THEN** the integration branch passes the pre-push and pre-PR gate of `Strict` mode before its pull request opens, and no deferred check stays open

#### Scenario: Push of a working branch
- **WHEN** an agent pushes a working branch of a campaign to a remote
- **THEN** the pre-push hook of `lefthook.yml` runs lint, validate and test, and no CI run starts for the push

#### Scenario: Skill and guide agree
- **WHEN** a reader compares the `Checks` part of the campaign flow in the guide with section 6 of `.agents/skills/test-director/references/non-negotiables.md`
- **THEN** the two texts give the same exception, and the skill keeps each other invariant

#### Scenario: No campaign flow
- **WHEN** the user did not select the campaign flow
- **THEN** each merge needs the `Strict` gate

### Requirement: Evidence of a task
The guide SHALL tell an agent to tick a task in the first push of the integration pull request of its wave, after the code of the task passes the `Strict` gate. The guide SHALL tell an agent to record a measurement or other evidence that a task needs in the issue of the campaign, and SHALL state that a task does not need text in the description of a pull request.

#### Scenario: Baseline of the metrics
- **WHEN** a task records a report of the metrics script
- **THEN** the issue of the campaign has the report, the agent verifies it there, and the description of the pull request copies it when the pull request opens

#### Scenario: Tick in the first push
- **WHEN** the integration branch of a wave passes the `Strict` gate
- **THEN** the first push of its pull request has the tick of each complete task of the wave

### Requirement: Cost of a pull request in CI
The guide SHALL state the CI runs that each pull request of the campaign flow causes: the runs for its pushes and the run for the push to `main` after its merge. The guide SHALL state that a requirements pull request that also changes a file that is not a requirement file gets a full run.

#### Scenario: Wave with one push
- **WHEN** an integration pull request has code, gets one push, and merges
- **THEN** the guide gives two full runs for it: one for the pull request and one for the push to `main`

#### Scenario: Later push with the same code
- **WHEN** an integration pull request comes from a branch of this repository, a full run of the pull request passed and saved its record, and a later push changes only a tick in `tasks.md`, so the code of the merge with `main` is the same
- **THEN** the guide gives a light run for that push

#### Scenario: Requirements merged into main
- **WHEN** the full run of an integration pull request passed, a change of only requirement files merged into `main`, and a later push changes only a tick in `tasks.md`
- **THEN** the guide gives a light run for that push, because the code of the merge did not change

#### Scenario: No record of the passed code
- **WHEN** a later push of an integration pull request changes only a tick in `tasks.md`, and CI has no record of a passed run for that code in the pull request
- **THEN** the guide gives a full run for that push

#### Scenario: macOS record
- **WHEN** a later push has code that passed in the pull request, and the macOS smoke tests did not pass for that code
- **THEN** the guide says that the run still runs the macOS smoke tests, because CI keeps their record apart

#### Scenario: Later push after main moved
- **WHEN** the full run of an integration pull request passed, other code merged into `main`, and a later push changes only a tick in `tasks.md`
- **THEN** the guide gives a full run for that push

#### Scenario: Pull request from a fork
- **WHEN** a pull request with code comes from a fork, and a later push changes only a tick in `tasks.md`
- **THEN** the guide gives a full run for that push

#### Scenario: Requirements pull request from a fork
- **WHEN** a pull request from a fork changes only `openspec/changes/`
- **THEN** the guide gives a light run for each push

#### Scenario: Requirements pull request with a guide
- **WHEN** a requirements pull request changes `openspec/changes/` and `SOFTWARE_FACTORY.md`
- **THEN** the guide gives a full run for the pull request and a full run for the push to `main`

#### Scenario: Requirements only
- **WHEN** a requirements pull request changes only `openspec/changes/`, `openspec/specs/` and `openspec/ears.yaml`
- **THEN** the guide gives a light run for each push and a light run for the push to `main`

### Requirement: Runs on other systems
The guide SHALL state that, in the campaign flow, a run of a check on a system of a user is an option and not a gate, unless the user asks for strict checks on each system. The guide SHALL state that such a run does not replace a CI job. The repository SHALL NOT name the machine of one user in a guide, a requirement or a script.

#### Scenario: Long queue for macOS
- **WHEN** the queue for a macOS machine is long, and a user has a macOS machine in a shared environment for agents
- **THEN** the agent can run the steps of `.github/workflows/smoke-tests.yml` on that machine, and says in the pull request which system and which commit it used

#### Scenario: Evidence and not a gate
- **WHEN** such a run passes on a macOS machine of a user
- **THEN** `ci-ok` is still the gate for the merge, and the smoke tests of the Release workflow for macOS and Windows are still the gate for the publication

#### Scenario: No name of a machine
- **WHEN** a contributor adds a system of one user to the guide
- **THEN** the text names the system, such as macOS, and not the machine

### Requirement: Metrics script
The repository SHALL provide one task script, `scripts/factory-metrics.mbtx`, declared as the mise task `factory:metrics`, that reads the runs and the jobs of the CI workflow and the pull requests of this repository from GitHub and reports the measurements for a window of days. The metrics script SHALL change no file of the repository and nothing on GitHub.

#### Scenario: Read only
- **WHEN** the script ends
- **THEN** `git status --porcelain` shows the same files as before the run, and the script sent only read requests to GitHub

### Requirement: Repository of a report
The metrics script SHALL take the owner and the name of the repository from the URL of the remote `origin` of the checkout, read with no Git settings of the user or the system, and SHALL use them in each read from GitHub and in the report. IF the checkout has no remote `origin`, or its URL does not name a repository on `github.com`, THEN the metrics script SHALL print the reason on standard error, SHALL print no report, and SHALL end with the exit code 1.

#### Scenario: Default of the GitHub CLI points to a different remote
- **WHEN** `origin` is `https://github.com/moonrockz/mission-control.git`, the checkout has a second remote, and `gh repo set-default` selected `cli/cli`
- **THEN** each read and the report use `moonrockz/mission-control`

#### Scenario: Remote with SSH
- **WHEN** `origin` is `git@github.com:moonrockz/mission-control.git`
- **THEN** the repository of the report is `moonrockz/mission-control`

#### Scenario: No remote origin
- **WHEN** the checkout has no remote `origin`
- **THEN** standard error says that the script needs the remote `origin`, standard output is empty, and the exit code is 1

### Requirement: Window of a report
The metrics script SHALL use a window of full UTC seconds that ends at the start of the second in which the script started, and that does not include that second. The metrics script SHALL use a window of 14 days when the caller gives no number of days.

#### Scenario: Default window
- **WHEN** a person starts `mise run factory:metrics` at 19:10:00.400 UTC on 2026-12-07
- **THEN** the window is from 19:10:00 on 2026-11-23 through 19:09:59 on 2026-12-07, the read of the runs gives these two times as its limits, and the report gives the end of the window as `to_exclusive` with the value 19:10:00 on 2026-12-07

#### Scenario: Selected window
- **WHEN** a person runs `mise run factory:metrics -- --days 7`
- **THEN** the script reports the measurements for the runs of the 7 days before the second in which it started

#### Scenario: Run in the second of the start
- **WHEN** the script starts at 18:35:58.200, and GitHub makes a run at 18:35:58.900 that has the creation time 18:35:58
- **THEN** the run is not in the window, and it does not change the report

#### Scenario: Run made after the start of the script
- **WHEN** GitHub makes a run in a later second than the start of the script
- **THEN** the run is not in the window, and it does not change the report

### Requirement: Attempt of a run
The metrics script SHALL read the jobs of the last attempt of each run of the window, with the number of the attempt in the request. The metrics script SHALL report the number of runs with more than one attempt, and SHALL NOT give such a run a wait or a time of a run. The metrics script SHALL NOT measure a job whose start is before the start of the attempt, and SHALL count it as a result of an earlier attempt.

#### Scenario: Result of an earlier attempt
- **WHEN** the second attempt of a run starts at 21:27:01, and its lint job has the creation time 21:27:04 and the start time 18:53:54
- **THEN** the job adds no wait, the report has no wait below 0 seconds, and the job is in the count of the results of an earlier attempt

#### Scenario: Job that ran again
- **WHEN** a macOS job of that attempt is ready at 21:27:04 and starts at 21:32:09
- **THEN** its wait of 305 seconds is in the measurements for all jobs and for macOS

#### Scenario: Run with two attempts
- **WHEN** a completed run has two attempts
- **THEN** the run is in the number of runs with more than one attempt, and it adds no value to the wait of a run, to the full runs or to the light runs

### Requirement: Wait of a job for a machine
The metrics script SHALL report the time from the moment a job was ready to the moment a runner started it, for all jobs together and for each system of a runner. The metrics script SHALL include a started job of a run that is in progress. The metrics script SHALL NOT include a skipped job, and SHALL NOT include a job whose start is before the moment it was ready.

#### Scenario: macOS job that waits
- **WHEN** a job with the runner label `macos-latest` is ready at 18:44:25 and starts at 18:55:28
- **THEN** its wait is 663 seconds, and the wait is in the measurements for all jobs and for macOS

#### Scenario: Run in progress
- **WHEN** a run is in progress, its lint job was ready at 10:00:00 and started at 10:00:03, a test job runs, and a macOS job waits for a runner
- **THEN** the lint job and the test job each add a wait, and the macOS job adds no wait and is in the count of the jobs that wait

#### Scenario: Skipped job
- **WHEN** a job has the conclusion `skipped`
- **THEN** the job adds nothing to the waits and nothing to the jobs without a machine, and it is in the count of the skipped jobs

#### Scenario: Only macOS job on the last page
- **WHEN** a run has 101 jobs, and its one macOS job is on the second page of the jobs
- **THEN** the wait of that job is in the measurements for macOS

### Requirement: Jobs without a machine
The metrics script SHALL report, for each system of a runner, the cancelled jobs that waited for a runner and got none, with the time from the moment the job was ready to its end. The metrics script SHALL count a cancelled job as such a job only when its record has the runner number 0, no step, and an end that is not before the moment the job was ready. The metrics script SHALL report each other job that has no wait as a count for its class, and SHALL give it no time.

#### Scenario: Job that gets no machine
- **WHEN** a job with the runner label `macos-latest` has the runner number 0 and no step, is ready at 18:37:11, and is cancelled at 18:42:57
- **THEN** the job is not in the waits of the started jobs, and the report counts it for macOS as a job without a machine that waited 346 seconds

#### Scenario: Job cancelled before it waits
- **WHEN** a cancelled job with the runner label `ubuntu-latest` has no runner number and no step, the creation time 18:42:58 and the end 18:42:57
- **THEN** the job is not a job without a machine for Linux, the report has no time of -1 second, and the job is in the count of the jobs that are not measured

#### Scenario: Each job has one class
- **WHEN** the script reads 3194 jobs
- **THEN** the numbers of the started jobs, the jobs without a machine, the skipped jobs, the results of an earlier attempt, the jobs that wait and the jobs that are not measured add up to 3194

### Requirement: Time of a run
The metrics script SHALL report, for each run with one attempt and a started job, the time from the moment GitHub queued the run to the start of its first job. The metrics script SHALL report, for each full run, light run and light run with the macOS smoke tests, the time from the moment GitHub queued the run to its end, for each of these three kinds apart.

#### Scenario: Full run
- **WHEN** GitHub queues a run at 18:42:56, its first job starts at 18:43:21, the run passes at 19:04:06, and none of its 25 jobs is skipped
- **THEN** the wait of the run is 25 seconds, and its time of 1270 seconds is in the measurements for the full runs

#### Scenario: Cancelled run
- **WHEN** a new push to a pull request cancels a run
- **THEN** the run adds no time to the full runs and to the light runs, and the report counts it as a cancelled run

#### Scenario: Run in progress with a started job
- **WHEN** GitHub queued a run at 10:00:00, its first job started at 10:00:03, and the run is in progress
- **THEN** the wait of the run is 3 seconds, and the run adds no time of a run

### Requirement: Light and full runs
The metrics script SHALL class a run as a full run when at most half of its jobs were skipped. WHEN a run passed and more than half of its jobs were skipped, the metrics script SHALL class it as a light run with the macOS smoke tests if a macOS job started in it, else as a light run. IF a run did not pass and more than half of its jobs were skipped, THEN the metrics script SHALL count the run as a run with an unknown scope, and SHALL NOT give it a time from the queue to the end.

#### Scenario: Light run
- **WHEN** GitHub queues a run at 02:35:42, the run passes at 02:36:38, 14 of its 16 jobs are skipped, and the skipped jobs include the job `Smoke tests (macOS)`
- **THEN** its time of 56 seconds is in `run_time.light`, because no job started on a macOS runner

#### Scenario: Light run with the macOS smoke tests
- **WHEN** a run passes in 355 seconds, 10 of its 15 jobs are skipped, and two of the jobs that ran are macOS smoke tests
- **THEN** its time is in `run_time.light_with_macos`, and not in `run_time.light`

#### Scenario: Light run without a macOS job
- **WHEN** a run passes, 10 of its 15 jobs are skipped, and no job on a macOS runner started in it
- **THEN** its time is in `run_time.light`, and not in `run_time.light_with_macos`

#### Scenario: Full run that fails in its first job
- **WHEN** GitHub queues a run with 125 changed code files at 08:27:09, its lint job starts at 08:27:11, the run fails in its lint job after 62 seconds, and GitHub skips 14 of its 16 jobs
- **THEN** the run is in the count of the runs with an unknown scope, its wait of 2 seconds is in `run_wait`, and its 62 seconds are in no group of `run_time`

#### Scenario: Full run with a failed test
- **WHEN** a run fails in one test job, and none of its 25 jobs is skipped
- **THEN** its time is in the measurements for the full runs

#### Scenario: Full run without the macOS tests
- **WHEN** a run passes, and 1 of its 25 jobs is skipped
- **THEN** its time is in the measurements for the full runs

### Requirement: Runs and open pull requests
The metrics script SHALL report the number of runs of the window, the number of cancelled runs, and the number of runs that are queued or in progress. The metrics script SHALL report the number of open pull requests and the number of drafts among them, both from the list of the open pull requests only.

#### Scenario: Cancelled runs
- **WHEN** the window has 158 runs, and 20 of them were cancelled
- **THEN** the report gives 158 runs and 20 cancelled runs

#### Scenario: Open pull requests
- **WHEN** the repository has four open pull requests, and one of them is a draft
- **THEN** the report gives four open pull requests and one draft

#### Scenario: Draft on the last page
- **WHEN** the repository has 130 open pull requests, and its one draft is on the second page of the pull requests
- **THEN** the report gives 130 open pull requests and one draft

#### Scenario: Closed pull request without a head repository
- **WHEN** the repository has no open pull request, and its history has a closed pull request with no head repository
- **THEN** the report gives 0 open pull requests and 0 drafts

### Requirement: Runs for each pull request
The metrics script SHALL report, for each pull request with at least one run in the window, the number of the runs that the requirement `Pull request of a run` gives to it, where the number of the pull request identifies it. The metrics script SHALL NOT give a pull request without a run in the window the value 0. The metrics script SHALL report the number of the runs that that requirement gives to no pull request.

#### Scenario: Pull request without a run
- **WHEN** pull request 49 is open during a window of one day, and it has no run in that window
- **THEN** pull request 49 adds no value to the runs for each pull request, and `runs_per_pull_request.count` is the number of pull requests with at least one run

#### Scenario: Three pushes to one pull request
- **WHEN** one pull request has three runs in the window, and later pushes cancelled two of them
- **THEN** the pull request adds the value 3 to the runs for each pull request, and the two runs are in the number of cancelled runs

#### Scenario: Two pull requests from one branch
- **WHEN** pull request 41 closes, pull request 47 opens later from the same branch, and each of them has one run in the window
- **THEN** the runs for each pull request have the values 1 and 1, and no value 2

#### Scenario: Run for main
- **WHEN** a run comes from a push to `main`
- **THEN** the run is in the number of runs, it adds nothing to the runs for each pull request, and it is not a run without a pull request

#### Scenario: Run without a pull request
- **WHEN** a run of a pull request event names no pull request, and no pull request that the script read has its head branch at the time of the run
- **THEN** the run is in the count of the runs without a pull request, and it adds nothing to the runs for each pull request

### Requirement: Pull request of a run
WHEN a run of the event `pull_request` names exactly one pull request, the metrics script SHALL give the run to it. IF it names none or more, THEN the metrics script SHALL give the run to its one candidate: a pull request with the head repository and the head branch of the run, open at the time of the run, with the base `main` at that time. IF a run of the event has no candidate or more than one, THEN the metrics script SHALL give it to no pull request.

#### Scenario: Pull request that GitHub names
- **WHEN** a run names pull request 52 in its list of pull requests, and pull request 53 has the same head branch
- **THEN** the run belongs to pull request 52

#### Scenario: One head branch and two base branches
- **WHEN** a run names no pull request, and two open pull requests have its head branch, one with the base `main` and one with the base `release/0.9`
- **THEN** the run belongs to the pull request with the base `main`

#### Scenario: Pull request without a head repository
- **WHEN** GitHub gives an open draft pull request with no head repository, because its fork was removed
- **THEN** the report counts it in the open pull requests and the drafts, the script gives it no run by name, and the script does not stop

#### Scenario: Named pull request with a different branch
- **WHEN** a run names pull request 60, and no pull request that the script read has the head branch of the run
- **THEN** the run belongs to pull request 60, and it is not a run without a pull request

#### Scenario: Two candidates
- **WHEN** a run names no pull request, and two pull requests to `main` with its head branch were open at the time of the run
- **THEN** the run belongs to no pull request, and it is in the count of the runs without a pull request

#### Scenario: Base changed after the run
- **WHEN** pull requests 52 and 53 have the same head branch, at the time of a run 52 has the base `main` and 53 the base `release/0.9`, and later 52 moves to `release/1.0` and 53 moves to `main`
- **THEN** the run names no pull request, and it belongs to pull request 52, from the base that each pull request had at the time of the run

#### Scenario: Base at the time of the run is not known
- **WHEN** the only candidate of a run has more changes of its base than the script read
- **THEN** the run belongs to no pull request, and it is in the count of the runs without a pull request

#### Scenario: Run by hand on a branch of a pull request
- **WHEN** a person starts a run by hand on the head branch of an open pull request to `main`
- **THEN** the run adds nothing to the runs for each pull request, and it is not a run without a pull request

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
IF `gh` cannot start, has no login for GitHub, or a read from GitHub fails, THEN the metrics script SHALL print the reason on standard error, SHALL print no report, and SHALL end with the exit code 1.

#### Scenario: No network
- **WHEN** a person runs the script on a machine without a network connection
- **THEN** standard error has the command that failed and its reason, standard output is empty, and the exit code is 1

#### Scenario: No login
- **WHEN** a person runs the script, and `gh` has no login for GitHub
- **THEN** standard error tells the person to log in with `gh`, standard output is empty, and the exit code is 1

#### Scenario: One failed read of many
- **WHEN** the read of the jobs of one run fails, and each other read passes
- **THEN** the script prints no report, and the exit code is 1

### Requirement: Complete reads
The metrics script SHALL read each page of the runs, of the jobs of each run, and of the pull requests. IF the script read a number of different runs, jobs of a run, open pull requests or pull requests that is not the number that the first page of that list gives, THEN the metrics script SHALL print no report, SHALL tell the caller to start the script again, and SHALL end with the exit code 1.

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

### Requirement: Limit of the runs of a window
IF the first page of the runs gives more than 1000 runs for the window, THEN the metrics script SHALL read no more page of the runs, SHALL print no report, SHALL tell the caller to select fewer days, and SHALL end with the exit code 1.

#### Scenario: Window that is too large
- **WHEN** the first page of the runs gives 1400 runs for the window
- **THEN** the script reads no more page, prints no report, tells the caller to select fewer days, and ends with the exit code 1

#### Scenario: Number that GitHub limits
- **WHEN** the window has more than 2500 runs, and the first page of the runs gives the number 2500
- **THEN** the script prints no report, tells the caller to select fewer days, and ends with the exit code 1

#### Scenario: Window with 1000 runs
- **WHEN** the first page of the runs gives 1000 runs, and the ten pages have 1000 different runs
- **THEN** the script reports the measurements for 1000 runs

### Requirement: Usage errors of the metrics script
IF an argument is unknown, or the number of days is not a full number from 1 to 90, THEN the metrics script SHALL print its usage on standard error, SHALL read nothing from GitHub, and SHALL end with the exit code 2.

#### Scenario: Unknown argument
- **WHEN** a person runs the script with `--verbose`
- **THEN** the script prints its usage and ends with the exit code 2

#### Scenario: Number of days out of range
- **WHEN** a person runs the script with `--days 0`, `--days 91` or `--days week`
- **THEN** the script prints its usage and ends with the exit code 2

### Requirement: Guide and script agree
IF the table `Read on demand` of `AGENTS.md` has no link to `SOFTWARE_FACTORY.md`, or the file of the link does not exist, THEN the tests of the task scripts SHALL fail. IF the `Metrics` section of the guide does not name the task `factory:metrics`, or the names of its table of measurements are not the names that the metrics script reports, THEN the tests of the task scripts SHALL fail and SHALL name each missing or extra name.

#### Scenario: New measurement without a line in the guide
- **WHEN** a contributor adds a measurement to the script and does not name it in the `Metrics` section of the guide
- **THEN** `mise run test:scripts` fails and names the measurement

#### Scenario: Measurement that the script no longer reports
- **WHEN** a contributor removes a measurement from the script and keeps its row in the table of the guide
- **THEN** `mise run test:scripts` fails and names the extra measurement

#### Scenario: Link removed from the table
- **WHEN** a contributor removes the row with the link to `SOFTWARE_FACTORY.md` from the table `Read on demand`, and the section `Software factory` of `AGENTS.md` still has a link to the guide
- **THEN** `mise run test:scripts` fails and names the link

#### Scenario: Measurement in a different section
- **WHEN** a contributor moves the name of a measurement from the `Metrics` section to a different section of the guide
- **THEN** `mise run test:scripts` fails and names the measurement

### Requirement: Requirements of a later wave
WHEN the user selects the campaign flow, the guide SHALL tell the agent to put into the requirements pull request the OpenSpec changes of the first wave only, and to record a scope note for each change of a later wave in the issue of the campaign. The guide SHALL tell the agent to write the OpenSpec changes of a later wave on its integration branch after the wave before it merges, and to review each of them before its first task.

#### Scenario: Campaign with two waves
- **WHEN** the owner approves a plan with three changes in wave A and three changes in wave B
- **THEN** the requirements pull request has the three OpenSpec changes of wave A, and the issue of the campaign has a scope note for each change of wave B

#### Scenario: Requirements of the second wave
- **WHEN** the integration pull request of wave A merges
- **THEN** the agent makes the integration branch of wave B from `main`, writes the OpenSpec changes of wave B on it, and runs the adversarial review of each of them before its first task

#### Scenario: Review finding in the first wave
- **WHEN** the adversarial review of a change of wave A changes the model of the extension host
- **THEN** the agent corrects the changes of wave A, and no OpenSpec change of wave B exists to correct

### Requirement: Work during a wait
WHILE a step of the work waits for CI, for a review or for a merge, the guide SHALL tell the agent to start the next task that does not need that step. IF an agent works without a user and no task can start, THEN the guide SHALL tell the agent to end its turn and to name the step that blocks each remaining task.

#### Scenario: CI of the requirements pull request
- **WHEN** CI runs for the requirements pull request, and the first change of wave A has a task that needs only its requirements
- **THEN** the agent starts the integration branch of wave A from the requirements branch and the working branch of that change from the integration branch, and rebases the integration branch on `main` after the merge

#### Scenario: No task can start
- **WHEN** an agent works without a user, and each remaining task needs a merge that waits for the owner
- **THEN** the agent ends its turn and names that merge as the blocker of each remaining task

### Requirement: Delivery checkpoints
The guide SHALL tell an agent to run the agent `delivery-manager` at each delivery checkpoint: after the agent writes the requirements of a change, after the agent corrects a change for a review, before the agent opens a pull request, and before an agent that works without a user ends its turn. The entry guidance SHALL send an agent to the skill `delivery-manager` for a run without a user and for a campaign.

#### Scenario: Requirements written
- **WHEN** an agent finishes the proposal, specs, design and tasks of a change
- **THEN** the agent runs the agent `delivery-manager` and follows its verdict before the next step

#### Scenario: Agent finds the skill
- **WHEN** an agent starts a run without a user and reads the table `Read on demand` in `AGENTS.md`
- **THEN** the table has a link to `.agents/skills/delivery-manager/SKILL.md`, and the file exists
