# intent/sdd-frameworks Specification

## Purpose

Keep one reference fixture project for each supported spec-driven development (SDD) framework, record in tests what Mission Control does with each fixture, and document the projection that a future adapter of each framework must give.

The four fixtures describe one bookmarks feature in the same state:

| Behavior | State | OpenSpec | BMAD v6 | LID | Spec Kit |
| --- | --- | --- | --- | --- | --- |
| save | done | main spec | `FR1`, Story 1.1 | `BKMK-SAVE-001` | `001` `FR-001` |
| duplicate | done | main spec | `FR2`, Story 1.1 | `BKMK-SAVE-002` | `001` `FR-002` |
| list | done | main spec | `FR3`, Story 1.2 | `BKMK-LIST-001` | `001` `FR-003` |
| remove | open | change `add-bookmark-removal` | `FR4`, Story 1.3 | `BKMK-DEL-001` | `002` `FR-001` |

## Requirements

### Requirement: Framework fixtures

The repository SHALL keep one fixture project for each of OpenSpec, BMAD v6, LID and Spec Kit, in the folder `tests/sdd-fixtures/<framework>/workspace/`. Each fixture SHALL have the folder layout and the file names that the official documentation or repository of its framework gives for the version that `tests/sdd-fixtures/README.md` states.

#### Scenario: Layout of the BMAD fixture

- **WHEN** a reader opens `tests/sdd-fixtures/bmad-v6/workspace/`
- **THEN** the reader finds `_bmad/bmm/config.yaml`, `_bmad-output/planning-artifacts/prd.md`, `architecture.md` and `epics.md`, and `_bmad-output/implementation-artifacts/sprint-status.yaml` with one story file for each story key

#### Scenario: Layout of the LID fixture

- **WHEN** a reader opens `tests/sdd-fixtures/lid/workspace/`
- **THEN** the reader finds `docs/high-level-design.md`, `docs/intent/bookmarks/bookmarks-design.md`, `docs/intent/bookmarks/bookmarks-specs.md` and `docs/arrows/index.yaml`, and source and test files with `@spec` annotations

#### Scenario: Layout of the Spec Kit fixture

- **WHEN** a reader opens `tests/sdd-fixtures/spec-kit/workspace/`
- **THEN** the reader finds `.specify/memory/constitution.md` and the feature folders `specs/001-bookmarks/` and `specs/002-bookmark-removal/`, each with `spec.md`, `plan.md` and `tasks.md`

#### Scenario: Layout of the OpenSpec fixture

- **WHEN** a reader opens `tests/sdd-fixtures/openspec/workspace/`
- **THEN** the reader finds `openspec/config.yaml`, the main specification `openspec/specs/bookmarks/spec.md` and the live change `openspec/changes/add-bookmark-removal/`

### Requirement: One feature in each fixture

Each fixture SHALL describe the bookmarks feature with the four behaviors save, duplicate, list and remove. Each fixture SHALL show the save, duplicate and list behaviors as done work and the remove behavior as open work, in the form that its framework uses for done and open work.

#### Scenario: Open work in each framework

- **WHEN** a reader looks for the remove behavior in each fixture
- **THEN** the OpenSpec fixture has it in a live change with open tasks, the BMAD fixture has Story 1.3 with the status `in-progress`, the LID fixture has the spec `BKMK-DEL-001` with the marker `[ ]`, and the Spec Kit fixture has the feature `002-bookmark-removal` with open tasks

### Requirement: Original fixture content

The fixtures SHALL contain no sentence that is copied from a repository or from the documentation of a framework. The file `tests/sdd-fixtures/README.md` SHALL give, for each fixture, the framework version, the sources of the layout and the license of each source.

#### Scenario: Sources of a fixture

- **WHEN** a reader opens `tests/sdd-fixtures/README.md`
- **THEN** the reader finds, for each fixture, the framework version or commit, a link to each source of the layout, and the license of the framework

### Requirement: Discovery without configuration

WHEN the server discovers the bundles and the sources of a fixture workspace that has no configuration file, the server SHALL report no bundle. The server SHALL report one OpenSpec source for the OpenSpec fixture and no source for the BMAD, LID and Spec Kit fixtures.

#### Scenario: No bundle in a fixture without an index

- **WHEN** the server discovers the bundles of the BMAD, LID or Spec Kit fixture with the default strategies
- **THEN** the server reports no bundle and no problem

#### Scenario: OpenSpec source

- **WHEN** the server composes the sources of the OpenSpec fixture
- **THEN** the server reports one OpenSpec source for the folder `openspec`

### Requirement: Discovery with a declared bundle

WHEN the project configuration of a fixture workspace declares a bundle with the path of the intent folder of the fixture, the server SHALL report one folder bundle for that folder, found by the `declared` strategy. The intent folder SHALL be `_bmad-output` for BMAD, `docs` for LID and `specs` for Spec Kit.

#### Scenario: Declared BMAD output

- **WHEN** the project configuration of the BMAD fixture declares the bundle path `_bmad-output`
- **THEN** the server reports one folder bundle `_bmad-output` found by `declared`

### Requirement: Outline of fixture documents

WHEN the SDD acceptance suite asks for the outline of a file of a fixture, the server SHALL give the outline of the Markdown structure provider for a Markdown file, and an outline with no parts for a file of a different type, such as YAML or TypeScript.

#### Scenario: Outline of a LID specs file

- **WHEN** the suite asks for the outline of `docs/intent/bookmarks/bookmarks-specs.md` of the LID fixture
- **THEN** the outline has a section for each heading of the file, and a list item part for each spec line

#### Scenario: Outline of the BMAD sprint status

- **WHEN** the suite asks for the outline of `_bmad-output/implementation-artifacts/sprint-status.yaml`
- **THEN** the outline has no parts

### Requirement: EARS facts on requirement sentences

WHEN the EARS classifier gets the range of the requirement sentence of a behavior, without the ID or the list marker before it, the EARS classifier SHALL give the pattern `event-driven` for save, list and remove, and the pattern `unwanted-behaviour` for duplicate, in each fixture.

#### Scenario: Same patterns in each framework

- **WHEN** the suite gives the EARS classifier the sentence of each behavior from the LID spec lines, the Spec Kit `FR-NNN` items, the BMAD `FR` lines and the OpenSpec requirements
- **THEN** the patterns are equal for the same behavior in the four fixtures

### Requirement: EARS facts on lines with an ID

WHEN the EARS classifier gets the range of a whole requirement line that starts with a requirement ID, such as `BKMK-SAVE-001`, `FR-001` or `FR1`, the EARS classifier SHALL give the `ears-problem` fact `expected-system` and no `ears-pattern` fact.

#### Scenario: LID spec line with its ID

- **WHEN** the suite gives the EARS classifier the whole line of the spec `BKMK-SAVE-001`
- **THEN** the classifier gives the `ears-problem` fact `expected-system` and no `ears-pattern` fact

### Requirement: EARS facts in the resource view

WHEN the server makes the resource view of a fixture document, the view SHALL have `ears-pattern` facts only for the requirement parts of OpenSpec documents in the `openspec/` folder. The view of a BMAD, LID or Spec Kit document SHALL have no EARS fact.

#### Scenario: OpenSpec requirement

- **WHEN** the server makes the resource view of `openspec/specs/bookmarks/spec.md` of the OpenSpec fixture
- **THEN** the requirement part of the save behavior has the `ears-pattern` fact `event-driven`

#### Scenario: LID specs file

- **WHEN** the server makes the resource view of `docs/intent/bookmarks/bookmarks-specs.md` of the LID fixture
- **THEN** the view has no `ears-pattern` fact and no `ears-problem` fact

### Requirement: Link graph of a fixture

WHEN the SDD acceptance suite builds the link graph of a fixture, loaded as one bundle from its intent folder, the link library SHALL report no broken link. The link library SHALL report no orphan for the BMAD, LID and Spec Kit fixtures, because their documents have no type and are not concepts. The link library SHALL report the proposal of the change as the only orphan of the OpenSpec fixture.

#### Scenario: Links of the LID fixture

- **WHEN** the suite builds the link graph of the LID fixture from the folder `docs`
- **THEN** the graph has no broken link and no orphan, and the link from the high-level design to `intent/bookmarks/bookmarks-design.md` resolves

#### Scenario: Orphan of the OpenSpec fixture

- **WHEN** the suite builds the link graph of the OpenSpec fixture from the folder `openspec` with the OpenSpec profile
- **THEN** the only orphan is `changes/add-bookmark-removal/proposal.md`

### Requirement: Documents without a backlink

WHEN the SDD acceptance suite builds the link graph of a fixture, the SDD acceptance suite SHALL record each document of the fixture that has no backlink, from the backlinks of the link graph, also when the link library reports no orphan.

#### Scenario: Entry documents of the LID fixture

- **WHEN** the suite asks for the backlinks of each document of the LID fixture
- **THEN** the high-level design has no backlink and the node design has a backlink from the high-level design

### Requirement: Rule findings and scores of a fixture

WHEN the server applies its rule plan to a fixture, the OpenSpec profiles SHALL give their types, findings and scores to the documents of the OpenSpec fixture, and the OpenSpec checks SHALL report no error finding.

#### Scenario: OpenSpec fixture passes the OpenSpec checks

- **WHEN** the server validates the OpenSpec fixture with its rule plan
- **THEN** the report has no finding with the severity error, and each OpenSpec document has a score

### Requirement: No OpenSpec type outside an OpenSpec tree

WHEN the server loads a bundle for scoring, the server SHALL load it with the OpenSpec profile only when the bundle is the `openspec` folder or its `index.md` uses the built-in `openspec` profile. The server SHALL give no OpenSpec type to a document of a different bundle, also when its path has the form `specs/<name>/spec.md`.

#### Scenario: Spec Kit fixture as a workspace-root bundle

- **WHEN** the server loads the Spec Kit fixture as one bundle at the workspace root
- **THEN** the server does not use the OpenSpec profile, and `specs/001-bookmarks/spec.md` has no type

#### Scenario: Bundle that uses the OpenSpec profile

- **WHEN** the server loads a workspace-root bundle whose `index.md` uses the built-in `openspec` profile
- **THEN** the document `specs/bookmarks/spec.md` has the type `Requirements Specification`

### Requirement: Projection of the OpenSpec fixture

WHEN the OpenSpec adapter projects the files of the OpenSpec fixture, the adapter SHALL give one intent item `add-bookmark-removal` in the stage `implement` with the status `Active`, one main specification `bookmarks` with three requirements, and no diagnostic.

#### Scenario: Live change

- **WHEN** the OpenSpec adapter projects the OpenSpec fixture
- **THEN** the item `add-bookmark-removal` has a reading packet with the proposal, the design, one proposed requirements specification that adds the remove behavior, and the tasks, and its task progress counts the done and the open tasks of `tasks.md`

#### Scenario: Main specification

- **WHEN** the OpenSpec adapter projects the OpenSpec fixture
- **THEN** the projection has one main specification for `openspec/specs/bookmarks/spec.md` with the save, duplicate and list requirements

### Requirement: Projection targets of frameworks without an adapter

The repository SHALL keep the file `expected-projection.md` next to the workspace of each fixture whose framework has no adapter. The file SHALL state the work items, the requirements specifications with their scope, and the artifact kind of each document that a future adapter gives for the fixture. The SDD acceptance suite SHALL NOT read the file.

#### Scenario: Target of the LID fixture

- **WHEN** a reader opens `tests/sdd-fixtures/lid/expected-projection.md`
- **THEN** the reader finds the requirements specification `docs/intent/bookmarks/bookmarks-specs.md` with the baseline `current`, and the open work of the spec `BKMK-DEL-001`

#### Scenario: No test for a missing adapter

- **WHEN** a reader searches the SDD acceptance suite for a skipped, pending or failing scenario
- **THEN** the reader finds none

### Requirement: Recorded behavior fails on a change

WHEN a change alters what Mission Control gives for a fixture in discovery, outline, EARS facts, link graph, findings, scores or projection, the SDD acceptance suite SHALL fail in `mise run test` on the `js` and `native` targets.

#### Scenario: New discovery behavior

- **WHEN** a change makes the server report a bundle in the BMAD fixture without configuration
- **THEN** the scenario of discovery without configuration fails until the change updates the expectation

### Requirement: Open IntentSyncAdapter trait and sync domain model
The intent library SHALL expose an open `IntentSyncAdapter` trait alongside `IntentAdapter` with zero I/O on all four targets (`wasm`, `wasm-gc`, `js`, `native`). The intent library SHALL define immutable domain types for portable URIs, sync links, semantic fingerprints, exact-byte digests, draft digests, drift states, conflicts, and pure file write plans.

#### Scenario: Custom sync adapter registers through the open trait
- **WHEN** a caller implements `IntentSyncAdapter` for a custom `AdapterId` and invokes it on pure file snapshots
- **THEN** the caller receives typed adopt, materialize, and reconcile plans without modifying `pkgs/intent`

#### Scenario: Built-in Superpowers adapter identifier
- **WHEN** a caller requests the built-in Superpowers adapter identifier from the intent library
- **THEN** the intent library returns `AdapterId("superpowers")` equal to `AdapterId::superpowers()`

### Requirement: Semantic drift fingerprints
The intent library SHALL compute a deterministic `SemanticFingerprint` (`fnv1a64:<16-lowercase-hex>`) over LF-normalized UTF-8 text, excluding `x-intent-sync` frontmatter on product intent documents. WHEN comparing current semantic fingerprints against a recorded sync link, the intent library SHALL classify drift as `InSync`, `ProductChanged`, `FrameworkChanged`, `BothChanged`, `MissingProduct`, or `MissingFramework`.

#### Scenario: Both sides modified after hand-off
- **WHEN** the product intent document and a linked framework file both change semantically after the recorded sync link
- **THEN** the intent library classifies the link as `BothChanged` and records both current and expected fingerprints

### Requirement: Exact-byte concurrency digests
The intent library SHALL compute a separate `ExactByteDigest` (`fnv1a64:<16-lowercase-hex>:<byte-len>`) over raw unnormalized file bytes, including `x-intent-sync` metadata and exact CRLF or LF line endings, strictly for compare-and-swap concurrency verification.

#### Scenario: Line-ending and metadata-only edits preserve semantic equality but change concurrency token
- **WHEN** a caller modifies only CRLF/LF line endings or only `x-intent-sync` metadata in a product intent document
- **THEN** `SemanticFingerprint` remains equal and classifies as `InSync`, while `ExactByteDigest` changes

### Requirement: Authoritative ownership and OKF frontmatter preservation
The intent library SHALL enforce one authoritative side for each sync operation and SHALL NOT perform a silent two-way prose merge. The framework artifact SHALL be authoritative during `adopt`, and the `Ready` product intent document SHALL be authoritative during `materialize`. WHEN updating `x-intent-sync`, the intent library SHALL preserve existing YAML frontmatter comments and unknown `x-*` keys.

#### Scenario: Materialize refused before Ready status
- **WHEN** a caller plans `materialize` for a product intent document whose status is `Draft`
- **THEN** the intent library refuses the operation with a typed `NotReady` error and emits no planned file writes

#### Scenario: Updating x-intent-sync preserves comments and custom extension keys
- **WHEN** a caller updates `x-intent-sync` on a product intent document containing YAML frontmatter comments and an `x-owner-team` key
- **THEN** the updated document retains the YAML comments and `x-owner-team` key without adding unknown-key warnings

### Requirement: Reconcile draft and explicit conflict reporting
WHEN a caller plans `reconcile`, the intent library SHALL generate a reviewable draft updating only product-owned purpose and scope fields or recorded fingerprints. IF both sides changed after the recorded link, THEN the intent library SHALL emit explicit conflict records and SHALL require human approval before any write applies.

#### Scenario: Reconcile flags conflict when both sides changed
- **WHEN** a caller plans `reconcile` for a link in state `BothChanged`
- **THEN** the reconcile draft contains at least one explicit conflict naming the affected scope or requirement sections and marks approval as required

### Requirement: Canonical reconcile draft digest
WHEN the intent library builds a reconcile draft, the intent library SHALL compute a canonical `draft_digest` committing to the exact planned file writes, target paths, expected `ExactByteDigest` concurrency tokens, and conflict resolutions.

#### Scenario: Altered planned output changes canonical draft digest
- **WHEN** two reconcile drafts share identical source semantic fingerprints and exact-byte tokens but differ in a planned output write or conflict resolution
- **THEN** the two drafts produce different canonical `draft_digest` values

### Requirement: OpenSpec sync adapter
The OpenSpec sync adapter SHALL implement `IntentSyncAdapter` with adapter identifier `openspec`. WHEN materializing a `Ready` product intent item, the adapter SHALL plan native OpenSpec files (`proposal.md`, `design.md`, `specs/<capability>/spec.md`, `tasks.md`) with a portable `mc-intent:` URI back-link and no custom YAML frontmatter. WHEN adopting an OpenSpec change, the adapter SHALL plan a linked product intent document.

#### Scenario: Materialized OpenSpec change uses portable URI back-link and OpenSpec layout
- **WHEN** the OpenSpec sync adapter materializes a `Ready` product intent item for slug `add-billing-alerts` and capability `billing/alerts`
- **THEN** the plan produces `openspec/changes/add-billing-alerts/proposal.md`, `design.md`, `specs/billing/alerts/spec.md`, and `tasks.md` with a portable `mc-intent:` URI back-link (no cross-repo `../` path) and updates the product intent document with `x-intent-sync` metadata

#### Scenario: Invalid change slug rejected on materialize
- **WHEN** a caller requests OpenSpec materialization with slug `../escape`, `CON`, or trailing-dot segment `alerts.` on Windows
- **THEN** the OpenSpec sync adapter raises a typed path safety error and emits no planned file writes

### Requirement: Superpowers intent projection
The Superpowers adapter SHALL implement `IntentAdapter` with adapter identifier `superpowers` and configurable spec and plan directories defaulting to `docs/superpowers/specs/` and `docs/superpowers/plans/`. WHEN projecting a workspace snapshot, the adapter SHALL pair spec and plan files into canonical `IntentItem` values and SHALL count only non-fenced task checkboxes for `TaskProgress`.

#### Scenario: Superpowers spec and plan projected ignoring fenced example checkboxes
- **WHEN** the Superpowers adapter projects `docs/superpowers/specs/2026-12-10-bookmark-removal-design.md` and `docs/superpowers/plans/2026-12-10-bookmark-removal.md` containing one completed task, two open tasks, and two `- [ ]` checkboxes inside a fenced code block
- **THEN** the projection contains one `IntentItem` with adapter `superpowers`, slug `bookmark-removal`, stage `implement`, status `Active`, a two-document reading packet, and task progress `1` completed out of `3`

### Requirement: Superpowers sync adapter
The Superpowers sync adapter SHALL implement `IntentSyncAdapter` with adapter identifier `superpowers` and configurable directory options. WHEN the Superpowers sync adapter materializes a `Ready` product intent item with a valid `YYYY-MM-DD` calendar date, the adapter SHALL plan native Superpowers spec and plan files with a portable `mc-intent:` URI back-link.

#### Scenario: Invalid calendar date rejected on Superpowers materialize
- **WHEN** a caller requests Superpowers materialization with date `2026-02-30`
- **THEN** the Superpowers sync adapter raises a typed date validation error and emits no planned file writes

#### Scenario: Superpowers materialize generates spec and plan with portable back-link
- **WHEN** the Superpowers sync adapter materializes a `Ready` product intent item with date `2026-12-10` and slug `bookmark-removal`
- **THEN** the plan creates `docs/superpowers/specs/2026-12-10-bookmark-removal-design.md` and `docs/superpowers/plans/2026-12-10-bookmark-removal.md` with portable `mc-intent:` URI back-links and updates `x-intent-sync` on the product intent document

### Requirement: Superpowers reference fixture
The repository SHALL keep one original Superpowers reference fixture in `tests/sdd-fixtures/superpowers/workspace/` describing the same bookmarks feature in the official Superpowers layout (`docs/superpowers/specs/` and `docs/superpowers/plans/`). The file `tests/sdd-fixtures/README.md` SHALL record its version, layout sources, and license.

#### Scenario: Superpowers fixture projects through the Superpowers adapter
- **WHEN** the SDD acceptance suite projects `tests/sdd-fixtures/superpowers/workspace/` with the Superpowers adapter
- **THEN** the projection contains one active `IntentItem` for bookmark removal with its spec and plan documents and zero diagnostics
