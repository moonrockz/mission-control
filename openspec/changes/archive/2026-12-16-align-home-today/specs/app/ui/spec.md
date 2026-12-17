## MODIFIED Requirements

### Requirement: Primary sidebar
WHILE a strip item other than Home is selected, the UI SHALL show in the primary sidebar on the left the list column of the selected strip item. WHILE `Intent` or `Knowledge` is selected, the list column SHALL show the projects with a control that adds a project, and the UI SHALL show the name and the path of the open project in the main area.

#### Scenario: Open a project
- **WHEN** `Intent` is selected and a user selects the project `research` in the primary sidebar
- **THEN** the primary sidebar marks `research`, and the main area shows its name and its path

#### Scenario: Empty list
- **WHEN** `Intent` is selected and the project list is empty
- **THEN** the main area shows `Add a project to start`

#### Scenario: List column of Home
- **WHEN** a user selects `Home` in the strip
- **THEN** the Home toolbar shows the configured brand and Find, the strip offers Stop and Account, and the canvas provides the view tabs without a primary sidebar

### Requirement: Hide the primary sidebar
WHERE a view has a list column and a wide window, the UI SHALL let the user toggle the primary sidebar with controls and Ctrl+B or Cmd+B on macOS, remember the choice in this browser and move focus off hidden controls. WHERE a view has a list column in a small window, the UI SHALL show the same content in a sheet. WHILE Home is selected, the UI SHALL leave the saved choice and width unchanged.

#### Scenario: Control
- **WHEN** a user selects `Hide primary sidebar` in a wide window with a list column
- **THEN** the main area uses the space of the primary sidebar, and its control `Show primary sidebar` has the focus

#### Scenario: Shortcut in a dialog
- **WHEN** a dialog is open and a user presses Ctrl+B
- **THEN** the primary sidebar does not change

#### Scenario: Two open pages
- **WHEN** a user hides the primary sidebar in one of two open tabs
- **THEN** the other tab still shows it

#### Scenario: Next page of the same browser
- **WHEN** a user hides the primary sidebar and loads the page again
- **THEN** the primary sidebar is hidden

#### Scenario: Text that the UI does not know
- **WHEN** the browser kept no choice, or a text that is not a choice
- **THEN** the page shows the primary sidebar

#### Scenario: Small window
- **WHEN** a user hides the primary sidebar, makes the window small and opens the project list
- **THEN** the sheet shows the projects, and the shortcut does nothing

#### Scenario: Wide window again
- **WHEN** a user hides the primary sidebar, makes the window small and then wide again
- **THEN** the primary sidebar is hidden

#### Scenario: Workspace preference survives Home
- **WHEN** a user hides the list in Intent, visits Home, presses the sidebar shortcut and returns to Intent
- **THEN** the list stays hidden and its saved width is unchanged
