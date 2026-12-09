# Tasks

Tracking: GitHub issue #106, landing wave B. The campaign has no Beads issue. This change starts after `add-classifier-extensions` and `add-check-extensions` have their fixtures in the integration branch of wave B.

## 1. Adversarial review and check of the assumptions

- [ ] 1.1 Get an adversarial review of this change from an agent with a new context and a different model, correct each finding, and record the reviewer, the revision, each finding and the evidence that closed it in issue #106; verify that the record is in the issue and that `mise run validate:openspec` passes.
- [ ] 1.2 Add the task tool pins for `extism-js` and `scala-cli` (TOOL-1), build a TypeScript module with `bun build` and `extism-js` and a Scala.js module with `scala-cli` and `extism-js`, each with one export that returns its input, on Windows and on Linux, and call each through `moonrockz/extism@0.3.1`; record the versions, the commands, the sizes and the time of a run with empty caches in issue #106; verify that the record is in the issue and that each of the four builds gave a module that answers.

## 2. TypeScript kit (`kits/typescript`)

- [ ] 2.1 Add the types of the three requests and replies, the writer that leaves out an absent field and gives the wrapper form (KIT-3), and the reader of a request with an error that names the export and the key; add unit tests with `bun test` for each scenario of "Reply in the encoding of the contract" and "Request that a kit cannot read"; verify `bun test` passes in `kits/typescript`.
- [ ] 2.2 Add the export functions `outline`, `classify` and `check`, which wrap a handler and report an error of the handler as an error of the guest (KIT-2); add unit tests with a test double for the Extism host object for each scenario of "Function of an export" and "Error of a handler"; verify `bun test` passes.
- [ ] 2.3 Add `codePointIndex` and `sliceCodePoints` (KIT-4); add unit tests for each scenario of "Positions in code points" and a test that, for each index of a list of texts with characters outside the basic plane, the two functions agree with `Array.from(text)`; verify `bun test` passes.
- [ ] 2.4 Add the test that reads each fixture of `kits/contract/v1/` (KIT-5); verify `bun test` passes, and that it fails after a change of one wrapper form in the writer.

## 3. Scala kit (`kits/scala`)

- [ ] 3.1 Add the `scala-cli` project for Scala.js with the types, the writer and the reader of task 2.1 for Scala (KIT-3), with no library except the Scala.js library; add unit tests for the same scenarios; verify `scala-cli test kits/scala` passes with the pinned JDK and Node.js.
- [ ] 3.2 Add the export functions and the error report (KIT-2), and the code point functions (KIT-4), with unit tests for the scenarios of "Function of an export", "Error of a handler" and "Positions in code points"; verify the same command passes.
- [ ] 3.3 Add the test that reads each fixture of `kits/contract/v1/` (KIT-5); verify the same command passes, and that it fails after a change of one wrapper form in the writer.

## 4. Example, task and CI job

- [ ] 4.1 Add the case files `kits/examples/release-notes/cases/` for the three exports, with a text that has a character outside the basic plane, an empty text and a request that makes the handler raise an error (KIT-6), and a README that states the form of a case; verify that each expected reply passes the reader of Mission Control for its export in a unit test of `tests/extension-kits-acceptance/`.
- [ ] 4.2 Add the example `release-notes` in TypeScript and in Scala, each with the three handlers and one build command in its README; verify that each build command writes one module.
- [ ] 4.3 Add the native suite `tests/extension-kits-acceptance/`, which loads each module of a folder through `moonrockz/resource-extism` with the default limits, compares each reply with the expected reply as a JSON value, and runs the cases in two orders through two instances; add Gherkin scenarios for "Example extension in each language", "Example calls in two orders" and "Example modules through the host"; verify the suite passes for the two modules, and that it fails after a change of one handler that adds the number of earlier calls to a message.
- [ ] 4.4 Add `scripts/extension-kits.mbtx` with the commands `build` and `test`, a feature file in `scripts/features/`, and the mise tasks `extension:kits` and `test:extension-kits` (TASK-1), with the platform as a value and typed errors; add `test:extension-kits` to `scripts/check.mbtx`; verify `mise run test:scripts` passes and `mise run test:extension-kits` passes on Windows and on Linux.
- [ ] 4.5 Add the job `test-extension-kits` to `.github/workflows/ci.yml` on Linux with a time limit of 20 minutes and the scope condition of the other test jobs, add it to `needs` of `ci-ok`, and update the list in `scripts/ci-scope.mbtx`; verify `mise run test:scripts` passes and that the job passes in the integration pull request of wave B.

## 5. Python kit (`kits/python`)

- [ ] 5.1 Get the decision of the owner for the exception of TOOL-2 and record it in issue #106. Then, on Linux, build a Python module with `extism-py` 0.1.5 that has one export that returns its input, call it through `moonrockz/extism@0.3.1` with the default limits, and record the size of the module, the time of a load, the time of a call and the memory in issue #106; verify that the record is in the issue. If the owner says no, or the module does not load or answer within the default limits, remove the Python requirements and this group with an update of this change, and record that in the issue.
- [ ] 5.2 Add the exception to section 6 of `CODING_STANDARDS.md` and to `.agents/skills/code-review/SKILL.md`, and the task tool pin for `extism-py`; verify `mise run lint` passes.
- [ ] 5.3 Add the types as frozen dataclasses, the writer, the reader, the export functions and the error report (KIT-2, KIT-3), with unit tests for the scenarios of "Function of an export", "Reply in the encoding of the contract", "Request that a kit cannot read" and "Error of a handler", and the test that reads each fixture (KIT-5); verify `uv run python -m unittest` passes in `kits/python` on Windows and on Linux.
- [ ] 5.4 Add the example `release-notes` in Python and its build to the script, with the skip on Windows that names `extism-py` and the job `test-extension-kits`; add a scenario to the feature file of the script for each scenario of "Systems that build a module"; verify `mise run test:scripts` passes, `mise run test:extension-kits` passes on Windows with the one skip, and the suite of task 4.3 passes for the three modules on Linux.

## 6. Documents and integration

- [ ] 6.1 Add a README to each kit folder with the contract version, the exports, the copy of the folder and the build command, and add the sections of DOC-1 to `docs/guides/extensions.md`; verify `mise run lint` passes.
- [ ] 6.2 Add the tasks `extension:kits` and `test:extension-kits` and the CI job to the lists in `AGENTS.md` and in the test catalog of `.agents/skills/test-director/references/`; verify `mise run lint` and `mise run validate` pass.
- [ ] 6.3 Run `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, `mise run test:launch`, `mise run test:extension-kits` and `mise run build`; verify that each command passes.

## Workflow follow-up

- Follow AGENTS.md and SOFTWARE_FACTORY.md for the code review, the integration pull request of wave B, the archive and the release.
