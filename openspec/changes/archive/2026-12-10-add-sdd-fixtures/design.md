# Design

## Context

See [proposal.md](proposal.md) for the motivation. These facts shape the design. The sources of the framework facts are in [Sources](#sources).

- Mission Control has one SDD adapter, `OpenSpecIntentAdapter` (adapter identifier `openspec`). It reads `openspec/changes/` and `openspec/specs/` and gives an `IntentProjection`: intent items with a stage, a status and a reading packet, main specifications, and diagnostics. The artifact roles are `Proposal`, `Design`, `RequirementsSpecification(baseline)`, `Tasks` and `Custom(adapter)` (`pkgs/intent/pkg.generated.mbti`). The baseline is `Proposed` for the requirements specification of a change and `Current` for a main specification. The change `use-neutral-requirements-language` gives these names, the fact `baseline` and the fact `requirement-change`.
- Bundle discovery has three strategies: `declared`, `okf-scan` and `legacy` (`openspec/specs/app/bundle-discovery/spec.md`). `okf-scan` needs an `index.md` with `okf_version`. `legacy` needs an `index.md` in the scope root or in a top-level folder, and skips `openspec` at the workspace root. Each strategy skips hidden folders, so `.specify/` is never a bundle. No framework fixture of this change has an `index.md`. The entry point is `discover_bundles` in `pkgs/server/core/bundle_discovery.mbt`, which returns a pure `Inquiry`.
- Source composition (`compose_workspace_sources`, `pkgs/server/core/workspace_sources.mbt`) has two source adapters: `OpenSpecSourceAdapter` for `openspec/` and `DictionarySourceAdapter` for `.mission-control/dictionary/`.
- `pkgs/server/core` has no target limit. `FakeMachine` of `pkgs/server` builds only on `native` and `wasm`, and `moonbitlang/x/fs` reads files only on `js` and `native`.
- The Markdown structure provider is the only built-in structure provider (`pkgs/okf/markdown`). A YAML or TypeScript file gets an outline with no parts (`openspec/specs/resource/structure/spec.md`).
- The EARS classifier gives `ears-pattern`, `ears-problem` and `ears-role` facts for a range of requirement text that a caller gives (`openspec/specs/okf/classifiers/spec.md`). The server adds the OpenSpec classifiers, which select the `### Requirement:` parts, only for paths that start with `openspec/` (`pkgs/server/core/resource_view.mbt:153`). No classifier selects requirement text in a different layout.
- The link graph gives outbound links, backlinks, orphans and broken links for the documents of a set of bundles (`openspec/specs/okf/relationships/spec.md`, `@okf.Graph::build`).
- The OpenSpec adapter sets the stage `implement` and the status `Active` for a change with some open tasks (`infer_change_stage_and_status`, `pkgs/server/core/openspec_adapter.mbt:269`).
- The acceptance suites use `moonrockz/moonspec` Gherkin features with a `World` for each feature (`CODING_STANDARDS.md`, `tests/ears-acceptance/`). The suite `tests/okf-openspec-acceptance` reads a folder tree from the disk into an `@okf.DocumentSet` with `moonbitlang/x/fs` and runs on `js` and `native`.
- The `tests` module is unpublished and `moon.work` already lists it. A new package in it needs no change of `moon.work`.

## Goals / Non-Goals

**Goals:**

- One fixture for each framework, with a layout that agrees with the official sources at a stated version.
- One feature in all four fixtures, in the same state, so that a reader can compare the facts of the four fixtures line by line.
- Acceptance scenarios that record the current behavior, so that a change of that behavior fails a test.
- A documented projection target for each framework that has no adapter, which a later adapter change turns into a test.

**Non-Goals:**

- A test that fails, is skipped or is pending for an adapter that does not exist.
- A complete copy of each framework. A fixture holds the files that carry intent, not the tool files of the framework.
- Planted defects, such as a broken link put in to test the link graph. The link graph has its own suites. A fixture is a correct project of its framework.

## Decisions

The worked example is the bookmarks feature. A user saves a web address as a bookmark, the service refuses a second bookmark for the same address, the user sees the list of bookmarks with the newest first, and the user removes a bookmark. The first three behaviors are done. The removal is in progress. Each fixture states this one feature in its own form, as the [comparison of the fixtures](#comparison-of-the-fixtures) shows.

### FIX-1. One shared feature in one shared state

Each fixture describes the same four behaviors, and each fixture has the removal as open work. This gives each framework a done part and an open part, so the facts include completed and open tasks, statuses and markers. It also gives the comparison of the projections one key: a reader finds "remove a bookmark" in each fixture and compares how each framework states it.

The four behaviors, with the EARS text that each fixture uses in its own form:

| Key | Requirement |
| --- | --- |
| save | WHEN the user saves a web address with a title, the bookmarks service SHALL store a bookmark with that address and that title. |
| duplicate | IF the user saves a web address that a bookmark already has, THEN the bookmarks service SHALL keep the existing bookmark and report the duplicate. |
| list | WHEN the user opens the bookmark list, the bookmarks service SHALL show the bookmarks in the order of their save time, with the newest first. |
| remove | WHEN the user removes a bookmark, the bookmarks service SHALL delete that bookmark from the list. |

Alternatives considered: a different feature in each fixture, which shows more of each framework but makes the comparison impossible; and a large feature, which makes each fixture long and each expectation brittle.

### FIX-2. Folder layout of the fixtures

Each framework has a folder under `tests/sdd-fixtures/`. The folder `workspace/` is the root of the fixture project, as Mission Control sees a workspace. The files about the fixture are outside `workspace/`, so that no test reads them as a part of the project.

```text
tests/sdd-fixtures/
  README.md                    sources, versions and rules for a change
  openspec/
    workspace/
  bmad-v6/
    workspace/
    expected-projection.md     the target of a future adapter
  lid/
    workspace/
    expected-projection.md
  spec-kit/
    workspace/
    expected-projection.md
```

The OpenSpec fixture has no `expected-projection.md`, because the acceptance suite checks its projection directly (SUITE-4).

Alternative considered: the target files inside `workspace/`. Then discovery, the link graph and the outlines would see a file that the framework does not write, and the facts of the fixture would change.

### FIX-3. Content of each fixture

Each fixture holds the files that carry intent and leaves out the tool files that the framework installs, such as agent definitions, prompt files, scripts and templates. These tool files carry no intent of the project, and a copy of them would copy text of the framework. Where a tool file tells where the intent files are, the fixture has a short original version of it with the keys of the framework.

No fixture has an `AGENTS.md`, a `CLAUDE.md` or a different agent instruction file, also where the framework writes one (LID adds a `## LID` section to `CLAUDE.md`). A coding agent that works in this repository reads such a file in a subfolder as an instruction. The `expected-projection.md` of LID states that the real layout has this section.

**OpenSpec** (OpenSpec 2.3.0, the version that mise pins):

```text
workspace/openspec/
  config.yaml                              schema: spec-driven
  specs/bookmarks/spec.md                  save, duplicate, list
  changes/add-bookmark-removal/
    .openspec.yaml
    proposal.md
    design.md
    specs/bookmarks/spec.md                ADDED: remove
    tasks.md                               some tasks done, some open
```

**BMAD v6** (the layout of v6.2.2, which the v6.12 workflow `bmad-create-story` still reads):

```text
workspace/
  _bmad/
    _config/manifest.yaml                  short original version
    bmm/config.yaml                        output_folder, planning_artifacts, implementation_artifacts
  _bmad-output/
    planning-artifacts/
      prd.md                               FR1 to FR4, NFR1
      architecture.md
      epics.md                             Epic 1 with Story 1.1 to 1.3, FR coverage map
    implementation-artifacts/
      sprint-status.yaml                   1-1 and 1-2 done, 1-3 in-progress
      1-1-save-a-bookmark.md
      1-2-list-bookmarks.md
      1-3-remove-a-bookmark.md
```

BMAD names a functional requirement `FR1` and a story `Story 1.1`, and gives the acceptance criteria of a story in Given, When and Then form. The PRD of the fixture states each functional requirement as an EARS sentence after its `FR` number, as an author can do, so that the EARS facts of the four fixtures are comparable. The story keys in `sprint-status.yaml` and the story file names have the form `<epic>-<story>-<slug>`.

**LID** (repository `jszmajda/lid`, commit `64b2b6f0` of 2026-11-27):

```text
workspace/
  docs/
    high-level-design.md
    intent/bookmarks/
      bookmarks-design.md
      bookmarks-specs.md                   one-line EARS specs with IDs and status markers
    arrows/
      index.yaml                           schema_version 2, one leaf node
      bookmarks.md
    decisions/
      bookmark-storage.md
  src/bookmarks.ts                         // @spec annotations
  tests/bookmarks.test.ts                  // @spec annotations
```

Each spec line has a status marker, a bold ID and one EARS sentence: `- [x] **BKMK-SAVE-001**: WHEN ...`. The IDs follow the form `FEATURE-TYPE-NNN`. The save, duplicate and list specs have `[x]`. The remove spec has `[ ]`, an active gap, and no annotation in the code. LID edits its specs in place and has no deltas, so the open work is the `[ ]` marker and the `next` field of the node in `index.yaml`.

**Spec Kit** (`github/spec-kit` release 1.5.0 of 2026-12-09):

```text
workspace/
  .specify/
    memory/constitution.md
  specs/
    001-bookmarks/
      spec.md                              FR-001 to FR-003, SC-001
      plan.md
      data-model.md
      tasks.md                             all tasks done
    002-bookmark-removal/
      spec.md                              FR-001
      plan.md
      tasks.md                             some tasks done, some open
```

Spec Kit has no deltas. A later feature is a new numbered folder, which the Spec Kit guide calls the flow-forward convention, so the removal is the feature `002-bookmark-removal`. Each functional requirement is a list item with a bold `FR-NNN` ID and, in this fixture, an EARS sentence. Each task line has the form `- [ ] TNNN [P?] [USn?] text`, as `templates/tasks-template.md` of release 1.5.0 gives it: the `[P]` marker only for a task that can run in parallel, and the `[USn]` marker only for a task of a user story phase.

Alternatives considered: the BMAD v6.12 layout, where the PRD workflow writes `prds/prd-<project>-<date>/prd.md` and the architecture workflow writes an `ARCHITECTURE-SPINE.md`. Version 6.12 is a step to v7, and its own story workflow still reads `prd.md`, `architecture.md` and `epics.md` from the planning folder. The fixture uses the stable v6 layout. BMAD v7 has a different layout (a ticket tree with `tickets.toml`) and needs its own fixture.

#### Comparison of the fixtures

| Behavior | OpenSpec | BMAD v6 | LID | Spec Kit |
| --- | --- | --- | --- | --- |
| save | requirement in `specs/bookmarks/spec.md` | `FR1`, Story 1.1, done | `BKMK-SAVE-001` `[x]` | `001` `FR-001`, done |
| duplicate | requirement in `specs/bookmarks/spec.md` | `FR2`, Story 1.1, done | `BKMK-SAVE-002` `[x]` | `001` `FR-002`, done |
| list | requirement in `specs/bookmarks/spec.md` | `FR3`, Story 1.2, done | `BKMK-LIST-001` `[x]` | `001` `FR-003`, done |
| remove | ADDED in `add-bookmark-removal` | `FR4`, Story 1.3, in-progress | `BKMK-DEL-001` `[ ]` | `002` `FR-001`, open |

### SUITE-1. One acceptance package with one feature file for each concern

The package `tests/sdd-acceptance/` has one Gherkin feature file for each concern: `discovery.feature`, `structure.feature`, `ears.feature`, `links.feature`, `rules.feature` and `openspec-projection.feature`. Each scenario outline has one example row for each fixture, so that a reader sees the four frameworks side by side. One `World` holds the fixture that a scenario loads. A step reads the files of `workspace/` from the disk, in the way of `tests/okf-openspec-acceptance`. The package runs on `js` and `native`, the targets where `moonbitlang/x/fs` reads files.

Alternative considered: one feature file for each framework. That puts the facts of one framework together, but the comparison is the purpose of the change.

### SUITE-2. Record the current behavior, and nothing more

Each expectation states what Mission Control gives today, also when the answer is "nothing". Example: with no configuration, discovery finds no bundle in the BMAD fixture, because the fixture has no `index.md`. With a declared bundle for `_bmad-output`, discovery finds one folder bundle. Both are facts, and both get a scenario. When a later change makes Mission Control find more, that change updates the expectation in the same pull request, and the diff of the feature file shows the new behavior.

The suite calls the public functions of the libraries and of `pkgs/server/core` with the text of the fixture files. It starts no server process and uses no network. For discovery, the suite answers the steps of the `Inquiry` of `discover_bundles` from the fixture tree that it read from the disk, in the way of `run_discovery_inquiry` in `pkgs/server/core/bundle_discovery_test.mbt`. It does not use `FakeMachine`, which does not build on `js`. The configuration of the declared-bundle scenarios is a step of the scenario, not a file in the fixture.

### SUITE-3. EARS facts on the requirement lines

The suite gives the EARS classifier the text of each requirement line of each fixture: the LID spec lines, the Spec Kit `FR-NNN` items, the BMAD `FR` lines and the OpenSpec requirement texts. It gives each line two ranges: the sentence after the ID and the list marker, and the whole line. It records the facts of each range. A scenario also records the facts that the resource view of each document gives, so that the suite shows where Mission Control finds EARS text today and where it does not.

A scratch run of `@ears.parse_text` on the text of the fixtures, on 2026-12-10, gave these results:

| Text | Result |
| --- | --- |
| the save, list and remove sentences | `EventDriven` |
| the duplicate sentence | `UnwantedBehaviour` |
| `- [x] **BKMK-SAVE-001**: WHEN ...` (LID) | `ExpectedSystem` at offset 0 |
| `- **FR-001**: WHEN ...` (Spec Kit) | `ExpectedSystem` at offset 0 |
| `- FR1: WHEN ...` (BMAD) | `ExpectedSystem` at offset 0 |

`@ears.parse_markdown` on a LID spec line gave no requirement and no diagnostic: it skips a paragraph that does not start with an EARS keyword or a subject. So the EARS classifier finds the patterns of the three ID-first layouts only when a caller gives it the range after the ID. Each future adapter or profile for those layouts must select that range. The `expected-projection.md` of each framework states this.

### SUITE-4. The OpenSpec projection

For the OpenSpec fixture, the suite runs the OpenSpec adapter on the fixture files and checks the projection: one live intent item `add-bookmark-removal` with its stage, its status and its task progress; a reading packet with the proposal, the design, one proposed requirements specification, and the tasks; one main specification `bookmarks` with three requirements; and no diagnostic. The suite uses the names of `use-neutral-requirements-language`: the role `RequirementsSpecification(Proposed)` for the requirements specification of a change, and the role `RequirementsSpecification(Current)` for a main specification.

### SUITE-5. Links, findings and scores

A fixture has no `index.md`, so the suite loads the intent folder of each fixture as one bundle with `@okf.load_bundle` and a root: `openspec` for OpenSpec, `_bmad-output` for BMAD, `docs` for LID and `specs` for Spec Kit. The link graph of that bundle gives the broken links. The fixtures link their documents in the way of their frameworks: the LID high-level design links to the node design, the node design links to its specs, a BMAD story links to the PRD, and a Spec Kit plan links to its spec.

`Graph::orphans` (`pkgs/okf/graph.mbt:215`) counts only concepts. A document without a `type` is not a concept (`pkgs/okf/document.mbt:79`), so it gives no orphan for the BMAD, LID and Spec Kit fixtures. For the OpenSpec fixture, loaded with `OpenSpecProfile`, the profile derives a type for each file, and its relations link the proposal to the design, the tasks and the delta, and the delta to the main specification. So the proposal is the only orphan. The suite records these orphans, and it records each document without a backlink from `Graph::backlinks(key).is_empty()`, because that fact is the same for each framework.

For findings and scores, the suite uses the entry points of the server: `build_server_policy_layer` in `pkgs/server/core/rule_plans.mbt` with `RulePlan::merge`, and `evaluate_sdlc_pure` in `pkgs/server/core/scorecards.mbt` for the OpenSpec documents. The OpenSpec fixture gets the types, findings and scores of the OpenSpec profiles. The suite records no generic OKF finding, because the fixtures are not OKF bundles and those findings say nothing about SDD support.

### SRV-1. The OpenSpec profile only for an OpenSpec tree

The adversarial review found that `OpenSpecProfile` derives the type `Requirements Specification` for each bundle path of the form `specs/<name>/spec.md` (`classify_parts`, `pkgs/okf/openspec/profile.mbt:26`). The server loads most bundles with the profile only when the bundle is the `openspec` folder or its `index.md` uses the built-in `openspec` profile (`pkgs/server/analysis_cache.mbt:819`, `pkgs/server/scorecards.mbt:1026`). One loader does not: `build_scoring_bundle_from_files` in `pkgs/server/core/agent_verify.mbt` loads each bundle snapshot of an overlay verification with the profile. With a bundle at the workspace root, the Spec Kit file `specs/001-bookmarks/spec.md` gets the type `Requirements Specification` from the OpenSpec profile, and the OpenSpec rules apply to it. That breaks the rule that Mission Control does not depend on one framework.

This change adds `bundle_uses_openspec_profile(root_rel, bundle)` next to `should_include_openspec_classifiers` in `pkgs/server/core/rule_plans.mbt`, with the gate of the other loaders, and uses it in `build_scoring_bundle_from_files`. Tests in `pkgs/server/core/agent_verify_wbtest.mbt` cover the three cases: a Spec Kit file in a workspace-root bundle gets no type, a file of the `openspec` tree gets `Requirements Specification`, and a bundle that uses the `openspec` profile gets `Requirements Specification`. The first test fails without the gate.

Alternative considered: a root in `OpenSpecProfile` itself, so that `derive_metadata` reads only paths under its tree. The profile has no root when a caller makes it with `OpenSpecProfile()`, which most callers do, and `derive_metadata` gets a bundle path without its root. That change touches each caller of the profile and is larger than the fix of the one loader.

### TGT-1. The projection target of a framework without an adapter

Each `expected-projection.md` states, in tables, what a future adapter gives for the fixture:

- the work items, each with its origin path, its title, its stage and status, and its task progress;
- the requirements specifications, each with its scope (the current requirements of the product, or a change) and, for a change, the change that it belongs to;
- the artifact kind of each document of the fixture, or the statement that the adapter ignores the document.

Example, for the BMAD fixture: the work item of Story 1.3 has the origin `_bmad-output/implementation-artifacts/1-3-remove-a-bookmark.md`, the status from `sprint-status.yaml`, and the task progress from the checkboxes of its `Tasks / Subtasks` section. The PRD is a requirements specification with the baseline `current`.

The file is documentation. No test reads it in this change. The adapter change for the framework turns the tables into scenarios of its own suite and deletes the file or links to the scenarios. A table is easier to review than a serialized projection, and it does not break when the wire names change.

#### Sources

| Framework | Fact | Source |
| --- | --- | --- |
| OpenSpec | `openspec/specs/`, `openspec/changes/<name>/`, `openspec/changes/archive/` | https://github.com/Fission-AI/OpenSpec (README), release v2.3.0 of 2026-12-02; the pinned CLI in `.config/mise/config.toml` |
| BMAD | `output_folder` default `_bmad-output` | `src/core-skills/module.yaml` at tag `V6.12` of https://github.com/bmad-code-org/BMAD-METHOD |
| BMAD | `planning_artifacts` default `{output_folder}/planning-artifacts`, `implementation_artifacts` default `{output_folder}/implementation-artifacts`, `project_knowledge` default `docs` | `src/bmm-skills/module.yaml` at tag `V6.12` |
| BMAD | `{planning_artifacts}/prd.md`, `architecture.md`, `epics.md`; `{implementation_artifacts}/sprint-status.yaml` and `{story_key}.md` | `bmad-create-prd/workflow.md`, `bmad-create-architecture/steps/step-01-init.md`, `bmad-create-epics-and-stories/steps/`, `bmad-create-story/workflow.md` and `bmad-sprint-planning/workflow.md` at tag `v6.2.2`; `v6-shims/bmad-create-story/SKILL.md` at tag `V6.12` |
| BMAD | `FR1:` numbering of functional requirements | `bmad-create-prd/steps-c/step-09-functional.md` at tag `v6.2.2` |
| BMAD | epics headings (`## Epic N:`, `### Story N.M:`, Given/When/Then, FR coverage map) | `bmad-create-epics-and-stories/templates/epics-template.md` at tag `V6.12` |
| BMAD | story file sections and `Status:` | `v6-shims/bmad-create-story/template.md` at tag `V6.12` |
| BMAD | `sprint-status.yaml` keys and statuses | `bmad-sprint-planning/sprint-status-template.yaml` at tag `V6.12` |
| BMAD | `_bmad/_config/manifest.yaml`, `_bmad/<module>/config.yaml` | `tools/cli/installers/lib/core/manifest-generator.js` at tag `v6.2.2` |
| BMAD | v7 layout (ticket tree) | https://docs.bmad-method.org/reference/ticket-tree/, release v7.0.0 of 2026-11-29 |
| LID | MIT license, default branch `main` | https://github.com/jszmajda/lid (LICENSE) |
| LID | `docs/high-level-design.md`, `docs/intent/<node>/<node>-design.md` and `<node>-specs.md`, `// @spec` annotations, edit in place | README and `docs/decisions/spec-file-placement.md` at commit `64b2b6f0` |
| LID | spec line form, status markers `[x]`, `[ ]`, `[D]`, ID form `FEATURE-TYPE-NNN` | `docs/intent/extensions/extensions-specs.md` and `docs/high-level-design.md` at commit `64b2b6f0` |
| LID | `docs/arrows/index.yaml` schema version 2 | `plugins/arrow-maintenance/skills/arrow-maintenance/references/index-schema.md` at commit `64b2b6f0` |
| LID | design document sections | `plugins/linked-intent-dev/skills/linked-intent-dev/references/lld-templates.md` at commit `64b2b6f0` |
| Spec Kit | `.specify/memory/constitution.md` | `templates/commands/constitution.md` of https://github.com/github/spec-kit |
| Spec Kit | `specs/<NNN>-<short-name>/`, three digits | `scripts/bash/create-new-feature.sh` |
| Spec Kit | `spec.md`, `plan.md`, `tasks.md` sections; `FR-001`, `SC-001`, task line form | `templates/spec-template.md`, `templates/plan-template.md`, `templates/tasks-template.md` |
| Spec Kit | no deltas; the flow-forward convention | `docs/how-to/persisting-specs.md`, `docs/how-to/evolving-specs.md` |
| Spec Kit | release 1.5.0 of 2026-12-09 | https://github.com/github/spec-kit/releases |

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A framework changes its layout, and the fixture becomes old. BMAD v7 already did this. | The README of the fixtures gives the version of each layout. A fixture of a new layout is a new folder, such as `bmad-v7/`. The old fixture stays while projects use that layout. |
| A fixture copies text of a framework by accident. | The fixtures are hand-written for the bookmarks feature. They use the headings and keys of a framework, which are facts of a format, and no sentence from its templates. The review of the fixtures checks this. |
| The expectations record a weakness of today as if it were correct, for example no EARS facts in a LID spec file. | The feature files say in their descriptions that the scenarios record the current behavior and are not a target. The targets are in `expected-projection.md`. |
| The rename of `use-neutral-requirements-language` came to the integration branch after the suite. | The branch of that change moved the suite, the fixture documents and this text to its names: the role `RequirementsSpecification` with the baseline `Proposed` or `Current`, and the type `Requirements Specification`. |

## Open Questions

- Does the owner want a `bmad-v7/` fixture later? v7.0.0 came out on 2026-11-29 with a ticket tree layout, and the current BMAD documentation describes v7. This question does not change this change.
