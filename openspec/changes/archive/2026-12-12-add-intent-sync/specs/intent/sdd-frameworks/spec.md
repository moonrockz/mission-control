# intent/sdd-frameworks Delta Specification

## ADDED Requirements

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
