# Tasks

## 1. Scope script

- [x] 1.1 Write `scripts/ci-scope.mbtx`: parse the event and each path once into types, get the changed files and the SHA-256 of the code files, and write them to `GITHUB_OUTPUT`. Verify with scenarios in `scripts/features/ci_scope.feature` for each event, each kind of path, a rename, an unknown base and an unknown event.
- [x] 1.2 Verify with a temporary repository that the SHA-256 stays equal for a task tick, and changes for a changed code file, a file mode, a rename and a moved `main`.

## 2. Requirement checks

- [x] 2.1 Add the task `validate:openspec` and include it in `mise run validate`. Verify that it fails for a requirement without a scenario and for a sentence that is not in EARS form, and passes on the repository.
- [x] 2.2 Document in `AGENTS.md` that a test that reads `openspec/` must be in this task.

## 3. CI workflow

- [x] 3.1 Add `.github/actions/scope` and use it in the lint job. Add the condition to each other job. Verify with `actionlint`, and with a script test that each job of `ci.yml` except `lint` and `ci-ok` has the condition, and that each job except the macOS group and its record is in `needs` of `ci-ok`.
- [x] 3.2 Save the record in `ci-ok` only when every job that it needs passed in a full pull request run, and keep the rule of `ci-ok`. Verify the condition with the results of a full, a light, a failed, a skipped and a cancelled run as input.
- [x] 3.3 Add `paths-ignore` to `site.yml`. Verify with `actionlint`.
- [x] 3.4 Move `test-launch` and `check-desktop` to `.github/workflows/smoke-tests.yml`, and call it as `smoke-tests` for Linux and Windows and as `smoke-tests-macos` for macOS. Take only the first one into `needs` of `ci-ok`. Verify on the pull request that the three systems run the same steps as before, and that `ci-ok` does not wait for macOS.
- [x] 3.5 Save the macOS record in a job after `smoke-tests-macos`, and use the second scope for this group. Verify with a pull request that has no macOS record, as after a cancelled macOS group: a task tick runs the macOS group and no other test job.

## 4. Release dry run

- [x] 4.1 Use the action in the plan job of `release.yml` for pull requests only, and add the job `dry-run-ok`. Verify with the scenarios of `scripts/features/release.feature` that a push, a tag and a run by hand have the same plan as before.

- [x] 4.2 Call `smoke-tests.yml` for macOS and Windows in `release.yml`, for a release and for a dry run by hand, and add it to `needs` of `publish`. Verify with `actionlint` and with a dry run by hand.

## 5. Check on GitHub

- [x] 5.1 Document the light run in `AGENTS.md`, with the advice to push a task tick after the checks pass. Document that `ci-ok` does not include macOS, that a release does, and how an administrator merges without `ci-ok`.
- [x] 5.2 Verify on the pull request of this change that the first run is full, and that a push with only a task tick after the macOS group passed runs `lint` and `ci-ok` and no other CI job, and only `plan` of the Release workflow. Record both times in the pull request.

## Workflow follow-up

- After the merge, create the ruleset `Protect main` from SCO-10 with `gh api`, and read it back. This changes a setting of the repository, so it needs the approval of the owner. Done on 2026-12-04, after the approval and the merge of #59.
- Archive this change in its own pull request. That pull request is the check for a change of only requirements, and for the ruleset.
