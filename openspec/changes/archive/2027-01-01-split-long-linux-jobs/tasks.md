# Tasks

Beads issue: `moonbase-5jv`.

## 1. Add the parts to the commands

- [x] 1.1 Add `--part suites|modules` to `scripts/test.mbtx`. Verify with tests that each package that the script finds is in exactly one part, that no option selects each package, that an unknown part ends with the exit code 2, and that a part with no package fails.
- [x] 1.2 Add `--engine chromium|webkit|firefox` to `scripts/browser.mbtx`. Verify with tests that one engine selects only its project in each suite and only its launch checks, that no option selects all three, that `--install` still installs all three browsers, that it works with the container, and that it is refused with `--defer-webkit` and for an unknown engine. Describe both options in `tests/README.md`.

## 2. Prepare the readers that accept both forms

- [x] 2.1 Map the parts to the canonical labels in `scripts/factory-metrics.mbtx`, and correct the rule for a recovered failure. Verify a window with the old and the new names, and the case in which only a different part passed later.

## 3. Split the jobs and change the other readers

The tasks 3.1 to 3.4 are one commit, because the tests compare the workflow with the readers.

- [x] 3.1 Add the matrix, the names and `fail-fast: false` to `test` and `test-browser` in `ci.yml`. Give the browser step a name without the three browsers, also in the tables of `scripts/ci-local.mbtx` and `scripts/features/compiler_store.feature`, and correct the comment about the time limit. Fill in the matrix in the coverage test of `scripts/ci-local.mbtx`. Change the test `CI and release invoke the full browser task without local deferral`, and add the other tests of TEST-1. Verify that they fail for a removed part, an added part, a command without the value of the matrix, a missing `fail-fast: false`, and an `--engine` in `release.yml`.
- [x] 3.2 Change `linux_pass_jobs` and its comparison with a job in `scripts/ci-scope.mbtx`. Verify that a run with all five parts is a complete Linux pass, and that a run with a missing, failed, cancelled or skipped part is not.
- [x] 3.3 Change `classify_ci_run_jobs` in `scripts/release.mbtx`. Verify the same five cases for the native tests and for the browsers, and update `docs/guides/release-process.md`.
- [x] 3.4 Join the parts of one run in `scripts/fast-track.mbtx`, and take each browser from its part. Verify a passed and a failed part in both orders, a cancelled part, and one failed browser. Compare the copies of the names in the three readers in `scripts/test-scripts.mbtx`, and compare them with the parts in `scripts/test.mbtx` and `scripts/browser.mbtx` through the matrix in `ci.yml`. Verify that a new part in only one of the source scripts fails.
- [x] 3.5 Describe the parts in `SOFTWARE_FACTORY.md`. Verify with `mise run test:scripts`, `mise run validate` and `mise run lint`.
- [x] 3.6 Run the pull request. Verify that the sum of the native tests of both parts, and the number of checks of each browser, are equal to a run before the split with the same tests. Verify that the longest Linux job takes 17 minutes or less with a stored release command. Record the time of each part, the waits for a machine and the time of the whole run in the issue.

## Workflow follow-up

- After the merge, check that the run on `main` found the proof of the pull request with the new names.
- Archive the change after this check.
