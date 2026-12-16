## MODIFIED Requirements

### Requirement: Non-overlapping top-bar workspace switcher
WHILE a project is open at any viewport width from 320 px to 1440 px, the UI SHALL shrink the top-bar project title and workspace branch pill cleanly so that no part of the rollup grade badge or of a button is cut and the switcher never overlaps the `Delivery` switch. WHERE the bar has no space for both, the UI SHALL hide the branch pill and keep the project title.

#### Scenario: Long project and branch names across desktop and mobile widths
- **WHEN** an open project has a long title and branch name at 320 px, 390 px, 1000 px, or 1440 px
- **THEN** the workspace switcher truncates with ellipsis, shows the complete rollup grade badge, does not overlap the `Delivery` switch, and keeps the controls of the top bar inside the viewport

#### Scenario: Grade with a decimal score on a phone
- **WHEN** the rollup score of an open project is 99.5 and the viewport is 320 px wide
- **THEN** the top bar shows the complete badge with the grade, the start of the project title in at least 40 px, and each button in full

### Requirement: Icon-first dock panel chrome and shared-slot tabs
Each dockable panel (`Specs`, `Packet`, `Docs`, `Dictionary`, `Metadata`, `Links`, `Audit`, `Review`, and `Project`) SHALL declare a vector icon, a short label of one to two words, and a full accessible title. WHERE a single panel occupies a dock slot, the UI SHALL render one uniform header with its icon, short label, and quiet close control. WHERE two or more panels occupy the same dock slot, the UI SHALL render compact icon tabs, and SHALL omit the icons before it cuts a label.

#### Scenario: Single panel in Inspector renders icon and short label
- **WHEN** `Metadata` is the sole panel docked in `Inspector`
- **THEN** the slot header displays the info vector icon, the short label `Metadata`, and a quiet collapse trigger without long cramped text or redundant tabs

#### Scenario: Multiple panels assigned to one slot render icon tabs
- **WHEN** a user configures both `Inspector` and `Project` panels to dock in `Secondary Sidebar`
- **THEN** `Secondary Sidebar` renders compact icon tabs for both panels and switches panel content on activation

#### Scenario: Three tabs in the Inspector of Review
- **WHEN** a user opens a document with one open comment thread in `Review` at a width of 1440 px with the default width of the `Inspector`
- **THEN** the tabs show the complete labels `Metadata`, `Comments` with its count, and `Scoring`

### Requirement: Neutral name of a requirements specification
WHEN the UI shows the kind of a document that has the role of a requirements specification, the UI SHALL show `Requirements specification` and the baseline of the document as `Proposed` or `Current`. The UI SHALL NOT show `Spec Delta`, `Spec delta` or `Main Spec` as the kind of a document in Plan, Build, Review or the mockup data.

#### Scenario: Role of a proposed specification in Review
- **WHEN** a user opens the requirements specification `openspec/changes/add-thing/specs/app/gates/spec.md` of a live change in Review
- **THEN** the document header shows the role `Requirements specification` and the baseline `Proposed`

#### Scenario: Proposed specification without a requirement
- **WHEN** the reading packet of a live change has a requirements specification with the baseline `Proposed` and no requirement
- **THEN** the row of the document in Review shows `Requirements specification`, and it does not show `Spec delta`

#### Scenario: Current specification in Plan
- **WHEN** the workspace has the requirements specification `openspec/specs/app/gates/spec.md` with the baseline `Current`, and a user opens it from the Plan perspective
- **THEN** the UI shows the role `Requirements specification` and the baseline `Current`, and it does not show `Main Spec`

#### Scenario: Mockup data
- **WHEN** a user opens Review with the mockup data
- **THEN** the reading packet names the kind of each of its EARS documents `Requirements specification`, and no row shows `Spec Delta`

### Requirement: Delivery lists the runs
WHILE `Delivery` is selected, the list column SHALL show the tracked active runs of the open project by default in the order of Home, each with its name, its branch when it differs from the name, or `On the base` for a run with no branch, its kind and its health, and then the folder of parked runs of `app/home`. WHEN a user selects a run whose branch has a peer workspace, the UI SHALL open that workspace in `Delivery`.

#### Scenario: Run with a workspace
- **WHEN** a user selects the run of `feat/shell-home` and a peer workspace has that branch
- **THEN** the UI opens that workspace and keeps `Delivery` selected

#### Scenario: Run without a workspace
- **WHEN** a user selects a discovered run whose branch has no registered workspace
- **THEN** the UI marks the run and shows its numbers, and the open workspace does not change

#### Scenario: Parked runs in Delivery
- **WHEN** the open project has 4 tracked active runs and 24 tracked parked runs, and the browser has no kept choice of the folder
- **THEN** the list column shows 4 runs and the closed folder `Parked (24)`

#### Scenario: Run with the name of its branch
- **WHEN** the run `billing-fee` is on the branch `billing-fee` and the run `billing-fee` of a second worktree is on the branch `fee`
- **THEN** the first row shows `billing-fee` one time, and the second row shows `billing-fee` and its branch `fee`

### Requirement: Run identity in Delivery
WHEN the list column of `Delivery` marks a run, the UI SHALL identify the run by its branch, or by its change for a run with no branch, and SHALL NOT mark another run with the same name.

#### Scenario: Two runs of one change
- **WHEN** the change `add-shell-strip-and-home` has a run on `feat/shell-home` and a run on `demo/shell-home`, and a user selects the run on `demo/shell-home`
- **THEN** each row shows its branch, because no branch has the name of the run, and only the row of `demo/shell-home` is marked

### Requirement: Structured EARS specification reader
WHERE a user views a requirements specification in `Review` Structured mode, the UI SHALL display, from the facts of the resource view of the document, numbered requirement cards (`R1`…`Rn`), EARS pattern badges, highlighted clauses and modals, aligned `WHEN`/`THEN` scenario grids, and, for two or more requirements, a Reading Companion EARS pattern breakdown.

#### Scenario: Render EARS requirements and scenarios in Review
- **WHEN** a user opens a requirements specification with two requirements in `Review` Structured mode
- **THEN** the main pane displays numbered EARS-highlighted requirement cards and aligned scenario grids alongside the Reading Companion pattern breakdown

#### Scenario: Pattern badge from a fact
- **WHEN** the resource view of a requirements specification has the fact `ears-pattern: event-driven` about the requirement `Score floor`
- **THEN** the card of `Score floor` has the badge `Event-driven`, and the UI did not parse the text of the requirement

#### Scenario: One requirement
- **WHEN** a user opens a requirements specification with one requirement
- **THEN** its card has the pattern badge, and no breakdown repeats it
