# Design

## Context

See [proposal.md](proposal.md) for the motivation. The contract, the host and the three functions of an extension come from the five earlier changes of the campaign. This change adds no behavior to Mission Control. It adds source folders for the authors of extensions, and the tests that keep these folders correct.

Facts that the author checked with a tool on 2026-12-09, on Windows ARM64 with the x64 toolchain:

- A Scala.js program, linked as one CommonJS file and built with `extism-js`, gave a module of 3.8 MB that the host `moonrockz/extism@0.3.1` loads in 233 ms and calls in 17 ms for each call. Its export is `exports.classify = function () { Host.outputString(f(Host.inputString())); return 0 }`.
- `gh release view v1.7.0 -R extism/js-pdk` lists a build of `extism-js` for Linux, macOS and Windows, each for x64 and ARM64. The binary of that release prints `extism-js 1.6.1` for its version, so a script cannot compare the printed version with the pin.
- `gh release view v0.1.5 -R extism/python-pdk` lists a build of `extism-py` for Linux x64, macOS x64 and macOS ARM64, and no other build. The release is from 2025-04-16, and `mise ls-remote github:extism/python-pdk` shows no later version.
- `mise registry` has `scala-cli` (`github:VirtusLab/scala-cli`). The configuration has Bun and Node.js as tools of the project, and Binaryen, uv and a JDK only as tools of single tasks.
- `moon add extism/moonbit-pdk@0.47.12` fails with the pinned toolchain.

Facts that the adversarial review found, each with the task that proves it in this repository:

- The archive of `extism-py` has the program and a folder `share/extism-py` with the WASI files that a build needs. The program looks for that folder in the home folder of the user unless `EXTISM_PYTHON_WASI_DEPS_DIR` names it (task 5.1).
- `extism-py` makes an export only from a function at the top level of the module that has the mark `@extism.plugin_fn`. A value that a function call returns is not an export (task 5.1).
- The module `extism` that a guest imports exists only inside `extism-py`. The package `extism` of PyPI is the host library, and it is a different module (task 5.3).
- mise installs the ARM64 build of `scala-cli` on Windows ARM64, and not the x64 build (task 1.2).
- `bun test` does not check types (task 2.1).

Facts that task 1.2 and the work on the kits found, on Windows ARM64 with the x64 toolchain:

- `bun build --format=cjs` writes one CommonJS file that `extism-js` accepts. The module of the TypeScript example has 2.5 MB.
- A CommonJS file that Scala.js links does not load in `extism-js` 1.7.0: the build answers "exports is not defined", also after `bun build` made a CommonJS file from it. The first proof had a prefix that a person wrote by hand. An ES module that Scala.js links, which `bun build` then makes a CommonJS file from, loads. The module of the Scala example has 5.0 MB.
- The release of `extism-js` for Windows is one file without a file extension, and mise installs it with that name. Windows starts no such file, and `mise which` does not find it.
- `scala-cli` 1.19.0 on Windows ARM64 is the ARM64 build. It has no native build of the Scala.js linker for that system, tries a download that fails, and then runs the linker on the JDK. The option `--js-cli-on-jvm` runs the linker on the JDK on each system, with no download of a second program.
- `scala-cli package` does not make the folder of its output.

Facts that no one checked, each with the task that checks it:

- `extism-py` builds a module that `moonrockz/extism` loads, and that module answers within the default limits (task 5.1). A guess: the module has more than 10 MB, because it has the Python interpreter.
- `scala-cli` links Scala.js with the pinned JDK on Linux and on macOS (task 4.5, in the job `test-extension-kits`).

## Goals / Non-Goals

**Goals:**

- A handler is a function from a typed request to a typed reply, in each of the three languages.
- A kit that is wrong fails a test of this repository, and not a run of a team.
- One contract, one set of fixtures: a new case of the contract reaches each kit with no change of a test.
- An honest record of what a Windows machine can build.

**Non-Goals:**

- A publication to a package registry.
- A kit for a language or a runtime that the proposal lists as out of scope.
- A build system for the extension of a team. Each kit shows one build command.

## Decisions

The worked example is the extension `release-notes`, which gives the outline of the text `Fixes\nNo crash on start.`, the facts of `release-note-fixes` and the findings of `release-note-fix-has-ticket`.

#### From a handler to a module

```mermaid
flowchart LR
    Handler["Handler of the team<br/>(TypeScript, Scala or Python)"] --> Kit["Guest kit<br/>types, export function, encoding"]
    Kit --> Pdk["Extism kit of the language<br/>extism-js or extism-py"]
    Pdk --> Module["Module release-notes.wasm"]
    Fixtures["kits/contract/v1/"] -.unit tests.-> Kit
    Cases["kits/examples/release-notes/cases/"] -.host tests.-> Module
```

The [From a handler to a module](#from-a-handler-to-a-module) diagram shows the two test levels. The unit tests run in the language of the kit and need no engine. The host tests run the built module through the host of the product.

### KIT-1. A kit is one source folder with no dependency of its own

A kit folder has the types, the three export functions, the code point functions, its unit tests and a README. It imports only the Extism kit of its language. A team copies the folder at a release tag.

Cost: a team gets a correction by a new copy, and no tool tells the team that its copy is old. The header of each file names the contract version, and the README tells the team to write the release tag in its copy, so a person can compare. The first form of this design put the release into each header. That number would change in each file at each release, which is a new step of the release for a value that the tag already gives.

Alternative: packages on npm, Maven Central and PyPI. A publication cannot be undone, each registry needs an account and a name of the owner, and the release workflow needs three new steps with secrets. It is a follow-up that the owner decides.

### KIT-2. An export is a wrapper of a handler

The author writes the export, and the kit gives its body:

```typescript
import { outline } from "./kit/outline";
export const outline_v1 = outline((request) => ({ parts: partsOf(request.text) }));
```

The wrapper reads the request, calls the handler, writes the reply and returns the result code of Extism. An extension that does not use a wrapper has no such export, so Mission Control reports "no export" for it and not an error of a handler.

The Python form is different, because `extism-py` makes an export only from a marked function at the top level of the module:

```python
import extism
from kit import outline

@extism.plugin_fn
def outline_v1():
    outline(lambda request: Outline(parts=parts_of(request.text)))
```

The author writes the mark and the name, and the kit function does the read, the call and the write. The first form of this design gave Python the same form as TypeScript, with a value that a function call returns, and that form makes no export.

The Python kit imports `extism` in one module only, `kit/_host.py`, with the two functions for the input and the output. The unit tests put a stand-in in the place of that module, because the tests run in a normal Python and the module `extism` of a guest does not exist there. A test checks that the stand-in and `kit/_host.py` have the same function names.

Alternative: a function `register` that makes all three exports. The module of each extension would then have the three exports, and a call of a function that the team did not write would be an error of the guest, which is a less clear report.

### KIT-3. The types of a kit make a reply that is not valid hard to write

Each kit has one type for each object of the contract, and an optional field for each optional key. The writer leaves out an absent field and never writes null. A union is a tagged type of the language: a discriminated union in TypeScript, an `enum` in Scala, a set of frozen dataclasses in Python. The writer gives the wrapper form.

The writer takes each key of the contract from the value by its name, and it does not copy a value as it is. A value with one more property, which TypeScript and Python allow at run time, thus gives a reply without that property. The first form of the requirement said that the types do not let a handler return an unknown key. No type of TypeScript or Python can promise that, so the requirement now states what the writer writes, and each kit has a unit test for it.

The TypeScript kit has a pin for the TypeScript compiler, and its tests run `tsc --noEmit` before `bun test`, because `bun test` removes the types and checks none.

A kit does not check the rules of the outline or the limits of a reply. Mission Control checks them, and one check in one place cannot disagree with itself. The guide says which rules a handler must keep.

### KIT-4. Positions count code points, and two kits change the index

A text of JavaScript and a text of Scala.js count UTF-16 code units. The contract counts code points. The two kits have `codePointIndex(text, utf16Index)` and `sliceCodePoints(text, start, end)`. A text of Python counts code points.

The request has no surrogate that is not in a pair, because the contract writes U+FFFD in its place. So the function for the index has two error cases: an index in the middle of a pair, and an index outside the text.

### KIT-5. The fixtures of the contract are the unit tests of a kit

Each kit has one test that lists the files of `kits/contract/v1/` at the time of the test, so a new fixture needs no new test. The comparison is by JSON value, because the contract fixes the bytes of a request and not the key order of a reply.

A fixture has the keys `request`, `reply` or `reply_base64`, `expected` and, for some, `limits` (FIX-1 of the contract change). A kit reads `request`, and it reads `reply` when the expected result is not an error. From `expected`, a kit reads only whether the result is an error. A fixture with `reply_base64` has bytes that a guest cannot write as a text, such as bytes that are not UTF-8 or a nesting of 2,000,000 levels, and it tests the reader of Mission Control and not a kit.

Runners: `tsc --noEmit` and `bun test` for TypeScript, `scala-cli test` with the Scala.js platform and Node.js for Scala, and `uv run python -m unittest` for Python. Each has a pin already or gets one in this change.

### KIT-6. One example in three languages, with shared cases

The folder `kits/examples/release-notes/` has `typescript/`, `scala/`, `python/` and `cases/`. A case file has the name of the export, the request and the expected reply. The cases cover the three exports, a text with a character outside the basic plane, an empty text, and a request that makes the handler raise an error.

The suite also has a guest of its own, `tests/extension-kits-acceptance/guests/outline-only`: an extension that uses only the outline function of the TypeScript kit, with the outline handler of the example. The task builds its module with the example modules, and the scenario "Extension with one function" expects the cause "no export" for the other two exports.

The writer of a kit stops with an error that names the key for a value that would be null in the JSON document: a number of TypeScript that is not a whole number, such as `NaN`, and a text of Scala that is null. The export function reports it as an error of the guest. The code review found that the first writers wrote null for these values.

The suite `tests/extension-kits-acceptance/` is native. It reads each module file, loads it through `moonrockz/resource-extism` with the default limits, calls each case and reads the reply with the reader of Mission Control. It then compares the reply with the expected reply as a JSON value. It runs the cases in two orders through two instances, which is the test that an export is a function of its request.

The modules are not in the repository. The module of the TypeScript example has 2.5 MB and the module of the Scala example has 5.0 MB, and their bytes change with each version of a tool. The task builds them into `_build/extension-kits/`.

### TASK-1. One script builds and tests, and the smoke tests run it on each system

`scripts/extension-kits.mbtx` has two commands. `build` writes the module of each language. `test` runs the unit tests of each kit, then `build`, then the native suite with the folder of the modules in the variable `MISSION_CONTROL_TEST_EXTENSION_KITS`, as the launch suite gets its programs. The mise tasks are `extension:kits` and `test:extension-kits`.

The build of the Scala example has three steps: `scala-cli` links an ES module, `bun build` makes one CommonJS file from it, and `extism-js` makes the module. On Windows, the script copies `extism-js` to a file with the ending `.exe` in `_build/extension-kits/tools/` and runs the copy. The script runs `scala-cli` with `--server=false`, so a run leaves no process, and with `--js-cli-on-jvm`, so the linker is the same program on each system.

Each of the two tasks names its tools in its own `tools` entry: `extism-js`, `scala-cli`, the TypeScript compiler, Binaryen and the JDK. The Python group adds uv and, on Linux and macOS, `extism-py`. Binaryen, uv and the JDK are tools of other single tasks today, and a task does not get the tools of a different task.

`mise run test` does not run the suite, as it does not run the launch scenarios: the suite needs tools of three languages. `mise run check` runs it.

The workflow `.github/workflows/smoke-tests.yml` gets the job `test-extension-kits`, with the list of systems of the workflow. CI calls that workflow for Linux and Windows in `smoke-tests`, which `ci-ok` needs, and for macOS in `smoke-tests-macos`, which does not stop a merge. `ci.yml` gets no new job, so the list of `ci-ok` and the test of that list in `scripts/ci-scope.mbtx` do not change.

The first form of this design had one job on Linux. The requirement "Systems that build a module" promises a build on three systems, and the cross-platform rules of `CODING_STANDARDS.md` say that a capability is verified on each system where it is claimed. A job on Linux alone leaves the Scala and TypeScript builds on Windows with no result. The adversarial review found this.

The job has a step that keeps the store of Coursier between runs. The setup action does not keep it. The two kits have no npm dependency, so Bun has no store to keep, and the store of uv comes with the Python group.

On Linux and macOS the job uses the setup action with the task tools. The setup action does not run on Windows. There, the job gets MoonBit from its own action, as the launch job does, and mise from `jdx/mise-action`. The task then installs its tools. The variable `MISE_DISABLE_TOOLS` keeps the MoonBit of mise away, because its archive has no core library.

### TOOL-1. The tools of the TypeScript and Scala kits have a build for each system

`extism-js` 1.7.0 has a build for each system of a developer. `scala-cli` has builds for Linux, macOS and Windows on x64 and on ARM64, and mise installs the ARM64 build on Windows ARM64. The TypeScript compiler is the package `npm:typescript`, which runs on Node.js. Binaryen, which `extism-js` needs, has a build for each system. Task 1.2 runs both builds on Windows and on Linux before the kits are written, and it records which build of `scala-cli` runs on Windows ARM64.

### TOOL-2. The Python tool has no released build for Windows, and the rule for a tool pin gets one exception

**Decision of the owner, 2026-12-09 (issue #106): option 1, no Python kit.** Mission Control loads an extension only as a WebAssembly module, so a native path for Python is not an option either. The Python text in the other decisions of this design is the proposal that the owner did not take: the change has no Python requirement, no Python task and no exception to the rule for a tool pin.

`CODING_STANDARDS.md`, section 6, says that a tool pin has a build for each system of a developer. `extism-py` has no released build for Windows. A person can build the tool from its source on Windows, and that is not a tool pin. The options are:

1. No Python kit in this campaign.
2. A Python kit whose module is built only on Linux and macOS, with a named skip on Windows.
3. A different route from Python to a module. The author knows none for this host: `componentize-py` makes a component, which the Extism host does not load.

This design proposes option 2, with this added sentence in the rule: "A tool of a guest kit that has no build for one system can have a pin when its task reports a named skip on that system and a CI job that `ci-ok` needs gives the result."

The pin has the field `os = ["linux", "macos"]`, so `mise install` on Windows does not try to install the tool and does not fail. The script sets `EXTISM_PYTHON_WASI_DEPS_DIR` to the folder `share/extism-py` of the mise install for each call of the tool. It writes nothing into the home folder of the user.

Cost: the owner of this repository works on Windows and cannot build or run the Python module there with the pinned tools. A fault of the Python example shows first in CI. The tool had no release for 20 months, so a fault in it can stay.

This is a change of a rule of the owner, and the author made the proposal while the owner was away. The Python tasks are the last group, and its first task is the decision of the owner. If the owner chooses option 1, an update of this change removes the Python requirements and group 5, and no other group changes.

The first plan was a Python kit with only a proof on Linux. The plan changed when the author read the rule for a tool pin.

### DOC-1. The guide has one section for each language

`docs/guides/extensions.md` gets "Write an extension in TypeScript", "in Scala" and "in Python". Each has the copy of the kit, a handler, the build command, the declaration in the configuration and the permit. The Python section says first that the pinned tool has no build for Windows, so a team on Windows builds the module in CI or on Linux.

The guide states the rule that an export is a function of its request: the host keeps one instance for the calls of one rule layer of a rule plan, so a value that a handler keeps between calls can change a result.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| `extism-py` does not build a module that the host loads, or the module is above a default limit. | Task 5.1 proves it before any other Python task. A failed proof removes the Python kit by an update of this change, and issue #106 records it. |
| The tool of the Python kit gets no more releases. | The pin is exact. The contract does not depend on the tool, and a different route replaces only the build command of the kit. |
| A copy of a kit in a repository of a team is old. | KIT-1: each file names the contract version, and the README tells the team to write the release tag in its copy. A package in a registry is a follow-up. |
| The new CI job is slow or fails for a reason of a registry (npm, Maven Central, PyPI). | The job has a time limit of 20 minutes. Task 1.2 measures a run with empty stores, and the job keeps the store of Coursier between runs (TASK-1). |
| The job adds a failure on Windows that is not a fault of the product. | It runs in the smoke tests, which CI needs for Linux and Windows. A failure there stops a merge, as each smoke test does. Task 1.2 proves the two builds on Windows before the job exists. |
| The Release workflow runs the smoke tests for macOS and Windows again, so a failure of this job stops a publication. | Stated. The job has no network call after its tools and packages are in the stores, and a failure of a registry is a reason to run the job again. |
| The stand-in for the module `extism` in the Python unit tests differs from the real module. | KIT-2: one small module has each use of `extism`, a test compares the names, and the host suite runs the built module on Linux and macOS. |
| The three examples drift, and one is tested less. | KIT-6: one set of cases and one suite for the three modules. |
| A handler in JavaScript is slow for a large document. | The measurement of the classifier change (its task 1.2) gives the numbers. The guide states them. |
| A team thinks that a kit checks the outline rules. | KIT-3 and the guide: Mission Control checks them, and the finding names the rule. |

## Migration Plan

No migration. No existing file or format changes. A removal of this change removes the folders, the tasks and the job of the smoke tests, and no code of the product depends on them.

## Open Questions

- None. The owner decided TOOL-2 on 2026-12-09: no Python kit.
- Does the owner want packages in the registries, and under which names? This needs accounts for npm, Maven Central and PyPI.
