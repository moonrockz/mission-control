# Proposal

## Why

Mission Control knows about spec-driven development (SDD), but it must not depend on one SDD framework. Today only OpenSpec has an adapter and test data, so nothing shows what Mission Control does with the files of a different framework. A regression for a BMAD, LID or Spec Kit project can occur and no test finds it.

This change makes the claim a tested fact. Small fixture projects, one for each framework and all about the same feature, let a test compare what Mission Control finds in each. Example: the bookmarks feature has a requirement "save a bookmark". The OpenSpec fixture states it in a main specification, the LID fixture in a one-line EARS spec with the ID `BKMK-SAVE-001`, the Spec Kit fixture as `FR-001`, and the BMAD fixture as `FR1` in a PRD. The tests show which of these facts Mission Control finds today without a new adapter.

## What Changes

- Add four hand-written fixture projects under `tests/sdd-fixtures/`: `openspec/`, `bmad-v6/`, `lid/` and `spec-kit/`. Each fixture has the layout of its framework, as the official documentation or repository of the framework states it, and each describes the same small bookmarks feature. The content is original. No text comes from the repositories of the frameworks.
- Add a Gherkin acceptance suite under `tests/sdd-acceptance/` that records what Mission Control does today with each fixture, with no new adapter:
  - bundle discovery with and without a declared bundle;
  - the structure outline of each document;
  - the EARS facts of the LID specs and of other EARS requirement lines;
  - the link graph: broken links and orphans;
  - the scores and rule findings where a profile applies;
  - for the OpenSpec fixture, the canonical intent projection of the OpenSpec adapter.
- Add, next to the BMAD, LID and Spec Kit fixtures, an `expected-projection.md` file. It states the canonical projection that a future adapter for that framework must give: the work items, the requirements specifications with their `scope`, and the artifact kinds. No test reads these files in this change. Each later adapter change turns its file into a test.
- Load a bundle for an overlay verification with the OpenSpec profile only when the bundle is the `openspec` folder or uses the built-in `openspec` profile, as the other loaders of the server do. Today a Spec Kit file `specs/001-bookmarks/spec.md` in a workspace-root bundle gets the type `Requirements Specification` from the OpenSpec profile. The adversarial review of this change found this.
- Add a `README.md` to `tests/sdd-fixtures/` that gives the sources and the version of each framework layout, and the rules for a change to a fixture.

Out of scope:

- An adapter for BMAD, LID or Spec Kit. Each one is a later change.
- Failing, skipped or pending tests for an adapter that does not exist.
- Framework mapping schemes in the project dictionary (`.mission-control/dictionary/frameworks/<id>.ttl`). A parallel change adds them. This change does not use them.
- The rename of "Spec Delta" to "Requirements specification". The parallel change `use-neutral-requirements-language` does it, and its branch moves the suite and the fixture documents of this change to the new names.
- BMAD v7 and BMAD v4 layouts. The fixture follows v6. See design.md.
- A change to the OpenSpec adapter, to discovery, to the structure providers, to the classifiers or to the scoring. The only change of behavior is the gate of the OpenSpec profile for an overlay verification.

## Capabilities

### New Capabilities

- `intent/sdd-frameworks`: the reference fixtures of each supported SDD framework layout, the behavior of Mission Control that the acceptance suite records for each fixture, and the documented projection target for each framework that has no adapter.

### Modified Capabilities

None. The gate of the OpenSpec profile for an overlay verification has no requirement in an existing capability. Its requirement `No OpenSpec type outside an OpenSpec tree` is in `intent/sdd-frameworks`, with the fixtures that show it.

## Tracking

Campaign `delivery-visibility`, tracking issue https://github.com/moonrockz/mission-control/issues/141. Beads tracks the implementation tasks. Make the issue of the change with `bd` when the work starts, and link it in tasks.md.

## Impact

- Tests: new package `tests/sdd-acceptance/` in the `tests` module, which `moon.work` already lists. New fixture files under `tests/sdd-fixtures/`.
- Published modules: `moonrockz/mission-control-server` (`pkgs/server/core/agent_verify.mbt`, `pkgs/server/core/rule_plans.mbt`: a new public function `bundle_uses_openspec_profile`). The `tests` module is not published.
- CI: the new suite runs in `mise run test`, on the targets that its `moon.pkg` declares.
- Requirements: a new capability `intent/sdd-frameworks` in `openspec/specs/`.
