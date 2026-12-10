# Spec Delta

## ADDED Requirements

### Requirement: Left strip of icons
The UI SHALL show a narrow strip of icons at the left edge with the items `Home`, `Products`, `Intent`, `Delivery`, a divider, `Knowledge`, `Agents` and `Process`, and at its bottom `Settings`, which opens the Settings overlay, and the account item. Each item SHALL have an accessible name, SHALL show its name and key in a tooltip, and the selected item SHALL be marked as the current page.

#### Scenario: Items and divider
- **WHEN** a user opens Mission Control
- **THEN** the strip shows seven items with a divider after `Delivery`, and `Settings` at the bottom

#### Scenario: Settings at the bottom
- **WHEN** a user selects `Settings` at the bottom of the strip
- **THEN** the Settings overlay opens, and the strip item that was selected stays selected

#### Scenario: Current item for a screen reader
- **WHEN** a user selects `Delivery`
- **THEN** the `Delivery` button has `aria-current="page"` and no other strip item has it

### Requirement: Strip items open views
WHEN a user selects a strip item, the UI SHALL open its view: `Home` opens the Today view, `Intent` opens `Plan`, `Delivery` opens `Build` or the last of `Build` and `Review` that the user opened, and `Knowledge` opens `Knowledge`. WHEN a user selects `Products`, `Agents` or `Process`, the UI SHALL show a placeholder that says the view is not ready.

#### Scenario: Intent opens Plan
- **WHEN** a project is open and a user selects `Intent`
- **THEN** the main area shows the `Plan` perspective of that project

#### Scenario: Placeholder
- **WHEN** a user selects `Process`
- **THEN** the main area shows `Process` and a text that says the view is not ready

#### Scenario: No open project
- **WHEN** no project is open and a user selects `Intent` or presses `3`
- **THEN** the strip marks `Intent`, and the main area asks the user to select a project in the list column

#### Scenario: Jump to Review keeps the strip correct
- **WHEN** a user opens the reading packet of a change from the inspector of `Plan`
- **THEN** the UI shows `Review`, and the strip marks `Delivery`

### Requirement: Delivery lists the runs
WHILE `Delivery` is selected, the list column SHALL show the active runs of the open project in the order of Home, each with its name, its branch or `On the base` for a run with no branch, its kind and its health, and then the folder of parked runs of `app/home`. WHEN a user selects a run whose branch has a peer workspace, the UI SHALL open that workspace in `Delivery`.

#### Scenario: Run with a workspace
- **WHEN** a user selects the run of `feat/shell-home` and a peer workspace has that branch
- **THEN** the UI opens that workspace and keeps `Delivery` selected

#### Scenario: Run without a workspace
- **WHEN** a user selects a run whose branch has no peer workspace
- **THEN** the UI marks the run and shows its numbers, and the open workspace does not change

#### Scenario: Parked runs in Delivery
- **WHEN** the open project has 4 active runs and 24 parked runs, and the browser has no kept choice of the folder
- **THEN** the list column shows 4 runs and the closed folder `Parked (24)`

### Requirement: Run identity in Delivery
WHEN the list column of `Delivery` marks a run, the UI SHALL identify the run by its branch, or by its change for a run with no branch, and SHALL NOT mark another run with the same name.

#### Scenario: Two runs of one change
- **WHEN** the change `add-shell-strip-and-home` has a run on `feat/shell-home` and a run on `demo/shell-home`, and a user selects the run on `demo/shell-home`
- **THEN** each row shows its branch, and only the row of `demo/shell-home` is marked

## MODIFIED Requirements

### Requirement: Activity perspectives
WHILE a project is open, the UI SHALL let the user select a perspective through the strip items `Intent` (`Plan`), `Delivery` (`Build` and `Review`) and `Knowledge` (`Knowledge`), via pointer or the `1` to `7` keys, keeping the open project and active item across switches. WHILE `Delivery` is selected, the top bar SHALL show a switch between `Build` and `Review` that Left/Right arrow keys can move.

#### Scenario: Switch from Plan to Review
- **WHEN** a user opens a project in `Intent`, selects a workflow item, selects `Delivery` and then `Review` in its switch
- **THEN** the UI shows the reading packet for that item and keeps the same open project

#### Scenario: Switch from Review to Build
- **WHEN** a user resolves a review finding in `Review` and selects `Build` in the switch of `Delivery`
- **THEN** the `Build` pipeline reflects the updated scorecard and gate state for that item

#### Scenario: Perspective keyboard shortcuts
- **WHEN** no dialog or text input has focus and a user presses a key from `1` to `7`
- **THEN** the UI selects the strip item at that position from the top: `Home`, `Products`, `Intent`, `Delivery`, `Knowledge`, `Agents` or `Process`

#### Scenario: Arrow-key navigation inside the perspective tablist
- **WHEN** focus is on the active tab of the `Delivery` switch and the user presses `ArrowRight` or `ArrowLeft`
- **THEN** the UI moves focus and activates the other tab of `Build` and `Review` while associating it with the perspective tabpanel

#### Scenario: Arrow keys stay in Delivery
- **WHEN** focus is on the `Review` tab of the `Delivery` switch and the user presses `ArrowRight`
- **THEN** the UI activates `Build` and does not open `Plan` or `Knowledge`

#### Scenario: No switch outside Delivery
- **WHEN** a user selects `Intent`
- **THEN** the top bar shows no perspective switch

### Requirement: Non-overlapping top-bar workspace switcher
WHILE a project is open at any viewport width from 320 px to 1440 px, the UI SHALL shrink the top-bar project title and workspace branch pill cleanly so the rollup grade badge stays visible, the switcher never overlaps the `Delivery` switch, and the controls of the top bar stay inside the viewport.

#### Scenario: Long project and branch names across desktop and mobile widths
- **WHEN** an open project has a long title and branch name at 320 px, 390 px, 1000 px, or 1440 px
- **THEN** the workspace switcher truncates with ellipsis, keeps the rollup grade badge visible, does not overlap the `Delivery` switch, and keeps the controls of the top bar inside the viewport

### Requirement: Back and Forward navigation history
WHEN the user navigates between strip items, open projects, perspectives, or review documents, the UI SHALL record each step in immutable history, SHALL let the user move back and forward without intercepting `Alt+Arrow` while typing, and SHALL fall back to the default workspace if a restored workspace URN no longer exists.

#### Scenario: Navigate back across perspectives
- **WHEN** a user switches from `Plan` to `Review` and selects the Back control
- **THEN** the UI returns to `Plan` and enables the Forward control

#### Scenario: Navigate back to Home
- **WHEN** a user opens Home, selects `Delivery` and selects the Back control
- **THEN** the UI shows Home, and the URL hash is `#/home`

#### Scenario: Home keeps the open project
- **WHEN** a project is open in `Delivery`, a user opens Home and then selects `Delivery` again
- **THEN** the same project and workspace are open in `Delivery`

#### Scenario: Open a project from the first page
- **WHEN** the page opens on Home with no open project, a user opens a project and selects the Back control
- **THEN** the UI shows Home, and the URL hash is `#/home`

#### Scenario: Open the open place again from Home
- **WHEN** a workspace is open, a user opens Home and then opens the same workspace or its project
- **THEN** the strip marks the item of the perspective, the main area shows the workspace, and the Back control returns to Home

#### Scenario: Navigate forward
- **WHEN** the Forward control is enabled and a user presses `Alt+Right` outside a text field
- **THEN** the UI moves forward to the previously visited target

#### Scenario: Back skips a removed workspace URN
- **WHEN** a user visits a peer workspace that is later removed from the project's workspace set and presses Back
- **THEN** the UI activates the project's default workspace and updates the URL hash instead of restoring the removed workspace URN

### Requirement: Four-slot workbench dock layout
The UI SHALL organize the workspace shell around the center `Main Canvas` into four independent dock slots: `Primary Sidebar` (outer left, the list column of the selected strip item), `Navigation Pane` (inner left), `Inspector` (inner right), and `Secondary Sidebar` (outer right). WHILE a dock slot has no active panels for the current perspective, the UI SHALL collapse that slot to zero width so the `Main Canvas` uses the available horizontal space.

#### Scenario: Default dock placement in Review
- **WHEN** a user opens a specification in `Review` with default configuration
- **THEN** the runs render in `Primary Sidebar`, `Specs` renders in `Navigation Pane`, `Metadata` renders in `Inspector`, and `Project` docks in `Secondary Sidebar`

#### Scenario: Empty inner slots collapse in Plan Board
- **WHEN** a user opens `Plan` in `Board` view where the perspective supplies no navigation or inspector panel
- **THEN** `Navigation Pane` and `Inspector` occupy zero width and the board spans the full center stage
