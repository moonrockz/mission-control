# Spec Delta

## ADDED Requirements

### Requirement: Bottom drawer state in the browser
WHEN a user opens or closes the bottom drawer, selects one of its tabs, or changes its docked height, the UI SHALL keep that state in the storage of the browser. WHEN the page loads, the UI SHALL restore the open or closed state, the selected tab and the docked height, and SHALL show the drawer docked. IF the storage has no valid state, THEN the UI SHALL show the drawer closed with the default height.

#### Scenario: Reload keeps the drawer
- **WHEN** a user opens the drawer on `Problems`, drags its height to 400 pixels, and reloads the page
- **THEN** the drawer is open on `Problems` with a height of 400 pixels

#### Scenario: Maximized drawer after a reload
- **WHEN** a user maximizes the drawer from a docked height of 400 pixels and reloads the page
- **THEN** the drawer is open and docked with a height of 400 pixels

#### Scenario: Stored value that is not valid
- **WHEN** the storage of the browser has the text `tall` for the height and no other state of the drawer
- **THEN** the drawer is closed, and it opens with the default height of 280 pixels

#### Scenario: Stored height out of range
- **WHEN** the storage of the browser has a height of 5,000 pixels
- **THEN** the drawer opens with a height of 720 pixels

### Requirement: Diagnostics control with the Problems tab
WHEN a user activates the status-bar Diagnostics control while the drawer shows the `Problems` tab, the UI SHALL keep the drawer open and SHALL show the diagnostics tab that the user selected last, or `Events` when the user selected none. WHEN a user activates the control while the drawer shows `Events` or `Activity`, the UI SHALL close the drawer.

#### Scenario: From Problems to Events
- **WHEN** the drawer shows `Problems`, the user selected no diagnostics tab before, and the user activates the Diagnostics control
- **THEN** the drawer stays open and shows `Events`

#### Scenario: From Problems to Activity
- **WHEN** a user selects `Activity`, then `Problems`, and then activates the Diagnostics control
- **THEN** the drawer shows `Activity`

#### Scenario: Close from a diagnostics tab
- **WHEN** the drawer shows `Events`, and a user activates the Diagnostics control
- **THEN** the drawer closes

### Requirement: Diagnostics calls only for the diagnostics tabs
WHEN the UI connects to the server while the drawer shows the `Problems` tab, the UI SHALL NOT invoke `list_diagnostics` or `list_activity`. WHEN a user then selects `Events` or `Activity`, the UI SHALL invoke the command of that tab.

#### Scenario: Reconnect with the drawer on Problems
- **WHEN** the drawer shows `Problems`, the connection to the server is lost, and the UI connects again
- **THEN** the UI invokes `list_workspace_problems` for the open workspace, and does not invoke `list_diagnostics`

#### Scenario: Reconnect with the drawer on Events
- **WHEN** the drawer shows `Events`, the connection to the server is lost, and the UI connects again
- **THEN** the UI invokes `list_diagnostics`
