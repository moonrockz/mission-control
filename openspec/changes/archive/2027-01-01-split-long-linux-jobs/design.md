# Design

## Context

See [proposal.md](proposal.md) for the motivation. These facts shape the approach.

**Time of the two jobs** (run 53216670741 on `main`, and run 53213480435 for the steps of the browser job, both with a stored result for the release command):

| `Test (native)` | Time | `test-browser` | Time |
| --- | --- | --- | --- |
| Setup | 0.4 min | Setup | 0.4 min |
| Build of 467 test programs | 14.3 min | Build of the command and the modules | 1.0 min |
| Run of 5046 tests | 8.3 min | Install of the browsers and their libraries | 0.4 min |
| | | 417 UI checks with 3 workers | 12.3 min |
| | | Build of the launch programs | 1.9 min |
| | | Two launch checks for each browser | 2.6 min |

**Native tests.** Measured on a local machine with two jobs, and with each tool timed (`moonbase-4f2`):

| Packages | Number | Tests | Link time (CPU) | Sum of the test times |
| --- | --- | --- | --- | --- |
| Under `tests/` | 78 | 933 | 390 s | 236 s |
| All others | 99 | 4113 | 171 s | 281 s |

`moonc` links each test program itself and takes more than 90% of the build. The acceptance suites under `tests/` link the full server, so they are slow to build. The unit tests of `pkgs/server`, `pkgs/numerics` and `apps/cli/shell` are slow to run: 95 s, 66 s and 35 s. `pkgs/server` is the longest single package, so no split by package can make a part shorter than that package.

**Browser checks.** The 417 UI checks are 139 checks in each browser. The sum of the check times is 540 s in Chromium, 809 s in WebKit and 839 s in Firefox.

**Who reads the job names.** `ci-ok` uses job IDs. These scripts compare the names of the jobs that the GitHub API gives: `scripts/ci-scope.mbtx`, `scripts/release.mbtx`, `scripts/fast-track.mbtx` and `scripts/factory-metrics.mbtx`. `scripts/ci-local.mbtx` compares the steps of the workflow with its table.

## Goals / Non-Goals

**Goals:**

- The longest Linux job takes about 15 minutes when the C of the release command did not change.
- A package or a browser cannot be in no part.
- A reader of CI results never accepts a job with a missing or failed part.

**Non-Goals:**

- Equal times for the parts.
- Fewer runner minutes.

## Decisions

### SPLIT-1. More machines, not more work on one machine

The job `test` has the limit `-j 2`, which also limits the build. A runner has 4 processors, so `-j 4` for the build was the first idea. A full local build took 380 s with `-j 2` and 334 s with `-j 4`. The machine was busier during the second build, so the true gain is not known. The peak memory went from 8.2 GB to at most 12.0 GB. One program used 4.9 GB, and a runner has 16 GB. The gain is not proven and the margin is small.

A second machine gives each part its own memory and processors. It needs no new limit.

The compiler store of `reuse-compiled-c-in-ci` does not help this job: `clang` compiles 101 small C files here, about 3% of the build.

### PART-1. The native tests have the parts `suites` and `modules`

A package belongs to `suites` when its path starts with `tests/`, and to `modules` in each other case. One function in `scripts/test.mbtx` gives the part of a path. It has an answer for each path, so each package that the script finds is in exactly one part. Nobody must keep a list.

The rule also matches the costs: `suites` has most of the link time, and `modules` has most of the slow tests. The estimates for CI are about 15 minutes for `suites` and about 11 minutes for `modules`.

Alternatives:

- *Every second package of the sorted list.* It is also complete, but a new package moves others to a different part. The build times were less equal (351 s and 210 s), and the name of a part says nothing about a failure.
- *A list of weights.* It can give equal times, but somebody must measure and change it.
- *Three parts.* `suites` would be about as long as the Linux smoke tests, which have 14.4 minutes. A third part does not make the run shorter now.

### PART-2. The browser checks have one part for each browser

Estimates with a stored release command: Chromium 8 minutes, WebKit 9.5 minutes, Firefox 10 minutes.

Two parts would use one machine less, but one of them would need about 13 minutes, and its name would have two browsers. With one browser for each part, the failed job names the browser. The fast-track workflow already has the three checks `Chromium`, `WebKit` and `Firefox`, and now takes all of them from one job.

The option `--shard` of Playwright divides the checks without a relation to the browser, and the launch checks are not a part of Playwright. It is not used.

Each part installs all three browsers, as now. The cache key `playwright-3-engines-…` has one cache for all jobs and workflows. If each part installed only its browser, the first part to finish would save a cache with one browser under that key. Separate keys would add about 480 MB for a repository that is already over the limit of 10 GB. The install takes 23 s. In the script, the list of the browsers to install is thus separate from the list of the browsers to test.

### JOB-1. A matrix keeps the job IDs

`test` and `test-browser` get a matrix, and no new job ID. GitHub gives `needs.test.result` the value `success` only when each machine of the matrix succeeded. `ci-ok`, its list `needs`, the conditions and the texts that name `test-browser` stay correct.

`fail-fast` is `false`. With the default, the first failure cancels the other parts, and the result of the other browsers is lost.

### NAME-1. A part has the name `<job> / <part>`

The names are `Test (native) / suites`, `Test (native) / modules`, and `Test browser (chromium, webkit, firefox) / chromium` with the same form for `webkit` and `firefox`.

GitHub already uses ` / ` for the job of a called workflow, such as `Smoke tests (Linux) / Smoke tests (ubuntu-latest)`. Most readers thus already have a rule for the part before ` / `. Old runs in the window of the factory metrics keep their meaning.

When a matrix job is skipped, GitHub lists it one time and does not fill in the values. This repository has an example: `Build desktop app (${{ matrix.platform }})`. The text before ` / ` is still the name of the job, and no reader accepts that text as a part.

### READ-1. A reader needs each part

A list of jobs with a missing part must not count as a pass. Each reader thus has the names of the parts and not only the name of the job:

| Reader | Change |
| --- | --- |
| `ci-scope.mbtx` | `linux_pass_jobs` has the five full names. Now `is_linux_pass` compares only the text before ` / `, so a full name would never match. It must compare the full name of a split job, and the text before ` / ` only for a called workflow (`Site`, `Smoke tests (Linux)`). The test that compares this list with the workflow fills in the matrix. |
| `release.mbtx` | `classify_ci_run_jobs` needs the two native parts and the three browser parts. |
| `fast-track.mbtx` | The parts of one run are joined before the result is recorded: failed if one failed, passed only if each passed, else not available. Each browser comes from its own part. |
| `factory-metrics.mbtx` | The text before ` / ` gives the canonical label, also for the two split jobs. A failure counts as recovered only when a later attempt has a success and no failure or missing machine for that label. Now one passed part would be sufficient. |

The change in `fast-track.mbtx` is necessary for correctness. `CiChecks::record` keeps a pass when a different run failed. Without a join, a passed part and then a failed part of the same run would give `Test (native)` as passed.

A script file cannot import another one, so each reader has a copy of the names. `scripts/test-scripts.mbtx` compares the copies with each other, `scripts/ci-scope.mbtx` compares its copy with the matrix in `ci.yml`, and `scripts/test.mbtx` and `scripts/browser.mbtx` compare the matrix with their parts. A difference at any place thus fails a test. A comparison of only the copies is not sufficient: a new part in the source and in the workflow would then be unknown to the release plan, which would accept a run where that part failed.

### TEST-1. The workflow and the scripts must have the same parts

The scripts are the source of the parts: an enum in `scripts/test.mbtx` and the list of engines in `scripts/browser.mbtx`. Tests read `ci.yml` and compare:

- the values of the matrix with the parts of the script, in both directions;
- the command of the step with the value of the matrix (`--part ${{ matrix.part }}`, `--engine ${{ matrix.engine }}`), so that a machine cannot run everything or a fixed part;
- `fail-fast: false`, and the limit of two test jobs;
- the browser job of `release.yml`, which must not have `--engine`. The present test needs the same command in `ci.yml` and `release.yml`, so it changes.

The first CI run gives one more proof: the sum of the tests of both parts must be the number of a run before the split with the same tests.

### OPT-1. The options are additions

`mise run test -- native` and `mise run test:browser` without an option stay complete. The release, the fast-track build, `mise run check` and a person use them and do not change.

`--part` applies to each target that the caller gives. `--engine` can be used with `--install` and with the local container, and not with `--defer-webkit`, which already selects the browsers.

### LOCAL-1. The local proxy runs each part

The coverage test of `scripts/ci-local.mbtx` compares the command of each step with its table. It fills in the values of the matrix and needs one step in the table for each value. The level `full` then runs the parts one after the other. The builds of the second and third part have nothing to do, because they use the same `_build`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A test is in no part | PART-1 gives each path a part, and TEST-1 compares the workflow with the scripts. |
| A reader accepts a run with a missing part | READ-1, with a test for a missing, a failed, a cancelled and a skipped part in each reader. |
| A test passes only because a different test of the other part ran first | Each package has its own program, and the parts do not share a folder. The first run shows such a case. |
| Two runs at the same time need 24 machines and the organization has 20 | The jobs then wait for a machine. The last two runs had waits of 1 to 20 s. Task 3.6 records the waits. |
| When the C of the release command changed, three browser machines compile it, and not one | Each browser part then needs about 18 to 27 minutes, which is still less than the 36 minutes of one job. The compile costs runner minutes, which are free for this repository. |
| A `dev` build of an older branch has CI runs with the old job names, and the script of `main` reads them | The script does not accept the old names, so the workflow runs these checks again. This is safe and costs machine time. |
| The parts grow apart with time | The run summary shows each time. A later change can move the limit between the parts in one function. |
| A pull request that was tested before this change merges after it | Its tree is then different from `main`, so it gives no proof, as for each concurrent merge. |

## Migration Plan

The pull request of this change is the first run with the parts. After the merge, `main` uses the same workflow.

To go back, remove the matrix from the two jobs and set the lists of the readers to the old names. The options of the two commands can stay.
