# Spec Delta

## ADDED Requirements

### Requirement: Live workspace switching
WHILE an open project has one or more workspaces, the UI SHALL display its peer workspaces in the primary sidebar (expanding multi-workspace projects and keeping single-workspace projects as one row), in the top-bar Workspace Pill, and in the command palette. WHEN the user selects a peer workspace, the UI SHALL call `open_workspace` and SHALL update the URL hash to `#/projects/<project-urn>/workspaces/<workspace-urn>` while keeping `#/projects/<project-urn>` valid.

#### Scenario: Switch between Git worktree workspaces in the UI
- **WHEN** an open Git project has two peer workspaces and a user selects the second workspace in the sidebar or command palette
- **THEN** the UI switches the active workspace, updates the URL hash to its URN, and keeps the open project

#### Scenario: Single-workspace project collapses cleanly
- **WHEN** an open project has exactly one workspace
- **THEN** the primary sidebar shows one project row without a redundant nested workspace list

#### Scenario: Hash names a missing workspace
- **WHEN** a user loads `#/projects/urn:mc:proj:payments-a1b2c3d4/workspaces/urn:mc:ws:missing-00000000` and that project has populated workspaces
- **THEN** the UI falls back to the project's default workspace and updates the URL hash

### Requirement: Zero and unavailable workspace states
WHILE an open project reports zero workspaces (`Empty`) or an unavailable store (`Unavailable`), the UI SHALL display a clear guided state in the main area instead of perspective tabs while keeping Settings accessible.

#### Scenario: Bare repository with zero workspaces
- **WHEN** a user opens a bare Git project that has zero workspaces
- **THEN** the main area shows a guided empty-workspace state explaining how to attach a checkout and keeps Settings accessible

#### Scenario: Unavailable repository store
- **WHEN** a user opens a project whose repository store is unavailable
- **THEN** the main area shows the unavailable reason and any remembered workspace paths
