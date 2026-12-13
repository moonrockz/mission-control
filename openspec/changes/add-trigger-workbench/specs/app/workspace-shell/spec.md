# Spec Delta

## MODIFIED Requirements

### Requirement: Strip items open views
WHEN a user selects a strip item, the UI SHALL open Today for Home, Products for Products, Plan for Intent, Build or the last of Build and Review for Delivery, and Knowledge for Knowledge. WHEN the user selects Agents, the UI SHALL show Sessions and a main work area for the active workspace or offer project selection if none is open. WHEN the user selects Process, the UI SHALL open Automation.

#### Scenario: Intent opens Plan
- **WHEN** a project is open and a user selects `Intent`
- **THEN** the main area shows the `Plan` perspective of that project

#### Scenario: Products opens the Products view
- **WHEN** a project is open and a user selects `Products` or presses `2`
- **THEN** the strip marks `Products` and the main area opens the Products view instead of a placeholder

#### Scenario: Placeholder
- **WHEN** the user selects `Agents` or `Process`
- **THEN** the main area shows the selected view without a placeholder

#### Scenario: Process opens Automation
- **WHEN** a user selects Process or presses its shortcut
- **THEN** the strip marks Process and the main area opens Automation

#### Scenario: No open project
- **WHEN** no project is open and a user selects `Intent` or presses `3`
- **THEN** the strip marks `Intent`, and the main area asks the user to select a project in the list column

#### Scenario: Jump to Review keeps the strip correct
- **WHEN** a user opens the reading packet of a change from the inspector of `Plan`
- **THEN** the UI shows `Review`, and the strip marks `Delivery`

#### Scenario: Open Agents from a rule
- **WHEN** the user selects `Agents` or presses `6` outside an input or dialog while the drawer shows a draft
- **THEN** the strip marks `Agents`, the list column shows Sessions, and the main area shows the same draft with its rule target
- **AND** the drawer closes and the project and workspace stay selected

#### Scenario: Open Agents before selecting a workspace
- **WHEN** the user opens `Agents` without an active workspace
- **THEN** the list column offers project selection and the main area explains how to open a workspace
- **AND** the UI makes no unfiltered session request

#### Scenario: Open Sessions on a small screen
- **WHEN** the user selects a session in the primary sidebar sheet
- **THEN** the sheet closes and focus moves to the selected conversation in the main area

## ADDED Requirements

### Requirement: Trigger history in Delivery
WHEN a user opens run activity in Delivery, the UI SHALL show the authorized timeline of events, reasons, trigger revisions, policy decisions, actors, inputs, outputs, outcomes and follow-up actions for that run. The UI SHALL link accessible artifacts and definitions and withhold protected details.

#### Scenario: Budget review
- **WHEN** the owner follows an Off plan review from Today
- **THEN** Delivery selects the matching project and run and shows the budget crossing, review and verdict in order

#### Scenario: No audit access
- **WHEN** a user can read the run but lacks audit permission
- **THEN** the run remains visible and the UI explains that history is restricted without displaying protected details
