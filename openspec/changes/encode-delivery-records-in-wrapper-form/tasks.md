# Tasks

Tracking: GitHub issue #106, landing wave C of the extensions campaign, on the integration branch `campaign/extensions-wave-c`. The campaign has no Beads issue.

In this file, "the four targets" means `--target wasm`, `--target wasm-gc`, `--target js` and `--target native`. The test packages are `moonrockz/mission-control-cli/output`, `moonrockz/mission-control-tests/cli-laws` (js and native only) and `moonrockz/mission-control-tests/cli-acceptance`.

Order: the law "every written record matches the schema of its type" in `tests/cli-laws/schema_wbtest.mbt` fails after the encoder changes and before the schemas change. No task of group 2 runs the whole package `tests/cli-laws`. Task 3.2 runs it after the schemas change.

## 1. Adversarial review

- [ ] 1.1 Get an adversarial review of this change from an agent with a new context, correct each finding, and record it in issue #106; verify `mise run validate:openspec` passes.

## 2. Encoder and reader of the two records (REC-1, REC-2, REC-3, requirement "Reader of the delivery records")

- [ ] 2.1 Write the failing tests first in `apps/cli/output/output_test.mbt`:
  - Change the expected lines of the test "the lines of the run list command" to `"kind":"Campaign"`, `"health":"OffPlan"`, `"pull_request":{"Open":{"number":121,"title":"Extensions wave A","draft":true,"url":"https://github.com/acme/payments/pull/121"}}`, `"kind":"Change"`, `"health":"Stuck"`, `"pull_request":{"Unknown":"gh is not installed"}` and `"pull_request":"NotOpen"`. Each line has no field `head_branch`.
  - Add a test with the exact lines of a parked branch with `"reason":{"Merged":96}` and of a parked change with `"reason":"Idle"` and no field `merged_pull_request`.
  - Add a test of the precedence of REC-2: a `DeliveryRunRecord` with `Unknown("gh is not installed")` and a run with a pull request gives `"pull_request":{"Unknown":"gh is not installed"}`, and the line has no `Open`.
  - Change the cases of "a delivery.run line with a value that breaks a rule is refused" to lines with the new form in each field except the field of the case, and add one case for each scenario of "Reader of the delivery records": `"kind":"campaign"` (field `kind`), `"health":"off_plan"` (field `health`), `{"state":"none"}` and `{"state":"open",...}` (field `pull_request`), `Open` with no `branch` (field `pull_request`), and `{"Unknown":"x","Open":{}}` (field `pull_request`).
  - Change the parked run test to a line with the new form in each field, no branch and `"reason":{"Merged":5}` (field `reason`), and add `"reason":"merged","merged_pull_request":96` and `"reason":"idle"` with the new form in each other field (field `reason`).

  Verify that `moon test -p moonrockz/mission-control-cli/output --target js` fails, and that each failure shows an old form or an accepted old line.
- [ ] 2.2 Add the private enum `RunPullRequest` (`Unknown(String)`, `NotOpen`, `Open(@app.PullRequest)`) with a total function from a `DeliveryRunRecord` that gives `Unknown` precedence, and its JSON: the object of `Open` has `number`, `title`, `draft` and `url` only. Change `Record::payload` to use the `ToJson` of `RunKind`, `RunHealth` and `ParkedReason`, and remove `run_kind_name`, `run_health_name` and `run_pull_request_json`. Change `Fields::delivery_run` and `Fields::delivery_parked_run` in `apps/cli/output/decode.mbt` to read `kind`, `health` and `reason` with the `FromJson` of the contracts and `pull_request` as `RunPullRequest`, with each error as `InvalidField` of the field; for `Open`, take the head branch from `branch`, and refuse `Open` with no `branch` on the field `pull_request`; remove `Fields::run_kind`, `Fields::run_health` and the old `Fields::run_pull_request`. Verify that the tests of task 2.1 pass on the four targets with `moon test -p moonrockz/mission-control-cli/output`, and that `moon check --deny-warn` passes. Do not run the whole package `tests/cli-laws` in this task.

## 3. Schemas (REC-4)

- [ ] 3.1 Write the failing test first in `tests/cli-laws/schema_wbtest.mbt`: a test "the delivery schemas enforce wrapper unions" that expects problems for an old-form `delivery.run` payload (`"kind":"campaign"`, `"health":"off_plan"`, `"pull_request":{"state":"none"}`), for an `Open` object with `head_branch`, and for an old-form `delivery.parked_run` payload (`"reason":"merged","merged_pull_request":96`); the problem `branch is missing` for `"reason":{"Merged":5}` with no branch; and no problem for an idle change on the base with no branch. Verify with `moon test -p moonrockz/mission-control-tests/cli-laws --target js` that this test fails, and that the only other failure is the law "every written record matches the schema of its type".
- [ ] 3.2 Change `condition_holds` to check the sub-schema of each property of `if` with `schema_problems`, and change `apps/cli/schemas/delivery.run/0.1.json` and `apps/cli/schemas/delivery.parked_run/0.1.json` as REC-4 states, with `"x-since": "0.1.0"` on each property. Verify that the whole package `moon test -p moonrockz/mission-control-tests/cli-laws` passes on js and native, with the test of task 3.1, the law "every written record matches the schema of its type", the law "a written line reads back as the same line", the test "every field of every schema has x-since" and the test "the schema check enforces wrapper unions and refuses legacy discriminator forms". Verify that no file `0.2.json` exists in the two schema folders.

## 4. Acceptance scenarios

- [ ] 4.1 In `tests/cli-acceptance/features/run-list.feature`, change the expected text of the scenarios "JSONL record" and "JSONL parked record" to `"kind":"Campaign","health":"OffPlan"`, `"pull_request":{"Open":{"number":121`, `"reason":{"Merged":96}` and `"reason":"Idle"`, and add the scenarios "JSONL record with no open pull request" (`"pull_request":"NotOpen"`) and "JSONL record with unknown pull requests" (`"pull_request":{"Unknown":"gh is not installed"}`); verify that they pass with `moon test -p moonrockz/mission-control-tests/cli-acceptance` on js and native, and that standard output of each has no `head_branch` and no `"state"`.
- [ ] 4.2 In `tests/cli-acceptance/features/jsonl-output.feature`, add the scenario "Old delivery line on standard input": `mission-control kb validate --stdin` with a `delivery.run` line that has the new form in each field except `kind`, which is `"kind":"campaign"`, exits with 2, and standard error mentions `line 1` and `kind`; verify that it passes on js and native, and that it fails when the reader accepts `"kind":"campaign"`.

## 5. Documents

- [ ] 5.1 In the `run list` section of `docs/guides/web-ui.md`, add one example line of `delivery.run` and of `delivery.parked_run` in the new forms, and state that the records encode the kind, the health, the pull request and the reason as in `CODING_STANDARDS.md`; verify that each example line is the same text as an expected line of the tests of task 2.1, and that `mise run lint` passes.

## 6. Integration

- [ ] 6.1 Run `git fetch --tags` and `git tag --contains a01047ab`; verify that the output is empty, and record the result in issue #106. If a tag contains the commit, stop and ask the owner, because a release then has the old forms.
- [ ] 6.2 Get a code review of the change from the agent `code-reviewer` with a new context, correct each finding, and record the findings and the corrections in issue #106; verify that the record is in the issue.
- [ ] 6.3 Run `mise run format`, `mise run lint`, `mise run validate` and `mise run test`; verify that each exits with 0, and that `git status` shows no change from `mise run format`.

## Review findings

The record of the adversarial review of revision `db0e6a8f` is in issue #106. A finding that names a task stays unresolved until the check of that task passes.

- F1 (P2), the field `head_branch` in the object of `Open` repeats `branch` and can contradict it (`CODING_STANDARDS.md`, section "Boundary DTOs vs. core business models"): closed in REC-3, the requirement "Delivery run record type" and its scenario "Run with an open pull request". The object of `Open` has four fields, and the reader takes the head from `branch`. The reader rule and the scenario for a head of another branch are removed. Closure: tasks 2.1, 2.2, 3.1 and 4.1, where the tests and the schema refuse `head_branch`.
- F2 (P3), the requirement "Reader of the delivery records" did not cover the scenario of a merged change with no branch: closed by inspection. The trigger now also names an `Open` pull request or the reason `Merged` with no `branch`.
- F3 (P3), a refusal scenario could name a field that the reader does not read first: closed by inspection of each scenario of "Reader of the delivery records", which now gives a line with the new form in each other field, and of tasks 2.1 and 4.2.
- F4 (P3), the law "every written record matches the schema of its type" fails between the encoder task and the schema task: closed by the order of groups 2 and 3. No task of group 2 runs the whole package `tests/cli-laws`, and task 3.2 runs it.
- F5 (P3), no precedence when the state is `Unknown` and the run has a pull request: closed in REC-2, where `Unknown` has precedence. Closure: the precedence test of task 2.1.
