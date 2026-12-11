# intent/canonical-model Specification

## Purpose

Provide a pure, adapter-agnostic canonical intent and reading packet domain model unifying workflow items, requirements specifications with a baseline, changes of requirements, task checklists, and diagnostics across SDD adapters.

## Requirements

### Requirement: Deterministic workspace-scoped intent identity
The intent library SHALL derive each `IntentId` as an RFC 8141 URN of the form `urn:mc:intent:<slug>-<fnv1a32hex>` from the workspace URN, adapter identifier, and canonical origin key. WHEN a caller parses a valid `urn:mc:intent:` string, the intent library SHALL return an equal `IntentId`. IF the input breaks the URN format, THEN the intent library SHALL raise a typed `IntentIdError`.

#### Scenario: Distinct peer worktrees derive distinct intent URNs
- **WHEN** two peer worktrees each contain an OpenSpec change named `add-auth`
- **THEN** `IntentId::for_origin` produces two distinct, deterministic `urn:mc:intent:` identifiers that round-trip through `IntentId::IntentId`

#### Scenario: Malformed intent URN rejected
- **WHEN** a caller parses `not-a-urn` as an `IntentId`
- **THEN** parsing raises `IntentIdError` naming the invalid input

### Requirement: Validated intent identifiers and confined document paths
The intent library SHALL validate `AdapterId` and `StageId` as lowercase ASCII slugs (1 to 32 characters starting with a letter), `IntentTitle` as trimmed non-empty single-line text (1 to 200 characters without control characters), and `DocumentPath` as a normalized workspace-relative path (1 to 256 characters without `\`, `:`, leading `/`, `.` or `..` segments, empty segments, or control characters).

#### Scenario: Traversal and backslash paths rejected
- **WHEN** a caller parses `../secrets.md` or `specs\auth\spec.md` as a `DocumentPath`
- **THEN** parsing raises `DocumentPathError` with the specific rule violated

#### Scenario: Empty or multiline titles rejected
- **WHEN** a caller parses `"   "` or `"Line 1\nLine 2"` as an `IntentTitle`
- **THEN** parsing raises `IntentTitleError`

### Requirement: Monotonic reading packets and derived task progress
WHEN a caller constructs a `ReadingPacket` from ordered documents, the intent library SHALL number document steps monotonically from `1` to `N` and SHALL derive `TaskProgress` directly from the checklist items contained in those documents so completed count never exceeds total count.

#### Scenario: Reading packet numbers steps and computes task progress
- **WHEN** a caller builds a `ReadingPacket` with a proposal document and a tasks document containing 2 completed tasks out of 4
- **THEN** the documents receive steps `1` and `2`, and `task_progress()` reports `2` completed, `4` total, and `50` percent

### Requirement: Open IntentAdapter trait and deterministic projection composition
The intent library SHALL expose an open `IntentAdapter` trait for projecting workspace file snapshots into `IntentProjection` values. WHEN `compose_projections` combines projections from multiple adapters, it SHALL preserve all unique items in deterministic order and SHALL record a `DuplicateId` diagnostic without dropping the first item when two adapters emit the same `IntentId`.

#### Scenario: Duplicate intent identifier recorded as diagnostic
- **WHEN** two adapters emit projections containing the same `IntentId`
- **THEN** `compose_projections` keeps the first `IntentItem`, emits a `DuplicateId` diagnostic naming that `IntentId`, and preserves all other items

### Requirement: Role of a requirements specification
The intent library SHALL give one artifact role for a requirements specification. The role SHALL hold one baseline: `Proposed` for a specification that a change proposes, or `Current` for a specification that is accepted. The intent library SHALL give the role the label `Requirements specification` for each baseline, and SHALL give each baseline its label, `Proposed` or `Current`.

#### Scenario: Two baselines
- **WHEN** a caller makes the role of a requirements specification with the baseline `Proposed` and the role with the baseline `Current`
- **THEN** the two roles are not equal, each role has the label `Requirements specification`, and the baselines have the labels `Proposed` and `Current`

#### Scenario: Document of a reading packet by role
- **WHEN** a reading packet has a proposal and a requirements specification with the baseline `Proposed`, and a caller asks for the document with the role of a requirements specification with the baseline `Proposed`
- **THEN** the caller gets the requirements specification

### Requirement: Change of a requirement
The intent library SHALL hold each requirement of a document with its title, its text, its scenarios and no more than one change. The change SHALL be `Added`, `Modified`, `Removed` or `Renamed`. The intent library SHALL hold the earlier title of the requirement in the change `Renamed`. The intent library SHALL accept a requirement that has no change.

#### Scenario: Requirement of a current specification
- **WHEN** a caller makes a requirement with the title `Score floor` and no change
- **THEN** the requirement has the title `Score floor` and no change

#### Scenario: Modified requirement
- **WHEN** a caller makes a requirement with the title `Score floor` and the change `Modified`
- **THEN** the requirement has the change `Modified`

#### Scenario: Renamed requirement
- **WHEN** a caller makes a requirement with the title `Score floor` and the change `Renamed` with the earlier title `Minimum score`
- **THEN** the requirement has the title `Score floor`, and its change gives the earlier title `Minimum score`
