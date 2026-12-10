# Tasks

Tracking: GitHub issue #106, landing wave B. The campaign has no Beads issue. This change starts after group 3 of `add-classifier-extensions`.

## 1. Adversarial review

- [x] 1.1 Get an adversarial review of this change from an agent with a new context and a different model, correct each finding, and record the reviewer, the revision, each finding and the evidence that closed it in issue #106; verify that the record is in the issue and that `mise run validate:openspec` passes.

## 2. Check and plan (`pkgs/okf/packs`)

- [x] 2.1 Add the alternative `Extension` to `Check` and the key `extension` to the check keys, with a typed `PackError` for a value that is not an extension name, and let the guard for a part selector accept it (KEY-1); add unit tests for each scenario of "Extension check of a pack rule" and for the new scenario of "Checks of a rule with a part selector"; verify `moon test pkgs/okf/packs --deny-warn` passes on the four targets.
- [x] 2.2 Give the extension names of the active rules to the record of the extensions that the plan uses, and admit at most 64 rules with an extension check in the order of the plan (LIM-1); add unit tests for the scenarios of "Use of an extension by a rule" and "Sixty-fifth rule"; verify the same command passes.
- [x] 2.3 Give the text of the check `{ extension: NAME }` in the merge results, with the fixed key order of the other checks; add a unit test; verify the same command passes.

## 3. Request, reply and findings (`pkgs/okf/packs`, `pkgs/okf`)

- [x] 3.1 Add the optional field `points` to `Issue` and to `Finding`, with an optional parameter of each constructor and no change to a caller that gives none, and carry the points from the issue to the finding (PTS-1); add the hint and the points as the last keys of `compare_findings` (SORT-1); add unit tests for the new scenarios of "Findings" and "Finding order"; verify `moon check --deny-warn` passes for each target of the workspace and `moon test pkgs/okf --deny-warn` passes on the four targets.
- [x] 3.2 Add the export name `check_v1` and the writer of the request: the rule, the view from the builder of the classifier change with the facts that the rule counts, and the targets, written with `Value::to_json_string` and the writer of a request text of `moonrockz/resource/extension` (REQ-1); add unit tests for each scenario of "Extension check request" and "Data that an extension check request does not have"; verify `moon test pkgs/okf/packs --deny-warn` passes on the four targets.
- [x] 3.3 Add the strict reader of the reply with the nesting check of `moonrockz/resource/extension`, its limits and each rule of "Finding object that is not valid" and "Text of a finding object" (REP-1, LIM-1); add unit tests for each scenario of "Extension check reply", "Extension check reply that is not valid", "Finding object that is not valid", "Text of a finding object" and "Too many finding objects", with the scenario "Reply that is nested too deep" on the four targets; verify the same command passes.
- [x] 3.4 Run the check: one call for each selected document of the scope of the plan, through the call port of the rule layer, in the order of the bundles and the paths (CALL-1); the findings with the name, the severity, the subject, the part, the line and the points; one error finding on the rule pack for a failed call and no finding for a call that ends with the stop cause (FAIL-1); add unit tests with a test double for each scenario of "Calls of an extension check", "Order of the calls of extension checks", "Call port of an extension check", "Findings of an extension check", "Line of a finding on a part", "Extension check failure" and "Extension check and a stopped call port"; verify the same command passes.
- [x] 3.5 Add laws in `tests/okf-laws/`: each finding of an extension check has the name and the effective severity of its rule and the document of its call; a reply with one finding object that is not valid gives no finding and one error finding; two validations of equal inputs make equal requests in the same order; each order of the finding objects of a reply gives an equal report (SORT-1); with a test double that is a function of its request, the findings for the documents of a scope are equal for a rule plan with that scope and for the same plan without a scope (CALL-1); and a rule plan without an extension check gives findings that are equal to the findings before this change; verify `moon test tests/okf-laws --deny-warn` passes on the four targets.
- [x] 3.6 Add a Gherkin feature in `tests/okf-acceptance/` with each scenario of the capability `okf/extension-checks` and the new scenarios of `okf/rule-packs` and `okf/validation`, with a test double for the call port; verify `moon test tests/okf-acceptance --deny-warn` passes on the four targets.

## 4. Scoring (`pkgs/okf/scoring`)

- [x] 4.1 Give a finding of a scoring rule the lower of the weight and its points, and the weight when it has no points (PTS-1); add unit tests for the three new scenarios of "Scoring rules" and for "Failure of a scoring rule in a scorecard"; verify `moon test pkgs/okf/scoring --deny-warn` passes on the four targets.
- [x] 4.2 Add laws in `tests/okf-laws/`: the points of a finding are never more than the weight of its rule in its layer; a finding without points has the points that it had before this change; and the rubric and its digest are equal for two plans that differ only in the points of their findings; verify `moon test tests/okf-laws --deny-warn` passes on the four targets.

## 5. The command and the server

- [x] 5.1 Collect the extension names of the rules of the admitted rule packs before the merge in the command and in the server, with the names of the classifier rules; add a scenario to `tests/cli-acceptance/` and a test in `pkgs/server` that a scorecard reply has the points of a finding of an extension check; add the scenario to `tests/cli-acceptance/` that a project of five bundles with a rule of the policy root gives the extension one request for each selected document and one finding for a failed call; verify `moon test tests/cli-acceptance --deny-warn` and `moon test pkgs/server --deny-warn` pass.

## 6. Guest, fixtures and launch scenario

- [x] 6.1 Add the guest `tests/extension-guests/team_checks`, which exports `check_v1` and gives the findings of the example, and run `mise run extension:guests`; add its cases to `tests/resource-extism-acceptance/`; verify the suite passes on native.
- [x] 6.2 Add the fixtures `kits/contract/v1/check/` (FIX-1), run `mise run extension:fixtures`, and run each fixture through the reader in `tests/okf-acceptance/`; verify `mise run validate` and the suite pass.
- [x] 6.3 Add a launch scenario in `tests/launch-acceptance/`: the native form of the real command validates the bundle of the example and reports the two findings, and a scorecard of the release note has a part with the score 98 and a part with the score 92; and the wasm form reports `extension-unavailable` and no finding of the rule; verify `mise run test:launch` passes.

## 7. Documents and integration

- [x] 7.1 Add the section "Check" to `docs/guides/extensions.md`, with the key, the request, the reply, the points and the weight, the rules for the text of a message, the finding of a failure and the finding `extension-stopped`; add the check to the guide of the rule packs; verify `mise run lint` passes.
- [x] 7.2 Run `mise run web:bundle` and commit `pkgs/server/ui/bundle.mbt` if it changed; run `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, `mise run test:launch` and `mise run build`; verify that each command passes.

## Review findings

The record of the adversarial review of revision `3404a383` is in issue #106. A finding that names a task stays unresolved until the check of that task passes.

- P1, one call for each document and each bundle in the command: tasks 3.4 and 5.1, with tasks 6.1 and 7.1 of `add-extension-host`. Closure: the scenario of five bundles in `tests/cli-acceptance/` shows one request for each selected document, one finding for the failed call and the findings of each other bundle.
- P2, a line of a finding that "Part selectors of a rule" did not allow: closed for the text by inspection of the modified requirement and of "Line of a finding on a part" in `specs/okf/rule-packs/spec.md`. Task 3.3 has the unit test for a `line` on a part in a named scheme.
- P3a, an `Issue` without points: task 3.1. Closure: a unit test in which the points of a finding of an extension check are in `Report::findings()`.
- P3b, the order of a reply in a report: tasks 3.1 and 3.5. Closure: the law that each order of the finding objects of a reply gives an equal report.
- P3c, control characters in a message: task 3.3. Closure: the reader refuses a reply whose message has a line break.
- Found with the local demo, after the code review: the reply of `read_rule_plan` gave a finding of an extension check the weight of its rule as its points, and the scorecard gave it the points of the check. Closure: the scorecard and the rule plan reply take the points of a finding from `finding_points` of `moonrockz/okf/scoring`, and the server has no condition of its own. `moon test pkgs/okf/scoring pkgs/server/core --deny-warn` passes on the four targets with the tests "Scoring rules: the points of a finding from its planned rule are its points in the scorecard" and "Findings now of a rule: points of a finding of an extension check"; the second test fails with the old line of the server. `moon test pkgs/server --deny-warn` passes for native and wasm with the test of the reply of `read_rule_plan`. "Findings now of a rule" of `app/rule-views` has the scenario "Points of a finding of an extension check". The code review of the correction found no blocker; the rule plan reply now also orders two findings that differ only in their points.

## Workflow follow-up

- Follow AGENTS.md and SOFTWARE_FACTORY.md for the code review, the integration pull request of wave B, the archive and the release.
