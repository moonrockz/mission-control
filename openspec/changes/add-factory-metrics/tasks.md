# Tasks

## 1. Adversarial review

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 1.1 Run an independent adversarial review of `openspec/changes/add-factory-metrics/` (`proposal.md`, `design.md`, the spec delta, and `tasks.md`) in a new agent context using a different model per `.agents/skills/adversarial-review/SKILL.md`, with the claims of MET-2 and MET-3 about the fields and the limits of the GitHub API checked against real runs, and verify the verdict holds or resolve all findings before any code task starts.

## 2. Pure core of the metrics script

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 2.1 Create `scripts/factory-metrics.mbtx` with the frontmatter import block (each import with its version), the doc comment with the usage, the shared `ExitCode` block, and the typed arguments (`--days <n>` as a full number from 1 to 90 with the default 14, `--json`, and a usage error for each other argument), and create `scripts/features/factory_metrics.feature` with the scenarios `Unknown argument` and `Number of days out of range` (MET-1, MET-3, MET-6); verify `mise run test:scripts` lists `scripts/factory-metrics.mbtx` and passes, including the test `every script keeps the same copy of the exit codes`.
- [ ] 2.2 Add the typed instant for the UTC form `YYYY-MM-DDTHH:MM:SSZ`, the typed pages of runs, jobs and pull requests, the three typed cases of a runner number (no value, 0, larger than 0), the closed `enum` for the system of a runner from the first label of a job (no label gives `other`), and the parsers of the JSON texts with a typed error that names a missing or wrong field (MET-2, MET-6), with scenarios that give the JSON as text in the feature file; verify `mise run test:scripts` passes.
- [ ] 2.3 Add the pure function that makes a complete list from the pages of a read, or a typed error (MET-3): the number of the first page, the different identifiers, the limit of 1000 runs, and the end of the closed pull requests. Add the fixtures of MET-6 for it: a first page with the number 1400, a first page with the number 2500, a second page with the number 0 and no rows, one run on two pages, two pages with 158 different runs, ten pages with 1000 different runs, a second page of open pull requests with the one draft, a second page of jobs with the one macOS job, and closed pull requests on two pages; verify `mise run test:scripts` passes.
- [ ] 2.4 Add the class of a job as a closed `enum`, with the rules of MET-2 in their order, and the measurements `job_wait`, `jobs_without_machine` and `jobs`. Add the fixtures of MET-6: attempt 2 of run `47402576247` (the lint job of an earlier attempt, and the macOS job with a wait of 305 seconds), the wait of 663 seconds, the macOS job without a machine of 346 seconds, job `146891157427` (not measured, no value below 0), a skipped job, and a run in progress with a started job and a job that waits. Add a test that the classes add up to `jobs.total`; verify `mise run test:scripts` passes.
- [ ] 2.5 Add the measurements of a run: `runs` with `total`, `cancelled`, `active`, `rerun` and `scope_unknown`, `run_wait`, and `run_time` for the full and the light runs, with the kind of a run of MET-2. Add the fixtures: the full run (25 seconds and 1270 seconds), the light run (56 seconds), run `47780469834` (unknown scope, and no value of 62 seconds in the light runs), a failed run with no skipped job (full), a passed run with 1 of 25 jobs skipped (full), a cancelled run, a run with two attempts, and a run in progress with a started job. Add a test that the full runs, the light runs and `runs.scope_unknown` add up to the completed runs with one attempt that were not cancelled; verify `mise run test:scripts` passes.
- [ ] 2.6 Add the pull request of a run (MET-2), `runs_per_pull_request`, `runs_without_pull_request` and `open_pull_requests`. Add the fixtures: three runs of one pull request, two pull requests from one branch with one run each (the values 1 and 1), a run for `main`, a run of a pull request event with no pull request, and a run whose branch has two open pull requests. Add a test that the runs of all pull requests and `runs_without_pull_request` add up to the runs of the event `pull_request`; verify `mise run test:scripts` passes.
- [ ] 2.7 Add the summary values of MET-4 by the nearest-rank method, with the scenarios `Five waits`, `Four values` and `Group without a value`; verify `mise run test:scripts` passes.
- [ ] 2.8 Add the report value with the one list of measurement names, the text report and the JSON document with `"format": 1`, the repository and the window (MET-5), with scenarios that the two forms have the same names and that a report has no name of a branch, no author, and no number or title of a pull request; verify `mise run test:scripts` passes.

## 3. Reads from GitHub and the mise task

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 3.1 Add the shell part: the reads of MET-1 through `gh` (the name of the repository, the pages of the runs with both ends of the `created` filter, the pages of the jobs of each run with the number of its attempt in the request, and the pages of the open and the closed pull requests with a cursor), at most 8 reads of jobs at the same time, the failure with the exit code 1 and no report for a read that fails or a list that is not complete, and the message that tells a person to log in with `gh` (MET-3), with scenarios for the pure decisions `No network`, `No login` and `One failed read of many`; verify `mise run test:scripts` passes, and that `moonx scripts/factory-metrics.mbtx --days 1` prints a report while `git status --porcelain` shows the same files before and after.
- [ ] 3.2 Declare the task `factory:metrics` in `.config/mise/config.toml` with a description (`run = "moonx scripts/factory-metrics.mbtx"`); verify `mise run factory:metrics -- --days 1 --json` prints one JSON document with `"format": 1` on standard output and nothing else there, and that `mise run factory:metrics -- --days 0` ends with the exit code 2.
- [ ] 3.3 Run `mise run factory:metrics` on your system for the default window, because the change adds a script that starts a tool (section 6 of `CODING_STANDARDS.md`), and measure the time of the run; verify the run ends with the exit code 0, and record in the issue of the campaign which systems you used and the time of the run. The description of the pull request copies this record.

## 4. Guide, agreement test and baseline

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 4.1 Update the `Metrics` section of `SOFTWARE_FACTORY.md`: remove the sentence that says the script is not in the repository, name the task `mise run factory:metrics` with its two arguments, name each measurement of the last table of MET-2 in backticks with one line of meaning, and keep the rule of FLOW-2 for an agent without a user while the guide has no thresholds, with the record of the report in the issue of the campaign; verify the test of task 4.2 passes.
- [ ] 4.2 Add the test of DOC-1 to `scripts/factory-metrics.mbtx`: the pure function that finds the table `Read on demand` of `AGENTS.md` and the `Metrics` section of the guide, the check of the link, of the text `factory:metrics` and of each name of the one list, and the two tests with text that the test makes (a table without the row while a different section has the link, and a guide with a name only in a different section); verify `mise run test:scripts` passes, and that it fails and names the missing text when you remove one measurement name from the `Metrics` section of the guide in a local trial that you do not commit.
- [ ] 4.3 Run `mise run factory:metrics` for the default window, and record the report and the date of the run in the issue of the campaign as the first baseline, with no threshold; verify in the issue that it has the report and the date. The description of the integration pull request of the wave of this change copies the report from the issue when the pull request opens.
- [ ] 4.4 Compare each requirement about the guide in the spec delta with `SOFTWARE_FACTORY.md`, and the requirement `Checks in the campaign flow` also with section 6 of `.agents/skills/test-director/references/non-negotiables.md`; verify that each scenario is true for the text, and correct the text in its source of truth when one is not.

## 5. Final checks

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 5.1 Run the code review against `CODING_STANDARDS.md` and `.agents/skills/code-review/SKILL.md`; verify each finding is resolved or has an answer.
- [ ] 5.2 Pass the pre-push and pre-PR gate of `.agents/skills/test-director/references/strict-mode.md`, with `mise run test:scripts` and `mise run check`. In the campaign flow of `SOFTWARE_FACTORY.md`, this gate runs on the integration branch of the wave of this change before its pull request opens; verify each command of the gate ends with the exit code 0.

## Workflow follow-up

- Create beads (`bd`) tracker items for the approved groups and add each issue ID to its group heading above.
- Archive the change with `openspec-archive-change` once implementation and all verification gates pass.
- Propose the thresholds for `SOFTWARE_FACTORY.md` in a later change, from the reports that the issues of the first campaigns record.
