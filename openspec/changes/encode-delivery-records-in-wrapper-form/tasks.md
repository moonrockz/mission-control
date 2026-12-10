# Tasks

Tracking: GitHub issue #106, landing wave C of the extensions campaign, on the integration branch `campaign/extensions-wave-c`. The campaign has no Beads issue.

In this file, "the four targets" means `--target wasm`, `--target wasm-gc`, `--target js` and `--target native`. The test packages are `moonrockz/mission-control-cli/output`, `moonrockz/mission-control-tests/cli-laws` (js and native only) and `moonrockz/mission-control-tests/cli-acceptance`.

## 1. Adversarial review

- [ ] 1.1 Get an adversarial review of this change from an agent with a new context, correct each finding, and record it in issue #106; verify `mise run validate:openspec` passes.

## 2. Encoder of the two records (REC-1, REC-2, REC-3)

- [ ] 2.1 Write the failing tests first in `apps/cli/output/output_test.mbt`: change the expected lines of the test "the lines of the run list command" to `"kind":"Campaign"`, `"health":"OffPlan"`, `"pull_request":{"Open":{"number":121,...,"head_branch":"campaign/extensions-wave-a"}}`, `"kind":"Change"`, `"health":"Stuck"`, `"pull_request":{"Unknown":"gh is not installed"}` and `"pull_request":"NotOpen"`, and add a test with the exact lines of a parked branch with `"reason":{"Merged":96}` and of a parked change with `"reason":"Idle"` and no field `merged_pull_request`; verify that `moon test -p moonrockz/mission-control-cli/output --target js` fails, and that each failure shows an old form.
- [ ] 2.2 Add the private enum `RunPullRequest` (`Unknown(String)`, `NotOpen`, `Open(@app.PullRequest)`) with its `ToJson`, a total function from a `DeliveryRunRecord`, and change `Record::payload` to use the `ToJson` of `RunKind`, `RunHealth`, `ParkedReason` and `PullRequest`; remove `run_kind_name`, `run_health_name` and `run_pull_request_json`; verify the tests of task 2.1 pass on the four targets, and that `moon check --deny-warn` passes.

## 3. Reader of the two records (REC-1, REC-3, requirement "Reader of the delivery records")

- [ ] 3.1 Write the failing tests first in `apps/cli/output/output_test.mbt`: change the cases of "a delivery.run line with a value that breaks a rule is refused" to the new forms, and add one case for each scenario of "Reader of the delivery records": `"kind":"campaign"` (field `kind`), `"health":"off_plan"` (field `health`), `{"state":"none"}` and `{"state":"open",...}` (field `pull_request`), `Open` with `head_branch` `feat/b` on the branch `feat/a` (field `pull_request`), `Open` with no `branch` (field `pull_request`), `{"Unknown":"x","Open":{}}` (field `pull_request`); change the parked run test to `"reason":{"Merged":5}` with no branch (field `reason`), and add `"reason":"merged","merged_pull_request":96` and `"reason":"idle"` (field `reason`); verify that the new cases fail with `moon test -p moonrockz/mission-control-cli/output --target js`.
- [ ] 3.2 Change `Fields::delivery_run` and `Fields::delivery_parked_run` in `apps/cli/output/decode.mbt` to read `kind`, `health` and `reason` with the `FromJson` of the contracts and `pull_request` as `RunPullRequest`, with each error as `InvalidField` of the field; check the head branch and the branch of an `Open` case before the constructor `Run`; remove `Fields::run_kind`, `Fields::run_health` and the old `Fields::run_pull_request`; verify the tests of tasks 2.1 and 3.1 pass on the four targets, and the law "a written line reads back as the same line" passes with `moon test -p moonrockz/mission-control-tests/cli-laws` on js and native.

## 4. Schemas (REC-4)

- [ ] 4.1 Write the failing test first in `tests/cli-laws/schema_wbtest.mbt`: a test "the delivery schemas enforce wrapper unions" that expects problems for an old-form `delivery.run` payload (`"kind":"campaign"`, `"health":"off_plan"`, `"pull_request":{"state":"none"}`) and an old-form `delivery.parked_run` payload (`"reason":"merged","merged_pull_request":96`), the problem `branch is missing` for `"reason":{"Merged":5}` with no branch, and no problem for an idle change on the base with no branch; verify that it fails with `moon test -p moonrockz/mission-control-tests/cli-laws --target js`.
- [ ] 4.2 Change `condition_holds` to check the sub-schema of each property of `if` with `schema_problems`, and change `apps/cli/schemas/delivery.run/0.1.json` and `apps/cli/schemas/delivery.parked_run/0.1.json` as REC-4 states, with `"x-since": "0.1.0"` on each property; verify on js and native that the test of task 4.1, the law "every written record matches the schema of its type", the test "every field of every schema has x-since" and the test "the schema check enforces wrapper unions and refuses legacy discriminator forms" pass, and that no file `0.2.json` exists in the two schema folders.

## 5. Acceptance scenarios

- [ ] 5.1 In `tests/cli-acceptance/features/run-list.feature`, change the expected text of the scenarios "JSONL record" and "JSONL parked record" to `"kind":"Campaign","health":"OffPlan"`, `"pull_request":{"Open":{"number":121`, `"reason":{"Merged":96}` and `"reason":"Idle"`, and add the scenarios "JSONL record with no open pull request" (`"pull_request":"NotOpen"`) and "JSONL record with unknown pull requests" (`"pull_request":{"Unknown":"gh is not installed"}`); verify that the changed scenarios fail before task 2.2 and pass after it, with `moon test -p moonrockz/mission-control-tests/cli-acceptance --target js`.
- [ ] 5.2 In `tests/cli-acceptance/features/jsonl-output.feature`, add the scenario "Old delivery line on standard input": `mission-control kb validate --stdin` with an old-form `delivery.run` line exits with 2, and standard error mentions `line 1` and `kind`; verify that it passes on js and native, and that it fails when the reader accepts `"kind":"campaign"`.

## 6. Documents

- [ ] 6.1 In the `run list` section of `docs/guides/web-ui.md`, add one example line of `delivery.run` and of `delivery.parked_run` in the new forms, and state that the records encode the kind, the health, the pull request and the reason as in `CODING_STANDARDS.md`; verify that each example line is the same text as an expected line of the tests of task 2.1, and that `mise run lint` passes.

## 7. Integration

- [ ] 7.1 Run `git fetch --tags` and `git tag --contains a01047ab`; verify that the output is empty, and record the result in issue #106. If a tag contains the commit, stop and ask the owner, because a release then has the old forms.
- [ ] 7.2 Get a code review of the change from the agent `code-reviewer` with a new context, correct each finding, and record the findings and the corrections in issue #106; verify that the record is in the issue.
- [ ] 7.3 Run `mise run format`, `mise run lint`, `mise run validate` and `mise run test`; verify that each exits with 0, and that `git status` shows no change from `mise run format`.

## Workflow follow-up

- Tick each task in this file after the checks of its code pass in CI, as `AGENTS.md` says.
- The change merges into `main` with the integration pull request of wave C. The release pull request of the campaign archives it, if wave C does not.
