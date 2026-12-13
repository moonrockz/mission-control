# Spec Delta

## MODIFIED Requirements

### Requirement: Workspace lifecycle actions in the palette
WHERE an open project uses the Git backend and the UI is connected, the palette SHALL include `Add workspace…`, `Create worktree workspace…`, `Discover repository activity`, `Forget workspace…` for a registration, rename and reset for available checkouts and `Delete workspace…` only for an available non-default linked worktree. WHERE the open project is a plain folder without Git, the palette SHALL NOT list those actions.

#### Scenario: Workspace lifecycle actions for a non-default Git worktree
- **WHEN** a user opens the palette with a non-default linked Git worktree available
- **THEN** the palette includes `Add workspace…`, `Forget workspace…`, `Discover repository activity`, `Create worktree workspace…`, `Rename workspace branch…`, `Reset workspace…`, and `Delete workspace…` for the eligible target without opening it

#### Scenario: Workspace lifecycle actions hidden for a plain folder project
- **WHEN** a user opens a plain-folder project without Git and opens the palette
- **THEN** the palette does not list `Add workspace…`, `Forget workspace…`, `Discover repository activity`, `Create worktree workspace…`, `Rename workspace branch…`, `Reset workspace…`, or `Delete workspace…`

### Requirement: Server-backed palette actions link to canonical tool metadata
Each server-backed action in the Command Palette (including Add workspace, Forget workspace and Discover repository activity) SHALL declare its canonical `ToolSpec` identifier from the shared contracts tool registry, while UI-local navigation, perspective, layout, and shortcut actions SHALL declare no server tool identifier.

#### Scenario: Every server-backed palette action resolves in the canonical tool registry
- **WHEN** a test inspects every Command Palette action that declares a server tool identifier (including `OpenConfigEditor`)
- **THEN** each identifier matches an existing `ToolSpec` entry in the shared contracts tool registry and requires an active server connection

#### Scenario: UI-local palette actions have no server tool identifier
- **WHEN** a test inspects UI-local navigation and layout actions such as `SetPerspective`, `NavigateBack`, and `SetPrimarySidebar`
- **THEN** each declares no server tool identifier and remains enabled according to UI state
