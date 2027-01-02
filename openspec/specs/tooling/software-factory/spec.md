# tooling/software-factory Specification

## Purpose

Give people and agents one map of the guidance, the skills, the agents and the automation of the repository, one source of truth for the delivery flows, and measured facts about the load on CI. The selection of a delivery flow then does not depend on an estimate.

A delivery flow is the path of a piece of work from a branch to its result: code on `main`, or for a spike a written finding. The standard flow has one pull request for one change. The campaign flows deliver a group of related changes together, either in squash waves with one final pull request or in one requirements pull request, one integration pull request for each landing wave, and one release pull request. The spike flow answers concrete questions in a time-limited investigation on a branch that is never merged and produces a written finding. The guide is `SOFTWARE_FACTORY.md`, and the metrics script is `scripts/factory-metrics.mbtx`.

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
The guide SHALL define the standard flow (one pull request for one change) as the default, the campaign flow (one requirements pull request for the first wave, one integration pull request per landing wave and one release pull request), and the spike flow (a time-limited investigation producing a written finding). The guide SHALL state that a wave's integration branch passes the `Strict` gate before its pull request opens.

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
The guide SHALL tell an agent to ask the user, at the start of a campaign, if the campaign uses a campaign flow and which one: the CI-optimized campaign flow, which is the default, or the campaign flow with landing waves. The guide SHALL tell an agent to record the answer in the issue that tracks the campaign, and not to select a campaign flow before the user answers.

#### Scenario: Campaign with a user
- **WHEN** an agent starts work that has three changes, and a user is available
- **THEN** the agent asks the question of the guide before the first task, and does not select a campaign flow before the answer

#### Scenario: Record of the answer
- **WHEN** the user answers that the campaign uses the CI-optimized campaign flow
- **THEN** the issue that tracks the campaign has the answer and the name of the flow

### Requirement: Flow for an agent without a user
The guide SHALL tell an agent that works without a user to select the flow with the measurements of the metrics script. IF the guide has no threshold for the measurements, THEN the guide SHALL tell an agent that works without a user to use the standard flow, unless the owner already selected a campaign flow for the campaign.

#### Scenario: Agent alone and no thresholds
- **WHEN** an agent starts a campaign without a user, the owner selected no flow, and the guide has no thresholds
- **THEN** the agent uses the standard flow and records the report of the metrics script in the issue that tracks the campaign

#### Scenario: Owner selected the flow before
- **WHEN** the issue of a campaign records that the owner selected the CI-optimized campaign flow, and an agent continues the campaign without a user
- **THEN** the agent uses the CI-optimized campaign flow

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
- **THEN** the pre-push hook of `lefthook.yml` runs lint and validate, and no CI run starts for the push

#### Scenario: Skill and guide agree
- **WHEN** a reader compares the `Checks` part of the campaign flow in the guide with section 6 of `.agents/skills/test-director/references/non-negotiables.md`
- **THEN** the two texts give the same exception, and the skill keeps each other invariant

#### Scenario: No campaign flow
- **WHEN** the user did not select a campaign flow
- **THEN** each merge needs the `Strict` gate

### Requirement: Evidence of a task
The guide SHALL tell an agent to tick a task in the first push of the integration pull request of its wave, after the code of the task passes the `Strict` gate. The guide SHALL tell an agent to record a measurement or other evidence that a task needs in the issue of the campaign, and SHALL state that a task does not need text in the description of a pull request.

#### Scenario: Baseline of the metrics
- **WHEN** a task records a report of the metrics script
- **THEN** the issue of the campaign has the report, the agent verifies it there, and the description of the pull request copies it when the pull request opens

#### Scenario: Tick in the first push
- **WHEN** the integration branch of a wave passes the `Strict` gate
- **THEN** the first push of its pull request has the tick of each complete task of the wave

### Requirement: Browser verification in delivery flows
The factory SHALL tell agents to assess browser dependencies for the combined change, record local engines and identify pending CI coverage before handing off work.

#### Scenario: Independent change
- **WHEN** all changed paths are known to be independent of the product browser suites
- **THEN** the agent may omit those suites and keeps other affected checks

#### Scenario: WebKit unavailable on the host
- **WHEN** the host lacks WebKit libraries and the candidate has a selected `test-browser` job
- **THEN** the agent may run Chromium and Firefox locally, records WebKit and release CLI coverage as pending and requires the full job before merge

#### Scenario: No CI coverage
- **WHEN** a browser change has no selected job to supply missing evidence
- **THEN** the agent runs all three engines on a compatible host or in the Ubuntu image before landing

### Requirement: Cost of a pull request in CI
The guide SHALL state the CI runs that each pull request of the campaign flow causes: Linux-only default runs for its pushes and for the push to `main` after its merge, and optional non-Linux slices (`ci:windows`, `ci:macos`, `ci:binaries`, `ci:full`) selected by pull request labels with per-slice cache reuse on re-runs. The guide SHALL state that a requirements pull request that also changes a file that is not a requirement file gets a Linux code run.

#### Scenario: Wave with one push
- **WHEN** an integration pull request has code, carries no `ci:*` label, gets one push, and merges
- **THEN** the guide gives two Linux-only CI runs for it (one for the pull request and one for the push to `main`) and zero macOS or Windows runner acquisitions

#### Scenario: Merge of an up-to-date pull request in reuse mode
- **WHEN** the reuse mode is `reuse` and the pull request pass is proven for the tree of the merge
- **THEN** the guide gives one Linux code run for the pull request and a run of only the lint job for the push to `main`

#### Scenario: Later push with the same code
- **WHEN** an integration pull request comes from a branch of this repository, a run of the pull request passed and saved its slice records, and a later push changes only a tick in `tasks.md`, so the code of the merge with `main` is the same
- **THEN** the guide gives a light run for that push

#### Scenario: Requirements merged into main
- **WHEN** the Linux run of an integration pull request passed, a change of only requirement files merged into `main`, and a later push changes only a tick in `tasks.md`
- **THEN** the guide gives a light run for that push, because the code of the merge did not change

#### Scenario: No record of the passed code
- **WHEN** a later push of an integration pull request changes only a tick in `tasks.md`, and CI has no record of a passed Linux run for that code in the pull request
- **THEN** the guide gives a Linux code run for that push

#### Scenario: macOS record
- **WHEN** a pull request has code that passed the Linux slice, and a contributor adds the label `ci:macos` and selects "Re-run all jobs"
- **THEN** the guide says that the scope planner reads the live label, reuses the passed Linux slice record, and runs only `smoke-tests-macos`

#### Scenario: Later push after main moved
- **WHEN** the run of an integration pull request passed, other code merged into `main`, and a later push changes only a tick in `tasks.md`
- **THEN** the guide applies Linux coverage to the combined change, including browser selection and any labeled slices

#### Scenario: Pull request from a fork
- **WHEN** a pull request with code comes from a fork, and a later push changes only a tick in `tasks.md`
- **THEN** the guide gives a full Linux run for that push

#### Scenario: Requirements pull request from a fork
- **WHEN** a pull request from a fork changes only `openspec/changes/`
- **THEN** the guide gives a light run for each push

#### Scenario: Requirements pull request with a guide
- **WHEN** a requirements pull request changes `openspec/changes/` and `SOFTWARE_FACTORY.md`
- **THEN** the guide gives a Linux code run for the pull request, and for the push to `main` a Linux code run or a proven pull request pass

#### Scenario: Requirements only
- **WHEN** a requirements pull request changes only `openspec/changes/`, `openspec/specs/` and `openspec/ears.yaml`
- **THEN** the guide gives a light run for each push and a light run for the push to `main`

### Requirement: Runs on other systems
The guide SHALL state that, in the campaign flow, a run of a check on a system of a user is an option and not a gate, unless the user asks for strict checks on each system. The guide SHALL state that such a run does not replace a CI job (except where an administrator explicitly invokes a release smoke override). The repository SHALL NOT name the machine of one user in a guide, a requirement or a script.

#### Scenario: Long queue for macOS
- **WHEN** the queue for a macOS machine is long, and a user has a macOS machine in a shared environment for agents
- **THEN** the agent can run the steps of `.github/actions/smoke-tests` on that machine, and says in the pull request which system and which commit it used

#### Scenario: Evidence and not a gate
- **WHEN** such a run passes on a macOS machine of a user
- **THEN** `ci-ok` is still the gate for the merge, and normal releases still require macOS and Windows smoke tests unless an administrator explicitly invokes `skip_macos_smoke` or `skip_windows_smoke`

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

### Requirement: CI-optimized campaign flow
The guide SHALL define the CI-optimized campaign flow, which integrates the changes of a campaign on an integration branch in squash waves without pull requests, and delivers them in one final pull request to the target branch. A squash wave SHALL be one squash commit on the integration branch.

#### Scenario: CI-optimized campaign with four changes
- **WHEN** an agent reads the CI-optimized campaign flow for a campaign with four changes
- **THEN** it finds a squash wave for the requirements, a squash wave for each change, an archive wave and one final pull request from the integration branch to the target branch

### Requirement: Names of the campaign flows
The guide SHALL name the two campaign flows "campaign flow with landing waves" and "CI-optimized campaign flow". The guide SHALL state that a rule that names "the campaign flow", "a landing wave" or "a wave" without the word "squash" applies only to the campaign flow with landing waves.

#### Scenario: Rule of the landing waves
- **WHEN** an orchestrator of a CI-optimized campaign reads the rule that ticks go into the first push of the integration pull request of a wave
- **THEN** the guide makes clear that the rule belongs to the campaign flow with landing waves, and the CI-optimized campaign flow has its own rule for ticks

### Requirement: Selection of a campaign flow
WHEN a user selects a campaign flow without a name, the guide SHALL give the CI-optimized campaign flow. The guide SHALL give the campaign flow with landing waves when other changes need a change on the target branch early, or when the diff of the campaign is too large for one review.

#### Scenario: Changes that land together
- **WHEN** a campaign has three changes, no change needs a different change on `main` early, and one review can read the diff of the campaign
- **THEN** the guide gives the CI-optimized campaign flow

#### Scenario: Base change needed early on main
- **WHEN** other work outside the campaign needs one change of the campaign on `main` before the campaign ends
- **THEN** the guide gives the campaign flow with landing waves

### Requirement: Branches of the CI-optimized campaign flow
WHEN the user selects the CI-optimized campaign flow, the guide SHALL tell the orchestrator to make the integration branch `campaign/<name>/integration` from the target branch, and to make one working branch `campaign/<name>/<change>` in its own worktree for each change.

#### Scenario: Names of the branches
- **WHEN** the orchestrator starts the campaign `extensions` with the change `add-kits`
- **THEN** the integration branch is `campaign/extensions/integration` and the working branch is `campaign/extensions/add-kits`

#### Scenario: Branch shared with a different machine
- **WHEN** a worker pushes its working branch to a remote, so that a worker on a different machine can use it
- **THEN** the pre-push hook of `lefthook.yml` runs, and no CI workflow starts unless the push changes the file of a workflow that has a path trigger

### Requirement: Roles in the CI-optimized campaign flow
The guide SHALL state that one orchestrator owns the integration branch and that each worker owns one change in its own worktree. The guide SHALL tell a worker not to push to the integration branch. The guide SHALL name the orchestrated environments only as examples, such as a T3 Code thread or an Orca workspace.

#### Scenario: Workers in parallel
- **WHEN** an orchestrator starts three workers for three changes of a campaign
- **THEN** each worker has its own worktree and working branch, and only the orchestrator changes the integration branch

#### Scenario: Environment without orchestration
- **WHEN** one agent does each change of a campaign in sequence
- **THEN** the agent has the role of the orchestrator and of each worker, and the rules of the flow do not change

### Requirement: Squash waves without a pull request
WHEN a change of a CI-optimized campaign is complete and reviewed, the guide SHALL tell the orchestrator to integrate it as one squash wave without a pull request. The squash commit SHALL have a Conventional Commits title, which is the changelog line of the wave, and SHALL include each generated file that the wave changes.

#### Scenario: Squash wave of one change
- **WHEN** the orchestrator integrates the change `add-kits`, and the change edits `apps/web`
- **THEN** the integration branch gets one commit with the change and the result of `mise run web:bundle`, no pull request opens, and no CI run starts

### Requirement: Gate of a squash wave
WHEN the orchestrator integrates a squash wave, the guide SHALL require that the integration branch with the wave passes lint, validate and test on the platform that runs the work. The guide SHALL state that runs on other platforms are optional unless the user asks for strict checks on each system, and SHALL tell the orchestrator to record the platform and the commit of each run.

#### Scenario: Squash wave tested on one platform
- **WHEN** the orchestrator runs on Windows, the user did not ask for strict checks on each system, and the wave passes lint, validate and test there
- **THEN** the orchestrator keeps the wave, records Windows and the commit, and does not wait for a run on a different platform

#### Scenario: Strict checks on each system
- **WHEN** the user asks for strict checks on each system
- **THEN** each squash wave also passes on each system that the user names, before the orchestrator pushes it

#### Scenario: Optional run on a different platform
- **WHEN** a squash wave changes code that is different on each system, and the user has a macOS machine
- **THEN** the orchestrator can run the steps of `.github/workflows/smoke-tests.yml` on that machine, and records the system and the commit

### Requirement: Recovery of a squash wave
IF a squash wave fails its gate or its squash merge has a conflict, THEN the guide SHALL tell the orchestrator to reset the local integration branch to its last pushed commit and to give the change back to its worker. The worker SHALL merge the integration branch into the working branch, correct the change, and report it again.

#### Scenario: Squash wave that fails its gate
- **WHEN** the integration branch with a squash wave fails a test
- **THEN** the orchestrator does not push the wave, resets the local integration branch, and the worker corrects the change

#### Scenario: Conflict in a squash merge
- **WHEN** the squash merge of a change has a conflict with an earlier wave
- **THEN** the worker merges the integration branch into its working branch, resolves the conflict there, and the orchestrator tries the squash merge again

### Requirement: Checks in the CI-optimized campaign flow
The guide SHALL state that, in the CI-optimized campaign flow, a working branch can use `Focused` mode and a squash wave does not need the `Strict` gate. The guide SHALL state that the integration branch passes the `Strict` gate before the final pull request opens and before each later push to it. The testing skill SHALL state the same exception.

#### Scenario: Skill and guide agree on the CI-optimized flow
- **WHEN** a reader compares the checks of the CI-optimized campaign flow in the guide with section 6 of `.agents/skills/test-director/references/non-negotiables.md`
- **THEN** the two texts give the same exception, and the skill keeps each other invariant

### Requirement: Ticks in the CI-optimized campaign flow
The guide SHALL tell the orchestrator to tick the tasks of each complete change of a CI-optimized campaign on the integration branch after the integration branch passes the `Strict` gate, in the first push of the final pull request.

#### Scenario: Ticks after the Strict gate
- **WHEN** the integration branch with each squash wave passes the `Strict` gate
- **THEN** the first push of the final pull request has the tick of each complete task, and no squash wave before it has a tick

### Requirement: Record of a squash wave
WHEN a squash wave is ready for its squash merge, the guide SHALL tell the orchestrator to get the code review of the diff of the wave first. The guide SHALL tell the orchestrator to record the change, the review verdict, the platforms and the commit of the gate in the body of the squash commit and in a comment on the issue of the campaign.

#### Scenario: Reviewed squash wave
- **WHEN** the code review of a squash wave gives no blocking finding, and the gate passes
- **THEN** the body of the squash commit and a comment on the issue of the campaign name the change, the verdict and the platforms and commit of the gate

#### Scenario: Squash wave with a blocking finding
- **WHEN** the code review of a squash wave gives a blocking finding
- **THEN** the orchestrator does not integrate the wave until the worker closes the finding

### Requirement: Requirements in the first wave
WHEN a CI-optimized campaign starts, the guide SHALL tell the orchestrator to integrate the OpenSpec changes of the campaign as the first squash wave. The guide SHALL require the adversarial review of each change before its first code task.

#### Scenario: Requirements before code
- **WHEN** a campaign has three changes
- **THEN** the first squash wave has the three OpenSpec changes, and each change has its adversarial review before a squash wave with its code

### Requirement: Delivery checks of a CI-optimized campaign
WHEN an agent runs the agent `delivery-manager` in a CI-optimized campaign, the guide SHALL tell it to use the integration branch as the base for a working branch, and the target branch as the base for the integration branch. The guide SHALL give a line budget of 2,000 lines for each change of the requirements wave.

#### Scenario: Requirements wave of five changes
- **WHEN** the orchestrator runs the delivery check after the requirements wave of five changes
- **THEN** the check runs with the target branch as the base and a line budget of 10,000 lines

### Requirement: Integration branch and the target branch
WHILE a CI-optimized campaign is open, the guide SHALL tell the orchestrator to merge the target branch into the integration branch, with the regenerated files in the same merge commit, and SHALL NOT allow a rebase or a force push of the integration branch. The orchestrator SHALL push to it only squash waves and merges from the target branch.

#### Scenario: Target branch moved
- **WHEN** other work merges into `main` while the campaign is open
- **THEN** the orchestrator merges `main` into the integration branch, runs the tasks that make generated files, adds their result to the merge commit, and does not rebase the integration branch

### Requirement: Working branch on a different change
WHEN a worker starts a working branch from the working branch of a different change, the guide SHALL tell the worker to record the fork commit. WHEN that change is squash merged, the guide SHALL tell the worker to move the branch with `git rebase --onto <integration branch> <fork commit>`.

#### Scenario: Dependent change after a squash merge
- **WHEN** the branch of change B starts from the branch of change A at commit F, and change A is later amended and squash merged
- **THEN** the worker of change B runs `git rebase --onto campaign/<name>/integration F`, and no commit of A is in B a second time

### Requirement: Cleanup of a squash wave
WHEN the orchestrator pushes a squash wave, or a change of the campaign stops, the guide SHALL tell the orchestrator to remove the worktree of the change and to delete its working branch on each machine and on each remote, after each dependent working branch has its fork commit recorded.

#### Scenario: Worktree and branch after a squash wave
- **WHEN** the squash wave of `add-kits` is on the integration branch
- **THEN** the worktree of `add-kits` is removed, and `campaign/extensions/add-kits` is not in the local branches or on the remote

#### Scenario: Worktree of an orchestrated environment
- **WHEN** a T3 Code thread or an Orca workspace made the worktree of a change
- **THEN** the orchestrator removes the worktree with the tool of that environment, so that the environment keeps no stale record

### Requirement: Archive wave
WHEN the integration branch passes the `Strict` gate before the final pull request, the guide SHALL tell the orchestrator to archive each complete OpenSpec change of the campaign in one squash wave. The guide SHALL tell the orchestrator to name each change that is not complete in the final pull request and to keep it in `openspec/changes/`.

#### Scenario: Archive of the complete changes
- **WHEN** four of five changes of a campaign are complete
- **THEN** the archive wave archives the four changes, and the description of the final pull request names the fifth change and its open tasks

### Requirement: Final pull request
WHEN each squash wave of a CI-optimized campaign is on the integration branch, the guide SHALL require the `Strict` gate on the integration branch and a run of the agent `delivery-manager` before the final pull request opens, and the `Strict` gate again before each later push to it. The guide SHALL tell the reviewer to check the integration of the waves and not to review each wave again, and SHALL tell the orchestrator to merge it with a merge commit after `ci-ok` passes.

#### Scenario: Merge that keeps each squash wave
- **WHEN** the final pull request of a campaign with four squash waves merges
- **THEN** the target branch has the four wave commits and one merge commit, and the changelog has one line for each wave

#### Scenario: Description of the final pull request
- **WHEN** the orchestrator opens the final pull request
- **THEN** its description lists each squash wave with its change, its review verdict and the platforms of its gate, from the comments on the issue of the campaign

#### Scenario: Failed CI of the final pull request
- **WHEN** a CI job of the final pull request fails
- **THEN** the orchestrator adds a squash wave with the correction to the integration branch, the integration branch passes the `Strict` gate again before the push, and the pull request runs CI again

### Requirement: Release after a campaign
WHEN the final pull request of a CI-optimized campaign merges and the owner wants a release, the guide SHALL tell the orchestrator to cut the release with the release process from the target branch, in its own release pull request.

#### Scenario: Release after the merge
- **WHEN** the final pull request merges into `main`
- **THEN** the orchestrator runs `mise run release:prepare` on `main`, and the release pull request is the second and last pull request of the campaign

### Requirement: Cleanup of a campaign
WHEN the final pull request of a CI-optimized campaign merges or the campaign stops, the guide SHALL tell the orchestrator to delete the integration branch and each remaining working branch of the campaign, on each machine and on each remote, to remove each remaining worktree, and to prune the stale worktree and remote branch records.

#### Scenario: Nothing left after the merge
- **WHEN** the final pull request of the campaign `extensions` merges
- **THEN** `git worktree list` shows no worktree of the campaign, and `git branch --list "campaign/extensions/*"` and `git ls-remote --heads origin "campaign/extensions/*"` show no branch

#### Scenario: Campaign that stops
- **WHEN** the owner stops a campaign before its final pull request
- **THEN** the orchestrator records the last commit of the integration branch in the issue of the campaign, and then deletes the branches and removes the worktrees of the campaign

### Requirement: Local CI proxy in the guide
The guide SHALL name `mise run ci:local` in "Execution environments" as the command that runs the CI checks on a local machine, with its levels and its option for a Linux container. The guide SHALL state that a run of the proxy is evidence and does not replace a CI job or `ci-ok`.

#### Scenario: Agent without GitHub CI
- **WHEN** an agent reads "Execution environments" to run the CI checks without GitHub
- **THEN** it finds `mise run ci:local`, the levels `wave`, `check` and `full`, and the option `--linux`

#### Scenario: Evidence and not CI
- **WHEN** a full level run of the proxy passes
- **THEN** the guide still requires `ci-ok` for the merge of a pull request

### Requirement: Gate of a squash wave with the local CI proxy
WHEN the orchestrator of a CI-optimized campaign gates a squash wave, the guide SHALL tell it to run `mise run ci:local` on the integration branch, on the platform that runs the work. The guide SHALL state that the option `--linux` is optional, and SHALL tell the orchestrator to put the text report in the body of the squash commit and in the comment on the issue of the campaign.

#### Scenario: Squash wave on Windows
- **WHEN** the orchestrator runs on Windows and the wave level of the proxy passes
- **THEN** the orchestrator keeps the squash wave and puts the report, with the commit, the platform and the architecture, in the body of the squash commit and in the comment on the issue of the campaign

#### Scenario: No container runtime
- **WHEN** the orchestrator gives `--linux` and the report shows the Linux run as unavailable
- **THEN** the squash wave passes its gate on the result of the native run, and the record keeps the reason

### Requirement: Full level as optional evidence
The guide SHALL state that the `Strict` gate runs `mise run check`, which is the `check` level of the proxy. The guide SHALL state that `mise run ci:local -- --level full` is optional evidence before a pull request, and SHALL NOT make it a part of a gate.

#### Scenario: Final pull request of a campaign
- **WHEN** the orchestrator prepares the final pull request of a CI-optimized campaign
- **THEN** the gate is `Strict` with `mise run check`, and a full level run is evidence that the orchestrator can add to the description of the pull request

### Requirement: Workflow packs of the delivery flows
The repository SHALL have one workflow pack for the standard flow, `.mission-control/workflows/standard-flow.yaml`, and one for the CI-optimized campaign flow, `.mission-control/workflows/ci-optimized-campaign-flow.yaml`. Each pack SHALL be a definition of `okf/workflow-packs` with tests. The task `mise run test` SHALL parse each of the two packs, SHALL merge it with no problem and SHALL run its tests.

#### Scenario: Pack test that fails
- **WHEN** a contributor removes the entry `proposal` from `requires` of the stage `propose` in `standard-flow.yaml`, and a test of the pack expects the status of that entry
- **THEN** `mise run test` fails and names the pack and the test

#### Scenario: Pack that does not parse
- **WHEN** a contributor gives a stage of `ci-optimized-campaign-flow.yaml` the identifier `Wave Gate`
- **THEN** `mise run test` fails and names the file, the line and the identifier

#### Scenario: Packs that pass
- **WHEN** a contributor runs `mise run test` with the two packs of the repository as they are
- **THEN** each pack parses, merges with no problem, and each of its tests passes

### Requirement: Guide and the workflow packs of the delivery flows
The guide SHALL name the two workflow packs of the delivery flows, and SHALL state that the guide wins when a pack and the guide disagree.

#### Scenario: Guide names the packs
- **WHEN** a reader opens `Delivery flows` in `SOFTWARE_FACTORY.md`
- **THEN** the guide names the two pack files and states that the guide wins when they disagree

### Requirement: Maintainable GitHub Actions
The factory guidance SHALL keep orchestration and direct command calls in workflow and composite action YAML. It SHALL direct authors to put new or changed automation logic in checked-in, locally testable task scripts. The code reviewer SHALL flag new or changed inline programs except documented interpreter bootstrap steps. The delivery auditor SHALL identify embedded or duplicated logic across workflows and actions.

#### Scenario: Release verification in an action
- **WHEN** a change embeds signature verification and release updates in an `actions/github-script` step
- **THEN** the reviewer asks for a standalone MoonBit task with direct success and failure tests, and checks the workflow's inputs, permissions and outputs separately

#### Scenario: A command spans several lines
- **WHEN** a step calls a task with its arguments wrapped across lines
- **THEN** the reviewer accepts the invocation and checks what the task does in the script

#### Scenario: Shared logic in composite actions
- **WHEN** an audit finds the same inline program in two composite actions
- **THEN** the auditor identifies both steps and recommends a shared task and a local verification command

### Requirement: Scarce-runner testing and review discipline
The testing skill (`test-director`) with `.agents/factory/local.md` SHALL keep OS-agnostic tests on Linux, limit `.github/actions/smoke-tests` to OS-dependent tests, and apply the minimal `ci:*` label on OS-specific pull requests. The code review skill (`code-review`) with `.agents/factory/local.md` SHALL flag scarce-runner budget violations and OS-agnostic smoke tests.

#### Scenario: Pull request touching OS-specific code
- **WHEN** an agent prepares a pull request that changes `apps/desktop-host/` or process-launch code and reads `.agents/skills/test-director/references/strict-mode.md` and `.agents/factory/local.md`
- **THEN** the guidance instructs the agent to run local cross-platform checks and apply the minimal matching `ci:*` label on the pull request

#### Scenario: Code review of a workflow regression
- **WHEN** a reviewer checks a pull request that adds a separate `macos-latest` job or an OS-agnostic unit test to `.github/actions/smoke-tests` against `.agents/skills/code-review/SKILL.md` and `.agents/factory/local.md`
- **THEN** the checklist flags the scarce-runner budget violation or non-platform smoke test as a finding

### Requirement: Spike flow
The guide SHALL define the spike flow as a time-limited investigation that answers concrete architectural, design or performance questions with real code and measured evidence before a change is designed. The guide SHALL require an owner-approved tracking issue stating the questions, plan and wall-clock time limit before work starts. WHEN the time limit ends, the guide SHALL tell the agent to stop work and write the findings, finished or not.

#### Scenario: Time-limited architectural investigation
- **WHEN** an agent needs measured evidence to answer whether a new navigation strip can sit on top of an existing view model before designing a change
- **THEN** the guide gives the spike flow, with a tracking issue stating the questions, what the spike will build and the wall-clock time limit approved by the owner

#### Scenario: Time limit expires before the spike finishes
- **WHEN** a spike reaches its wall-clock time limit with part of the planned prototype unfinished
- **THEN** the agent stops work at once and writes the findings from the evidence collected so far

### Requirement: Branch and cleanup of a spike
WHEN an agent runs a spike, the guide SHALL tell the agent to branch `spike/<name>` from `main`, SHALL forbid merging it or opening a pull request, and SHALL require deleting it locally and remotely after findings and decisions are recorded. IF visual evidence lives on an `evidence/<name>` branch referenced by links, THEN the guide SHALL tell the agent to keep that branch.

#### Scenario: Spike branch is never merged
- **WHEN** a spike produces working prototype code on `spike/shell-home`
- **THEN** the agent opens no pull request and does not merge the branch into `main` or an integration branch

#### Scenario: Cleanup after findings are recorded
- **WHEN** the findings of a spike and its settled decisions are recorded, and screenshots live on `evidence/spike-shell-home`
- **THEN** the agent deletes `spike/shell-home` locally and on `origin`, removes any worktree and stops and clears any temporary test instance, and keeps `evidence/spike-shell-home`

### Requirement: Skipped and retained rules of a spike
The guide SHALL state that a spike skips tests, code review, adversarial review, OpenSpec changes, delivery checkpoints, pull requests, release files and the `Strict` gate. The guide SHALL require spike commits to pass the pre-commit hook without `--no-verify` and keep secret-handling rules intact. The testing skill SHALL state the same exception for an unmerged spike branch.

#### Scenario: Commit on a spike branch
- **WHEN** an agent commits prototype code on `spike/shell-home`
- **THEN** the commit passes the pre-commit hook without `--no-verify`, and the spike needs no tests, no code review and no OpenSpec change

#### Scenario: Skill and guide agree on the spike flow
- **WHEN** a reader compares the skipped checks of the spike flow in the guide with section 6 of `.agents/skills/test-director/references/non-negotiables.md`
- **THEN** the two texts give the same exception for a spike branch that is never merged, and the skill keeps formatting, clean compilation and secret-handling invariants

### Requirement: Written finding of a spike
WHEN a spike ends, the guide SHALL require a written finding in the tracking issue, with settled decisions recorded in the product knowledge bundle or tracking issue to feed the next change's design. The guide SHALL require the finding to state the branch, commit, wall time used, measured answers, what was built or hard-coded, design inputs and rules followed.

#### Scenario: Complete spike finding
- **WHEN** a spike finishes inside its time limit
- **THEN** the tracking issue records the branch, commit and wall time used, measured answers to each question, what was hard-coded, the design inputs and open decisions for the next change, and confirmation that the spike rules were followed

#### Scenario: Findings feed the next change
- **WHEN** the owner settles decisions from a spike finding
- **THEN** those decisions are recorded in the product knowledge bundle or the tracking issue and inform the proposal and design of the following change

### Requirement: One rule for the documentation of a change
The user-documentation item of section 7 of the code review checklist (`.agents/skills/code-review/SKILL.md`), with the `user-docs` skill (`.agents/skills/user-docs/SKILL.md`), SHALL be the one rule for the documentation of a change that a user or an integrator sees. The checklist item SHALL count a guide (`docs/guides/`), a tutorial (`docs/tutorials/`) or a package guide (the `README.md` or `README.mbt.md` of a module or a package) as a user-documentation update.

#### Scenario: New option of a command
- **WHEN** a pull request adds an option to `mission-control kb validate`, and changes no guide, no tutorial and no package guide, and has no explicit note
- **THEN** the code review reports a finding with the user-documentation item of the checklist and the page to update

#### Scenario: Change that nobody sees
- **WHEN** a pull request changes only private code of a package, a test or a task script
- **THEN** the checklist item does not apply

### Requirement: Change that an integrator sees
WHEN a change alters the public API of a package, the extension contract or a guest kit of `kits/`, the user-documentation item of the code review checklist SHALL apply to it as to a change of visible UI or of a CLI command.

#### Scenario: Change only to the extension contract
- **WHEN** a pull request changes only the extension contract, and changes no guide, no tutorial and no package guide, and has no explicit note
- **THEN** the code review reports a finding with the user-documentation item of the checklist

### Requirement: Documentation of a change in the campaign flow
WHEN a change uses the campaign flow, the user-documentation item of the code review checklist SHALL let its update land in the integration pull request of its wave and not in the release pull request, and SHALL tell a reviewer of a working branch to report a missing update as a finding that closes before that integration pull request opens, with an update on the working branch or on the integration branch.

#### Scenario: Review of a working branch in the campaign flow
- **WHEN** a reviewer reads the diff of a working branch whose change alters the output of `kb rules test`, and the diff has no update of a guide or a tutorial
- **THEN** the reviewer reports a finding that closes before the integration pull request of the wave opens, and the update does not wait for the release pull request

### Requirement: Page that already describes a change
The explicit note of the user-documentation item of the code review checklist SHALL be able to name the page and the section that already describe the new behavior, in place of an update. The checklist item SHALL keep the finding open for a note that says a page describes the behavior and names no page and no section.

#### Scenario: Fix that agrees with the guide
- **WHEN** a pull request fixes a command so that it does what a guide already describes, and its explicit note names that page and its section
- **THEN** no page needs a change, and the code review reports no finding for this item

#### Scenario: Claim without a page
- **WHEN** the author states that a page already describes the new behavior, and the note names no page and no section
- **THEN** the code review reports a finding for this item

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

### Requirement: Continuous improvement across delivery

The factory SHALL support capture, joint refinement, owner decisions, authorized handoff and individual return checks before, during and after delivery.

#### Scenario: Two items travel together

- **WHEN** two items travel together
- **THEN** a failed outcome returns with evidence to its own review and leaves the other decision intact.

### Requirement: Milestones follow user journeys
WHEN a team plans a milestone, the guide SHALL instruct the team to name the owner, link the user journey and define observable conditions for the result.

#### Scenario: One journey crosses repositories
- **WHEN** two repositories contribute to one outcome
- **THEN** the guide links their work to the same milestone and identifies the evidence and tested revision for each condition

#### Scenario: A successful build leaves a broken download
- **WHEN** all changes land but the user cannot run the download
- **THEN** the guide keeps the milestone open, records the missing or failed evidence and calls for a repeat check before the owner records acceptance

#### Scenario: Small independent fix
- **WHEN** a single fix has no milestone
- **THEN** the guide allows the issue or change to state the outcome and check without a new milestone or mandatory document set

### Requirement: Split job in the factory metrics
WHEN a part of a split CI job fails or gets no machine, the metrics script SHALL count it under the canonical label of the whole job, such as `Test (native)`.

#### Scenario: Window with both forms of a job
- **WHEN** the window has a failure of `Test (native)` from before the split and a failure of the part `suites` from after the split
- **THEN** `failed_jobs` has one entry `Test (native)` with 2 total failures, and no entry `other`

#### Scenario: Different part passed later
- **WHEN** the part `suites` fails in attempt 1, and in attempt 2 the part `modules` passes and the part `suites` fails again
- **THEN** the failure of attempt 1 does not count as recovered

#### Scenario: Failed part that did not run again
- **WHEN** both parts fail in attempt 1, and in attempt 2 only the part `modules` runs again and passes
- **THEN** the failures of attempt 1 do not count as recovered
