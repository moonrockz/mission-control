# Tasks

Tracking: GitHub issue #106, landing wave A. The campaign has no Beads issue. This change starts after the tasks of group 2 of `add-extension-contract`.

## 1. Adversarial review and check of the assumptions

- [x] 1.1 Get an adversarial review of this change, which changes a security boundary, from an agent with a new context and a different model, correct each finding, and record the reviewer, the revision, each finding and the evidence that closed it in issue #106; verify that the record is in the issue and that `mise run validate:openspec` passes.
- [x] 1.2 Test the two assumptions of TEST-1 with a guest in MoonBit: build it on Linux and on Windows and compare the SHA-256 digests of the two modules, and call `clock_time_get` and `random_get` of WASI from it through `moonrockz/extism@0.3.1`; record the digests and the output in issue #106; verify that the record is in the issue. If the digests are different, use the fallback of the design for task 3.3 and record that in the issue.
- [x] 1.3 Measure a guest of the Extism JavaScript kit with a document of 1 MiB on the host: the time of a load, the time and the instructions of a call, and the memory; measure also the loads of a workspace of twenty bundles in which the policy root and each bundle use the guest (INST-1); record the numbers and the machine in issue #106; verify that each default of LIM-1 is more than two times the measured need, or change the default in the specification of this change and in the design.
- [x] 1.4 Record in issue #106 the two items of follow-up work for `moonrockz/extism` that the review found: an instruction that fills or copies memory counts by its length (LIM-1), and a plugin loads from a compiled module (INST-1); verify that the record is in the issue with the evidence of the review. The owner decides if and when that repository gets an issue.

## 2. Host contract, limits and digest (`pkgs/resource/extension`)

- [x] 2.1 Add the four limit types with their ranges, which include the total time of a call port, and `HostLimits` with the defaults (LIM-1), each with a smart constructor and a typed error, with unit tests for the scenarios "Declaration with one limit" and "Limit outside its range" and for the range of the total time; verify `moon test pkgs/resource/extension --deny-warn` passes on the four targets.
- [x] 2.2 Add `Sha256Digest`, which accepts 64 lower-case hexadecimal digits, with a smart constructor, a typed error and unit tests; verify the same command passes.
- [x] 2.3 Add the trait `ExtensionHost`, the value `ExtensionModule` and the function that makes the set of a program without a host (HOST-1), with unit tests that use a test double for the scenarios "Host in a different module" and "Two declarations"; verify the same command passes.
- [x] 2.4 Add laws in `tests/resource-laws/`: each accepted limit is equal to its number after a round trip, each number outside a range raises, and each accepted digest is equal to its text; verify `moon test tests/resource-laws --deny-warn` passes on the four targets.

## 3. Guests for the tests (`tests/extension-guests`)

- [x] 3.1 Add the package `tests/extension-guests/guest` with the imports of `extism:host/env` and the functions that read the request, write the reply and report an error (TEST-1); verify `moon check tests/extension-guests --target wasm --deny-warn` passes.
- [x] 3.2 Add the guests with their exports: a valid outline, an error of the guest, a trap, a loop without an end, a loop of `memory.fill` over 64 MiB, a call that takes a given time and gives a valid reply, a memory that grows, a call counter, a network request, a write of 10 MiB to standard output, and reads of the clock, of random bytes, of the environment, of the arguments and of a file through WASI; verify `moon build tests/extension-guests --target wasm --release` writes one module for each guest package.
- [x] 3.3 Add the task script `scripts/extension-guests.mbtx` and the mise task `extension:guests`, which build the guests and write their bytes into a generated MoonBit file, and add the freshness check to `mise run validate`; verify `mise run validate` fails after a change of one guest and passes after `mise run extension:guests`.

## 4. The host (`pkgs/resource-extism`)

- [x] 4.1 Create the module `moonrockz/resource-extism` in `pkgs/resource-extism` with `supported_targets = "native"`, the dependencies `moonrockz/extism@0.3.1` and `moonbitlang/x`, a README, and its entries in `moon.work`, `scripts/publish.mbtx` and `scripts/release.mbtx` (HOST-1); verify `moon check pkgs/resource-extism --target native --deny-warn` and `mise run validate` pass.
- [x] 4.2 Implement the load: the size limit, the digest, the check of the module and of its imports, and the check of the enforced limits (LIM-2), with the answer of the set for each failure; add the scenarios of "Digest of a module", "Module that does not load" and "Limit that the engine does not enforce" to the suite of task 4.6; verify the suite passes.
- [x] 4.3 Set the sandbox and the policy of BOX-1 and the clock and the random bytes of BOX-2; add the scenarios of "No capability of the machine" and "Fixed clock and fixed random bytes"; verify the suite passes.
- [x] 4.4 Set the three limits of a call from `HostLimits` and the fixed limit of the kernel memory, and map the two memory limits of the host library to the two memory causes (LIM-1); add the scenarios of "Limits of a call", which include "Loop of instructions that fill memory", of "Memory limits of a call" and of "Default limits and accepted limits"; verify the suite passes on Linux, Windows and macOS in the smoke tests. Evidence: the jobs "Test launch" of CI run 48365271348 ran the suite on `ubuntu-26.04`, `windows-2025-vs2026` and `macos-26-arm64`.
- [x] 4.5 Implement the call port: the map of each error of the host library to a call error, one instance for each load (INST-1), a new instance after a failed call, the sum of the call times with a clock that the host gets as a parameter, the stop after four failed calls and at the total time, and `stop_reason` (INST-2, LIM-1); add the scenarios of "Instance of a load", "Instance after a failed call", "Stop after four failed calls", "Total time of a call port", "Stopped call port" and "Errors of a call"; verify the suite passes.
- [x] 4.6 Add the Gherkin suite `tests/resource-extism-acceptance/` for the native target with the guests of group 3, and add it to `mise run test` and to the smoke tests of `.github/workflows/smoke-tests.yml` for Linux, Windows and macOS, because the C code of the engine is different on each system; verify `moon test tests/resource-extism-acceptance --target native --deny-warn` passes and `scripts/ci-scope.mbtx` still passes.

## 5. Declarations and the permit

- [x] 5.1 Read `kb.extensions` in the configuration scope of `pkgs/okf/packs/settings.mbt` into `KbSettings`, with a `SettingProblem` for each wrong name, key and value (CFG-1), and keep the bundle scope without the key; add unit tests for each scenario of "Extension declarations" and for "Key in a bundle"; verify `moon test pkgs/okf/packs --deny-warn` passes on the four targets.
- [x] 5.2 Keep `kb.extensions` out of the values that the command reads from the environment, as `workspace.mounts` is, and add the scenario "Environment variable" to `tests/cli-acceptance/`; verify `moon test tests/cli-acceptance --deny-warn` passes.
- [x] 5.3 Read `extensions.project` in `apps/cli/settings` only from the system file, the user file and the environment, with the default `deny`, the warning for a wrong value and the warning for a project file or a local override file (TRUST-2); add each scenario of "Permit for the extensions of a project" that needs no load and of "Files that can set the permit" to `tests/cli-acceptance/`; verify the suite passes.
- [x] 5.4 Add the pure function that says if a declaration is of a project, from the origins of its keys (TRUST-1), with unit tests for the two scenarios of "Declaration of a project", and add the law in `tests/cli-laws/` that a declaration with one or more keys from a project file or a local override file is never trusted; verify `moon test tests/cli-laws --deny-warn` passes.

## 6. Extensions of a rule plan (`pkgs/okf/packs`, `pkgs/okf/scoring`)

- [x] 6.1 Give `RulePlan::merge` the source of extensions, the names that the caller found and the optional scope, with the defaults of a source without extensions and of no scope; make one set of extensions for each rule layer that uses an extension, and record each used extension with its answer in the order of the names (PLAN-1, INST-1); add unit tests with a test double that counts its questions and its calls for the scenarios of "Extensions that a rule plan uses", "Call ports of a rule plan" and "Scope of the extension calls of a rule plan"; verify `moon test pkgs/okf/packs --deny-warn` passes on the four targets.
- [x] 6.2 Add the rule of the merge `extension-unavailable`, with one error finding on the configuration for each used extension that is unavailable or not declared, and the rule `extension-stopped`, which runs after each other rule of the plan and reports one finding for each stopped call port; add the scenarios of "Extension of a rule plan that is unavailable" and "Extension that the host stopped" to `tests/okf-acceptance/`; verify `moon test tests/okf-acceptance --deny-warn` passes.
- [x] 6.3 Make one rule problem that names the extension and no rule in each scorecard of such a plan, for the two findings, and give the two findings no points; add unit tests for the scenarios of "Extensions of a rule plan that did not load" and "Extension that the host stopped in a scorecard"; verify `moon test pkgs/okf/scoring --deny-warn` passes on the four targets.
- [x] 6.4 Add the law in `tests/okf-laws/` that a merge with a set of extensions and no used extension gives a rule plan, findings and scorecards that are equal to those of the same merge without a set; verify `moon test tests/okf-laws --deny-warn` passes.

## 7. The command

- [x] 7.1 Add the host to the `Host` record of `apps/cli/command`, and add the steps of the diagram "From a declaration to a state" before the merge: collect the names, decide the permit, check the file with `check_policy_file` and the limit of 67108864 bytes, read the bytes one time for a run, call the host for each question of a rule plan, and give each rule plan its bundle as its scope (TRUST-3, PLAN-1, INST-1); add the scenarios of "File of an extension", which include the local override file, of "File of an extension that the command does not read", "Extensions that the command loads" and "Scope of the rule plans of the command" to `tests/cli-acceptance/` with a test double for the host that counts its calls; verify the suite passes on the four targets.
- [x] 7.2 Move the code of the root package of `apps/cli` and its tests to the library package `apps/cli/shell` with the function `run`, make `apps/cli` the wasm entry without a host, and add the native entry `apps/cli/native` with the host (BIN-1); verify `moon check --deny-warn` passes for wasm and native, `moon test apps/cli --deny-warn` passes for the two targets, and `moon build apps/cli/native --target native --release` writes the program.
- [x] 7.3 Change `scripts/browser.mbtx`, `scripts/build-glibc.mbtx`, `scripts/dist.mbtx` and `scripts/test-launch.mbtx` to build the native form from `apps/cli/native`, change the path of `cli_wbtest.mbt` in the list of `scripts/versions.mbtx`, search `scripts/` and `.github/` for each other use of a file of the root package, and name the new path in the README of `apps/cli`; verify `mise run validate:versions`, `mise run test:scripts`, `mise run build:binary` and `mise run test:launch` pass, the last for the native form and the wasm form.
- [x] 7.4 Add a launch scenario in `tests/launch-acceptance/` that `mission-control config show` prints a declared extension with its file of origin and prints no extension from the environment, and a scenario that `kb validate` reads no file of a declared extension that nothing uses; verify `mise run test:launch` passes.
- [x] 7.5 When the native entry builds, run the CI workflow on the working branch with `workflow_dispatch`, and open no pull request for it; verify that the CI job `binaries` builds the six release binaries with the engine. The integration pull request of wave A opens only after the `Strict` gate of SOFTWARE_FACTORY.md, which includes `mise run check`; verify in that pull request that the release dry run of CI passes with the new module in the publish lists.

## 8. The server

- [x] 8.1 Add the host and the permit to `ServeOptions`, with the defaults of no host and of `deny`, give them from `apps/cli/shell`, and give no host from `apps/desktop-host` (BIN-1, TRUST-2); add the scenarios of "Permit and host of a server that the command starts" to `tests/cli-acceptance/`; verify `moon check --deny-warn` passes for each target of `pkgs/server`, and `moon check apps/desktop-host --target native` passes.
- [x] 8.2 Read the declarations of a workspace from the committed project configuration as declarations of a project, take the permit from `ServeOptions`, add a bounded read of bytes inside the workspace with the limit of 67108864 bytes, which does not decode the bytes as text (TRUST-3), and ask the host again for each rule plan, with the bundle of the plan as its scope (INST-1); add tests in `pkgs/server/core` and `pkgs/server` for each scenario of "Extensions of a workspace", "Bounded read of an extension file", "Uses of an extension in the server" and "Extensions of each rule plan read", with a test double for the host that records the SHA-256 digest of the bytes that it gets; verify `moon test pkgs/server --deny-warn` passes for native and wasm.

## 9. Documents and integration

- [x] 9.1 Write `docs/guides/extensions.md`: how to declare an extension, the permit and its risk, the limits, each reason of an unavailable extension and what to do for it, and the programs that have a host; add the module to `README.md` and `docs/guides/product-layout.md`, and add the guide to the table of `AGENTS.md`; verify `mise run lint` passes and each command of the guide runs as written.
- [x] 9.3 Correct the paragraph about `foreign_library` on the native target in `.agents/skills/moonbit-agent-guide/references/advanced-moonbit-build.md`: MoonBit writes a static library there, the host calls `moonbit_init()` first, and `moon` writes no shared library. The owner asked for this correction in the exploration of issue #106; verify that `moon build --target native` of a `foreign_library` package prints the path of an `.a` or `.lib` file, and that `mise run lint` passes.
- [x] 9.4 Run `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, `mise run test:launch` and `mise run build`; verify that each command passes. Evidence: CI run 48365271348 on the integration branch passed each command on Linux. On the Windows machine of the work, `mise run test` has four old failures of `pkgs/server` that the campaign does not cause.

## Notes of the implementation

These notes record where the code is different from the text of a task, what the code review found, and what waits for a later change.

### Work that moved to `add-classifier-extensions`

No kind of rule source names an extension in this change (`RuleSource::extension_names` gives no name), so `kb validate` and the server load none through their real requests. The loader of the command is tested as a component through `@command.load_extensions` with a host double, in `tests/cli-acceptance/features/extensions.feature`. The loader of the server is tested as a component in `pkgs/server/extensions_wbtest.mbt`, and each test states the uses of its rule plans.

The tests that need a real use from one end to the other are tasks 4.3 to 4.6 of `add-classifier-extensions`, which is the first change that gives a rule source a use of an extension:

- from task 7.1, the scenarios "Rule of the policy root and five bundles" and "One document that reaches a limit" through `kb validate`;
- from task 8.2, the scenario "Rule plan that uses an extension" through `read_rule_plan`;
- task 8.3 of this change, "Same findings as the command", which also closes the review finding P2b;
- task 9.2 of this change, the permit in the launch scenarios that load an extension of a project. A launch scenario gets no variable `MISSION_CONTROL_*` of the caller, so such a scenario sets `MISSION_CONTROL__EXTENSIONS__PROJECT` in its own `Given` step.

Tasks 7.1 and 8.2 have their ticks for the rest of their text.

### Differences from the text of a task

- Task 3.2: no guest has an export that takes a given time. The clock of a guest is fixed (BOX-2), so a guest cannot wait for a given time, and the scenario "Slow guest" gives the host a clock that counts 300 milliseconds for each call of the export `count`.
- Task 3.3: the committed modules of the guests are from a build on Windows. Task 1.2 is open: the freshness check of `mise run validate` in CI on Linux shows if a build on Linux gives the same bytes.
- Task 4.4: the suite passes on Windows on the machine of the implementer. The tick waits for the smoke tests on Linux, Windows and macOS in the integration pull request of wave A, as do tasks 7.5 and 9.4.
- Task 7.5: the check ran in the integration pull request #123 at the commit `cd2baf1f`, and not with `workflow_dispatch` on a working branch. The CI run 48374668461 built the six release binaries with the engine in the job `binaries`, and `ci-ok` passed. The release dry run 48374668382 passed its plan, its validation, its build, the six binaries and their smoke tests with the new module in the publish lists.
- Task 7.3: `mise run test:scripts` fails on the Windows machine of the implementer in the tests of `apps/tools`, with `Access is denied` from `@fs.rmdir`. The same tests fail there without this change. CI on Linux is the check.
- Task 7.4: the scenario of `kb validate` has the tag `@unix`, because the `kb` commands do not run on Windows yet.
- Task 8.1: the host and the permit are the record `ServerExtensions`, an optional argument of `serve`, and not fields of `ServeOptions`. The design has the reason. `Launcher::serve` carries the two from the command.
- Task 8.2: the test double of the host keeps the bytes that it gets, and the test compares them with the bytes of the file. The server module has no SHA-256 function, and equal bytes are a stronger check than equal digests. The rule plan reply names a used extension that is unavailable as a `File` problem with the path `extension NAME`, which is an existing case of the wire type. The code review asks for a case of its own, which is a change of the wire format and is not in this change.

### Decisions of the implementer that the owner did not see before

- A wrong value of `extensions.project` and a section `extensions` that is not a table are warnings and never an error, and a wrong value is not shown as a setting.
- `kb validate` prints the warnings of the permit only when a run uses an extension. `config show` and `serve` print them always.
- A variable of the environment cannot change a key of a declaration, because `ConfigSource::exclude` removes `kb.extensions` from the environment.
- The files `mission-control.user.toml`, an environment file, a profile file and an explicit file are not of the machine, so a declaration with a key from one of them is of a project.
- The command follows a symbolic link as the file of a declaration. For a declaration of a project the real path must be inside the project folder. A trusted declaration has no such rule.
- The path of the file of a declaration has `/` as its separator on each system, so `ext\a.wasm` names the same file in the command and in the server, on Linux also.
- The root package `apps/cli` supports only wasm after the split.

### Code review

Two agents `code-reviewer` reviewed the branch at `fa5b8b79` with the launch scenarios of task 7.4, one for the host and one for the command and the server. Neither had a blocking finding. These findings changed the code, each with a test:

- A project folder whose name ends in `.mission-control` had its parent folder as its root, so a declaration could name a file of a folder next to the project. Closure: the tests of `base_of_config_file` in `apps/cli/command/extensions_wbtest.mbt`.
- A path with `..` got a different answer for a target that exists and for a target that is absent, and the command listed a folder out of the project. The command now compares the written path first and looks at no file, and for an absent file it asks for the real path of the nearest folder that exists. Closure: the scenarios "File outside the project that is absent" and "Folder link out of the project with an absent file".
- `serve` printed no warning of the permit. Closure: the scenarios "Server with a wrong value of the permit" and "Server in a repository that gives the permit to itself".
- The Windows case of the file check of the command had no test. Closure: the two tests "on Windows" in `apps/cli/command/extensions_wbtest.mbt`.
- The separator rule of the file of a declaration was in two places with two results. Closure: `ExtensionFile` keeps `/` and has `is_absolute`, with the test "file with the separator of Windows".
- A limit in the start of the guest runtime (`_initialize`), which the host library runs in the first call and not in the load, was an engine failure. It is now the limit of the call. Closure: the tests of `call_failure` in `pkgs/resource-extism/host_wbtest.mbt`. No guest fails in its start, so no scenario runs this path in the engine.
- No test used the host as the native command makes it. Closure: the scenario "Host as the native command makes it", which asks the engine for the limits that it enforces and uses the clock of the system.
- The host asked the engine for its limits when the program started, also for a run that loads no extension. It now asks at the first load.
- The reasons of an import with a different signature named the wrong parts. Closure: the test "the reason of an import that the host does not link".
- The guide said that a declaration in the user file makes an extension of a project usable without the permit, and it did not say that a server keeps the permit of its start. The guide is correct now.

These findings did not change the code:

- When the thread that watches the deadline does not start, the engine of `moonrockz/extism@0.3.1` runs the call with no time limit and reports nothing (`engine/wamr/extism_engine.c`, `extism_wamr_call`). With a loop of `memory.fill`, which the instruction limit does not stop, such a call has no end. It is a third item of follow-up work for that repository, next to the two of task 1.4, and issue #106 has it.
- The time of a load is not in the total time of a call port, and the clock of the host is the wall clock, so a step of the clock can stop a port early.
- The scenario "Request above the memory of the transfer" asserts the cause and no number, because the cause holds no number.
- The loader scenarios of `tests/cli-acceptance` and the trust law run with the Linux platform only. The `kb` commands do not run on Windows yet.
- A read error of the file of a trusted declaration has the reason "is absent".
- A relative `MISSION_CONTROL_HOME`, `HOME` or `APPDATA` makes a file of the working directory the user file. The environment is of the machine, and a repository cannot set it.
- Both reviewers ask for an adversarial review of the implementation. SOFTWARE_FACTORY.md allows one adversarial review of a change, and task 1.1 was that review, so the owner decides if a second one runs.
- The defaults of the instructions and of the time of one call are 4000000000 and 60000 ms, after the measurement of task 1.3. The first defaults were 500000000 and 30000 ms, and a guest of the Extism JavaScript kit reached the instruction limit with a document of 1 MiB. A call of a module that does not end now ends after up to 60 s, and not after 30 s. The total time of a call port is still 120000 ms, so the longest wait of the server for one call port did not change.

## Review findings

The record of the adversarial review of revision `3404a383` is in issue #106. A finding that names a task stays unresolved until the check of that task passes.

- P1, instructions that fill or copy memory pass the instruction limit: task 4.4 tests what this change promises, which is a call that ends in less than 5000 milliseconds (scenario "Loop of instructions that fill memory"). The design no longer claims that the instruction limit gives equal results on each machine. The cause is in `moonrockz/extism`. Task 1.4 records it, and it stays unresolved in that repository.
- P2a, no limit for the total time of a run: task 4.5. Closure: the scenarios of "Total time of a call port" and "Stop after four failed calls" pass with a clock that the host gets as a parameter.
- P2b, a different lifetime of an instance in the command and in the server: tasks 6.1 and 7.1, and task 4.5 of `add-classifier-extensions`, to which task 8.3 moved. It stays unresolved until that test passes. Closure: the test "Same findings as the command" passes, and it fails when the command gives its rule plans no scope.
- P2c, a conflict with `add-structure-provider-extensions`: closed by inspection of "Extensions that the command loads" in `specs/cli/configuration/spec.md` and of "Bounded read of an extension file" in `specs/app/rule-views/spec.md`, which name a use of the extension.
- P3a, a permit that the server does not read from the environment: task 8.1. Closure: the scenarios of "Permit and host of a server that the command starts" pass.
- P3b, a bounded read that gives text: task 8.2. Closure: the test double gets bytes whose SHA-256 digest is the digest of the file.
- P3c, a script that reads a moved file: task 7.3. Closure: `mise run validate:versions` passes after the move.
- P3d, the file of an extension that the local override file names: task 7.1. Closure: the scenario of the local override file of "File of an extension" passes.

## Workflow follow-up

- The launch scenarios of "Programs that have a host" need a use of an extension. They are in the tasks of `add-structure-provider-extensions`, which lands in the same wave.
- Follow AGENTS.md and SOFTWARE_FACTORY.md for the code review, the integration pull request of wave A, the archive and the release.
