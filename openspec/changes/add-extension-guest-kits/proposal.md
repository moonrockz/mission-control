# Proposal

## Why

The extension contract is a set of exports and JSON documents. A team that writes an extension by hand must write the exports, read and write the JSON, keep the wrapper form of each case, write no null, and count positions in code points. A fault in one of these gives a reply that Mission Control refuses, and the team finds it only at a run.

Example: the team of the repository `notes` has its ticket rules in a Scala library. Without a kit, the team writes the export `check_v1`, a reader for the request and a writer for the reply. With the Scala kit, the team writes one function from a typed request to a typed reply:

```scala
@JSExportTopLevel("check_v1")
def checkV1(): Int = check { request =>
  CheckReply(request.targets.getOrElse(Seq.empty).flatMap(part => ticketFinding(request.view, part)))
}
```

This change is the last change of landing wave B of the campaign of issue #106. It needs the three functions of the contract: the outline of wave A, and the classifier and the check of wave B.

## What Changes

- The repository gets a guest kit for TypeScript in `kits/typescript`, for Scala in `kits/scala` and for Python in `kits/python`. Each kit implements version 1 of the contract.
- Each kit has the types of the requests and the replies, one function for each export that takes a handler, and a report of an error of the handler as an error of the guest.
- The TypeScript kit and the Scala kit have functions that change a UTF-16 index into a code point index, because the positions of the contract count code points.
- The tests of each kit read the conformance fixtures of `kits/contract/v1/`.
- The repository gets one example extension, `release-notes`, in each of the three languages. The three modules give equal replies for the cases in `kits/examples/release-notes/cases/`.
- A new mise task builds the modules of the examples and runs them through the host. The smoke tests run it on Linux, on Windows and on macOS, and `ci-ok` needs the results for Linux and Windows.
- The guide of the extensions gets a section for each language.

Limits of this change, stated plainly:

- A team gets a kit by a copy of its folder at a release tag. This change does not publish a kit to npm, Maven Central or PyPI. A publication cannot be undone, and it needs accounts that only the owner has.
- The build tool of the Python kit, `extism-py`, has no released build for Windows. Its last release, 0.1.5, is from 2025-04-16 and has builds for Linux x64 and for macOS. So the pinned tools cannot build a Python module on Windows, for a developer of this repository and for a team. A build of the tool from its source is possible and is not a part of this change. The types and the unit tests of the Python kit run on each system. This conflicts with the rule of `CODING_STANDARDS.md` that a tool pin has a build for each system of a developer. The design proposes one narrow exception to that rule, and the owner decides it before the first Python task starts.
- No one ran `extism-py` for this change. The first task of the Python group proves it on Linux before any other Python task.

Out of scope:

- A publication of a kit to a package registry.
- A kit for MoonBit. The guests of the tests are MoonBit packages that import the host functions directly, and the kit `extism/moonbit-pdk@0.47.12` does not install with the pinned toolchain.
- A kit for Scala on the JVM or with Scala Native. The Scala kit is for Scala.js.
- A kit that makes a component of the WebAssembly component model. That needs a different engine, which is a later exploration.
- A project template or a command that makes a new extension.

## Capabilities

### New Capabilities

- `resource/extension-kits`: the guest kits for TypeScript, Scala and Python: the function for each export, the encoding of a reply, the errors, the positions in code points, the tests with the conformance fixtures, the example extension and the systems that build a module.

### Modified Capabilities

None.

## Tracking

- Campaign: GitHub issue #106, "Campaign: extensions in other languages (Scala, TypeScript, Python)". This change is in landing wave B, after `add-classifier-extensions` and `add-check-extensions`.
- The campaign has no Beads issue. Issue #106 is the record of the wave plan and of each decision.

## Impact

- No change to a published MoonBit module. The kits are source folders in `kits/`, and no release of a registry has them.
- New folders `kits/typescript`, `kits/scala`, `kits/python` and `kits/examples/release-notes`.
- New task scripts `scripts/extension-kits.mbtx` and the mise tasks `extension:kits` and `test:extension-kits`. `mise run check` runs the test task.
- New tool pins for the tasks: `github:extism/js-pdk` 1.7.0, `scala-cli`, `npm:typescript`, and `github:extism/python-pdk` 0.1.5 for Linux and macOS only. Binaryen, Bun, Node.js, uv and the JDK have a pin already, and the two new tasks name the ones that they need.
- `.github/workflows/smoke-tests.yml`: the new job `test-extension-kits`, on each system of the smoke tests. `ci.yml` and the list of `ci-ok` do not change. The Release workflow runs the smoke tests again, so it also runs this job.
- `CODING_STANDARDS.md`, section 6: one exception to the rule for a tool pin, if the owner agrees. `.agents/skills/code-review/SKILL.md` states the same rule and gets the same exception.
- Tests: the unit tests of each kit in its language, and the native suite `tests/extension-kits-acceptance/`, which loads each module through `moonrockz/resource-extism`.
- Documents: `docs/guides/extensions.md`, a README in each kit folder, and `AGENTS.md` for the new task and the new job of the smoke tests.
