# Spec Delta

## MODIFIED Requirements

### Requirement: Live workspace switching
WHILE an open project has one or more workspaces, the UI SHALL render peer workspaces in the sidebar as 3-row minimal cards (Row 1: glyph, branch-first label, and rollup grade badge; Row 2: active workflow item context; Row 3: compact telemetry counts using the live available mount count once loaded) with collapsible disclosure (keeping full paths in tooltips and the header), and SHALL call `open_workspace` and update `#/projects/<project-urn>/workspaces/<workspace-urn>` on selection.

#### Scenario: Switch between Git worktree workspaces in the UI
- **WHEN** an open Git project has two peer workspaces and a user selects the second workspace in the sidebar or command palette
- **THEN** the UI switches the active workspace, updates the URL hash to its URN, and keeps the open project

#### Scenario: Workspace card displays 3 rows for branch, active context, and telemetry
- **WHEN** a present workspace card renders inside a multi-workspace project in the sidebar and live sources are loaded for the active workspace
- **THEN** Row 1 displays the branch and rollup grade, Row 2 displays the active workflow item context, and Row 3 displays compact preview telemetry counts with the live available mounted source count on the active card (without showing fake mount counts on unloaded sibling cards) instead of the raw worktree folder basename, while the full folder name and path remain available in the card tooltip

#### Scenario: Collapse and expand a multi-workspace project tree
- **WHEN** a user activates the disclosure control on an open multi-workspace project in the desktop sidebar or the mobile project sheet
- **THEN** the nested workspace cards hide or reappear, `aria-expanded` updates, the collapsed project card displays the active workspace branch and rollup grade, and the mobile project sheet stays open

#### Scenario: Single-workspace project collapses cleanly
- **WHEN** an open project has exactly one workspace
- **THEN** the primary sidebar shows one minimal project card with its backend glyph and rollup grade without a redundant nested workspace list

#### Scenario: Hash names a missing workspace
- **WHEN** a user loads `#/projects/urn:mc:proj:payments-a1b2c3d4/workspaces/urn:mc:ws:missing-00000000` and that project has populated workspaces
- **THEN** the UI falls back to the project's default workspace and updates the URL hash

## ADDED Requirements

### Requirement: Live workspace mounts inspection
WHEN the active workspace changes to a populated workspace or the user opens Settings -> `Mounts & Workspaces`, the UI SHALL request `list_workspace_sources` from the server and SHALL display live in-tree sources, configured mounts, trust tiers, origins, refusal reasons, and configuration problems inside Settings -> `Mounts & Workspaces` with a live rail count badge.

#### Scenario: Inspect live in-tree sources and mounts in Settings
- **WHEN** a user opens a workspace with `openspec/` and a configured mount and opens Settings -> `Mounts & Workspaces`
- **THEN** the UI displays the live in-tree `openspec` source, the configured mount with its trust tier, access mode, status, and origin file, and the live source count in the Settings rail

#### Scenario: Refused mount displays diagnostic warning
- **WHEN** the active workspace has a project-declared mount refused for symlink escape or path traversal and the user opens Settings -> `Mounts & Workspaces`
- **THEN** the UI displays the refused mount with a warning badge, its refusal reason, and its origin file

#### Scenario: Loading, error, empty mounts, and no open workspace states
- **WHEN** `list_workspace_sources` is loading, fails with a server error, returns zero configured mounts, or no workspace is open
- **THEN** Settings -> `Mounts & Workspaces` renders the matching loading notice, error message, `mission-control.toml` mount example, or open-a-project guidance
