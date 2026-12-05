# app/command-palette Specification

## Purpose
Let a user find and run each action of the UI from the keyboard, with one list that a person can search, so that a new action does not need its own place on the screen.

The palette is in the browser and in the desktop window. It opens with a shortcut or with a control in the primary sidebar.

## Requirements

### Requirement: Open the palette
WHEN the user presses Ctrl+K or Ctrl+Shift+P, or Cmd+K or Cmd+Shift+P on macOS, the UI SHALL open the command palette with the cursor in its search field. The UI SHALL also have a control in the primary sidebar that opens the palette and shows the first shortcut.

#### Scenario: Shortcut
- **WHEN** a user presses Ctrl+K in the browser on Windows
- **THEN** the palette opens and the search field has the focus

#### Scenario: Shortcut that the browser keeps
- **WHEN** a browser uses Ctrl+Shift+P for itself
- **THEN** Ctrl+K and the control in the primary sidebar open the palette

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

### Requirement: Search in the palette
WHEN the user types in the palette, the UI SHALL show only the actions that contain each typed word in their title or their search words, in any order and without a difference between upper case and lower case. A project action SHALL also match the path of its project.

#### Scenario: Words in another order
- **WHEN** a user types `project add`
- **THEN** the palette shows `Add project…`

#### Scenario: Part of a path
- **WHEN** the list has `/work/docs` and `/home/docs`, and a user types `docs work`
- **THEN** the palette shows the project `/work/docs` and does not show `/home/docs`

#### Scenario: No match
- **WHEN** no action matches the text
- **THEN** the palette says that it found no command

### Requirement: Run an action
WHEN the user selects an action with Enter or with the pointer, the UI SHALL close the palette and SHALL do the same operation as the control for that action on the screen.

#### Scenario: Open a project from the keyboard
- **WHEN** a user presses Ctrl+K, types `research` and presses Enter
- **THEN** the palette closes and the main area shows the project `research`

### Requirement: Keyboard use of the palette
WHILE the palette is open, the Up and Down keys SHALL move the selection, and the Escape key SHALL close the palette without an action and SHALL give the focus back to the element that had it.

#### Scenario: Escape
- **WHEN** a user opens the palette, types `stop` and presses Escape
- **THEN** the palette closes and Mission Control continues
