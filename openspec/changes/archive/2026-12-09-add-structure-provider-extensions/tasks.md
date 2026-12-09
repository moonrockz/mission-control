# Tasks

Tracking: GitHub issue #106, landing wave A. The campaign has no Beads issue. This change starts after group 6 of `add-extension-host`.

## 1. Adversarial review

- [x] 1.1 Get an adversarial review of this change from an agent with a new context and a different model, correct each finding, and record the reviewer, the revision, each finding and the evidence that closed it in issue #106; verify that the record is in the issue and that `mise run validate:openspec` passes.

## 2. Structure declaration (`pkgs/okf/packs`)

- [x] 2.1 Read the key `structure` of a declaration in `pkgs/okf/packs/settings.mbt`, with a `MediaType`, file extensions in ASCII lower case and a `SettingProblem` for each wrong key and value (DECL-1); add unit tests for each scenario of "Structure declaration of an extension"; verify `moon test pkgs/okf/packs --deny-warn` passes on the four targets.
- [x] 2.2 Keep the key `structure` only from a project file, and give a `SettingProblem` that names the key and its file for the key in the system file, the user file and the local override file (DECL-2); add unit tests for each scenario of "Files that can make an extension a structure provider"; verify the same command passes.

## 3. Provider and structure plan (`pkgs/resource/extension`)

- [x] 3.1 Add `ExtensionStructureProvider` with its implementation of `StructureProvider` (PROV-1) and the map of each failure to `ParseFailed` (PROV-2); add unit tests with a test double for each scenario of "Structure provider of an extension", "Extension that gives no outline" and the two new scenarios of "Same text, same outline"; verify `moon test pkgs/resource/extension --deny-warn` passes on the four targets.
- [x] 3.2 Add `StructurePlan` with its constructor, `problems`, `extension_for`, `refusal_for` and `registry`, with a typed problem for each refused declaration (REG-1); add unit tests for each scenario of "Provider registry with extensions" and "Structure declaration of a path", with a set of extensions that fails the test when `extension_for` or `refusal_for` asks it a question; verify the same command passes.
- [x] 3.3 Add laws in `tests/resource-laws/`: for each outline of the generator, a provider whose test double answers with the written reply gives an equal outline; for each list of declarations, the registry of the plan gives the Markdown provider for each path that the default registry gives it for; and for each list of declarations and each path, the registry gives the provider of an extension exactly when `extension_for` gives that extension; verify `moon test tests/resource-laws --deny-warn` passes on the four targets.
- [x] 3.4 Add a Gherkin feature in `tests/resource-extension-acceptance/` with the scenarios of the four new requirements of `resource/structure` and the two new scenarios of "Same text, same outline"; verify `moon test tests/resource-extension-acceptance --deny-warn` passes on the four targets.

## 4. The command

- [x] 4.1 Report each problem of the structure plan as a finding of the configuration, make the plan only from the declarations of the project files, and keep the module of a structure declaration unread in `kb validate` (CLI-1, DECL-2); add the scenarios of "Structure declaration that names a taken media type or file extension" and "Structure declarations in validation" to `tests/cli-acceptance/`, with a host double that fails the test when it is called; verify `moon test tests/cli-acceptance --deny-warn` passes.

## 5. The server

- [x] 5.1 Add the provider registry to `ViewContext` with the default Markdown registry, and use it in `resource_view_of` (SRV-1); add the scenario "Context with the provider of an extension" and keep each existing test of the function; verify `moon test pkgs/server/core --deny-warn` passes on each target of the package.
- [x] 5.2 In the shell of `read_resource_view`, do the five steps of SRV-1: read the committed structure declarations, make the structure plan, do the permit check, the file checks and the bounded read only when `extension_for` gives an extension, and add the `NoOutline` problem of `refusal_for`; add tests with a test double for the host for each scenario of "Structure providers of a workspace", "Document whose extension gives no outline", "Document of a refused structure declaration" and "Module that is a link out of the workspace", which include the two tests that a request for a Markdown document reads no module; verify `moon test pkgs/server --deny-warn` passes for native and wasm.
- [x] 5.3 Make a new set of extensions for each request for a view (SRV-2); add the scenario "Guest that counts its calls" with a test double that counts the calls of one call port, and a test that fails when a `ViewContext` of one request serves a second request; verify the same command passes.

## 6. Guest of the example and launch scenarios

- [x] 6.1 Add the guest `tests/extension-guests/team_notes`, a parser of the example format that exports `outline_v1` and reports `line N: no heading` for a block without a title, and run `mise run extension:guests`; add its cases to `tests/resource-extism-acceptance/`; verify the suite passes on native.
- [x] 6.2 Add the three launch scenarios of TEST-1 to `tests/launch-acceptance/`, which run the native form with the permit, the native form without the permit and the wasm form of the real command; verify `mise run test:launch` passes.

## 7. Documents and integration

- [x] 7.1 Add the section "Structure provider" to `docs/guides/extensions.md`, with the declaration, the rule that only a project file makes a structure provider, the limit that no screen of the app opens a file of a declared format, the limit that rules and scores read only Markdown documents, and the example with `read_resource_view`; update the README of `pkgs/resource`; verify `mise run lint` passes.
- [x] 7.2 Run `mise run web:bundle`, and commit `pkgs/server/ui/bundle.mbt` if it changed; run `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, `mise run test:launch` and `mise run build`; verify that each command passes. Evidence: CI run 48365271348 on the integration branch passed each command on Linux. On the Windows machine of the work, `mise run test` has four old failures of `pkgs/server` that the campaign does not cause. `mise run validate` finds the UI bundle up to date, so `pkgs/server/ui/bundle.mbt` did not change.

## Review findings

The record of the adversarial review of revision `3404a383` is in issue #106. The verdict was that the change does not hold. A finding that names a task stays unresolved until the check of that task passes.

- F1 (P1), no screen of the app opens a file of a declared format: the change now gives the server command `read_resource_view` and no screen, and it makes no claim about the app or about comments. Closed for the text by inspection of `proposal.md`. The first open question of `design.md` asks the owner for the next step.
- F2 (P2), a read of the module that `add-extension-host` did not allow: closed by inspection of "Bounded reads for a resource view" and "Structure providers of a workspace" in `specs/app/resource-views/spec.md`, and of the use that `add-extension-host` states in its `specs/app/rule-views/spec.md`.
- F3 (P2), a path that the server compares with the declarations and not with the registry: tasks 3.2, 3.3 and 5.2. Closure: a test of `pkgs/server` with a read double that counts its reads shows no read for `docs/guide.md`, and a problem in the reply for `releases/1.4.tnote` of a refused declaration.
- F4 (P2), declarations that the command and the server read from different files: tasks 2.2 and 4.1. Closure: the scenario "Earlier name in the user file" passes in `tests/cli-acceptance/`.
- F5 (P3), a guest with state and "Same text, same outline": closed for the text by inspection of the modified requirement in `specs/resource/structure/spec.md`. Task 5.3 tests the new call port of each request.

## Decisions during the implementation

The agent made these decisions without the owner. Each one is also in issue #106.

- The problems of the structure plan have their own function, `KbSettings::structure_problems`. The reader of the settings does not give them. The command adds them to the findings of the configuration. The server shows them in the rule view, and gives the problem `NoOutline` only to the view of a document with a file extension of the refused declaration. The reason is the scenario "Markdown document and a declaration that names the extension of Markdown", which asks for a reply with no problem: a problem of the settings is a problem of each document of the workspace.
- The search of `kb validate` for the bundles below a folder reads only Markdown files. Before this change it read each file of the folder as an asset, and so it read the module of a structure declaration. Limit: a module in the folder of a bundle is still read as an asset of that bundle.
- A structure table of a project file in which a local override file changes one key gives no provider in the command, and the finding names the override file. The server reads only the project files and uses the value of the project. Limit: the two differ for such a table until the user removes the key from the override file.
- The command loads the files of the machine to find the place of a `structure` key only when a declaration has the key.
- The general world of `tests/cli-acceptance` has a test double of the extension host for each scenario, which counts the modules that it gets. The step "the extension host of the program gets no module" fails a scenario whose command gave it one.
- The laws and the feature of the structure plan use the real Markdown registry, `@markdown.default_registry()`.
- In the format of team notes of the guest `team_notes`, a block whose first line starts with a space or a tab has no title.
- The launch scenarios give the permit with the variable `MISSION_CONTROL__EXTENSIONS__PROJECT`, because the place of a scenario has no user file. The scenario without the permit sets `deny`, so the user file of the machine does not change its result. The tags `@native_form` and `@wasm_form` select the scenarios of one form of the command.
- `tests/launch-acceptance` reads the module of the guest from the generated file of `tests/resource-extism-acceptance`.
- `scripts/dist.mbtx` gives the cross build for macOS an empty `sys/timeb.h`, because zig has no such header and the engine of `moonrockz/extism` includes it without a use. The right place for the correction is `moonrockz/extism` or `moonrockz/zig-cross`. No issue is filed there, because the owner did not ask for one.
- A key `structure` of a project file has no effect when the last file that sets the key `file` of the same declaration is the system file or the user file, and the finding names that file. The server has no declaration of such an extension. The requirement "Structure key of a declaration with its file outside the project" has this rule and a scenario for it, from the code review. Limit: the configuration keeps only the last place of a key, so the command does not see a declaration whose key `file` is only in a local override file. The command then has a structure provider that the server does not have.
- When the own files of the machine do not load, the command makes no structure provider and reports each key `structure`. Before the code review it read each file as a project file.
- The pure function of a resource view gets the refusal of a structure declaration as an input, `ViewContext.refused_structure`. A document of a refused declaration then has no outline, no part fact and no run of a classifier, as a document whose provider failed.
- `StructurePlan` and `KbSettings` do not check that the names of the declarations are different. The reader of the settings gives one declaration for each name, and the documents of the two constructors state the precondition.
- The implementation has no adversarial review. The rule of AGENTS.md asks for one for a change to a format on disk and for platform behavior that CI does not run: the key `structure`, the read of a module for a view, and the header for the macOS cross build. The agent did not start one, because the owner had said that a second round of adversarial review starts only on request. The question is open in issue #106.

## Workflow follow-up

- Follow AGENTS.md and SOFTWARE_FACTORY.md for the code review, the integration pull request of wave A, the archive and the release.
- The code review of this change checks that no `ViewContext` with a set of extensions is kept between two requests (SRV-1).
