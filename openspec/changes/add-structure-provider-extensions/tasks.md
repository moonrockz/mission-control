# Tasks

Tracking: GitHub issue #106, landing wave A. The campaign has no Beads issue. This change starts after group 6 of `add-extension-host`.

## 1. Adversarial review

- [x] 1.1 Get an adversarial review of this change from an agent with a new context and a different model, correct each finding, and record the reviewer, the revision, each finding and the evidence that closed it in issue #106; verify that the record is in the issue and that `mise run validate:openspec` passes.

## 2. Structure declaration (`pkgs/okf/packs`)

- [ ] 2.1 Read the key `structure` of a declaration in `pkgs/okf/packs/settings.mbt`, with a `MediaType`, file extensions in ASCII lower case and a `SettingProblem` for each wrong key and value (DECL-1); add unit tests for each scenario of "Structure declaration of an extension"; verify `moon test pkgs/okf/packs --deny-warn` passes on the four targets.
- [ ] 2.2 Keep the key `structure` only from a project file, and give a `SettingProblem` that names the key and its file for the key in the system file, the user file and the local override file (DECL-2); add unit tests for each scenario of "Files that can make an extension a structure provider"; verify the same command passes.

## 3. Provider and structure plan (`pkgs/resource/extension`)

- [ ] 3.1 Add `ExtensionStructureProvider` with its implementation of `StructureProvider` (PROV-1) and the map of each failure to `ParseFailed` (PROV-2); add unit tests with a test double for each scenario of "Structure provider of an extension", "Extension that gives no outline" and the two new scenarios of "Same text, same outline"; verify `moon test pkgs/resource/extension --deny-warn` passes on the four targets.
- [ ] 3.2 Add `StructurePlan` with `new`, `problems`, `extension_for`, `refusal_for` and `registry`, with a typed problem for each refused declaration (REG-1); add unit tests for each scenario of "Provider registry with extensions" and "Structure declaration of a path", with a set of extensions that fails the test when `extension_for` or `refusal_for` asks it a question; verify the same command passes.
- [ ] 3.3 Add laws in `tests/resource-laws/`: for each outline of the generator, a provider whose test double answers with the written reply gives an equal outline; for each list of declarations, the registry of the plan gives the Markdown provider for each path that the default registry gives it for; and for each list of declarations and each path, the registry gives the provider of an extension exactly when `extension_for` gives that extension; verify `moon test tests/resource-laws --deny-warn` passes on the four targets.
- [ ] 3.4 Add a Gherkin feature in `tests/resource-extension-acceptance/` with the scenarios of the four new requirements of `resource/structure` and the two new scenarios of "Same text, same outline"; verify `moon test tests/resource-extension-acceptance --deny-warn` passes on the four targets.

## 4. The command

- [ ] 4.1 Report each problem of the structure plan as a finding of the configuration, make the plan only from the declarations of the project files, and keep the module of a structure declaration unread in `kb validate` (CLI-1, DECL-2); add the scenarios of "Structure declaration that names a taken media type or file extension" and "Structure declarations in validation" to `tests/cli-acceptance/`, with a host double that fails the test when it is called; verify `moon test tests/cli-acceptance --deny-warn` passes.

## 5. The server

- [ ] 5.1 Add the provider registry to `ViewContext` with the default Markdown registry, and use it in `resource_view_of` (SRV-1); add the scenario "Context with the provider of an extension" and keep each existing test of the function; verify `moon test pkgs/server/core --deny-warn` passes on each target of the package.
- [ ] 5.2 In the shell of `read_resource_view`, do the five steps of SRV-1: read the committed structure declarations, make the structure plan, do the permit check, the file checks and the bounded read only when `extension_for` gives an extension, and add the `NoOutline` problem of `refusal_for`; add tests with a test double for the host for each scenario of "Structure providers of a workspace", "Document whose extension gives no outline", "Document of a refused structure declaration" and "Module that is a link out of the workspace", which include the two tests that a request for a Markdown document reads no module; verify `moon test pkgs/server --deny-warn` passes for native and wasm.
- [ ] 5.3 Make a new set of extensions for each request for a view (SRV-2); add the scenario "Guest that counts its calls" with a test double that counts the calls of one call port, and a test that fails when a `ViewContext` of one request serves a second request; verify the same command passes.

## 6. Guest of the example and launch scenarios

- [ ] 6.1 Add the guest `tests/extension-guests/team_notes`, a parser of the example format that exports `outline_v1` and reports `line N: no heading` for a block without a title, and run `mise run extension:guests`; add its cases to `tests/resource-extism-acceptance/`; verify the suite passes on native.
- [ ] 6.2 Add the three launch scenarios of TEST-1 to `tests/launch-acceptance/`, which run the native form with the permit, the native form without the permit and the wasm form of the real command; verify `mise run test:launch` passes.

## 7. Documents and integration

- [ ] 7.1 Add the section "Structure provider" to `docs/guides/extensions.md`, with the declaration, the rule that only a project file makes a structure provider, the limit that no screen of the app opens a file of a declared format, the limit that rules and scores read only Markdown documents, and the example with `read_resource_view`; update the README of `pkgs/resource`; verify `mise run lint` passes.
- [ ] 7.2 Run `mise run web:bundle`, and commit `pkgs/server/ui/bundle.mbt` if it changed; run `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, `mise run test:launch` and `mise run build`; verify that each command passes.

## Review findings

The record of the adversarial review of revision `3404a383` is in issue #106. The verdict was that the change does not hold. A finding that names a task stays unresolved until the check of that task passes.

- F1 (P1), no screen of the app opens a file of a declared format: the change now gives the server command `read_resource_view` and no screen, and it makes no claim about the app or about comments. Closed for the text by inspection of `proposal.md`. The first open question of `design.md` asks the owner for the next step.
- F2 (P2), a read of the module that `add-extension-host` did not allow: closed by inspection of "Bounded reads for a resource view" and "Structure providers of a workspace" in `specs/app/resource-views/spec.md`, and of the use that `add-extension-host` states in its `specs/app/rule-views/spec.md`.
- F3 (P2), a path that the server compares with the declarations and not with the registry: tasks 3.2, 3.3 and 5.2. Closure: a test of `pkgs/server` with a read double that counts its reads shows no read for `docs/guide.md`, and a problem in the reply for `releases/1.4.tnote` of a refused declaration.
- F4 (P2), declarations that the command and the server read from different files: tasks 2.2 and 4.1. Closure: the scenario "Earlier name in the user file" passes in `tests/cli-acceptance/`.
- F5 (P3), a guest with state and "Same text, same outline": closed for the text by inspection of the modified requirement in `specs/resource/structure/spec.md`. Task 5.3 tests the new call port of each request.

## Workflow follow-up

- Follow AGENTS.md and SOFTWARE_FACTORY.md for the code review, the integration pull request of wave A, the archive and the release.
- The code review of this change checks that no `ViewContext` with a set of extensions is kept between two requests (SRV-1).
