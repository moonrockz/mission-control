## MODIFIED Requirements

### Requirement: Non-overlapping top-bar workspace switcher
WHILE a project is open at any viewport width from 320 px to 1440 px, the UI SHALL shrink the top-bar project title and workspace branch pill cleanly so that no part of the rollup grade badge is cut, the switcher never overlaps the `Delivery` switch, and the controls of the top bar stay inside the viewport.

#### Scenario: Long project and branch names across desktop and mobile widths
- **WHEN** an open project has a long title and branch name at 320 px, 390 px, 1000 px, or 1440 px
- **THEN** the workspace switcher truncates with ellipsis, shows the complete rollup grade badge, does not overlap the `Delivery` switch, and keeps the controls of the top bar inside the viewport

#### Scenario: Grade with a decimal score on a phone
- **WHEN** the rollup score of an open project is 99.5 and the viewport is 320 px wide
- **THEN** the top bar shows the complete badge with the grade, and the first word of the project title or its ellipsis

### Requirement: Icon-first dock panel chrome and shared-slot tabs
Each dockable panel (`Specs`, `Packet`, `Docs`, `Dictionary`, `Metadata`, `Links`, `Audit`, `Review`, and `Project`) SHALL declare a vector icon, a short label of one to two words, and a full accessible title. WHERE a single panel occupies a dock slot, the UI SHALL render one uniform header with its icon, short label, and quiet close control. WHERE two or more panels occupy the same dock slot, the UI SHALL render compact icon tabs to switch between them, and SHALL leave out the icons before it cuts the short label of a tab.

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
