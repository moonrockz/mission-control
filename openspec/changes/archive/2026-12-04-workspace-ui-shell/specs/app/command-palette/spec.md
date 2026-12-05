# Spec Delta

## MODIFIED Requirements

### Requirement: Actions in the palette
The palette SHALL list each action of the UI that the user can do at that time: one action that opens each project, `Add project…`, `Remove project from list` for the open project, `Switch to Plan`, `Switch to Build`, and `Switch to Review` when a project is open, `Navigate Back` and `Navigate Forward`, `Open Settings`, `Hide primary sidebar` or `Show primary sidebar` in a wide window, and `Stop Mission Control`. The palette SHALL group the projects and the commands.

#### Scenario: No open project
- **WHEN** the project list is empty and a user opens the palette
- **THEN** the palette has `Add project…` and does not have `Remove project from list`

#### Scenario: No connection
- **WHEN** the UI shows `Reconnecting…` and a user opens the palette
- **THEN** the actions that need the server are disabled

#### Scenario: Primary sidebar with no connection
- **WHEN** the UI shows `Reconnecting…` and a user opens the palette in a wide window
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
