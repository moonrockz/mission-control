# Spec Delta

## MODIFIED Requirements

### Requirement: Live workspace switching
WHILE an open project has one or more workspaces, the UI SHALL render peer workspaces in the sidebar as minimal cards with glyphs, branch-first labels, rollup grade badges, active context and compact preview summary counts on Line 2, and collapsible disclosure (keeping full paths in tooltips and the header), and SHALL call `open_workspace` and update `#/projects/<project-urn>/workspaces/<workspace-urn>` on selection.

#### Scenario: Switch between Git worktree workspaces in the UI
- **WHEN** an open Git project has two peer workspaces and a user selects the second workspace in the sidebar or command palette
- **THEN** the UI switches the active workspace, updates the URL hash to its URN, and keeps the open project

#### Scenario: Workspace card Line 2 shows active context and summary counts
- **WHEN** a present workspace card renders inside a multi-workspace project in the sidebar
- **THEN** Line 2 displays the active workflow item context and compact telemetry counts instead of the raw worktree folder basename, while the full folder name and path remain available in the card tooltip

#### Scenario: Collapse and expand a multi-workspace project tree
- **WHEN** a user activates the disclosure control on an open multi-workspace project in the desktop sidebar or the mobile project sheet
- **THEN** the nested workspace cards hide or reappear, `aria-expanded` updates, the collapsed project card displays the active workspace branch and rollup grade, and the mobile project sheet stays open

#### Scenario: Single-workspace project collapses cleanly
- **WHEN** an open project has exactly one workspace
- **THEN** the primary sidebar shows one minimal project card with its backend glyph and rollup grade without a redundant nested workspace list

#### Scenario: Hash names a missing workspace
- **WHEN** a user loads `#/projects/urn:mc:proj:payments-a1b2c3d4/workspaces/urn:mc:ws:missing-00000000` and that project has populated workspaces
- **THEN** the UI falls back to the project's default workspace and updates the URL hash
