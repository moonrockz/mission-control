# Tasks

Tracking: GitHub issue #106, landing wave A. The campaign has no Beads issue. This change starts after the tasks of group 2 of `add-extension-contract`.

## 1. Adversarial review and check of the assumptions

- [ ] 1.1 Get an adversarial review of this change, which changes a security boundary, from an agent with a new context and a different model, correct each finding, and record the reviewer, the revision, each finding and the evidence that closed it in issue #106; verify that the record is in the issue and that `mise run validate:openspec` passes.
- [ ] 1.2 Test the two assumptions of TEST-1 with a guest in MoonBit: build it on Linux and on Windows and compare the SHA-256 digests of the two modules, and call `clock_time_get` and `random_get` of WASI from it through `moonrockz/extism@0.3.1`; record the digests and the output in issue #106; verify that the record is in the issue. If the digests are different, use the fallback of the design for task 3.3 and record that in the issue.
- [ ] 1.3 Measure a guest of the Extism JavaScript kit with a document of 1 MiB on the host: the time of a load, the time and the instructions of a call, and the memory; record the numbers and the machine in issue #106; verify that each default of LIM-1 is more than two times the measured need, or change the default in the specification of this change and in the design.

## 2. Host contract, limits and digest (`pkgs/resource/extension`)

- [ ] 2.1 Add the three limit types with their ranges and `HostLimits` with the defaults (LIM-1), each with a smart constructor and a typed error, with unit tests for the scenarios "Declaration with one limit" and "Limit outside its range"; verify `moon test pkgs/resource/extension --deny-warn` passes on the four targets.
- [ ] 2.2 Add `Sha256Digest`, which accepts 64 lower-case hexadecimal digits, with a smart constructor, a typed error and unit tests; verify the same command passes.
- [ ] 2.3 Add the trait `ExtensionHost`, the value `ExtensionModule` and the function that makes the set of a program without a host (HOST-1), with unit tests that use a test double for the scenarios "Host in a different module" and "Two declarations"; verify the same command passes.
- [ ] 2.4 Add laws in `tests/resource-laws/`: each accepted limit is equal to its number after a round trip, each number outside a range raises, and each accepted digest is equal to its text; verify `moon test tests/resource-laws --deny-warn` passes on the four targets.

## 3. Guests for the tests (`tests/extension-guests`)

- [ ] 3.1 Add the package `tests/extension-guests/guest` with the imports of `extism:host/env` and the functions that read the request, write the reply and report an error (TEST-1); verify `moon check tests/extension-guests --target wasm --deny-warn` passes.
- [ ] 3.2 Add the guests with their exports: a valid outline, an error of the guest, a trap, a loop without an end, a memory that grows, a call counter, a network request, a write of 10 MiB to standard output, and reads of the clock, of random bytes, of the environment, of the arguments and of a file through WASI; verify `moon build tests/extension-guests --target wasm --release` writes one module for each guest package.
- [ ] 3.3 Add the task script `scripts/extension-guests.mbtx` and the mise task `extension:guests`, which build the guests and write their bytes into a generated MoonBit file, and add the freshness check to `mise run validate`; verify `mise run validate` fails after a change of one guest and passes after `mise run extension:guests`.

## 4. The host (`pkgs/resource-extism`)

- [ ] 4.1 Create the module `moonrockz/resource-extism` in `pkgs/resource-extism` with `supported_targets = "native"`, the dependencies `moonrockz/extism@0.3.1` and `moonbitlang/x`, a README, and its entries in `moon.work`, `scripts/publish.mbtx` and `scripts/release.mbtx` (HOST-1); verify `moon check pkgs/resource-extism --target native --deny-warn` and `mise run validate` pass.
- [ ] 4.2 Implement the load: the size limit, the digest, the check of the module and of its imports, and the check of the enforced limits (LIM-2), with the answer of the set for each failure; add the scenarios of "Digest of a module", "Module that does not load" and "Limit that the engine does not enforce" to the suite of task 4.6; verify the suite passes.
- [ ] 4.3 Set the sandbox and the policy of BOX-1 and the clock and the random bytes of BOX-2; add the scenarios of "No capability of the machine" and "Fixed clock and fixed random bytes"; verify the suite passes.
- [ ] 4.4 Set the three limits of a call from `HostLimits` and the fixed limit of the kernel memory (LIM-1); add the scenarios of "Limits of a call" and "Default limits and accepted limits"; verify the suite passes.
- [ ] 4.5 Implement the call port: the map of each error of the host library to a call error, one instance for each load (INST-1), a new instance after a failed call and the stop after four (INST-2); add the scenarios of "Instance of a load", "Instance after a failed call", "Stop after four failed calls" and "Errors of a call"; verify the suite passes.
- [ ] 4.6 Add the Gherkin suite `tests/resource-extism-acceptance/` for the native target with the guests of group 3, and add it to `mise run test` and to the smoke tests of `.github/workflows/smoke-tests.yml` for Linux, Windows and macOS, because the C code of the engine is different on each system; verify `moon test tests/resource-extism-acceptance --target native --deny-warn` passes and `scripts/ci-scope.mbtx` still passes.

## 5. Declarations and the permit

- [ ] 5.1 Read `kb.extensions` in the configuration scope of `pkgs/okf/packs/settings.mbt` into `KbSettings`, with a `SettingProblem` for each wrong name, key and value (CFG-1), and keep the bundle scope without the key; add unit tests for each scenario of "Extension declarations" and for "Key in a bundle"; verify `moon test pkgs/okf/packs --deny-warn` passes on the four targets.
- [ ] 5.2 Keep `kb.extensions` out of the values that the command reads from the environment, as `workspace.mounts` is, and add the scenario "Environment variable" to `tests/cli-acceptance/`; verify `moon test tests/cli-acceptance --deny-warn` passes.
- [ ] 5.3 Read `extensions.project` in `apps/cli/settings` only from the system file, the user file and the environment, with the default `deny`, the warning for a wrong value and the warning for a project file or a local override file (TRUST-2); add each scenario of "Permit for the extensions of a project" that needs no load and of "Files that can set the permit" to `tests/cli-acceptance/`; verify the suite passes.
- [ ] 5.4 Add the pure function that says if a declaration is of a project, from the origins of its keys (TRUST-1), with unit tests for the two scenarios of "Declaration of a project", and add the law in `tests/cli-laws/` that a declaration with one or more keys from a project file or a local override file is never trusted; verify `moon test tests/cli-laws --deny-warn` passes.

## 6. Extensions of a rule plan (`pkgs/okf/packs`, `pkgs/okf/scoring`)

- [ ] 6.1 Give `RulePlan::merge` the set of extensions and the names that the caller found, with the default of an empty set, and record each used extension with its answer in the order of the names (PLAN-1); add unit tests for the scenarios of "Extensions that a rule plan uses"; verify `moon test pkgs/okf/packs --deny-warn` passes on the four targets.
- [ ] 6.2 Add the rule of the merge `extension-unavailable`, with one error finding on the configuration for each used extension that is unavailable or not declared; add the scenarios of "Extension of a rule plan that is unavailable" to `tests/okf-acceptance/`; verify `moon test tests/okf-acceptance --deny-warn` passes.
- [ ] 6.3 Make one rule problem that names the extension and no rule in each scorecard of such a plan, and give the finding no points; add unit tests for the scenarios of "Extensions of a rule plan that did not load"; verify `moon test pkgs/okf/scoring --deny-warn` passes on the four targets.
- [ ] 6.4 Add the law in `tests/okf-laws/` that a merge with a set of extensions and no used extension gives a rule plan, findings and scorecards that are equal to those of the same merge without a set; verify `moon test tests/okf-laws --deny-warn` passes.

## 7. The command

- [ ] 7.1 Add the host to the `Host` record of `apps/cli/command`, and add the steps of the diagram "From a declaration to a state" before the merge: collect the names, decide the permit, check the file with `check_policy_file` and the limit of 67108864 bytes, read the bytes, and call the host (TRUST-3, PLAN-1); add the scenarios of "File of an extension", "File of an extension that the command does not read" and "Extensions that the command loads" to `tests/cli-acceptance/` with a test double for the host; verify the suite passes on the four targets.
- [ ] 7.2 Move the code of the root package of `apps/cli` and its tests to the library package `apps/cli/shell` with the function `run`, make `apps/cli` the wasm entry without a host, and add the native entry `apps/cli/native` with the host (BIN-1); verify `moon check --deny-warn` passes for wasm and native, `moon test apps/cli --deny-warn` passes for the two targets, and `moon build apps/cli/native --target native --release` writes the program.
- [ ] 7.3 Change `scripts/browser.mbtx`, `scripts/build-glibc.mbtx`, `scripts/dist.mbtx` and `scripts/test-launch.mbtx` to build the native form from `apps/cli/native`, and name the new path in the README of `apps/cli`; verify `mise run test:scripts`, `mise run build:binary` and `mise run test:launch` pass, the last for the native form and the wasm form.
- [ ] 7.4 Add a launch scenario in `tests/launch-acceptance/` that `mission-control config show` prints a declared extension with its file of origin and prints no extension from the environment, and a scenario that `kb validate` reads no file of a declared extension that nothing uses; verify `mise run test:launch` passes.
- [ ] 7.5 Open the integration pull request of wave A as a draft when the native entry builds; verify that the CI job `binaries` builds the six release binaries with the engine, and that the release dry run of CI passes with the new module in the publish lists.

## 8. The server

- [ ] 8.1 Add the host to `ServeOptions` with the default of no host, give it from `apps/cli/shell`, and give no host from `apps/desktop-host` (BIN-1); verify `moon check --deny-warn` passes for each target of `pkgs/server`, and `moon check apps/desktop-host --target native` passes.
- [ ] 8.2 Read the declarations of a workspace from the committed project configuration as declarations of a project, read the permit with the trusted tiers of the server, read an extension file with the bounded read and the limit of 67108864 bytes, and load the used extensions again for each rule plan (INST-1); add tests in `pkgs/server/core` and `pkgs/server` for each scenario of "Extensions of a workspace", "Bounded read of an extension file" and "Extensions of each rule plan read", with a test double for the host; verify `moon test pkgs/server --deny-warn` passes for native and wasm.

## 9. Documents and integration

- [ ] 9.1 Write `docs/guides/extensions.md`: how to declare an extension, the permit and its risk, the limits, each reason of an unavailable extension and what to do for it, and the programs that have a host; add the module to `README.md` and `docs/guides/product-layout.md`, and add the guide to the table of `AGENTS.md`; verify `mise run lint` passes and each command of the guide runs as written.
- [ ] 9.2 Set `MISSION_CONTROL__EXTENSIONS__PROJECT=allow` in the launch scenarios that load an extension of a project, in `scripts/test-launch.mbtx` and not in the workflow file; verify `mise run test:launch` passes on a machine whose user file does not have the key.
- [ ] 9.3 Correct the paragraph about `foreign_library` on the native target in `.agents/skills/moonbit-agent-guide/references/advanced-moonbit-build.md`: MoonBit writes a static library there, the host calls `moonbit_init()` first, and `moon` writes no shared library. The owner asked for this correction in the exploration of issue #106; verify that `moon build --target native` of a `foreign_library` package prints the path of an `.a` or `.lib` file, and that `mise run lint` passes.
- [ ] 9.4 Run `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, `mise run test:launch` and `mise run build`; verify that each command passes.

## Workflow follow-up

- The launch scenarios of "Programs that have a host" need a use of an extension. They are in the tasks of `add-structure-provider-extensions`, which lands in the same wave.
- Follow AGENTS.md and SOFTWARE_FACTORY.md for the code review, the integration pull request of wave A, the archive and the release.
