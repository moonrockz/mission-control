# Tasks

Beads issue: `moonbase-2xl`.

## 1. Set up and report the compiler store

- [x] 1.1 Add `scripts/compiler-store.mbtx` with the commands `name` and `prepare`, and the mise task `ci:compiler-store` without `tools`. Verify the names for two runs of one week, for the last and the first day of two weeks, and for a week at the change of the year. Verify the values in `GITHUB_ENV`.
- [x] 1.2 Verify the failure cases of `prepare`: a failed install, a missing compiler, and a store folder without write access. In each case `MOON_CC` must stay as it was, and the script must write a warning. Verify that `mise install --include-task-tools --dry-run` does not name `ccache`.
- [x] 1.3 Verify the key with the real `ccache` and a small C file: an equal input is reused; a changed source, header, option and version text each compile again. The case of the version text uses a compiler script whose file does not change.
- [x] 1.4 Add `report`, which reads the log of the results. Verify the summary and the output `new-results` for all results reused, one new result, a compiled release command, and a log that the script cannot read.

## 2. Use the store in the Linux jobs

- [x] 2.1 Add `.github/actions/compiler-store` and use it in `build`, `test-browser` and, through an input that is off by default, in the Linux smoke job. Add the steps for `report` and the save. Verify with scenarios on the workflow files: the three jobs restore the store after the setup action and before the build; only `build` saves it; `report` and the save have the condition `!cancelled()`; each step of the store has `continue-on-error`; the macOS and Windows callers do not set the input.
- [x] 2.2 Add the steps to the coverage table of `scripts/ci-local.mbtx`. Verify with `mise run test:scripts` and `mise run validate:factory`.
- [x] 2.3 Add the test that follows each local `uses:` from the release workflows. Verify that it fails for a fixture with the store in `binaries.yml`, one with the store in `fast-track-build`, one with the input on by default, and one in which a release caller sets the input.
- [ ] 2.4 Run the pull request without a store. Verify that the three jobs compile the command, that `build` saves one store, that its size is less than 500 MB, and that the steps of the store and the extra time of the compile are less than 1 minute in each job. Compare the compile with the last 5 full runs, because one run is not a reliable limit. Record the times in the issue.
- [ ] 2.5 Run the same C again. Verify that no job compiles the command, that each job runs the same number of tests as in task 2.4, and that `test-browser` ends in 25 minutes or less. Record the times in the issue.

## 3. Explain the store

- [x] 3.1 Describe the store, its inputs, its maximum age and the limit for release builds in `SOFTWARE_FACTORY.md`, and add one line to the CI checks in `AGENTS.md`. Verify with `mise run validate`.
- [x] 3.2 Record the effect of the mode `reuse` on the store of `main` in `moonbase-7dr`. Verify with `bd show moonbase-7dr`.

## Workflow follow-up

- After the merge, check that the run on `main` saved a store, and that the next pull request reused it.
- Check the first Linux run of the next calendar week: it must compile the command again.
- Archive the change after these two checks.
