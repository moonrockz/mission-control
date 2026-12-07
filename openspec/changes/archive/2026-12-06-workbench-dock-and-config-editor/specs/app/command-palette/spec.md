# app/command-palette Delta Specification

## ADDED Requirements

### Requirement: Category prefixes in the command palette
The palette SHALL display a VS Code-style category prefix (`Preferences:`, `View:`, `Navigation:`, `Workspace:`, `Diagnostics:`, or `App:`) before each command title. WHEN the user types words matching a category prefix, a command title, or both, the UI SHALL filter the list to matching commands.

#### Scenario: Filter commands by Preferences category prefix
- **WHEN** a user opens the command palette and types `Preferences:`
- **THEN** the palette lists Settings and configuration editor commands under the `Preferences` category and hides unrelated workspace lifecycle commands

#### Scenario: Match across category and title words
- **WHEN** a user opens the command palette and types `view inspector`
- **THEN** the palette matches `View: Toggle Inspector`

### Requirement: Palette mode and extension prefixes
WHEN the user starts the palette query with a mode prefix (`>` for commands only, `@` for workspace symbols and dictionary concepts, `#` for specifications and knowledge base documents, or `<category>:` for a command category), the UI SHALL filter results to that mode and SHALL display subtle inline prefix hints inside the palette.

#### Scenario: Restrict palette to commands with leading greater-than prefix
- **WHEN** a user opens the command palette and types `> user config`
- **THEN** the palette runs in command mode, excludes project and workspace entries, and selects `Preferences: Open User Config (TOML)`

#### Scenario: Jump to a specification with hash prefix
- **WHEN** a user opens the command palette and types `# launch`
- **THEN** the palette lists matching OpenSpec specifications and knowledge documents so pressing Enter opens the selected document directly

#### Scenario: Jump to a dictionary concept with at-sign prefix
- **WHEN** a user opens the command palette and types `@`
- **THEN** the palette lists live Data Dictionary concepts and symbols in the active workspace so pressing Enter opens the selected concept

### Requirement: Reach every config editor and dock toggle from the palette
The palette SHALL include commands to open each configuration scope editor directly on the main canvas (`Preferences: Open Project Config (TOML)`, `Preferences: Open Local Override Config (TOML)`, `Preferences: Open User Config (TOML)`, and `Preferences: Open Global Config (TOML)`), `Preferences: Open Settings (UI)`, and dock toggle commands (`View: Toggle Primary Sidebar`, `View: Toggle Navigation Pane`, `View: Toggle Inspector`, and `View: Toggle Secondary Sidebar`).

#### Scenario: Open Project Config Editor from the command palette
- **WHEN** a workspace is open and a user opens the command palette, types `Preferences: Open Project Config`, and presses Enter
- **THEN** the palette closes and the `Project` configuration editor opens on the main canvas

#### Scenario: Toggle Navigation Pane from the command palette
- **WHEN** a user opens the command palette, types `View: Toggle Navigation Pane`, and presses Enter
- **THEN** the palette closes and `Navigation Pane` toggles its visibility without changing the open perspective
