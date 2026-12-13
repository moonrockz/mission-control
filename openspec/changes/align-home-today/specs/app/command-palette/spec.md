## MODIFIED Requirements

### Requirement: Open the palette
WHEN the user presses Ctrl+K or Ctrl+Shift+P, or Cmd+K or Cmd+Shift+P on macOS, the UI SHALL open the command palette with the cursor in its search field. The UI SHALL also have a control in the Home toolbar or the workspace primary sidebar that opens the palette and shows the first shortcut.

#### Scenario: Shortcut
- **WHEN** a user presses Ctrl+K in the browser on Windows
- **THEN** the palette opens and the search field has the focus

#### Scenario: Shortcut that the browser keeps
- **WHEN** a browser uses Ctrl+Shift+P for itself
- **THEN** Ctrl+K and the visible Find control open the palette

### Requirement: Actions in the palette
The palette SHALL list each action of the UI that the user can do at that time: one action that opens each project, `Add project…`, `Remove project from list` for the open project, `Switch to Plan`, `Switch to Build`, and `Switch to Review` when a project is open, `Navigate Back` and `Navigate Forward`, `Open Settings`, `Hide primary sidebar` or `Show primary sidebar` in a wide window with a list column, and `Stop Mission Control`. The palette SHALL group the projects and the commands.

#### Scenario: No open project
- **WHEN** the project list is empty and a user opens the palette
- **THEN** the palette has `Add project…` and does not have `Remove project from list`

#### Scenario: No connection
- **WHEN** the UI shows `Reconnecting…` and a user opens the palette
- **THEN** the actions that need the server are disabled

#### Scenario: Primary sidebar with no connection
- **WHEN** the UI shows `Reconnecting…` and a user opens the palette in a wide window with a list column
- **THEN** `Hide primary sidebar` is enabled, or `Show primary sidebar` while the primary sidebar is hidden

#### Scenario: Primary sidebar in a small window
- **WHEN** a user opens the palette in a small window
- **THEN** the palette has no action for the primary sidebar

#### Scenario: Switch perspective from the palette
- **WHEN** a project is open and a user opens the palette, types `review`, and presses Enter
- **THEN** the palette closes and the UI activates the `Review` perspective

#### Scenario: Back and Forward availability in the palette
- **WHEN** navigation history has no earlier entry and a user opens the palette
- **THEN** `Navigate Back` is disabled, and `Navigate Back` is enabled after visiting another perspective or project

#### Scenario: Open Settings from the palette
- **WHEN** a user opens the palette, types `settings`, and presses Enter
- **THEN** the palette closes and the full-page Settings overlay opens

#### Scenario: Home canvas
- **WHEN** a user opens Find in the Home toolbar
- **THEN** the palette offers Home view and perspective commands and omits the primary sidebar toggle

### Requirement: Reach every config editor and dock toggle from the palette
The palette SHALL include commands to open each configuration scope editor directly on the main canvas (`Preferences: Open Project Config (TOML)`, `Preferences: Open Local Override Config (TOML)`, `Preferences: Open User Config (TOML)`, and `Preferences: Open Global Config (TOML)`), `Preferences: Open Settings (UI)`, and commands for available docks (`View: Toggle Primary Sidebar`, `View: Toggle Navigation Pane`, `View: Toggle Inspector`, and `View: Toggle Secondary Sidebar`).

#### Scenario: Open Project Config Editor from the command palette
- **WHEN** a workspace is open and a user opens the command palette, types `Preferences: Open Project Config`, and presses Enter
- **THEN** the palette closes and the `Project` configuration editor opens on the main canvas

#### Scenario: Toggle Navigation Pane from the command palette
- **WHEN** a user opens the command palette, types `View: Toggle Navigation Pane`, and presses Enter
- **THEN** the palette closes and `Navigation Pane` toggles its visibility without changing the open perspective
