# Tasks

Tracking: GitHub issue #106, landing wave A. The campaign has no Beads issue.

## 1. Adversarial review

- [ ] 1.1 Get an adversarial review of this change from an agent with a new context and a different model, correct each finding, and record the reviewer, the revision, each finding and the evidence that closed it in issue #106; verify that the record is in the issue and that `mise run validate:openspec` passes.

## 2. Names, call port, call errors and the set of extensions (`pkgs/resource/extension`)

- [ ] 2.1 Create the package `pkgs/resource/extension` with imports of `moonrockz/resource/view` and `moonrockz/resource/text` only and no target restriction (PKG-1); verify `moon check --deny-warn` passes for the targets wasm, wasm-gc, js and native.
- [ ] 2.2 Add `ExtensionName` with a smart constructor and a typed error, with unit tests for each text of the scenarios "Valid name" and "Refused texts"; verify `moon test pkgs/resource/extension --deny-warn` passes on the four targets.
- [ ] 2.3 Add `ExportName` and the function that makes the export name from a function name and a contract version, with the value `outline_v1` (VER-1), with unit tests; verify the same command passes.
- [ ] 2.4 Add the trait `ExtensionPort`, the error `ExtensionCallError` with its seven causes and `GuestMessage` with the limit of 1024 characters (PORT-1, PORT-2), with unit tests that use a test double for the scenarios "Error of the guest", "Long message", "Capability that the host does not give" and "Two limits"; verify the same command passes.
- [ ] 2.5 Add `ExtensionSet`, `ExtensionState` and `UnavailableReason` (SET-1), with a source that the set asks one time for each name and a constructor that gives each declared name the reason `NoHost`, and unit tests for the scenarios "Three names", "Empty set", "Three questions about one name" and "Name that no caller asks for"; verify the same command passes.
- [ ] 2.6 Add laws in `tests/resource-laws/`: each accepted extension name is equal to its text after a round trip, and each refused text raises; verify `moon test tests/resource-laws --deny-warn` passes on the four targets.

## 3. Encoding and the outline request and reply

- [ ] 3.1 Add the writer of an outline request, with the keys in a fixed order and U+FFFD for a surrogate that is not in a pair (ENC-1, ENC-4), with unit tests for the scenarios "Request of the example", "Two requests for one text" and "Lone surrogate before a word"; verify `moon test pkgs/resource/extension --deny-warn` passes on the four targets.
- [ ] 3.2 Add the strict reader of a reply: UTF-8, one JSON document, no unknown key, no null value, and the two forms of a case (ENC-2, ENC-3), with a typed error for each cause and unit tests for the scenarios "Unknown key", "Null title", "Bytes that are not UTF-8", "The two forms" and "Tag field"; verify the same command passes.
- [ ] 3.3 Add the reader of an outline reply that makes part drafts and calls `Outline::from_drafts` (OUT-1), with a typed error for each outline rule and unit tests for each scenario of "Outline reply" and "Outline rules of a reply"; verify the same command passes.
- [ ] 3.4 Add the reply limits with their defaults (LIM-1), with unit tests for the scenarios "Too many parts", "Parts that are too deep" and "Reply that is too large", which includes a test that the reader does not parse a reply over the byte limit; verify the same command passes.
- [ ] 3.5 Add the writer of an outline reply from an `Outline`, for a guest in MoonBit and for the tests, and add the law in `tests/resource-laws/` that the reader gives an equal outline for each outline that a generator makes and the writer writes; verify `moon test tests/resource-laws --deny-warn` passes on the four targets.
- [ ] 3.6 Add the law in `tests/resource-laws/` that the reader raises a typed error and gives no outline for each reply that a generator makes with one broken outline rule; verify the same command passes.
- [ ] 3.7 Add a Gherkin feature in `tests/resource-acceptance/` with each scenario of the capability `resource/extensions`, with a test double for the call port; verify `moon test tests/resource-acceptance --deny-warn` passes on the four targets.

## 4. Conformance fixtures

- [ ] 4.1 Add the fixture files under `kits/contract/v1/outline/`: one file for each scenario of "Outline reply", "Outline rules of a reply", "Limits of a reply", "Encoding of a request and a reply" and "Cases in a request and a reply", each with the request, the reply and the expected result (FIX-1), and a `README.md` in `kits/contract/` that states the form of a fixture; verify each file is valid JSON with `mise run validate`.
- [ ] 4.2 Add the task script `scripts/extension-fixtures.mbtx` and the mise task `extension:fixtures`, which write the fixtures into a generated MoonBit file for the tests, and add the freshness check to `mise run validate`; verify `mise run validate` fails after a change of one fixture file and passes after `mise run extension:fixtures`.
- [ ] 4.3 Add a test in `tests/resource-acceptance/` that runs each fixture through the reader and compares the result with the expected result; verify `moon test tests/resource-acceptance --deny-warn` passes on the four targets.

## 5. Documents and integration

- [ ] 5.1 Add the package and its purpose to the README of `pkgs/resource` and to `docs/guides/product-layout.md`; verify `mise run lint` passes.
- [ ] 5.2 Run `mise run format`, `mise run lint`, `mise run validate` and `mise run test`; verify that each command passes.

## Workflow follow-up

- Follow AGENTS.md and SOFTWARE_FACTORY.md for the code review, the integration pull request of wave A, the archive and the release.
