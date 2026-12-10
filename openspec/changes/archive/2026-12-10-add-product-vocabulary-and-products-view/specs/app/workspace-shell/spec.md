# Spec Delta

## MODIFIED Requirements

### Requirement: Strip items open views
WHEN a user selects a strip item, the UI SHALL open its view: `Home` opens the Today view, `Products` opens the Products view, `Intent` opens `Plan`, `Delivery` opens `Build` or the last of `Build` and `Review` that the user opened, and `Knowledge` opens `Knowledge`. WHEN a user selects `Agents` or `Process`, the UI SHALL show a placeholder that says the view is not ready.

#### Scenario: Intent opens Plan
- **WHEN** a project is open and a user selects `Intent`
- **THEN** the main area shows the `Plan` perspective of that project

#### Scenario: Products opens the Products view
- **WHEN** a project is open and a user selects `Products` or presses `2`
- **THEN** the strip marks `Products` and the main area opens the Products view instead of a placeholder

#### Scenario: Placeholder
- **WHEN** a user selects `Process`
- **THEN** the main area shows `Process` and a text that says the view is not ready

#### Scenario: No open project
- **WHEN** no project is open and a user selects `Intent` or presses `3`
- **THEN** the strip marks `Intent`, and the main area asks the user to select a project in the list column

#### Scenario: Jump to Review keeps the strip correct
- **WHEN** a user opens the reading packet of a change from the inspector of `Plan`
- **THEN** the UI shows `Review`, and the strip marks `Delivery`
