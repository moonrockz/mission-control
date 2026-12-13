## MODIFIED Requirements

### Requirement: Hosted session orientation
WHEN preparing a hosted turn, the server SHALL supply deterministic Mission Control orientation within the UTF-8 byte budget (project, workspace, branch, action, policy, focus). WHEN the action is not assist-form, the server SHALL include workflow, tool pointers, and project guidance as space permits. WHEN the action is assist-form, the server SHALL omit workflow and general exploration guidance and include only a concise tool hint when attached tools fit.

#### Scenario: General session without advisory paths
- **WHEN** Claude or Codex receives a general turn with room for orientation and no advisory paths
- **THEN** it receives workspace orientation, workflow, and guidance matching the actual tool transport

#### Scenario: Launch from a view
- **WHEN** a client supplies the optional view_context on a new session and the quoted value fits
- **THEN** the first turn receives the view as quoted data without changing the bound target or permissions
- **AND** older requests without the field still work

#### Scenario: Little space remains
- **WHEN** optional guidance exceeds the remaining UTF-8 byte budget
- **THEN** whole sections are omitted without truncating the user prompt or breaking Unicode

#### Scenario: Assist form across tool transports and tight budgets
- **WHEN** the server prepares an `assist-form` turn with `Unattached`, `ManagedMcp`, or `HostedCatalog` tools, including when the remaining budget is full, one byte short of the tool hint, or contains multi-byte Unicode
- **THEN** whole sections are omitted cleanly without truncating the prompt or splitting Unicode
- **AND** workflow, scorecard, rule-plan, and `AGENTS.md` / `.agents/skills/` prompts are never included

## ADDED Requirements

### Requirement: Structural target label for form assist sessions
WHEN starting an `assist-form` session, the server SHALL record a bounded `SessionTargetLabel` (<= 80 Unicode scalar values, no control characters) derived solely from mode and resource kind (`Product`, `Product Suite`, `Component`) for creates and from the verified stored baseline (disambiguating conventional filenames via meaningful parent folder or bundle identity) for edits, without storing unsaved draft text.

#### Scenario: Create and edit form labels across all resource kinds
- **WHEN** users start `assist-form` sessions to create a Product, Product Suite, or Component with unsaved titles and explicit placements, and to edit `products/alpha/product.md` and `products/beta/product.md`
- **THEN** creates record `New Product`, `New Product Suite`, and `New Component` with zero unsaved title, placement, description, charter, attribute, or guidance text in `target_label` or `SessionStarted`
- **AND** the two edits record distinct labels (`Edit Product: alpha` and `Edit Product: beta`) derived from their verified stored baselines

#### Scenario: Replay older session logs and enforce Unicode bounds
- **WHEN** the server replays a `SessionStarted` event written without `target_label`, or derives an edit label at 79, 80, and 81 Unicode scalar values including non-BMP characters
- **THEN** older logs replay with `target_label: None` and fall back to bound `SubjectRef` rules
- **AND** derived labels strip control characters and truncate on Unicode scalar boundaries to at most 80 characters

### Requirement: Project committed provenance into session replies
WHEN recording, replaying, listing, reading, or streaming agent sessions, the server SHALL validate single-key `context_preparation` unions on disk, record updated provenance on follow-up turns even without an external handle, fold `ProvenanceRecorded` into `SessionSummaryView`, project `provenance` onto `AgentSessionSummaryDto` and `AgentSessionDetailDto`, and emit live `ProvenanceRecorded` events.

#### Scenario: Start, follow-up without handle, and malformed disk union
- **WHEN** a hosted session starts with model A, submits a follow-up with model B (with or without a captured external handle), or decodes a disk event containing both `FreshContext` and `InheritedContext`
- **THEN** `list_agent_sessions`, `read_agent_session`, and live events report the latest committed provenance (`FreshContext`, `InheritedContext`, or `UnknownContext` with model B)
- **AND** the multi-key malformed disk event is rejected by the codec instead of becoming `FreshContext`

#### Scenario: Session without provenance event
- **WHEN** a historical session stream has no `ProvenanceRecorded` event
- **THEN** `list_agent_sessions` and `read_agent_session` return `provenance: None` without error
