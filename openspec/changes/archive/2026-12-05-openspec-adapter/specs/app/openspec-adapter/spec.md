# app/openspec-adapter Specification

## Purpose
Parse live OpenSpec changes and main specifications from a workspace into canonical intent projections and surface them in the server RPC and web UI.

## ADDED Requirements

### Requirement: OpenSpec adapter implements canonical IntentAdapter
The server SHALL provide an `OpenSpecIntentAdapter` implementing `@intent.IntentAdapter` with adapter identifier `openspec` that maps workspace OpenSpec documents into a canonical `IntentProjection`.

#### Scenario: Active OpenSpec change parsed into reading packet
- **WHEN** `OpenSpecIntentAdapter` projects `openspec/changes/add-audit/proposal.md`, `design.md`, `specs/audit/spec.md`, and `tasks.md`
- **THEN** the projection contains one `IntentItem` with slug `add-audit`, canonical reading packet documents in role order, parsed requirement deltas, and parsed checklist task progress

#### Scenario: Archived changes excluded from active items
- **WHEN** `openspec/changes/archive/2026-12-05-old/proposal.md` is present in the workspace document set
- **THEN** `OpenSpecIntentAdapter` omits archived change directories from active `IntentItem`s

#### Scenario: Main specs collected separately
- **WHEN** `openspec/specs/cli/version/spec.md` is present in the workspace document set
- **THEN** `OpenSpecIntentAdapter` collects it as a `MainSpec` document in `IntentProjection::specs`

### Requirement: Symlink-confined OpenSpec workspace traversal
WHEN the server inspects a workspace for OpenSpec intent, the server SHALL traverse `openspec/changes/` and `openspec/specs/` through pure `Inquiry` steps and SHALL refuse to read any directory or file whose canonical real path escapes the workspace root.

#### Scenario: Symlink escape skipped with diagnostic
- **WHEN** a file inside `openspec/changes/escape/proposal.md` resolves outside the workspace root
- **THEN** the server skips reading the escaped file and records a parse diagnostic in the returned `WorkspaceIntent`

### Requirement: Live workspace intent RPC
WHEN a client invokes `list_workspace_intent` with a valid `WorkspaceRef`, the server SHALL inspect the target workspace and SHALL return a `WorkspaceIntent` reply containing its live items, main specs, and diagnostics.

#### Scenario: Unknown workspace refused
- **WHEN** a client invokes `list_workspace_intent` for an unknown project or workspace ID
- **THEN** the server refuses the call with a human-readable message

### Requirement: Live OpenSpec display in web UI
WHEN the active workspace has live OpenSpec changes returned by `list_workspace_intent`, the UI SHALL display those live changes, stages, reading packet documents, and task counts in Plan, Build, and Review.

#### Scenario: Real OpenSpec change visible in Plan and Review
- **WHEN** a user opens a workspace containing `openspec/changes/add-live-audit/`
- **THEN** the Plan perspective lists the live change title and the Review perspective renders its live reading packet documents
