# Tasks

Tracking: https://github.com/moonrockz/mission-control/issues/141

## 1. Start condition and server gate

- [x] 1.1 Merge `campaign/delivery-visibility/integration` into the branch. The suite uses the names of the adapter after `use-neutral-requirements-language`: the role `RequirementsSpecification` with the baseline `Proposed` or `Current`. Verify: `moon check` passes.
- [x] 1.2 Add `bundle_uses_openspec_profile` to `pkgs/server/core/rule_plans.mbt` and use it in `build_scoring_bundle_from_files` of `pkgs/server/core/agent_verify.mbt` (SRV-1). Add `pkgs/server/core/agent_verify_wbtest.mbt` with the three cases of SRV-1. Verify: the tests pass on `js`, and the Spec Kit case fails when the gate is removed.

## 2. Fixtures

- [x] 2.1 Write `tests/sdd-fixtures/README.md`: the purpose, the folder layout (FIX-2), the version and the sources of each fixture with their licenses (the Sources table of `design.md`), the rule that the content is original (FIX-3), and the rule that a new framework layout is a new folder. Verify: each fixture folder has a row with a version, links and a license, and `mise run lint:yaml` passes with the fixture YAML files in its scope.
- [x] 2.2 Write the OpenSpec fixture under `tests/sdd-fixtures/openspec/workspace/openspec/` (FIX-3): `config.yaml`, the main specification of save, duplicate and list, and the change `add-bookmark-removal` with a proposal, a design, a delta that adds the remove behavior and a `tasks.md` with done and open tasks. Verify: `openspec validate --all --strict`, run in `tests/sdd-fixtures/openspec/workspace/`, passes.
- [x] 2.3 Write the BMAD v6 fixture under `tests/sdd-fixtures/bmad-v6/workspace/` (FIX-3): `_bmad/_config/manifest.yaml`, `_bmad/bmm/config.yaml`, `prd.md` with `FR1` to `FR4` as EARS sentences, `architecture.md`, `epics.md` with Epic 1, Stories 1.1 to 1.3 and an FR coverage map, `sprint-status.yaml` and the three story files. Verify: each story key in `sprint-status.yaml` has a story file, each story file has a `Status:` line that agrees with it, and each story links to `prd.md`.
- [x] 2.4 Write the LID fixture under `tests/sdd-fixtures/lid/workspace/` (FIX-3): the high-level design, the node design and specs of `bookmarks`, `docs/arrows/index.yaml` (schema version 2) with `docs/arrows/bookmarks.md`, one decision, and `src/bookmarks.ts` and `tests/bookmarks.test.ts` with `// @spec` annotations for the done specs. Verify: each `[x]` spec ID has an annotation in the code or the tests, `BKMK-DEL-001` has none, and `index.yaml` parses as YAML.
- [x] 2.5 Write the Spec Kit fixture under `tests/sdd-fixtures/spec-kit/workspace/` (FIX-3): `.specify/memory/constitution.md`, `specs/001-bookmarks/` with `spec.md`, `plan.md`, `data-model.md` and `tasks.md` (all tasks done), and `specs/002-bookmark-removal/` with `spec.md`, `plan.md` and `tasks.md` (some tasks open). Verify: each task line has the form `- [ ] TNNN [P?] [USn?] text` or its done form, and each `FR-NNN` item is one EARS sentence after its ID.
- [x] 2.6 Write `expected-projection.md` for the BMAD, LID and Spec Kit fixtures (TGT-1): the work items with origin path, title, stage, status and task progress; the requirements specifications with their scope and change; the artifact kind of each file or the statement that the adapter ignores it; and the range rule for EARS sentences after an ID (SUITE-3). Verify: each file of each `workspace/` is in the table of artifact kinds of its fixture.
- [x] 2.7 Review the fixtures for copied text: compare each fixture file with the template of its framework that the Sources table names. Verify: no sentence of a template is in a fixture, and the review result is in the situation ledger of the wave.

## 3. Suite and discovery

- [x] 3.1 Add the package `tests/sdd-acceptance/` with `moon.pkg` (`supported_targets = "js+native"`), a `World` that loads a fixture from `tests/sdd-fixtures/<framework>/workspace/` with `moonbitlang/x/fs`, and an `async test` that runs the feature files with `@moonspec.run_or_fail` (SUITE-1). Verify: `moon test sdd-acceptance --target js` and `--target native`, run in `tests/`, pass.
- [x] 3.2 Add `discovery.feature` with scenarios for discovery without configuration (four fixtures) and for a declared bundle (three fixtures), with an interpreter of the `Inquiry` of `discover_bundles` over the loaded fixture tree, and the sources of `compose_workspace_sources` (SUITE-2). Verify: the scenarios of the requirements `Discovery without configuration` and `Discovery with a declared bundle` pass on `js` and `native`.

## 4. Outlines and EARS facts

- [x] 4.1 Add `structure.feature`: for each fixture, the titles and levels of the sections of its Markdown files, and the files that get an outline with no parts. Verify: the scenarios of the requirement `Outline of fixture documents` pass.
- [x] 4.2 Add `ears.feature`: for each behavior and each fixture, the pattern of the sentence range after the ID, and the problem of the whole line for the LID, Spec Kit and BMAD lines (SUITE-3). Verify: the scenarios of `EARS facts on requirement sentences` and `EARS facts on lines with an ID` pass.
- [x] 4.3 Add to `ears.feature` the EARS facts of the resource view of the OpenSpec main specification and of one document of each other fixture. Verify: the scenarios of `EARS facts in the resource view` pass.

## 5. Links, findings and scores

- [x] 5.1 Add `links.feature`: for each fixture, the bundle of its intent folder (SUITE-5), no broken link, no orphan for the BMAD, LID and Spec Kit fixtures, `changes/add-bookmark-removal/proposal.md` as the only orphan of the OpenSpec fixture, and the documents without a backlink from `Graph::backlinks`. Verify: the scenarios of `Link graph of a fixture` and `Documents without a backlink` pass.
- [x] 5.2 Add `rules.feature`: the rule plan of `build_server_policy_layer` on the OpenSpec fixture with its findings, and the scores of `evaluate_sdlc_pure`; and the profile gate `bundle_uses_openspec_profile` on the Spec Kit fixture as a workspace-root bundle (SUITE-5, SRV-1). The suite calls the gate, not the private loader `build_scoring_bundle_from_files`; the regression test of the loader is `pkgs/server/core/agent_verify_wbtest.mbt` (task 1.2). Verify: the scenarios of `Rule findings and scores of a fixture` and `No OpenSpec type outside an OpenSpec tree` pass.

## 6. OpenSpec projection

- [x] 6.1 Add `openspec-projection.feature`: the projection of `OpenSpecIntentAdapter` on the OpenSpec fixture, with the item, its stage, status, task progress and reading packet, the main specification and no diagnostic (SUITE-4). Verify: the scenarios of `Projection of the OpenSpec fixture` pass.

## 7. Integration checks

- [x] 7.1 Search the suite for skipped, pending or failing scenarios and for a read of `expected-projection.md`. Verify: the search finds none (`Projection targets of frameworks without an adapter`).
- [x] 7.2 Run `mise run format`, `mise run lint`, `mise run validate` and `mise run test`. Verify: all pass, and the output of `mise run test` lists the package `sdd-acceptance` on `js` and `native`.
- [x] 7.3 Run the code review of `.agents/skills/code-review/SKILL.md` on the branch. Verify: each finding is fixed or answered in the situation ledger.

## Workflow follow-up

- Follow `SOFTWARE_FACTORY.md` for the CI-optimized campaign flow: the orchestrator squash-merges the branch into `campaign/delivery-visibility/integration` after the gate of the wave.
- Archive the change after the final pull request of the campaign merges.
