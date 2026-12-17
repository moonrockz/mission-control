## ADDED Requirements

### Requirement: Sidebar names

WHILE the sidebar is visible, the UI SHALL show Home, Intents, Agents, Delivery, Knowledge, Linked Data, Processes and People in that order with a divider after Knowledge and the icon above each name by default and keep its width when the perspective changes.

#### Scenario: Change perspective

- **WHEN** a person uses each number shortcut from Home
- **THEN** each name stays visible, the corresponding destination is selected and the work area keeps its left edge

#### Scenario: Narrow or short window

- **WHEN** the window cannot show all destinations at once
- **THEN** the responsive navigation keeps every destination and bottom action reachable without clipped text or focus

### Requirement: Saved sidebar presentation

WHEN a person selects Icons only or Icons and names in Settings under Application, Appearance & Layout, Sidebar, the UI SHALL preview the result immediately and retain the selection across navigation and, when preference storage is available, reloads.

#### Scenario: Compact view

- **WHEN** a person selects Icons only and reloads the page
- **THEN** all eight icons retain their accessible names, tooltips, number shortcuts, keyboard focus indication and current page indication without visible labels

#### Scenario: Return to names

- **WHEN** a person restores Icons and names and enters and leaves Zen or Reading
- **THEN** the restored sidebar shows names in the active scheme, appearance and contrast

#### Scenario: Storage is unavailable

- **WHEN** the browser refuses to save the choice
- **THEN** the selection stays active for the current session

#### Scenario: Preview from Delivery

- **WHEN** the person changes presentation in Settings from Delivery and closes Settings
- **THEN** Delivery remains the only current destination throughout the preview and on return
