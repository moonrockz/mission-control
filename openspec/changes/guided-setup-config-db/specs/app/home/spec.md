# Spec Delta

## MODIFIED Requirements

### Requirement: Home opens on Today
WHEN the page opens with no route or with the route `#/home`, the UI SHALL select the Home item of the strip and SHALL show Today with a resumable setup entry, including when no project exists.

#### Scenario: First page
- **WHEN** a user opens Mission Control with no route
- **THEN** the strip marks Home and the main area shows Today and My reviews tabs, a Today breadcrumb with the current persona, and its question as the main heading

### Requirement: Home list column
WHILE Home is selected, the UI SHALL provide Today and My reviews with its pending count in one tab row on the canvas and omit the duplicate list column, splitter and mobile sheet.

#### Scenario: Persona view
- **WHEN** a user opens Home and uses the arrow keys on the tabs
- **THEN** Today and My reviews switch with a single focus target per view, and Account still offers all five personas

### Requirement: Home persona perspectives preserving work context
WHILE Home is visible on `Today` or `My reviews`, the UI SHALL provide a keyboard-accessible persona picker through the Account button and the Command Palette for `Product owner`, `Engineering director`, `Architect`, `Engineering lead`, and `Engineer` with each persona's starting question and relevant emphasis. WHEN a user switches persona, the UI SHALL preserve the selected work item, selected review and revision, linked resource focus, and actor permissions.

#### Scenario: Switch perspective while keeping selected work and permissions
- **WHEN** a user selects a work item in `Today` and switches persona from `Engineer` to `Architect`
- **THEN** the header updates to `Are our implementations consistent with our architecture?`, the same work item stays selected in focus even if the new persona reorders items, and actor permissions remain unchanged

#### Scenario: Open a PRD or ADR before a delivery run exists
- **WHEN** a selected work item or product links a PRD, ADR, or charter resource in a workspace with zero delivery runs
- **THEN** activating the linked document opens that resource directly in `Knowledge` with Back navigation returning to `Today`

#### Scenario: Change perspective from Account
- **WHEN** the user opens Account and selects Architect with the keyboard
- **THEN** the Home persona changes to Architect and the active profile stays the same

### Requirement: Focused action
WHILE Today has actions, the UI SHALL show one selected row with its source, identifier, status, title and component or project, and SHALL show its details beside the list above the activity sections. WHEN no selected action is available, the UI SHALL select the first available row.

#### Scenario: Select another row
- **WHEN** the user selects a second action with Enter and changes persona
- **THEN** the second action stays selected and the details and primary action still belong to it
