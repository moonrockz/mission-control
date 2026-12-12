# Spec Delta

## MODIFIED Requirements

### Requirement: Strip items open views
WHEN a user selects a strip item, the UI SHALL open its view: `Home` opens the Today view, `Products` opens the Products view, `Intent` opens `Plan`, `Delivery` opens `Build` or the last of `Build` and `Review` that the user opened, and `Knowledge` opens `Knowledge`. WHEN a user selects `Process`, the UI SHALL open Automation. WHEN a user selects `Agents`, the UI SHALL show a placeholder that says the view is not ready.

#### Scenario: Intent opens Plan
- **WHEN** a project is open and a user selects `Intent`
- **THEN** the main area shows the `Plan` perspective of that project

#### Scenario: Products opens the Products view
- **WHEN** a project is open and a user selects `Products` or presses `2`
- **THEN** the strip marks `Products` and the main area opens the Products view instead of a placeholder

#### Scenario: Placeholder
- **WHEN** a user selects `Agents`
- **THEN** the main area shows `Agents` and a text that says the view is not ready

#### Scenario: No open project
- **WHEN** no project is open and a user selects `Intent` or presses `3`
- **THEN** the strip marks `Intent`, and the main area asks the user to select a project in the list column

#### Scenario: Jump to Review keeps the strip correct
- **WHEN** a user opens the reading packet of a change from the inspector of `Plan`
- **THEN** the UI shows `Review`, and the strip marks `Delivery`

#### Scenario: Process opens Automation
- **WHEN** a user selects Process or presses its shortcut
- **THEN** the strip marks Process and the main area opens Automation

## ADDED Requirements

### Requirement: Trigger history in Delivery
WHEN a user opens run activity in Delivery, the UI SHALL show the authorized timeline of events, reasons, trigger revisions, policy decisions, actors, inputs, outputs, outcomes and follow-up actions for that run. The UI SHALL link accessible artifacts and definitions and withhold protected details.

#### Scenario: Budget review
- **WHEN** the owner follows an Off plan review from Today
- **THEN** Delivery selects the matching project and run and shows the budget crossing, review and verdict in order

#### Scenario: No audit access
- **WHEN** a user can read the run but lacks audit permission
- **THEN** the run remains visible and the UI explains that history is restricted without displaying protected details
