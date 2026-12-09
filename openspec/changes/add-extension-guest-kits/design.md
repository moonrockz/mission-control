# Design

## Context

See [proposal.md](proposal.md) for the motivation. The contract, the host and the three functions of an extension come from the five earlier changes of the campaign. This change adds no behavior to Mission Control. It adds source folders for the authors of extensions, and the tests that keep these folders correct.

Facts that I checked with a tool on 2026-12-09, on Windows ARM64 with the x64 toolchain:

- A Scala.js program, linked as one CommonJS file and built with `extism-js`, gave a module of 3.8 MB that the host `moonrockz/extism@0.3.1` loads in 233 ms and calls in 17 ms for each call. Its export is `exports.classify = function () { Host.outputString(f(Host.inputString())); return 0 }`.
- `gh release view v1.7.0 -R extism/js-pdk` lists a build of `extism-js` for Linux, macOS and Windows, each for x64 and ARM64.
- `gh release view v0.1.5 -R extism/python-pdk` lists a build of `extism-py` for Linux x64, macOS x64 and macOS ARM64, and no other build. The release is from 2025-04-16, and `mise ls-remote github:extism/python-pdk` shows no later version.
- `mise registry` has `scala-cli` (`github:VirtusLab/scala-cli`), and the configuration has pins for Bun, Node.js, Binaryen, uv and a JDK.
- `moon add extism/moonbit-pdk@0.47.12` fails with the pinned toolchain.

Facts that I did not check, each with the task that checks it:

- `extism-py` builds a module that `moonrockz/extism` loads, and that module answers within the default limits (task 5.1). A guess: the module has more than 10 MB, because it has the Python interpreter.
- `bun build` writes one CommonJS file that `extism-js` accepts (task 2.1).
- `scala-cli` links Scala.js with the pinned JDK on each system of a developer (task 3.1).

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

Cost: a team gets a correction by a new copy, and no tool tells the team that its copy is old. The header of each file names the contract version and the release, so a person can compare.

Alternative: packages on npm, Maven Central and PyPI. A publication cannot be undone, each registry needs an account and a name of the owner, and the release workflow needs three new steps with secrets. It is a follow-up that the owner decides.

### KIT-2. An export is a wrapper of a handler

The author writes the export, and the kit gives its body:

```typescript
import { outline } from "./kit/outline";
export const outline_v1 = outline((request) => ({ parts: partsOf(request.text) }));
```

The wrapper reads the request, calls the handler, writes the reply and returns the result code of Extism. An extension that does not use a wrapper has no such export, so Mission Control reports "no export" for it and not an error of a handler.

Alternative: a function `register` that makes all three exports. The module of each extension would then have the three exports, and a call of a function that the team did not write would be an error of the guest, which is a less clear report.

### KIT-3. The types of a kit make a reply that is not valid hard to write

Each kit has one type for each object of the contract, and an optional field for each optional key. The writer leaves out an absent field and never writes null. A union is a tagged type of the language: a discriminated union in TypeScript, an `enum` in Scala, a set of frozen dataclasses in Python. The writer gives the wrapper form.

A kit does not check the rules of the outline or the limits of a reply. Mission Control checks them, and one check in one place cannot disagree with itself. The guide says which rules a handler must keep.

### KIT-4. Positions count code points, and two kits change the index

A text of JavaScript and a text of Scala.js count UTF-16 code units. The contract counts code points. The two kits have `codePointIndex(text, utf16Index)` and `sliceCodePoints(text, start, end)`. A text of Python counts code points.

The request has no surrogate that is not in a pair, because the contract writes U+FFFD in its place. So the function for the index has one error case: an index in the middle of a pair.

### KIT-5. The fixtures of the contract are the unit tests of a kit

Each kit has one test that lists the files of `kits/contract/v1/` at the time of the test, so a new fixture needs no new test. The comparison is by JSON value, because the contract fixes the bytes of a request and not the key order of a reply.

Runners: `bun test` for TypeScript, `scala-cli test` with the Scala.js platform and Node.js for Scala, and `uv run python -m unittest` for Python. Each has a pin already or gets one in this change.

### KIT-6. One example in three languages, with shared cases

The folder `kits/examples/release-notes/` has `typescript/`, `scala/`, `python/` and `cases/`. A case file has the name of the export, the request and the expected reply. The cases cover the three exports, a text with a character outside the basic plane, an empty text, and a request that makes the handler raise an error.

The suite `tests/extension-kits-acceptance/` is native. It reads each module file, loads it through `moonrockz/resource-extism` with the default limits, calls each case and reads the reply with the reader of Mission Control. It then compares the reply with the expected reply as a JSON value. It runs the cases in two orders through two instances, which is the test that an export is a function of its request.

The modules are not in the repository. A JavaScript module has 3.8 MB, and its bytes change with each version of a tool. The task builds them into `_build/extension-kits/`.

### TASK-1. One script builds and tests, and one CI job runs it

`scripts/extension-kits.mbtx` has two commands. `build` writes the three modules. `test` runs the unit tests of each kit, then `build`, then the native suite with the folder of the modules as an argument. The mise tasks are `extension:kits` and `test:extension-kits`.

`mise run test` does not run the suite, as it does not run the launch scenarios: the suite needs tools of three languages. `mise run check` runs it. The CI job `test-extension-kits` runs on Linux, and `ci-ok` needs it.

### TOOL-1. The tools of the TypeScript and Scala kits have a build for each system

`extism-js` 1.7.0 has a build for each system of a developer. `scala-cli` has builds for Linux, macOS and Windows on x64, and Windows ARM64 runs the x64 build, as it does for MoonBit. Binaryen, which `extism-js` needs, has a pin. Task 1.2 runs both builds on Windows and on Linux before the kits are written.

### TOOL-2. The Python tool has no build for Windows, and the rule for a tool pin gets one exception

`CODING_STANDARDS.md`, section 6, says that a tool pin has a build for each system of a developer. `extism-py` has none for Windows. I see three options:

1. No Python kit in this campaign.
2. A Python kit whose module is built only on Linux and macOS, with a named skip on Windows.
3. A different route from Python to a module. I know none for this host: `componentize-py` makes a component, which the Extism host does not load.

I propose option 2, with this added sentence in the rule: "A tool of a guest kit that has no build for one system can have a pin when its task reports a named skip on that system and a CI job that `ci-ok` needs gives the result."

Cost: the owner of this repository works on Windows and cannot build or run the Python module there. A fault of the Python example shows first in CI. The tool had no release for 20 months, so a fault in it can stay.

This is a change of a rule of the owner, and I made the proposal while the owner was away. The Python tasks are the last group, and its first task is the decision of the owner. If the owner chooses option 1, an update of this change removes the Python requirements and group 5, and no other group changes.

At first I planned the Python kit with only a proof on Linux. I changed the plan when I read the rule for a tool pin.

### DOC-1. The guide has one section for each language

`docs/guides/extensions.md` gets "Write an extension in TypeScript", "in Scala" and "in Python". Each has the copy of the kit, a handler, the build command, the declaration in the configuration and the permit. The Python section says first that a module cannot be built on Windows.

The guide states the rule that an export is a function of its request: the host keeps one instance for the calls of a rule plan, so a value that a handler keeps between calls can change a result.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| `extism-py` does not build a module that the host loads, or the module is above a default limit. | Task 5.1 proves it before any other Python task. A failed proof removes the Python kit by an update of this change, and issue #106 records it. |
| The tool of the Python kit gets no more releases. | The pin is exact. The contract does not depend on the tool, and a different route replaces only the build command of the kit. |
| A copy of a kit in a repository of a team is old. | KIT-1: each file names the contract version and the release. A package in a registry is a follow-up. |
| The new CI job is slow or fails for a reason of a registry (npm, Maven Central, PyPI). | The job has a time limit of 20 minutes. Task 1.2 measures a run with empty caches, and the job uses the caches of the setup action. |
| The three examples drift, and one is tested less. | KIT-6: one set of cases and one suite for the three modules. |
| A handler in JavaScript is slow for a large document. | The measurement of the classifier change (its task 1.2) gives the numbers. The guide states them. |
| A team thinks that a kit checks the outline rules. | KIT-3 and the guide: Mission Control checks them, and the finding names the rule. |

## Migration Plan

No migration. No existing file or format changes. A removal of this change removes the folders, the tasks and the CI job, and no code of the product depends on them.

## Open Questions

- Does the owner agree to the exception of TOOL-2, or does the Python kit wait?
- Does the owner want packages in the registries, and under which names? This needs accounts for npm, Maven Central and PyPI.
