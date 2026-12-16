## ADDED Requirements

### Requirement: One workflow in Process

The UI SHALL offer Workflow, Automation and Improvements in Process and open Workflow from the existing Plan workflow name.

#### Scenario: Inspect Review and return

- **WHEN** a user opens Workflow from Plan, selects Review, switches diagrams and returns to Plan
- **THEN** switching representations retains stage selection. Back restores project, workspace, original change, Plan view, active edits and focus. Existing problem links open the correct destination.

### Requirement: Keyboard and narrow layouts

The UI SHALL provide one keyboard-operable control per stage with an accessible full label, visible focus and a readable name at narrow widths.

#### Scenario: A long stage has no short name

- **WHEN** a long stage has no short name
- **THEN** labels do not overlap. Selection reveals full wording and the contract. Dismissal restores focus. Zero counters, duplicate chips, renderer branding and repeated headings are absent.

## MODIFIED Requirements

### Requirement: Plan perspective workflow views
WHILE the `Plan` perspective is active for an open project, the UI SHALL stretch stage board lanes to fill vertical canvas height, SHALL open the Process workflow from the board, and SHALL restore focus to the trigger when closing the gate inspector.

#### Scenario: Open and dismiss the gate inspector
- **WHEN** a user selects a workflow card on the `Plan` board and then presses `Escape` or clicks the inspector close button
- **THEN** the gate inspector opens on selection, closes without changing the open project, and returns focus to the triggering control

#### Scenario: Switch between board and diagram previews
- **WHEN** a user selects `State Machine` or `BPMN 2.0` in `Process`
- **THEN** the main canvas shows the corresponding diagram preview for the active workflow preset without inert clickable buttons

#### Scenario: Board lanes fill the vertical canvas
- **WHEN** the `Plan` board renders in a desktop window
- **THEN** the stage lanes stretch to fill the available vertical space of the board container

### Requirement: Accessible selection semantics
The UI SHALL expose programmatic selection state (`aria-pressed`, `aria-current`, `aria-expanded`, or `aria-selected`) on all workspace shell view switches, reading packet items, companion tabs, settings navigation controls, and project tree disclosures so assistive technologies identify every active control.

#### Scenario: Inspect selected state on shell mode switches
- **WHEN** a user activates `BPMN 2.0` in `Process`, `Preview` in `Review`, or `Workflow Studio` in `Settings`
- **THEN** the active control exposes its selected ARIA state and inactive siblings expose the unselected state

### Requirement: Dedicated Plan Intents catalog view and Board links
The UI SHALL provide an adapter-agnostic `Intents` sub-view in `Plan` (`Board`, `Intents`, `Specifications`) with filtering and `Cards`, `Grid`, and `Panels` (`1`, `2`, or `3` columns) layouts. WHERE the `Plan` board has active changes or main specs, the UI SHALL render clickable summary links to `Intents` and `Specifications`.

#### Scenario: Navigate from Plan Board active changes link to Intents catalog
- **WHEN** a workspace has active changes and a user activates the active changes link in the `Plan` board summary bar
- **THEN** the UI switches `Plan` to the `Intents` catalog view, records the step in navigation history, and displays the active intent and change items

#### Scenario: Switch Intents layouts, filter items, and open in Review
- **WHEN** a user switches `Plan` → `Intents` between `Cards`, `Grid`, and `Panels` (`1`, `2`, or `3` columns), filters by stage or slug, and activates `Open in Review →`
- **THEN** the catalog updates its layout and filtered results and opens the chosen item's reading packet in `Review`

### Requirement: Live change inspector in Plan and Build
WHEN a user selects a live change card on the `Plan` board or a live pipeline row in `Build`, the UI SHALL open a live Change & Gate Inspector sheet displaying stage, task progress, scorecard grade, Rego gate checks, and packet artifacts. WHEN the user activates Close or presses `Escape`, the UI SHALL dismiss the inspector and SHALL return focus to the triggering control.

#### Scenario: Click a live change card in Plan opens the inspector
- **WHEN** a live workspace has active OpenSpec changes and a user clicks a change card on the `Plan` board
- **THEN** the live Change & Gate Inspector sheet opens showing that change's title, live Rego gate checks, and packet artifacts

#### Scenario: Click a live pipeline row in Build opens the inspector
- **WHEN** a user switches to `Build` and clicks a live change pipeline row
- **THEN** the live Change & Gate Inspector sheet opens for that change and closes cleanly on `Escape`

#### Scenario: Re-selecting the already focused change re-opens a closed inspector
- **WHEN** a user closes the live Change & Gate Inspector and clicks the same change card again
- **THEN** the live Change & Gate Inspector opens again instead of ignoring the click
