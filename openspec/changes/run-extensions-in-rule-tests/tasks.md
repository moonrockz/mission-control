# Tasks

Tracking: GitHub issue #106, landing wave C of the extensions campaign. The campaign has no Beads issue. Each group writes its failing tests first, then the code that makes them pass.

## 1. Adversarial review

- [ ] 1.1 Get an adversarial review of this change from an agent with a new context, correct each finding, and record it in issue #106; verify `mise run validate:openspec` passes.

## 2. Runner of a test case in `okf/packs` (`moonrockz/okf`)

- [ ] 2.1 Add failing unit tests in `pkgs/okf/packs/` with `ExtensionPort` test doubles for each scenario of the ADDED requirements of `okf/rule-packs`, `okf/extension-checks` and `okf/extension-classifiers` in this change: an extension check that gives the expected finding, a guest that counts its calls in two test cases, two runs with equal requests, each cause of the table of RUN-5 with its message, a fault together with a missing finding, and an extension classifier whose fact a rule needs; verify that `moon test -p moonrockz/okf/packs` fails only in these new tests.
- [ ] 2.2 Add `PackTest::run`, `PackTestRun` and `ExtensionFault` (RUN-1), the fixture rule plan of each test case (RUN-2, RUN-3) and the faults from the typed data of the plan and its report (RUN-5); keep the profile path for a pack that names no extension; verify that the tests of task 2.1 and each earlier test of `moonrockz/okf` pass with `moon test` in `pkgs/okf`.
- [ ] 2.3 Add the step budget of the fixture plan through a field that only the package sets (RUN-4), with a test for a pack with a Rego rule and an extension check whose budget runs out, and a test that compares the findings of the rules without extension of one pack on the two paths; verify that `PackStepBudget::limit_reached` is true in that test, that the public signature of `RulePlan::merge` in `pkgs/okf/packs/pkg.generated.mbti` does not change, and that `moon test` passes in `pkgs/okf`.
- [ ] 2.4 Add the law of RUN-1 to `tests/okf-laws/`: for each generated pack without an extension and each fixture, `PackTest::run` with a source of extensions gives the outcome of the profile path, no fault, and asks the source nothing; verify that the law passes with `moon test` in `tests/okf-laws`, and that it fails after a change that sends each pack through the plan path.
- [ ] 2.5 Describe `PackTest::run` and the faults in `pkgs/okf/packs/README.mbt.md`, and run `moon info` for `pkgs/okf`; verify that the README tests pass with `moon test` and that the change of `pkg.generated.mbti` has only the new functions and types.

## 3. `kb rules test` (`moonrockz/mission-control-cli`)

- [ ] 3.1 Add failing scenarios for `kb rules test` to `tests/cli-acceptance/features/extension-checks.feature` and `extension-classifiers.feature`, one for each scenario of the ADDED requirements of `cli/kb-rules`: a passing test case of an extension check and of an extension classifier, two test cases with one read of the module, a pack without an extension that reads no module, a program without the permit, a guest that counts its calls in two test cases, and a call that reaches the instruction limit with the `error` key of the JSONL record; verify that `moon test` in `tests/cli-acceptance` fails only in these scenarios.
- [ ] 3.2 Change `rules_test` and `run_fixture` in `apps/cli/command/rules.mbt` (RUN-6): read the packs first, call `load_extensions` one time with the names that they use, print the warnings of the permit, give `extensions.source()` to `PackTest::run`, give a fault for a configuration that does not load, and print one `error:` line for each fault; verify that the scenarios of task 3.1 and each earlier scenario of `tests/cli-acceptance` pass.
- [ ] 3.3 Add launch scenarios to `tests/launch-acceptance/features/extensions.feature` for `kb rules test` of a pack with the real modules `team_checks` and `team_facts`: a passing test case in the native form, and a failed test case with the reason that the program has no extension host in the wasm form; verify that `mise run test:launch` passes with them, and that the native scenario fails when its fixture expects no finding.

## 4. Tests of a pack in the server (`moonrockz/mission-control-server`)

- [ ] 4.1 Add failing tests to `pkgs/server/core/rule_plan_reply_test.mbt` with `ExtensionPort` test doubles for each scenario of the ADDED requirements of `app/rule-views`: a passing test case, a test case with a fault and its problem that names the fixture, a server without a host, the limit of two test cases, and a pack without an extension after the limit; verify that `moon test` in `pkgs/server` fails only in these tests.
- [ ] 4.2 Add `test_extensions` to `RulePlanEvalOptions` and give it through `evaluate_policy_file_input` to `run_pack_tests_pure`, which calls `PackTest::run` and counts a test case with a fault as one error with one problem for each fault (RUN-7); add `max_extension_test_cases` with the default 64 to `RulePlanLimits` and to the worker protocol, and its count in `run_pack_tests_pure` (RUN-8); verify that the tests of task 4.1, a round trip test of the worker protocol with the new limit, and each earlier test of `pkgs/server/core` pass.
- [ ] 4.3 Call `read_used` with the uses of the policy root and of each bundle in `exec_read_rule_plan` before `build_workspace_rule_plan`, and give `loaded.extensions.source()` as `test_extensions` (RUN-7); add tests to `pkgs/server/extension_checks_wbtest.mbt` for the permit `allow`, for the permit `deny` with no read of the module, and for a rule that the configuration turns off and whose pack has a test case; verify that `moon test` in `pkgs/server` passes.
- [ ] 4.4 Add a step for `read_rule_plan` and a launch scenario in the native form that reads the rule plan of a project whose pack has a test case of the real module `team_checks` through the analysis worker; verify that `mise run test:launch` passes and that the reply gives the pack one passed test.

## 5. Documents

- [ ] 5.1 Add the section "The tests of a rule pack" to `docs/guides/extensions.md`: the load of the extensions as in `kb validate`, new call ports for each test case, the table of the faults with their messages, the output of `kb rules test` and of the Rules view, the limit of the server, and the programs without a host; verify that `mise run lint` passes and that each message in the section is the message that a test of group 2, 3 or 4 checks.

## 6. Integration

- [ ] 6.1 Run `mise run format`, `mise run lint`, `mise run validate`, `mise run test` and `mise run test:launch`; verify that each command passes, and that `pkgs/server/ui/bundle.mbt` needs no change (`mise run validate` checks it).

## Workflow follow-up

- Follow AGENTS.md and SOFTWARE_FACTORY.md for the review, the integration pull request of wave C, and the archive of this change.
