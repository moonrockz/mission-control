# Tasks

Tracking: GitHub issue #106, landing wave A. The campaign has no Beads issue.

## 1. Adversarial review

- [x] 1.1 Get an adversarial review of this change from an agent with a new context and a different model, correct each finding, and record the reviewer, the revision, each finding and the evidence that closed it in issue #106; verify that the record is in the issue and that `mise run validate:openspec` passes.

## 2. Names, call port, call errors and the set of extensions (`pkgs/resource/extension`)

- [x] 2.1 Create the package `pkgs/resource/extension` with imports of `moonrockz/resource/view` and `moonrockz/resource/text` only and no target restriction (PKG-1); verify `moon check --deny-warn` passes for the targets wasm, wasm-gc, js and native.
- [x] 2.2 Add `ExtensionName` with a smart constructor and a typed error, with unit tests for each text of the scenarios "Valid name" and "Refused texts"; verify `moon test pkgs/resource/extension --deny-warn` passes on the four targets.
- [x] 2.3 Add `ExportName` and the function that makes the export name from a function name and a contract version, with the value `outline_v1` (VER-1), with unit tests that include the scenario of "Parts of an export name"; verify the same command passes.
- [x] 2.4 Add the trait `ExtensionPort` with `call` and `stop_reason`, the error `ExtensionCallError` with its eight causes, `MemoryKind`, `StopReason`, and `GuestMessage` with the limit of 1024 code points and U+FFFD for a lone surrogate (PORT-1, PORT-2), with unit tests that use a test double for each scenario of "Call errors", "Message of a call error" and "Stop of a call port"; the test of the scenario "Character outside the Basic Multilingual Plane at the cut" gives the message to `@utf8.encode`; verify the same command passes, and that this test fails on native and wasm-gc when the cut counts UTF-16 code units.
- [x] 2.5 Add `ExtensionSet`, `ExtensionState` and `UnavailableReason` (SET-1), with a source that the set asks one time for each name and a constructor that gives each declared name the reason `NoHost`, and unit tests for the scenarios "Three names", "Empty set", "Long message of a failed load", "Three questions about one name" and "Name that no caller asks for"; verify the same command passes.
- [x] 2.6 Add laws in `tests/resource-laws/`: each accepted extension name is equal to its text after a round trip, and each refused text raises; verify `moon test tests/resource-laws --deny-warn` passes on the four targets.

## 3. Encoding and the outline request and reply

- [x] 3.1 Add the writer of a request text, which gives U+FFFD for a surrogate that is not in a pair and which the writer of each request of the campaign uses, and the writer of an outline request with the keys in a fixed order (ENC-1, ENC-4), with unit tests for the scenarios "Request of the example", "Two requests for one text", "Lone surrogate before a word" and "Lone surrogate on each target"; verify `moon test pkgs/resource/extension --deny-warn` passes on the four targets.
- [x] 3.2 Add the strict reader of a reply: UTF-8, one JSON document, the nesting check on the text before the parse (ENC-5), no unknown key, no null value, the last value of a key that an object has two times, and the two forms of a case (ENC-2, ENC-3), with a typed error for each cause and unit tests for each scenario of "Encoding of a request and a reply", "Strict reader of a reply", "Key that an object has two times", "Nesting of a reply" and "Cases in a request and a reply"; add the law in `tests/resource-laws/` that the reader refuses each generated JSON text with more than 128 levels and reads each one with 128 levels or fewer, where each level has a string with brackets, a quotation mark and a backslash; verify the same command passes, with the test of two million nested arrays on native and wasm-gc.
- [x] 3.3 Add the reader of an outline reply that makes part drafts and calls `Outline::from_drafts`, with the typed error `OutlineReplyError` for each outline rule, each range rule and the scheme rule, and with no `abort` (OUT-1); add unit tests for each scenario of "Outline reply", "Integers of an outline reply", "Outline rules of a reply" and "Reply that breaks an outline rule"; verify the same command passes.
- [x] 3.4 Add the reply limits with their defaults (LIM-1), with unit tests for the scenarios "Too many parts", "Parts that are too deep", "Reply that is too large" and "Limit of zero parts", which includes a test that the reader does not parse a reply over the byte limit; verify the same command passes.
- [x] 3.5 Add the writer of an outline reply from an `Outline`, for a guest in MoonBit and for the tests, and add the law in `tests/resource-laws/` that the reader gives an equal outline for each outline that a generator makes and the writer writes; verify `moon test tests/resource-laws --deny-warn` passes on the four targets.
- [x] 3.6 Add the law in `tests/resource-laws/` that the reader raises a typed error and gives no outline for each reply that a generator makes with one broken rule, where the generator makes each rule of "Outline rules of a reply": a negative start, an end before the start, a range past the text, outside the parent and out of order, a level below one, a section without a title, a title on a different part, a custom kind without a name and a scheme name that is not valid; verify the same command passes.
- [x] 3.7 Add a Gherkin feature in the new suite `tests/resource-extension-acceptance/` with each scenario of the capability `resource/extensions`, with a test double for the call port; verify `moon test tests/resource-extension-acceptance --deny-warn` passes on the four targets. The suite `tests/resource-acceptance/` runs only on native and wasm, because it starts the server and Git.
- [x] 3.8 Add `request_outline`, which writes the request, calls the export `outline_v1` one time and reads the reply, with the error `OutlineCallError` for a call error and for a reply error, and unit tests with a test double for the call port; use it in the steps of the acceptance feature; verify `moon test pkgs/resource/extension --deny-warn` passes on the four targets.

## 4. Conformance fixtures

- [x] 4.1 Add the fixture files under `kits/contract/v1/outline/`: one file for each scenario of "Outline reply", "Integers of an outline reply", "Outline rules of a reply", "Reply that breaks an outline rule", "Limits of a reply", "Nesting of a reply", "Encoding of a request and a reply", "Strict reader of a reply", "Key that an object has two times" and "Cases in a request and a reply", each with the keys of FIX-1 (`request`, `reply` or `reply_base64`, optional `limits`, `expected`), and a `README.md` in `kits/contract/` that states the form of a fixture; the fixture of "Two million nested arrays" has 129 arrays, and the fixture of "Too many parts" gives a limit of 3 parts (FIX-1); add the `eol=lf` entry for `kits/contract/**` to `.gitattributes`; verify each file is valid JSON with `mise run validate`.
- [x] 4.2 Add the task script `scripts/extension-fixtures.mbtx` and the mise tasks `extension:fixtures` and `validate:extension-fixtures`, which write the fixtures into the generated MoonBit file `tests/resource-extension-acceptance/fixtures.generated.mbt` and check it, add the `eol=lf` entry for the generated file to `.gitattributes`, and add the freshness check to `mise run validate`; verify `mise run validate:extension-fixtures` fails after a change of one fixture file and passes after `mise run extension:fixtures`, and that the check passes on a Windows checkout with `core.autocrlf=true`.
- [x] 4.3 Add a test in `tests/resource-extension-acceptance/` that runs each fixture through the reader and compares the result with the expected result; verify `moon test tests/resource-extension-acceptance --deny-warn` passes on the four targets.

## 5. Documents and integration

- [x] 5.1 Add the package and its purpose to the README of `pkgs/resource` and to `docs/guides/product-layout.md`; verify `mise run lint` passes.
- [x] 5.2 Run `mise run format`, `mise run lint`, `mise run validate` and `mise run test`; verify that each command passes. State on the working branch: format, lint and validate pass, and the tests of the three packages of this change pass on the four targets. `mise run test` did not pass on the Windows machine of the working branch: 16 tests of `pkgs/server` and `apps/tools`, which this change does not touch, fail there with a refused symbolic link, a folder that Windows does not remove and a time limit. The CI run of the integration pull request closes this task. CI run 48365271348 on the integration branch passed each command on Linux.

## Review findings

The record of the adversarial review of revision `3404a383` is in issue #106. A finding that names a task stays unresolved until the check of that task passes.

- F1 (P1), a guest message that is cut in the middle of a surrogate pair: task 2.4. Closure: the test of "Character outside the Basic Multilingual Plane at the cut" gives the message to `@utf8.encode` on native and wasm-gc with no panic, and it fails when the cut counts UTF-16 code units.
- F2 (P2), a fixture form that cannot hold a limit or bytes that are not UTF-8: tasks 4.1 and 4.3. Closure: one fixture for each scenario of task 4.1 loads, and the test of task 4.3 passes for each fixture.
- F3 (P2), reply rules without a typed error: tasks 3.3 and 3.6. Closure: the fixture of each rule gives the named error, and the law of task 3.6 generates each rule.
- F4 (P3), a key that an object has two times: tasks 3.2 and 4.3. Closure: the fixture with such a key gives its stated result.
- F5 (P3), the arithmetic of the reply limits: closed by inspection of the row "Bytes of the reply" of LIM-1 in `design.md`.
- F6 (P3), one cause for two memories: closed by inspection of PORT-2 in `design.md`, which has `MemoryLimit(MemoryKind)`.
- F7 (P3), the line endings of the fixtures: task 4.2. Closure: the freshness check passes on a Windows checkout with `core.autocrlf=true`.

The record of the code review of the working branch is also in issue #106. That review added the requirements "Parts of an export name", "Strict reader of a reply", "Integers of an outline reply", "Values of the reply limits" and "Detail of a load that failed", task 3.8 and the nesting law of task 3.2. The nesting check on the text (ENC-5) had no adversarial review of its own: the law of task 3.2 and four mutants of the scanner that the law refuses are its evidence.

## Workflow follow-up

- Follow AGENTS.md and SOFTWARE_FACTORY.md for the code review, the integration pull request of wave A, the archive and the release.
