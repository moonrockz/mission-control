# Proposal

## Why

Mission Control reads the documents of more than one spec-driven development (SDD) framework, but its own language has a term of one framework. "Spec Delta" is the OpenSpec name for a file that states the changes to a specification. The canonical intent model, the wire contract, the facts of a resource view and the web UI use that name as the name of a Mission Control concept.

Other frameworks have no delta:

| Framework | What the framework writes |
| --- | --- |
| OpenSpec | A delta spec for each capability of a change, with the sections `ADDED`, `MODIFIED`, `REMOVED` and `RENAMED` |
| BMAD v6 | Full planning documents (PRD, architecture, epics) and full stories |
| GitHub Spec Kit | A full `spec.md`, `plan.md` and `tasks.md` for each feature |
| LID | Documents that the author edits in place, so that each document shows the current intent |

Example: the `spec.md` of a Spec Kit feature states each requirement of the feature. It is not a delta, so Mission Control cannot give it the role `SpecDelta` or the fact `type: Spec Delta` without a false statement.

The intended outcome is one neutral language. A document that states requirements is a requirements specification (the term of ISO/IEC/IEEE 29148). Two facts hold what the word "delta" held: the baseline of the specification, and the change of each requirement.

## What Changes

- Use the product term "Requirements specification" where Mission Control used "Spec Delta", "Main Spec" or "Specification" for its own concept.
- Add the fact `baseline` about a requirements specification, with the values `proposed` (a change proposes the specification) and `current` (the specification is accepted). The word is the baseline vocabulary of ISO/IEC/IEEE 29148. The word "scope" is not used, because that standard, LID and the configuration of Mission Control use it with different meanings.
- Add the fact `requirement-change` about a requirement, with the values `added`, `modified` and `removed`. Each fact has the origin that `resource/classification` defines. The OpenSpec profile, which reads the changes that an author states in delta sections, gives the fact with the built-in origin. The field `change` of the OpenSpec profile continues to hold the name of a change.
- **BREAKING** (`moonrockz/intent`): replace the artifact roles `SpecDelta` and `MainSpec` with one role for a requirements specification that has a baseline. Replace `RequirementDeltaKind` with a requirement change, and `RequirementDelta` with a requirement that has an optional change. The change `Renamed` holds the earlier title of the requirement.
- **BREAKING** (`moonrockz/mission-control-contracts`, a wire format change): the JSON of the artifact role and of a requirement in the reply of `list_workspace_intent` changes. The role strings `SpecDelta` and `MainSpec` and the member `kind` of a requirement go away.
- **BREAKING** (`moonrockz/okf`): the OpenSpec profile gives the type `Requirements Specification` with a `baseline` where it gave the types `Specification` and `Spec Delta`. A native OKF bundle with OpenSpec content, a rule selector and a Rego rule that use the two old type names must change.
- Change the behavior of the OpenSpec adapter for a requirement that has no stated change. A requirement of a current specification, and a requirement of a proposed specification that is in no delta section, has no change. Before this change the adapter gave the kind `Added`.
- Give a renamed requirement from the `FROM:` and `TO:` lines of a `RENAMED Requirements` section. Before this change the adapter gave no requirement for a rename, so no code made the kind `Renamed`.
- Change the labels of the web UI in Review, Plan, Build, the Knowledge Base reader and the mockup data. A requirement card shows its change from the `requirement-change` fact. A label for the collection of the specifications with the baseline `current` uses the word `current`, where it used `main`.
- Keep the OpenSpec word where the text names the concept of OpenSpec: in the OpenSpec profile (`okf/openspec`), the OpenSpec adapter (`app/openspec-adapter`), the OpenSpec extension (`apps/openspec-ext`), the OpenSpec schema and the OpenSpec skills.

Out of scope:

- The derivation of requirement changes from version control: the pure comparison of two versions, the shell that reads the base version from Git, and the fact origin for version control. See [Changes from version control](#changes-from-version-control).
- An adapter or a profile for BMAD v6, Spec Kit or LID. The change `add-sdd-fixtures` adds their fixtures.
- The project data dictionary and the term audit. The change `add-project-domain-language` adds them, with the concept `https://mission-control.local/ns/artifact-kind#requirements-specification` for this kind and the mapping schemes of the frameworks.
- The UI text that shows the term of the framework as context, such as "Requirements specification (OpenSpec: delta spec)". The source of that text is the mapping scheme of the data dictionary.
- The names of the rules and the classifiers of the OpenSpec profile that have the word `delta`, such as `openspec-delta-unknown-capability` and `openspec-delta-section`, and the facts `type: Delta Section` and `operation`. They name the delta sections of OpenSpec, and the configuration of a user refers to the rule names.
- The names of the scenarios in `openspec/specs/`. A scenario name is a label, and a delta cannot change it. Some names keep the words "spec delta" and "main specification".
- The words "main specification" in the text of a requirement that this change does not edit for a different reason. There they name the `openspec/specs/` file of OpenSpec.
- The archived changes in `openspec/changes/archive/`.

### Changes from version control

A framework without deltas needs its requirement changes from version control: a pure function that compares the requirements of the base version and of the head version by identity, and a shell that reads the base version from Git. This change has neither. The change `derive-requirement-changes-from-git`, after `add-sdd-fixtures`, adds them together, with the fact origin and the cache.

The reasons, with measurements from this branch on 2026-12-10:

| Fact | Measurement |
| --- | --- |
| Callers of the comparison | 0 in this change. A function with its laws and no caller is code that no user can reach. |
| Size of the rename | `git grep -n -i "spec.\?delta"` gives 288 lines in 79 files outside `openspec/changes/archive/` and the UI bundle. The change also has two public APIs and one wire format. |
| Processes for each request | The collection of workspace intent starts no process now: `pkgs/server/core/openspec_adapter.mbt` has no `Run` step. The derivation needs 6 calls of Git for each request (repository, base name, base commit, merge base, files at the base, changed paths) and 1 call for each changed specification. |
| Time of one call | 42 ms to 62 ms for `git rev-parse`, `git diff --name-only` and `git show` on the development machine (Windows ARM64, 3 to 5 runs each). 6 calls are 250 ms or more for each `list_workspace_intent` request, so the shell needs a cache decision. |
| Documents that need it | 1 intent adapter is in the code (`OpenSpecIntentAdapter`), and its framework states its changes. No fixture of a framework without deltas is in the repository. |

Two design questions also belong to that change:

- A removed requirement has no part in the head text, so a `requirement-change` fact about a part cannot hold it.
- A fact origin for version control changes the trust rule of `resource/classification`, which is a security boundary.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `intent/canonical-model`: add the role of a requirements specification with its baseline, and the change of a requirement.
- `contracts/commands`: change the JSON of the artifact role and of a requirement in the workspace intent reply.
- `okf/openspec`: give the type `Requirements Specification` with the `baseline` fact, and the `requirement-change` fact of each requirement in a delta section; change the type names of the native form.
- `app/openspec-adapter`: use the role with a baseline, give the change of a requirement only when the document states it, give a renamed requirement from the rename lines, and use the name "requirement" where the text had "requirement delta".
- `app/resource-views`: show the change of a requirement card from the `requirement-change` fact; use the neutral term in the examples.
- `app/workspace-shell`: show the neutral name and the baseline of a requirements specification, use the word `current` in the labels of the collection, and use the neutral term for the documents of the Structured mode of Review.
- `app/scorecards-and-sdlc`: use the neutral term in the examples.
- `resource/classification`: use the neutral type name in the examples.
- `okf/classifiers`: use the neutral type name and the baseline in the examples of facts from metadata.
- `okf/rego-rules`: use the neutral type name in the input of a Rego classifier, and the neutral term in the examples.
- `okf/rule-packs`: use the neutral type name in the selector examples.
- `okf/scoring`: use the neutral type name in the selector examples.

## Tracking

- Campaign: `delivery-visibility`, tracking issue [#141](https://github.com/moonrockz/mission-control/issues/141), change 2 of the campaign. The campaign uses the CI-optimized campaign flow.
- Beads tracks the implementation tasks. Make the issue of the change with `bd` when the work starts, and link it here.

## Impact

- Published modules with a breaking change: `moonrockz/intent` (public API), `moonrockz/mission-control-contracts` (public API and wire format), `moonrockz/okf` (types of the OpenSpec profile, and the facts that it gives).
- Published modules that change with no breaking change of their own API: `moonrockz/mission-control-server` (the OpenSpec adapter and the path classifier of a live change), `moonrockz/mission-control-web` (labels, cards and mockup data), `moonrockz/mission-control-cli` and `moonrockz/mission-control-desktop` (they carry the server and the UI bundle).
- Not changed: `moonrockz/resource` (only the examples of its requirements change), `moonrockz/openspec-ext`, `moonrockz/ears`, `moonrockz/rego`.
- Wire format: a client and a server of different versions cannot exchange the reply of `list_workspace_intent`. The server and the web UI ship together, so no migration is necessary for them.
- Formats on disk: a native OKF bundle with the frontmatter `type: Specification` or `type: Spec Delta` must change to `type: Requirements Specification` with `baseline`. A rule pack with `type: Spec Delta` or `type: Specification` in a selector must change.
- Generated files: `pkgs/server/ui/bundle.mbt` (`mise run web:bundle`), `apps/web/theme/page_css.generated.mbt` when a CSS class changes (`mise run web:assets`), and each `pkg.generated.mbti` of a changed package.
- Documentation: `docs/guides/okf-and-openspec.md`, `docs/guides/validate-knowledge.md`, `docs/guides/web-ui.md` with its screenshots, `pkgs/okf/README.md`, `pkgs/okf/packs/README.mbt.md` and `pkgs/intent/README.md`.
- CI: the change edits code, so the final pull request of the campaign gets a full run.
