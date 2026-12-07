# Tasks

## 1. Adversarial review

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 1.1 Run an independent adversarial review of `openspec/changes/add-factory-metrics/` (`proposal.md`, `design.md`, the spec delta, and `tasks.md`) in a new agent context using a different model per `.agents/skills/adversarial-review/SKILL.md`, with the claims of MET-2 and MET-3 about the fields and the limits of the GitHub API checked against real runs, and verify the verdict holds or resolve all findings before any code task starts.

## 2. Pure core of the metrics script

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 2.1 Create `scripts/factory-metrics.mbtx` with the frontmatter import block (each import with its version), the doc comment with the usage, the shared `ExitCode` block, and the typed arguments (`--days <n>` as a full number from 1 to 90 with the default 14, `--json`, and a usage error for each other argument), and create `scripts/features/factory_metrics.feature` with the scenarios `Unknown argument` and `Number of days out of range` (MET-1, MET-3, MET-6); verify `mise run test:scripts` lists `scripts/factory-metrics.mbtx` and passes, including the test `every script keeps the same copy of the exit codes`.
- [ ] 2.2 Add the typed instant for the UTC form `YYYY-MM-DDTHH:MM:SSZ`, the typed runs, jobs and open pull requests, the closed `enum` for the system of a runner from the first label of a job, and the parsers of the three JSON texts with a typed error that names a missing or wrong field (MET-2, MET-6), with scenarios that give the JSON as text in the feature file; verify `mise run test:scripts` passes.
- [ ] 2.3 Add the measurements of MET-2 (`runs`, `run_wait`, `run_time` for full and light runs, `job_wait` and `jobs_without_machine` for each system, `runs_per_pull_request`, `open_pull_requests`) and the summary values of MET-4 by the nearest-rank method, with the scenarios of the specification and their numbers (663 seconds, 346 seconds, 25 seconds, 1270 seconds, 56 seconds for the light run, the skipped job, the cancelled run, the run for `main`, the five waits, the four values and the group without a value); verify `mise run test:scripts` passes.
- [ ] 2.4 Add the report value with the one list of measurement names, the text report and the JSON document with `"format": 1`, the repository and the window (MET-5), with scenarios that the two forms have the same names and that a report has no name of a branch and no author; verify `mise run test:scripts` passes.

## 3. Reads from GitHub and the mise task

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 3.1 Add the shell part: the four reads through `gh` (MET-1), the pages of the list of runs, the comparison of `total_count` with the number of runs that the script read, the failure with the exit code 1 and no report for a read that fails or a window that is too large, and the message that tells a person to log in with `gh` (MET-3), with scenarios for the pure decisions `No network`, `No login` and `Window that is too large`; verify `mise run test:scripts` passes, and that `moonx scripts/factory-metrics.mbtx --days 1` prints a report while `git status --porcelain` shows the same files before and after.
- [ ] 3.2 Declare the task `factory:metrics` in `.config/mise/config.toml` with a description (`run = "moonx scripts/factory-metrics.mbtx"`); verify `mise run factory:metrics -- --days 1 --json` prints one JSON document with `"format": 1` on standard output and nothing else there, and that `mise run factory:metrics -- --days 0` ends with the exit code 2.
- [ ] 3.3 Run `mise run factory:metrics` on your system, because the change adds a script that starts a tool (section 6 of `CODING_STANDARDS.md`); verify the run ends with the exit code 0, and record in the pull request which systems you used.

## 4. Guide, agreement test and baseline

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 4.1 Update the `Metrics` section of `SOFTWARE_FACTORY.md`: remove the sentence that says the script is not in the repository, name the task `mise run factory:metrics` with its two arguments, name each measurement of MET-2 in backticks with one line of meaning, and give the rule of FLOW-2 for an agent without a user while the guide has no thresholds; verify the test of task 4.2 passes.
- [ ] 4.2 Add the test of DOC-1 to `scripts/factory-metrics.mbtx`, which reads `../AGENTS.md` and `../SOFTWARE_FACTORY.md` and uses the one list of measurement names; verify `mise run test:scripts` passes, and that it fails and names the missing text when you remove one measurement name from the guide in a local trial that you do not commit.
- [ ] 4.3 Run `mise run factory:metrics` for the default window and record the report as the first baseline in the issue of the campaign and in the description of the integration pull request of its wave, with no threshold; verify that both have the report and the date of the run.

## 5. Final checks

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 5.1 Run the code review against `CODING_STANDARDS.md` and `.agents/skills/code-review/SKILL.md`; verify each finding is resolved or has an answer.
- [ ] 5.2 Pass the pre-push and pre-PR gate of `.agents/skills/test-director/references/strict-mode.md`, with `mise run test:scripts` and `mise run check`. In the campaign flow of `SOFTWARE_FACTORY.md`, this gate runs on the integration branch of the wave of this change before its pull request opens; verify each command of the gate ends with the exit code 0.

## Workflow follow-up

- Create beads (`bd`) tracker items for the approved groups and add each issue ID to its group heading above.
- Archive the change with `openspec-archive-change` once implementation and all verification gates pass.
- Propose the thresholds for `SOFTWARE_FACTORY.md` in a later change, from the reports that the issues of the first campaigns record.
