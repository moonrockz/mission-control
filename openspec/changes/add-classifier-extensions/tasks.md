# Tasks

Tracking: GitHub issue #106, landing wave B. The campaign has no Beads issue. This change starts after wave A is in `main`.

## 1. Adversarial review and check of the assumptions

- [x] 1.1 Get an adversarial review of this change from an agent with a new context and a different model, correct each finding, and record the reviewer, the revision, each finding and the evidence that closed it in issue #106; verify that the record is in the issue and that `mise run validate:openspec` passes.
- [ ] 1.2 Measure the guest of task 5.1 and a guest of the Extism JavaScript kit with a document of 1 MiB: the bytes of the request, the time and the instructions of a call; record the numbers and the machine in issue #106; verify that a validation of 500 documents of 10 KiB with 8 extension classifiers of one extension ends with no `extension-stopped` finding with the default total time of 120000 ms and the JavaScript guest, or change the example and the number of calls in LIM-1 and in the guide to what the measurement gives.

- [ ] 1.3 Before the tasks of group 2 start, update this change for the finding of the review of pull request #108: an extension classifier whose guest keeps state gives different views for one document, and "Classifier order" of `resource/classification` and "Pure view function of the server" of `app/resource-views` promise equal views. Add a delta that states the promise for an extension classifier as equal requests for equal inputs and equal facts for equal replies, with a scenario of a guest that counts its calls, or give each view a new call port; verify `openspec validate add-classifier-extensions --strict` and `mise run validate:openspec` pass.

## 2. Key and plan (`pkgs/okf/packs`)

- [ ] 2.1 Add the alternative `Extension` to `ClassifierBody` and parse the key `extension` with `name` and `in` only, with a typed `PackError` for each other key with it and for a value that is not an extension name (KEY-1); add unit tests for each scenario of "Extension classifier rule" and for the new scenario of "Classifier rules in packs"; verify `moon test pkgs/okf/packs --deny-warn` passes on the four targets.
- [ ] 2.2 Give the names of the extension classifiers of each admitted rule pack to the record of the extensions that the plan uses, and admit at most 32 extension classifiers in the order of the plan with a `rule-pack-invalid` finding for the pack that goes above the count (LIM-1); add unit tests for the scenarios of "Use of an extension by a classifier rule" and "Thirty-third extension classifier"; verify the same command passes.

## 3. Request, reply and failure (`pkgs/okf/packs`)

- [ ] 3.1 Add the export name `classify_v1` and the writer of the request, which wraps the result of `build_rego_classifier_input`, writes `view` with `Value::to_json_string` and the name of the rule with the writer of a request text of `moonrockz/resource/extension`, and does not use `Json::stringify` with `@utf8.encode` (REQ-1); add unit tests for each scenario of "Extension classifier request" and "Text of an extension classifier request", the last on the four targets with a surrogate that is not in a pair in a line, in a title and in the value of a fact; verify `moon test pkgs/okf/packs --deny-warn` passes on the four targets.
- [ ] 3.2 Add the reader of the reply, which uses the strict reader and the nesting check of `moonrockz/resource/extension` before `decode_rego_classifier_output`, the byte limit and the host limits (REP-1, LIM-1); add unit tests for each scenario of "Extension classifier reply", "Extension classifier reply that is not valid" and "Too many fact objects", with the scenario "Value that is nested too deep" on the four targets; verify the same command passes.
- [ ] 3.3 Implement the classifier that calls the port of its rule layer and maps each call error that is not the stop cause and each refused reply to the fact `classifier-problem` (FAIL-1), and that gives nothing for the stop cause and when the set says that the extension is unavailable or not declared; add unit tests with a test double for each scenario of "Extension classifier failure", "Extension classifier and a stopped call port", "Call port of an extension classifier" and "Extension classifier fact origin"; verify the same command passes.
- [ ] 3.4 Add the pass that makes the views of the documents in the scope of the plan in the order of the bundles and the paths before the first rule runs, and give `RulePlan::has_rego_or_profile_classifier_for` the extension classifiers (ORD-1, FAIL-1); add unit tests for each scenario of "Order of the calls of extension classifiers", "Documents of the calls of an extension classifier" and "View of each document of an extension classifier"; verify the same command passes.
- [ ] 3.5 Add laws in `tests/okf-laws/`: for each generated document and rule plan, the value of `view` in the request is equal to the input of a Rego classifier at the same place, after the replacement of each surrogate that is not in a pair; a reply with one fact object that is not valid gives no fact; two validations of equal inputs make equal requests in the same order; the requests of a validation do not change when the rules of the plan change their order (ORD-1); and, with a test double that is a function of its request, the findings for the documents of a scope are equal for a rule plan with that scope and for the same plan without a scope; verify `moon test tests/okf-laws --deny-warn` passes on the four targets.
- [ ] 3.6 Add a Gherkin feature in `tests/okf-acceptance/` with each scenario of the capability `okf/extension-classifiers`, with a test double for the call port; verify `moon test tests/okf-acceptance --deny-warn` passes on the four targets.

## 4. The command and the server

- [ ] 4.1 In the command, collect the extension names of the classifier rules of the admitted rule packs before the merge, so that the first step of the host change reads their files; add scenarios to `tests/cli-acceptance/` that a pack with an extension classifier causes one read of the module, that a pack without one causes none, and that a project of five bundles with a classifier of the policy root gives the extension one request for each document; verify `moon test tests/cli-acceptance --deny-warn` passes.
- [ ] 4.2 Do the same in the server for the rule plan of a workspace and for the classifiers of `read_resource_view`; add tests in `pkgs/server` with a test double for the host, which include the test that the command and the server give the extension equal requests in an equal order for one workspace of two bundles; verify `moon test pkgs/server --deny-warn` passes for native and wasm.
- [ ] 4.3 Add the scenarios "Rule of the policy root and five bundles" and "One document that reaches a limit" of the change `add-extension-host` to `tests/cli-acceptance/` through `kb validate`, with a test double for the host that counts its calls. They moved here from task 7.1 of that change, because this change gives the first rule source that uses an extension; verify `moon test tests/cli-acceptance --deny-warn` passes.
- [ ] 4.4 Add a test in `pkgs/server` for the scenario "Rule plan that uses an extension" of `add-extension-host` through the command `read_rule_plan`, which includes the problem of the reply for a used extension that is unavailable. It moved here from task 8.2 of that change; verify `moon test pkgs/server --deny-warn` passes for native and wasm.
- [ ] 4.5 Add a test for the scenario "Same findings as the command" of `add-extension-host` (its former task 8.3, and its review finding P2b): one workspace of two bundles, a test double whose guest adds the number of its earlier calls to each message, the findings of the command from `tests/cli-acceptance/` and the findings of the server; verify that the two lists are equal, and that the test fails when the command gives its rule plans no scope.
- [ ] 4.6 In each launch scenario that loads an extension of a project, set `MISSION_CONTROL__EXTENSIONS__PROJECT=allow` in a `Given` step of the scenario, because a launch scenario gets no variable `MISSION_CONTROL_*` of the caller (the former task 9.2 of `add-extension-host`); verify `mise run test:launch` passes on a machine whose user file does not have the key.

## 5. Guest, fixtures and launch scenario

- [ ] 5.1 Add the guest `tests/extension-guests/team_facts`, which exports `classify_v1` and gives the facts of the example, and run `mise run extension:guests`; add its cases to `tests/resource-extism-acceptance/`; verify the suite passes on native.
- [ ] 5.2 Add the fixtures `kits/contract/v1/classify/` (FIX-1), run `mise run extension:fixtures`, and run each fixture through the reader in `tests/okf-acceptance/`; verify `mise run validate` and the suite pass.
- [ ] 5.3 Add a launch scenario in `tests/launch-acceptance/`: the native form of the real command validates a bundle with the rule pack of the example and a rule `parts: { of: { type: Fix }, min: 1 }` on a release note, and reports no finding for a note with a ticket and one finding for a note without one; and the wasm form reports `extension-unavailable`; verify `mise run test:launch` passes.

## 6. Documents and integration

- [ ] 6.1 Add the section "Classifier" to `docs/guides/extensions.md`, with the key, the request, the reply, the finding name of a failure, the finding `extension-stopped`, the number of calls that the default total time allows with the key `total_ms`, and the rule that an export is a function of its request; add the key to the guide of the rule packs; verify `mise run lint` passes.
- [ ] 6.2 Run `mise run web:bundle` and commit `pkgs/server/ui/bundle.mbt` if it changed; run `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, `mise run test:launch` and `mise run build`; verify that each command passes.

## Review findings

The record of the adversarial review of revision `3404a383` is in issue #106. A finding that names a task stays unresolved until the check of that task passes.

- P1-1, a reply that is nested too deep stops the program: task 3.2, with the nesting check of task 3.2 of `add-extension-contract`. Closure: the scenario "Value that is nested too deep" gives `classifier-problem` with no crash on the four targets.
- P1-2, four failed calls give each later document an error finding: tasks 3.3 and 3.6, with task 6.2 of `add-extension-host`. Closure: the scenario of "Extension classifier and a stopped call port" passes with a test double. The documents after the stop get no `rego-classifier-failed` finding, and the plan has one `extension-stopped` finding.
- P2-1, one instance for each rule layer: task 3.3. Closure: the scenario of "Call port of an extension classifier" passes. After a call of a bundle layer, the guest of the layer of the policy root counts no earlier call.
- P3-1, a failure finding that no code ensures: task 3.4. Closure: the scenario "Plan with only an extension classifier" passes. The correction is a new requirement of `okf/extension-classifiers` and not a delta of "Rego classifier failure finding", because the text of that requirement is at the limit of 500 characters.
- Review of pull request #108 (P2), a guest with state and the promise of equal views: unresolved. Task 1.3 changes the requirements before the tasks of group 2 start.
- P3-2, a writer of the request that the change did not name: task 3.1. Closure: the test with a surrogate that is not in a pair in a line, in a title and in the value of a fact gives a request that is valid UTF-8 on the four targets.

## Workflow follow-up

- Follow AGENTS.md and SOFTWARE_FACTORY.md for the code review, the integration pull request of wave B, the archive and the release.
