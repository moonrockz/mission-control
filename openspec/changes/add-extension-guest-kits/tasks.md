# Tasks

Tracking: GitHub issue #106, landing wave B. The campaign has no Beads issue. This change starts after `add-classifier-extensions` and `add-check-extensions` have their fixtures in the integration branch of wave B.

## 1. Adversarial review and check of the assumptions

- [x] 1.1 Get an adversarial review of this change from an agent with a new context and a different model, correct each finding, and record the reviewer, the revision, each finding and the evidence that closed it in issue #106; verify that the record is in the issue and that `mise run validate:openspec` passes.
- [x] 1.2 Add the task tool pins for `extism-js`, `scala-cli` and `npm:typescript` (TOOL-1), build a TypeScript module with `bun build` and `extism-js` and a Scala.js module with `scala-cli`, `bun build` and `extism-js`, on Windows and on Linux, and call each through `moonrockz/extism@0.3.1`. The modules of the example of group 4, each with its three exports, are these builds, in place of modules with one export that returns its input; record the versions, the commands, the sizes, the build of `scala-cli` that runs on Windows ARM64 and the time of a run with empty stores in issue #106; verify that the record is in the issue and that each of the four builds gave a module that answers.

## 2. TypeScript kit (`kits/typescript`)

- [x] 2.1 Add the types of the three requests and replies, the writer that takes each key of the contract by its name, leaves out an absent field and gives the wrapper form (KIT-3), and the reader of a request with an error that names the export and the key; add unit tests with `bun test` for each scenario of "Reply in the encoding of the contract", which include the value with a property that the contract does not define, and of "Request that a kit cannot read"; verify `tsc --noEmit` and `bun test` pass in `kits/typescript`.
- [x] 2.2 Add the export functions `outline`, `classify` and `check`, which wrap a handler and report an error of the handler as an error of the guest (KIT-2); add unit tests with a test double for the Extism host object for each scenario of "Function of an export" and "Error of a handler"; verify `tsc --noEmit` and `bun test` pass.
- [x] 2.3 Add `codePointIndex` and `sliceCodePoints`, with an error for an index in the middle of a pair and for an index outside the text (KIT-4); add unit tests for each scenario of "Positions in code points" and a test that, for each index of a list of texts with characters outside the basic plane, the two functions agree with `Array.from(text)`; verify `bun test` passes.
- [x] 2.4 Add the test that reads each fixture of `kits/contract/v1/`, with the keys `request`, `reply` and `expected` only (KIT-5); verify `bun test` passes, that it passes for a fixture with only `reply_base64`, and that it fails after a change of one wrapper form in the writer.

## 3. Scala kit (`kits/scala`)

- [x] 3.1 Add the `scala-cli` project for Scala.js with the types, the writer and the reader of task 2.1 for Scala (KIT-3), with no library except the Scala.js library; add unit tests for the same scenarios; verify `scala-cli test kits/scala` passes with the pinned JDK and Node.js.
- [x] 3.2 Add the export functions and the error report (KIT-2), and the code point functions with their two error cases (KIT-4), with unit tests for the scenarios of "Function of an export", "Error of a handler" and "Positions in code points"; verify the same command passes.
- [x] 3.3 Add the test that reads each fixture of `kits/contract/v1/`, with the keys `request`, `reply` and `expected` only (KIT-5); verify the same command passes, that it passes for a fixture with only `reply_base64`, and that it fails after a change of one wrapper form in the writer.

## 4. Example, task and CI job

- [x] 4.1 Add the case files `kits/examples/release-notes/cases/` for the three exports, with a text that has a character outside the basic plane, an empty text and a request that makes the handler raise an error (KIT-6), and a README that states the form of a case; verify that each expected reply passes the reader of Mission Control for its export in a unit test of `tests/extension-kits-acceptance/`.
- [x] 4.2 Add the example `release-notes` in TypeScript and in Scala, each with the three handlers and one build command in its README; verify that each build command writes one module.
- [x] 4.3 Add the native suite `tests/extension-kits-acceptance/`, which loads each module of a folder through `moonrockz/resource-extism` with the default limits, compares each reply with the expected reply as a JSON value, and runs the cases in two orders through two instances; add Gherkin scenarios for "Example extension in each language", "Example calls in two orders" and "Example modules through the host", and for "Extension with one function" with a guest of the suite that uses only the outline function; verify the suite passes for the two modules, and that it fails after a change of one handler that adds the number of earlier calls to a message.
- [x] 4.4 Add `scripts/extension-kits.mbtx` with the commands `build` and `test`, a feature file in `scripts/features/`, and the mise tasks `extension:kits` and `test:extension-kits` (TASK-1), with the platform as a value and typed errors, and with a `tools` entry in each of the two tasks for `extism-js`, `scala-cli`, `npm:typescript`, Binaryen and the JDK (uv comes with task 5.2); add `test:extension-kits` to `scripts/check.mbtx`; verify `mise run test:scripts` passes, that `mise run test:extension-kits` passes on Windows and on Linux in a shell that has only the tools of the project and of the task, and that it fails after a type error is put into `kits/typescript`.
- [x] 4.5 Add the job `test-extension-kits` to `.github/workflows/smoke-tests.yml`, with the list of systems of that workflow, a time limit of 20 minutes and a step that keeps the store of Coursier between runs (TASK-1); add no job to `ci.yml` and change no list of `ci-ok`; verify `mise run test:scripts` passes, and that the job passes on Linux and on Windows in the integration pull request of wave B and has a result on macOS.

## 5. Python kit

- [x] 5.1 Get the decision of the owner for the exception of TOOL-2 and record it in issue #106. If the owner says no, remove the Python requirements and this group with an update of this change, and record that in the issue. The owner said no on 2026-12-09; the record is in issue #106, and this update removed the Python requirements and tasks 5.2 to 5.4.

## 6. Documents and integration

- [x] 6.1 Add a README to each kit folder with the contract version, the exports, the copy of the folder and the build command, and add the sections of DOC-1 to `docs/guides/extensions.md`; verify `mise run lint` passes.
- [x] 6.2 Add the tasks `extension:kits` and `test:extension-kits` and the job of the smoke tests to the lists in `AGENTS.md` and in the test catalog of `.agents/skills/test-director/references/`; verify `mise run lint` and `mise run validate` pass.
- [ ] 6.3 Run `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, `mise run test:launch`, `mise run test:extension-kits` and `mise run build`; verify that each command passes.

## Review findings

The record of the adversarial review of revision `3404a383` is in issue #106. A finding that names a task stays unresolved until the check of that task passes.

- F1 (P2), a tool pin without a build for Windows stops the task: closed by the decision of task 5.1, which removed the Python tool.
- F2 (P2), the data folder and the form of an export of `extism-py`: closed by the decision of task 5.1, which removed the Python kit.
- F3 (P2), types that cannot stop a key that the contract does not define: tasks 2.1 and 3.1. Closure: a unit test of each kit gives the writer a value with such a key, and the reply does not have the key.
- F4 (P2), no check of the TypeScript types: tasks 2.1 and 4.4. Closure: `mise run test:extension-kits` fails after a type error is put into `kits/typescript`.
- F5 (P2), no run on macOS and on Windows: task 4.5. Closure: the job `test-extension-kits` passes on Linux and on Windows, and has a result on macOS, in the integration pull request of wave B.
- P3 notes: the version text of `extism-js`, the build of `scala-cli` on Windows ARM64, the stores of the CI job and the wording about Windows are closed by inspection of TOOL-1, TOOL-2 and TASK-1 in `design.md`. The second error case of `codePointIndex` closes with tasks 2.3 and 3.2.

## Workflow follow-up

- Follow AGENTS.md and SOFTWARE_FACTORY.md for the code review, the integration pull request of wave B, the archive and the release.
