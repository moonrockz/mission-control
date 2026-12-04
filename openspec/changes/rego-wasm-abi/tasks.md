# Tasks

The beads epic is `moonbase-dei`.

## 1. Trial with a stop point

Beads issue: `moonbase-dei.1`

Stop after this group and report the results. Change the design before more work when the module does not run in Node.js or in the compiler mode of Endive, when the module has more than 600 KB after `wasm-opt`, or when an SDK refuses the module for a reason that the bundler cannot correct.

- [x] 1.1 Make a trial package for `wasm-gc` below `.dev/` with the 23 exports, the `env` imports and the engine. The functions that `loadPolicy`, `setData` and `evaluate` use must work for one fixed policy. Verify with `wasm-tools print` that the module has the imports and exports of the spec `rego/wasm-abi`, except the two globals.
- [x] 1.2 Add the payload, the two globals and the smaller export list with a trial script, and process the module with `wasm-merge` and `wasm-opt`. Verify that no import outside `env` is left, and record the size before and after, with and without gzip.
- [x] 1.3 Run the module with the npm SDK 1.10.0 in Node.js, and in Chromium, Firefox and WebKit. Verify that `evaluate` gives `[{"result": true}]` for `demo/allow`, and record the versions that work.
- [x] 1.4 Run the module with the Java SDK 2.1.1 and Endive 1.2.0 and 1.3.0, with the compiler and with the interpreter, with and without an input. Verify the same result, and record the time of the start and of one evaluation. Make a small example of the `null structure reference` failure for the module without `wasm-opt`.
- [x] 1.5 Record the steps in one second and the recursion depth that works in each host. Verify that the default budget of 10,000,000 steps is acceptable, or change it in the spec `rego/wasm-bundle`.
- [x] 1.6 Update the observed facts in `design.md` and report the result against the stop conditions. Verify with `openspec validate rego-wasm-abi --strict`, and continue only after the user accepts the result.

## 2. Prepared policy

Beads issue: `moonbase-dei.2`

- [x] 2.1 Make the largest step budget stop an evaluation in `pkgs/rego/vm`. Verify with a test beside the package for the counter at 2,147,483,647, and with the current tests of the budget.
- [x] 2.2 Write characters above U+FFFF in `Value::to_json_string` and `Value::format_rego` in `pkgs/rego/value`. Verify with tests on four targets for one such character in a string and in an object key, and for half of a surrogate pair.
- [x] 2.3 Add `pkgs/rego/policy` with the types for entrypoints, entrypoint IDs, arities and host builtins. Verify with unit tests on four targets on each side of each limit.
- [x] 2.4 Add the plan walk that lists the used host builtins. Verify with a test for each place in a plan that can call a builtin, and with a law that the list has the declared names that a rule calls.
- [x] 2.5 Add `PreparedPolicy` with the checks of the entrypoints and the one `evaluate` function. Verify with Gherkin scenarios in `tests/rego-wasm-acceptance/` for each scenario of the spec `rego/prepared-policy`.
- [x] 2.6 Add a law in `tests/rego-wasm-laws/` that `evaluate` gives the same value as `eval_rule` for the same path, input, data and budget. Verify on four targets with a fixed seed.
- [x] 2.7 Describe the prepared policy in `pkgs/rego/README.mbt.md`, and correct its text about `with_builtins`, which has no effect on an evaluation. Verify that the examples run with `moon test`.

## 3. ABI layer

Beads issue: `moonbase-dei.3`

- [x] 3.1 Add `pkgs/rego/abi` with the traits for the memory and the host, the arena and the value table. Verify with unit tests for the reset, the growth, a full memory and an address without a value, and with a law that compares the values of the module with a simple model for random operations.
- [x] 3.2 Add the parser for `opa_value_parse` and the writer for `opa_json_dump`. Verify with the texts of the spec `rego/wasm-abi`, and with a law that each generated value is equal after a dump and a parse.
- [x] 3.3 Add the contexts, `eval`, `opa_eval`, the two tables and the result sets. Verify with scenarios that repeat the calls of the npm SDK and of the Java SDK in their order, also `evaluate()` without an input and an input over old values.
- [x] 3.4 Add the calls of host builtins, with calls of the host into the module, and the errors with `opa_abort`. Verify with a fake host that loads a value during a builtin, one that fails, and an evaluation after an error.
- [x] 3.5 Add `opa_value_add_path`, `opa_value_remove_path` and the free functions. Verify with each scenario of the spec, and with a law that an add and a remove of a new key give the same document.

## 4. Engine module

Beads issue: `moonbase-dei.4`

- [x] 4.1 Add `pkgs/rego/wasm` with the imports, the exports, the stash functions that do nothing, and the start function, and with the reason for its target limit in `moon.pkg`. Verify with `moon build --target wasm-gc`, and that `mise run test` and `mise run lint` pass on the other targets.
- [x] 4.2 Pin Binaryen with mise and add `scripts/rego-engine.mbtx` with the task `mise run rego:engine`. Verify with script tests that it stops for an import outside `env`, for a missing export, and for a module above the size limit.
- [x] 4.3 Name the tool and the task in `AGENTS.md`. Verify that the documented command gives the same bytes two times on one computer.

## 5. Bundler

Beads issue: `moonbase-dei.5`

- [x] 5.1 Add the payload format with its writer and reader. Verify with a law that each generated payload is equal after a write and a read, and with unit tests for a short payload and another version.
- [x] 5.2 Add the reader and writer for Wasm sections and the engine module check. Verify with tests for a module of `opa build`, a damaged module, and an engine with another payload version.
- [x] 5.3 Add the bundler with the default budget and the size of the first memory. Verify with the scenarios of the spec `rego/wasm-bundle`, with equal bytes on four targets, and with `WebAssembly.compile` in Node.js for the result.
- [x] 5.4 Write the guide `docs/guides/rego-wasm.md` with a bundle, a Node.js host and a Java host, the necessary host versions, the differences from OPA and the limits from the design. Verify that the commands and the programs of the guide run as they are written.

## 6. SDK acceptance

Beads issue: `moonbase-dei.6`

- [x] 6.1 Add the case files and the comparison of results with sets. Verify with tests of the comparison for a set in another order, an array in another order and different number texts.
- [x] 6.2 Add the npm SDK and the harness without an SDK, with pinned versions, and the task `mise run test:rego-wasm`. Verify that each case is equal for the bundler and `opa build` 1.23.0 in Node.js, and that each known difference has its own case.
- [x] 6.3 Pin a JDK with mise and add the Java SDK with checksums for its files. Verify that each case is equal with the compiler and with the interpreter.
- [x] 6.4 Add the cases to `mise run test:browser`. Verify in headless Chromium, Firefox and WebKit.
- [x] 6.5 Add the task to `mise run check` and to CI. Verify that a wrong result in one case makes the CI job fail.

## 7. Release

Beads issue: `moonbase-dei.7`

- [x] 7.1 Build the engine module in `.github/workflows/release.yml` and add it with its checksum to the files of the release. Verify with a manual run with `dry_run`, and with the script tests of the release files.
- [x] 7.2 Check the released engine module in the job `smoke-engine` with one bundle and one evaluation in Node.js. Verify that the job fails for a damaged file.
- [x] 7.3 Run `mise run check`, `mise run test:browser` and `openspec validate --all --strict` for the complete change. Verify that all pass.

## Workflow follow-up

- Archive the change after the review and the merge of all groups.
- The first release with the engine module needs the approval of the user.
