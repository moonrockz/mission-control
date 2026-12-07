# app/workspace-shell Delta Specification

## ADDED Requirements

### Requirement: Four-slot workbench dock layout
The UI SHALL organize the workspace shell around the center `Main Canvas` into four independent dock slots: `Primary Sidebar` (outer left), `Navigation Pane` (inner left), `Inspector` (inner right), and `Secondary Sidebar` (outer right). WHILE a dock slot has no active panels for the current perspective, the UI SHALL collapse that slot to zero width so the `Main Canvas` uses the available horizontal space.

#### Scenario: Default dock placement in Review
- **WHEN** a user opens a specification in `Review` with default configuration
- **THEN** `Projects` renders in `Primary Sidebar`, `Specs` renders in `Navigation Pane`, `Metadata` renders in `Inspector`, and `Project` docks in `Secondary Sidebar`

#### Scenario: Empty inner slots collapse in Plan Board
- **WHEN** a user opens `Plan` in `Board` view where the perspective supplies no navigation or inspector panel
- **THEN** `Navigation Pane` and `Inspector` occupy zero width and the board spans the full center stage

### Requirement: Icon-first dock panel chrome and shared-slot tabs
Each dockable panel (`Specs`, `Packet`, `Docs`, `Dictionary`, `Metadata`, `Links`, `Audit`, `Review`, and `Project`) SHALL declare a vector icon, a short label of one to two words, and a full accessible title. WHERE a single panel occupies a dock slot, the UI SHALL render one uniform header with its icon, short label, and quiet close control. WHERE two or more panels occupy the same dock slot, the UI SHALL render compact icon tabs to switch between them.

#### Scenario: Single panel in Inspector renders icon and short label
- **WHEN** `Metadata` is the sole panel docked in `Inspector`
- **THEN** the slot header displays the info vector icon, the short label `Metadata`, and a quiet collapse trigger without long cramped text or redundant tabs

#### Scenario: Multiple panels assigned to one slot render icon tabs
- **WHEN** a user configures both `Inspector` and `Project` panels to dock in `Secondary Sidebar`
- **THEN** `Secondary Sidebar` renders compact icon tabs for both panels and switches panel content on activation

### Requirement: Top-bar dock toggles and quiet navigation controls
The UI SHALL provide quiet icon-only dock toggles in the top shell bar (`Primary Sidebar` and `Navigation Pane` on the left; `Inspector` and `Secondary Sidebar` on the right) and SHALL NOT render floating canvas companion buttons or rotated vertical companion text rails. The UI SHALL render back-navigation controls (`Back to Workspace`, `All reviews`, `All bundles & entries`) as borderless icon-led chrome links rather than outlined form buttons.

#### Scenario: Collapse and reopen Inspector from the top bar
- **WHEN** a user collapses `Inspector` in `Review` or `Knowledge`
- **THEN** `Inspector` disappears without rendering a floating button inside the document canvas or a rotated vertical strip, and activating the top-bar `Inspector` icon toggle reopens it

#### Scenario: Quiet Back to Workspace link in Settings
- **WHEN** a user opens the Settings overlay
- **THEN** `Back to Workspace` renders as a borderless navigation link with a left chevron icon rather than an outlined button with ASCII arrows

### Requirement: Configurable per-panel dock placement via moon-lander-config
The server SHALL resolve per-panel dock assignments under `[ui.panels]` (`navigation`, `inspector`, and `project`, each accepting `navigation`, `inspector`, or `secondary`) through `moon-lander-config` precedence (`Default < Global < User < Project < Local Override < Environment`). WHEN the user saves panel placement in Settings at `Local Project`, `User`, or `Global` scope, the server SHALL update `[ui.panels]` while preserving unrelated TOML sections and comments.

#### Scenario: Move Navigation Pane panel to Secondary Sidebar at project level
- **WHEN** a user assigns `navigation = "secondary"` in Settings and saves at `Local Project` scope
- **THEN** the server persists `[ui.panels]` to the workspace configuration file without removing existing sections, and reloading the page docks perspective navigation in `Secondary Sidebar`

#### Scenario: Fall back cleanly on invalid dock slot value
- **WHEN** a configuration file sets `ui.panels.navigation = "unknown"`
- **THEN** the server reports a configuration diagnostic problem and falls back to the next valid layer or default `navigation` slot

### Requirement: Dedicated Plan Intents catalog view and Board links
The UI SHALL provide an adapter-agnostic `Intents` sub-view in `Plan` (`Board`, `Intents`, `Specifications`, `State Machine`, `BPMN 2.0`) with filtering and `Cards`, `Grid`, and `Panels` (`1`, `2`, or `3` columns) layouts. WHERE the `Plan` board has active changes or main specs, the UI SHALL render clickable summary links to `Intents` and `Specifications`.

#### Scenario: Navigate from Plan Board active changes link to Intents catalog
- **WHEN** a workspace has active changes and a user activates the active changes link in the `Plan` board summary bar
- **THEN** the UI switches `Plan` to the `Intents` catalog view, records the step in navigation history, and displays the active intent and change items

#### Scenario: Switch Intents layouts, filter items, and open in Review
- **WHEN** a user switches `Plan` → `Intents` between `Cards`, `Grid`, and `Panels` (`1`, `2`, or `3` columns), filters by stage or slug, and activates `Open in Review →`
- **THEN** the catalog updates its layout and filtered results and opens the chosen item's reading packet in `Review`

### Requirement: Dedicated Review landing page
WHEN a user opens the `Review` perspective for a live workspace without jumping directly to a specific packet document or specification, the UI SHALL display a dedicated landing page listing active change packets, a resume action, domain filters, search filtering, and committed main specifications. WHILE the `Review` document reader is active, the UI SHALL provide a quiet `All reviews` back link to return to the landing page.

#### Scenario: Pick a specification or change packet from the Review landing page
- **WHEN** a user switches to `Review`, filters by domain or search text, and selects an active change packet or main specification
- **THEN** the UI enters the Review reader for that target with its `Specs` or `Packet` navigation panel and `Metadata` inspector panel

#### Scenario: Return from the Review reader to the landing page
- **WHEN** a user is reading a specification or change packet in `Review` and activates `All reviews`
- **THEN** the UI returns to the Review landing page and collapses empty navigation and inspector dock slots
