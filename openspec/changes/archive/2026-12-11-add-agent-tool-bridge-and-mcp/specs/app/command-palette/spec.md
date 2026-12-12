# Spec Delta

## ADDED Requirements

### Requirement: Server-backed palette actions link to canonical tool metadata
Each server-backed action in the Command Palette (`AddProject`, `RemoveProject`, `CreateWorkspaceAction`, `RenameWorkspaceAction`, `ResetWorkspaceAction`, `DeleteWorkspaceAction`, `RefreshProblems`, `OpenConfigEditor`, and `StopApp`) SHALL declare its canonical `ToolSpec` identifier from the shared contracts tool registry, while UI-local navigation, perspective, layout, and shortcut actions SHALL declare no server tool identifier.

#### Scenario: Every server-backed palette action resolves in the canonical tool registry
- **WHEN** a test inspects every Command Palette action that declares a server tool identifier (including `OpenConfigEditor`)
- **THEN** each identifier matches an existing `ToolSpec` entry in the shared contracts tool registry and requires an active server connection

#### Scenario: UI-local palette actions have no server tool identifier
- **WHEN** a test inspects UI-local navigation and layout actions such as `SetPerspective`, `NavigateBack`, and `SetPrimarySidebar`
- **THEN** each declares no server tool identifier and remains enabled according to UI state
