## MODIFIED Requirements

### Requirement: Strip items open views
WHEN a user selects a strip item, the UI SHALL open Today for Home, the product catalog for Linked Data, the shared directory for People, Plan for Intents, Roadmaps for Delivery, and Knowledge for Knowledge. WHEN the user selects Agents, the UI SHALL show Sessions and a main work area for the active workspace or offer project selection if none is open. WHEN the user selects Processes, the UI SHALL open Workflow for a demo project and Automation otherwise.

#### Scenario: Intents opens Plan
- **WHEN** a project is open and a user selects `Intents`
- **THEN** the main area shows the `Plan` perspective of that project

#### Scenario: Products opens the Products view
- **WHEN** a project is open and a user selects `Linked Data` or presses `6`
- **THEN** the strip marks `Linked Data` and the main area opens the Products view instead of a placeholder

#### Scenario: Placeholder
- **WHEN** the user selects `Agents` or `Processes`
- **THEN** the main area shows the selected view without a placeholder

#### Scenario: Processes opens Automation
- **WHEN** a user selects Processes or presses `7` outside a demo project
- **THEN** the strip marks Processes and the main area opens Automation

#### Scenario: Processes opens the sample workflow
- **WHEN** a demo project is open and a user presses `7`
- **THEN** the strip marks Processes and the main area opens Workflow

#### Scenario: No open project
- **WHEN** no project is open and a user selects `Intents` or presses `2`
- **THEN** the strip marks `Intents`, and the main area asks the user to select a project in the list column

#### Scenario: Jump to Review keeps the strip correct
- **WHEN** a user opens the reading packet of a change from the inspector of `Plan`
- **THEN** the UI shows `Review`, and the strip marks `Delivery`

#### Scenario: Open Agents from a rule
- **WHEN** the user selects `Agents` or presses `3` outside an input or dialog while the drawer shows a draft
- **THEN** the strip marks `Agents`, the list column shows Sessions, and the main area shows the same draft with its rule target
- **AND** the drawer closes and the project and workspace stay selected

#### Scenario: Open Agents before selecting a workspace
- **WHEN** the user opens `Agents` without an active workspace
- **THEN** the list column offers project selection and the main area explains how to open a workspace
- **AND** the UI makes no unfiltered session request

#### Scenario: Open Sessions on a small screen
- **WHEN** the user selects a session in the primary sidebar sheet
- **THEN** the sheet closes and focus moves to the selected conversation in the main area

### Requirement: Delivery lists the runs
WHILE Build or Review is selected in Delivery and a project is open, the list column SHALL show the tracked active runs of the open project by default in the order of Home, each with its name, its branch or `On the base` for a run with no branch, its kind and its health, and then the folder of parked runs of `app/home`. WHEN a user selects a run whose branch has a peer workspace, the UI SHALL open that workspace in `Delivery`.

#### Scenario: Run with a workspace
- **WHEN** a user selects the run of `feat/shell-home` and a peer workspace has that branch
- **THEN** the UI opens that workspace and keeps `Delivery` selected

#### Scenario: Run without a workspace
- **WHEN** a user selects a discovered run whose branch has no registered workspace
- **THEN** the UI marks the run and shows its numbers, and the open workspace does not change

#### Scenario: Parked runs in Delivery
- **WHEN** the open project has 4 tracked active runs and 24 tracked parked runs, and the browser has no kept choice of the folder
- **THEN** the list column shows 4 runs and the closed folder `Parked (24)`

### Requirement: Scope of Delivery
WHEN a user opens Delivery, the UI SHALL allow browsing plans across the suite without selecting a repository, request tracked run activity for the selected run context and SHALL offer the same explicit discovery and return controls as Home. WHEN the user changes project, the UI SHALL reset discovery and discard the prior selection.

#### Scenario: Discover another branch
- **WHEN** a user inspects a discovered run without a workspace and selects Add workspace
- **THEN** the UI offers the branch in the binding flow and registers nothing until confirmation

### Requirement: Activity perspectives
WHILE a project is open, the UI SHALL let the user select a perspective through the strip items `Intents` (`Plan`), `Delivery` (`Roadmaps`, `Milestones`, `Build` and `Review`) and `Knowledge` (`Knowledge`), via pointer or the `1` to `8` keys, keeping the open project and active item across switches. WHILE `Delivery` is selected, the UI SHALL show a switch between Roadmaps, Milestones, Build and Review that Left/Right arrow keys can move.

#### Scenario: Switch from Plan to Review
- **WHEN** a user opens a project in `Intents`, selects a workflow item, selects `Delivery` and then `Review` in its switch
- **THEN** the UI shows the reading packet for that item and keeps the same open project

#### Scenario: Switch from Review to Build
- **WHEN** a user resolves a review finding in `Review` and selects `Build` in the switch of `Delivery`
- **THEN** the `Build` pipeline reflects the updated scorecard and gate state for that item

#### Scenario: Perspective keyboard shortcuts
- **WHEN** no dialog or text input has focus and a user presses a key from `1` to `8`
- **THEN** the UI selects the strip item at that position from the top: `Home`, `Intents`, `Agents`, `Delivery`, `Knowledge`, `Linked Data`, `Processes` or `People`

#### Scenario: Arrow-key navigation inside the perspective tablist
- **WHEN** focus is on the active tab of the `Delivery` switch and the user presses `ArrowRight` or `ArrowLeft`
- **THEN** the UI moves focus and activates the adjacent tab in this order, wrapping at both ends, while associating it with the perspective tabpanel

#### Scenario: Arrow keys stay in Delivery
- **WHEN** focus is on the `Review` tab of the `Delivery` switch and the user presses `ArrowRight`
- **THEN** the UI activates `Roadmaps` and does not open `Plan` or `Knowledge`

#### Scenario: No switch outside Delivery
- **WHEN** a user selects `Intents`
- **THEN** the top bar shows no perspective switch
