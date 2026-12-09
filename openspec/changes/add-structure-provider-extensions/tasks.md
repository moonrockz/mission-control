# Tasks

Tracking: GitHub issue #106, landing wave A. The campaign has no Beads issue. This change starts after group 6 of `add-extension-host`.

## 1. Adversarial review

- [ ] 1.1 Get an adversarial review of this change from an agent with a new context and a different model, correct each finding, and record the reviewer, the revision, each finding and the evidence that closed it in issue #106; verify that the record is in the issue and that `mise run validate:openspec` passes.

## 2. Structure declaration (`pkgs/okf/packs`)

- [ ] 2.1 Read the key `structure` of a declaration in `pkgs/okf/packs/settings.mbt`, with a `MediaType`, file extensions in ASCII lower case and a `SettingProblem` for each wrong key and value (DECL-1); add unit tests for each scenario of "Structure declaration of an extension"; verify `moon test pkgs/okf/packs --deny-warn` passes on the four targets.

## 3. Provider and registry (`pkgs/resource/extension`)

- [ ] 3.1 Add `ExtensionStructureProvider` with its implementation of `StructureProvider` (PROV-1) and the map of each failure to `ParseFailed` (PROV-2); add unit tests with a test double for each scenario of "Structure provider of an extension", "Extension that gives no outline" and "Equal texts and an extension"; verify `moon test pkgs/resource/extension --deny-warn` passes on the four targets.
- [ ] 3.2 Add the function that makes a provider registry from the built-in providers and the declarations, with a typed problem for each refused declaration (REG-1); add unit tests for each scenario of "Provider registry with extensions"; verify the same command passes.
- [ ] 3.3 Add laws in `tests/resource-laws/`: for each outline of the generator, a provider whose test double answers with the written reply gives an equal outline; and for each list of declarations, the registry gives the Markdown provider for each path that the default registry gives it for; verify `moon test tests/resource-laws --deny-warn` passes on the four targets.
- [ ] 3.4 Add a Gherkin feature in `tests/resource-acceptance/` with the scenarios of the four new requirements of `resource/structure`; verify `moon test tests/resource-acceptance --deny-warn` passes on the four targets.

## 4. The command

- [ ] 4.1 Report each problem of the registry function as a finding of the configuration, and keep the module of a structure declaration unread in `kb validate` (CLI-1); add the scenarios of "Structure declaration that names a taken media type or file extension" and "Structure declarations in validation" to `tests/cli-acceptance/`, with a host double that fails the test when it is called; verify `moon test tests/cli-acceptance --deny-warn` passes.

## 5. The server

- [ ] 5.1 Add the provider registry to `ViewContext` with the default Markdown registry, and use it in `resource_view_of` (SRV-1); add the scenario "Context with the provider of an extension" and keep each existing test of the function; verify `moon test pkgs/server/core --deny-warn` passes on each target of the package.
- [ ] 5.2 In the shell of `read_resource_view`, make the registry of the workspace, and for a path whose file extension a declaration names, do the permit check, the file checks and the bounded read before the pure function; add tests for each scenario of "Structure providers of a workspace" and "Document whose extension gives no outline" with a test double for the host, which include the test that a request for a Markdown document reads no module; verify `moon test pkgs/server --deny-warn` passes for native and wasm.

## 6. Guest of the example and launch scenarios

- [ ] 6.1 Add the guest `tests/extension-guests/team_notes`, a parser of the example format that exports `outline_v1` and reports `line N: no heading` for a block without a title, and run `mise run extension:guests`; add its cases to `tests/resource-extism-acceptance/`; verify the suite passes on native.
- [ ] 6.2 Add the three launch scenarios of TEST-1 to `tests/launch-acceptance/`, which run the native form with the permit, the native form without the permit and the wasm form of the real command; verify `mise run test:launch` passes.

## 7. Documents and integration

- [ ] 7.1 Add the section "Structure provider" to `docs/guides/extensions.md`, with the declaration, the limit that rules and scores read only Markdown documents, and the example; update the README of `pkgs/resource`; verify `mise run lint` passes.
- [ ] 7.2 Run `mise run web:bundle`, and commit `pkgs/server/ui/bundle.mbt` if it changed; run `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, `mise run test:launch` and `mise run build`; verify that each command passes.

## Workflow follow-up

- Follow AGENTS.md and SOFTWARE_FACTORY.md for the code review, the integration pull request of wave A, the archive and the release.
