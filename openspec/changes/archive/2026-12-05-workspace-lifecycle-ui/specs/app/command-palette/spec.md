## ADDED Requirements

### Requirement: Workspace lifecycle actions in the palette
WHERE an open project uses the Git backend and the UI is connected, the palette SHALL include `Create worktree workspace…`, `Rename workspace branch…`, `Reset workspace…`, and (when the active workspace is not the default workspace) `Delete workspace…`. WHERE the open project is a plain folder without Git, the palette SHALL NOT list those actions.

#### Scenario: Workspace lifecycle actions for a non-default Git worktree
- **WHEN** a user opens a non-default Git worktree and opens the palette
- **THEN** the palette includes `Create worktree workspace…`, `Rename workspace branch…`, `Reset workspace…`, and `Delete workspace…`

#### Scenario: Workspace lifecycle actions hidden for a plain folder project
- **WHEN** a user opens a plain-folder project without Git and opens the palette
- **THEN** the palette does not list `Create worktree workspace…`, `Rename workspace branch…`, `Reset workspace…`, or `Delete workspace…`
