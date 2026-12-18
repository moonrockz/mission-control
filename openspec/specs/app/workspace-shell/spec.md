# app/workspace-shell Specification

## Purpose

Give users one calm adaptive workspace shell that moves cleanly across Plan, Build, Review, and Knowledge activities over live Mission Control projects, with Back and Forward history, full-page Settings, Workflow Studio preview, and clear indication when preview mockup data is active.

## Requirements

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

### Requirement: Plan perspective workflow views
WHILE the `Plan` perspective is active for an open project, the UI SHALL stretch stage board lanes to fill vertical canvas height, SHALL open the workflow in Processes from the board, and SHALL restore focus to the trigger when closing the gate inspector.

#### Scenario: Open and dismiss the gate inspector
- **WHEN** a user selects a workflow card on the `Plan` board and then presses `Escape` or clicks the inspector close button
- **THEN** the gate inspector opens on selection, closes without changing the open project, and returns focus to the triggering control

#### Scenario: Switch between board and diagram previews
- **WHEN** a user selects `State Machine` or `BPMN 2.0` in `Processes`
- **THEN** the main canvas shows the corresponding diagram preview for the active workflow preset without inert clickable buttons

#### Scenario: Board lanes fill the vertical canvas
- **WHEN** the `Plan` board renders in a desktop window
- **THEN** the stage lanes stretch to fill the available vertical space of the board container

### Requirement: Build perspective pipeline
WHILE the `Build` perspective is active for an open project, the UI SHALL group workflow items by stage, SHALL stack row metadata on narrow viewports with the gate inspector anchored below the project strip, and SHALL create missing required stage artifacts when simulating gate resolution.

#### Scenario: Advance an item after resolving gates
- **WHEN** a user opens an item in `Build`, resolves its open preview gates, and selects the advance control
- **THEN** the item moves to the next workflow stage in both `Build` and `Plan`

#### Scenario: Resolve gates on an item missing stage artifacts
- **WHEN** a user advances an exploration item from `Explore` to `Propose` and selects `Simulate Resolving Open Gates`
- **THEN** the UI adds and cleans the required `Propose` artifacts so all transition gates pass and the item can advance to `Implement`

#### Scenario: Build layout on narrow viewport with inspector open
- **WHEN** a user opens `Build` at 390 px width and selects a pipeline row
- **THEN** row readiness remains inside the viewport without horizontal clipping and the gate inspector does not cover the project header strip or `Remove project from list`

### Requirement: Review perspective reader
WHILE the `Review` perspective is active for an open project, the UI SHALL scope reading packet documents, paths, scores, and read progress to the active workflow item, SHALL project `Structured`, `Preview`, and `Source` from one shared requirement source with inline clickable terms, SHALL link Concept Peek to `Knowledge`, and SHALL adapt panes to available workspace width.

#### Scenario: Inspect a dictionary term in prose
- **WHEN** a user selects a highlighted dictionary term inline in `Structured` or `Preview`
- **THEN** the reading companion shows the concept definition, source graph, and constraint summary and reveals `Concept Peek` in view on narrow screens without leaving the document

#### Scenario: Open active concept in Knowledge Data Dictionary
- **WHEN** a user activates `Open in Dictionary` from Review's Concept Peek panel
- **THEN** the UI switches to `Knowledge` in `Data Dictionary` view with that concept selected

#### Scenario: Switch document reading modes
- **WHEN** a user selects `Preview` or `Source` in `Review`
- **THEN** the reading canvas displays the matching prose preview (with inline dictionary terms) or line-numbered source text for the active item and active document

#### Scenario: Review follows the selected workflow item
- **WHEN** a user selects a different workflow item in `Build` or `Plan` and opens `Review`
- **THEN** the reading packet outline, document paths, read flags, and sign-off target all belong to that selected workflow item

### Requirement: Knowledge perspective workbench
WHILE the `Knowledge` perspective is active for an open project, the UI SHALL let the user switch between `Data Dictionary` (Named Graph filter, searchable SKOS concepts, `Structured`/`Turtle`/`JSON-LD` view, local concept creation, backlinks, and live Prose Term Audit) and `Knowledge Base` (source filter, searchable local and mounted OKF documents, inline term links, and link neighborhood).

#### Scenario: Filter dictionary concepts and inspect RDF serializations
- **WHEN** a user opens `Knowledge` in `Data Dictionary`, filters by Named Graph or search text, selects a concept, and switches to `Turtle` or `JSON-LD`
- **THEN** the concept list filters accordingly and the reader displays valid `Turtle` or `JSON-LD` serialization matching the selected concept

#### Scenario: Add a local dictionary concept and resolve Prose Term Audit findings
- **WHEN** a user adds a valid local concept to the writable graph or accepts an unlinked term / normalizes `CC#` in the Prose Term Audit
- **THEN** the new local concept appears in the concept list immediately and term audit normalization updates the live scorecard and sidebar warnings across perspectives

#### Scenario: Browse Knowledge Base documents and jump to linked dictionary terms
- **WHEN** a user switches `Knowledge` to `Knowledge Base`, filters documents, selects a document, and clicks an inline dictionary term or link-neighborhood item
- **THEN** the UI navigates to the target document or opens that concept in `Data Dictionary`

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

### Requirement: Full-page settings and workflow studio
WHEN the user opens Settings, the UI SHALL display a full-page overlay with `Back to Workspace`, workflow presets, and a responsive Workflow Studio whose controls select the edited stage contract, preserve per-format source drafts, validate supported syntax accurately, and close on `Escape` even from text fields.

#### Scenario: Select a canned workflow preset for the open project
- **WHEN** a user opens Settings for the active project and selects a different canned workflow preset
- **THEN** the effective project configuration preview updates and returning to the workspace applies that preset to the active project

#### Scenario: Add a stage in Workflow Studio
- **WHEN** a user opens `Workflow Studio` in Settings and toggles the Security Gate stage
- **THEN** both the live diagram preview and the generated Mermaid, BPMN, and YAML source previews update immediately

#### Scenario: Studio source editing and format switching
- **WHEN** a user edits a Workflow Studio source draft, introduces invalid syntax, or switches between Mermaid, BPMN, and YAML formats
- **THEN** invalid syntax is rejected with an accurate validation message and switching formats preserves custom drafts without silently discarding edits

#### Scenario: Close Settings with Escape
- **WHEN** the full-page Settings overlay is open (including with focus inside a Studio text field) and a user presses `Escape`
- **THEN** the Settings overlay closes and returns to the active workspace perspective

### Requirement: Live workspace switching
WHILE an open project has one or more workspaces, the UI SHALL render peer workspaces in the sidebar as 3-row minimal cards (Row 1: glyph, branch-first label, and rollup grade badge; Row 2: active workflow item context; Row 3: compact telemetry counts using the live available mount count once loaded) with collapsible disclosure (keeping full paths in tooltips and the header), and SHALL call `open_workspace` and update `#/projects/<project-urn>/workspaces/<workspace-urn>` on selection.

#### Scenario: Switch between Git worktree workspaces in the UI
- **WHEN** an open Git project has two peer workspaces and a user selects the second workspace in the sidebar or command palette
- **THEN** the UI switches the active workspace, updates the URL hash to its URN, and keeps the open project

#### Scenario: Workspace card displays 3 rows for branch, active context, and telemetry
- **WHEN** a present workspace card renders inside a multi-workspace project in the sidebar and live sources are loaded for the active workspace
- **THEN** Row 1 displays the branch and rollup grade, Row 2 displays the active workflow item context, and Row 3 displays compact preview telemetry counts with the live available mounted source count on the active card (without showing fake mount counts on unloaded sibling cards) instead of the raw worktree folder basename, while the full folder name and path remain available in the card tooltip

#### Scenario: Collapse and expand a multi-workspace project tree
- **WHEN** a user activates the disclosure control on an open multi-workspace project in the desktop sidebar or the mobile project sheet
- **THEN** the nested workspace cards hide or reappear, `aria-expanded` updates, the collapsed project card displays the active workspace branch and rollup grade, and the mobile project sheet stays open

#### Scenario: Single-workspace project collapses cleanly
- **WHEN** an open project has exactly one workspace
- **THEN** the primary sidebar shows one minimal project card with its backend glyph and rollup grade without a redundant nested workspace list

#### Scenario: Hash names a missing workspace
- **WHEN** a user loads `#/projects/urn:mc:proj:payments-a1b2c3d4/workspaces/urn:mc:ws:missing-00000000` and that project has populated workspaces
- **THEN** the UI falls back to the project's default workspace and updates the URL hash

### Requirement: Zero and unavailable workspace states
WHILE an open project reports zero workspaces (`Empty`) or an unavailable store (`Unavailable`), the UI SHALL display a clear guided state in the main area instead of perspective tabs while keeping Settings accessible. WHILE a repository is `Empty`, the guided state SHALL include an `Add project…` control and Add workspace, Discover repository activity and a branch-neutral Git worktree hint.

#### Scenario: Bare repository with zero workspaces
- **WHEN** a user opens a bare Git project that has zero workspaces
- **THEN** the main area shows a guided empty-workspace state with an `Add project…` control, a branch-neutral `git worktree add` example, and Settings access

#### Scenario: Unavailable repository store
- **WHEN** a user opens a project whose repository store is unavailable
- **THEN** the main area shows the unavailable reason and registered workspace paths

### Requirement: Non-overlapping top-bar workspace switcher
WHILE a project is open at any viewport width from 320 px to 1440 px, the UI SHALL shrink the top-bar project title and workspace branch pill cleanly so the rollup grade badge stays visible, the switcher never overlaps the `Delivery` switch, and the controls of the top bar stay inside the viewport.

#### Scenario: Long project and branch names across desktop and mobile widths
- **WHEN** an open project has a long title and branch name at 320 px, 390 px, 1000 px, or 1440 px
- **THEN** the workspace switcher truncates with ellipsis, keeps the rollup grade badge visible, does not overlap the `Delivery` switch, and keeps the controls of the top bar inside the viewport

### Requirement: Accessible selection semantics
The UI SHALL expose programmatic selection state (`aria-pressed`, `aria-current`, `aria-expanded`, or `aria-selected`) on all workspace shell view switches, reading packet items, companion tabs, settings navigation controls, and project tree disclosures so assistive technologies identify every active control.

#### Scenario: Inspect selected state on shell mode switches
- **WHEN** a user activates `BPMN 2.0` in `Processes`, `Preview` in `Review`, or `Workflow Studio` in `Settings`
- **THEN** the active control exposes its selected ARIA state and inactive siblings expose the unselected state

### Requirement: Live workspace mounts inspection
WHEN Settings -> `Mounts & Workspaces` is visible for a populated workspace and its sources are missing or stale, the UI SHALL request `list_workspace_sources` from the server and SHALL display live in-tree sources, configured mounts, trust tiers, origins, refusal reasons, and configuration problems inside Settings -> `Mounts & Workspaces` with a live rail count badge.

#### Scenario: Inspect live in-tree sources and mounts in Settings
- **WHEN** a user opens a workspace with `openspec/` and a configured mount and opens Settings -> `Mounts & Workspaces`
- **THEN** the UI displays the live in-tree `openspec` source, the configured mount with its trust tier, access mode, status, and origin file, and the live source count in the Settings rail

#### Scenario: Refused mount displays diagnostic warning
- **WHEN** the active workspace has a project-declared mount refused for symlink escape or path traversal and the user opens Settings -> `Mounts & Workspaces`
- **THEN** the UI displays the refused mount with a warning badge, its refusal reason, and its origin file

#### Scenario: Loading, error, empty mounts, and no open workspace states
- **WHEN** `list_workspace_sources` is loading, fails with a server error, returns zero configured mounts, or no workspace is open
- **THEN** Settings -> `Mounts & Workspaces` renders the matching loading notice, error message, `mission-control.toml` mount example, or open-a-project guidance

### Requirement: Live status bar without Mockup chip
The UI SHALL render the bottom status bar with live connection state, instance badge (when non-stable), surface label, and server version without displaying a `Mockup` chip.

#### Scenario: Status bar omits Mockup chip
- **WHEN** a user opens Mission Control in a browser
- **THEN** the status bar shows connection status, surface label, and version, and does not show a `Mockup` chip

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

### Requirement: Pin live change inspector to secondary sidebar
The live Change & Gate Inspector SHALL provide a Pin toggle that docks the inspector inline as a secondary sidebar pane. WHILE the inspector is pinned, the UI SHALL keep the inspector open across `Plan` and `Build` perspective switches.

#### Scenario: Pin inspector to secondary sidebar across Plan and Build
- **WHEN** a user opens the live Change & Gate Inspector, activates the Pin button, and switches between `Plan` and `Build`
- **THEN** the inspector remains docked inline beside the perspective content instead of closing on the perspective switch

### Requirement: Jump from live change inspector to Review packet
WHEN a user activates `Open Reading & Review Packet →` or selects a specific artifact inside the live Change & Gate Inspector, the UI SHALL close the inspector, SHALL record the navigation step in history, SHALL switch to the `Review` perspective, and SHALL display that active change's packet at the chosen document.

#### Scenario: Open a specific artifact directly in Review
- **WHEN** a user clicks a change card in `Plan` and selects `design.md` inside the live Change & Gate Inspector
- **THEN** the UI closes the inspector, switches to `Review` focused on that change's `design.md`, and enables Back navigation to return to `Plan`

#### Scenario: Open the reading packet from Build
- **WHEN** a user clicks a change row in `Build` and activates `Open Reading & Review Packet →`
- **THEN** the UI switches to `Review` displaying that change's first packet document even if Main Specifications were previously open

### Requirement: Dedicated Plan Specifications catalog view
The UI SHALL provide a dedicated `Specifications` sub-view in `Plan` with live filtering, semantic domain and metric SVG glyphs, and three layouts (`Cards`, `Grid`, and `Panels` with `1`, `2`, or `3` columns). WHEN a user selects any specification in `Plan`, the UI SHALL open it in `Review` and SHALL push navigation history.

#### Scenario: Switch Specifications layouts and panel columns
- **WHEN** a user opens `Plan` → `Specifications` and switches between `Cards`, `Grid`, and `Panels` with `1`, `2`, or `3` columns
- **THEN** the specifications catalog updates to the selected layout with domain glyphs and remembers the last chosen panel column count

### Requirement: Structured EARS specification reader
WHERE a user views a requirements specification in `Review` Structured mode, the UI SHALL display, from the facts of the resource view of the document, numbered requirement cards (`R1`…`Rn`), EARS pattern badges, highlighted clauses and modals, aligned `WHEN`/`THEN` scenario grids, and a Reading Companion EARS pattern breakdown.

#### Scenario: Render EARS requirements and scenarios in Review
- **WHEN** a user opens a requirements specification in `Review` Structured mode
- **THEN** the main pane displays numbered EARS-highlighted requirement cards and aligned scenario grids alongside the Reading Companion pattern breakdown

#### Scenario: Pattern badge from a fact
- **WHEN** the resource view of a requirements specification has the fact `ears-pattern: event-driven` about the requirement `Score floor`
- **THEN** the card of `Score floor` has the badge `Event-driven`, and the UI did not parse the text of the requirement

### Requirement: Reading Packet selector hover popover
WHEN a user hovers over or focuses a Reading Packet document or Main Specification entry in the Review sidebar, the UI SHALL display a floating viewport-positioned detail popover summarizing its role, path, summary, progress, or requirement titles without clipping.

#### Scenario: Hover a Reading Packet item shows detail popover
- **WHEN** a user hovers over a document in the Review Reading Packet selector
- **THEN** a floating detail popover appears beside the selector summarizing that document without clipping inside the scroll container

### Requirement: Reconnect workspace load recovery and staged progress
WHEN a WebSocket connection drops while workspace telemetry loads are in flight and subsequently reconnects, the UI SHALL clear interrupted loading states and SHALL resume only the reads required by visible views while presenting staged loading progress indicators.

#### Scenario: Resume interrupted workspace loads after reconnect
- **WHEN** a workspace load is interrupted by a reconnect transition and the connection returns to `Connected`
- **THEN** the UI re-issues only the interrupted RPCs still needed by the visible view and transitions cleanly to ready state without remaining stuck on `Loading`

### Requirement: Four-slot workbench dock layout
The UI SHALL organize the workspace shell around the center `Main Canvas` into four independent dock slots: `Primary Sidebar` (outer left, the list column of the selected strip item), `Navigation Pane` (inner left), `Inspector` (inner right), and `Secondary Sidebar` (outer right). WHILE a dock slot has no active panels for the current perspective, the UI SHALL collapse that slot to zero width so the `Main Canvas` uses the available horizontal space.

#### Scenario: Default dock placement in Review
- **WHEN** a user opens a specification in `Review` with default configuration
- **THEN** the runs render in `Primary Sidebar`, `Specs` renders in `Navigation Pane`, `Metadata` renders in `Inspector`, and `Project` docks in `Secondary Sidebar`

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
The UI SHALL provide an adapter-agnostic `Intents` sub-view in `Plan` (`Board`, `Intents`, `Specifications`) with filtering and `Cards`, `Grid`, and `Panels` (`1`, `2`, or `3` columns) layouts. WHERE the `Plan` board has active changes or main specs, the UI SHALL render clickable summary links to `Intents` and `Specifications`.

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

### Requirement: Left strip of icons
The UI SHALL show a narrow strip of icons at the left edge with the items `Home`, `Intents`, `Agents`, `Delivery`, `Knowledge`, a divider, `Linked Data`, `Processes` and `People`, and at its bottom `Settings`, which opens the Settings overlay, and the account item. Each item SHALL have an accessible name, SHALL show its name and key in a tooltip, and the selected item SHALL be marked as the current page.

#### Scenario: Items and divider
- **WHEN** a user opens Mission Control
- **THEN** the strip shows eight items with a divider after `Knowledge`, and `Settings` at the bottom

#### Scenario: Settings at the bottom
- **WHEN** a user selects `Settings` at the bottom of the strip
- **THEN** the Settings overlay opens, and the strip item that was selected stays selected

#### Scenario: Current item for a screen reader
- **WHEN** a user selects `Delivery`
- **THEN** the `Delivery` button has `aria-current="page"` and no other strip item has it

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

### Requirement: Run identity in Delivery
WHEN the list column of `Delivery` marks a run, the UI SHALL identify the run by its branch, or by its change for a run with no branch, and SHALL NOT mark another run with the same name.

#### Scenario: Two runs of one change
- **WHEN** the change `add-shell-strip-and-home` has a run on `feat/shell-home` and a run on `demo/shell-home`, and a user selects the run on `demo/shell-home`
- **THEN** each row shows its branch, and only the row of `demo/shell-home` is marked

### Requirement: Neutral name of a requirements specification
WHEN the UI shows the kind of a document that has the role of a requirements specification, the UI SHALL show `Requirements specification` and the baseline of the document as `Proposed` or `Current`. The UI SHALL NOT show `Spec Delta`, `Spec delta` or `Main Spec` as the kind of a document in Plan, Build, Review or the mockup data.

#### Scenario: Role of a proposed specification in Review
- **WHEN** a user opens the requirements specification `openspec/changes/add-thing/specs/app/gates/spec.md` of a live change in Review
- **THEN** the details of the document show the role `Requirements specification` and the baseline `Proposed`

#### Scenario: Proposed specification without a requirement
- **WHEN** the reading packet of a live change has a requirements specification with the baseline `Proposed` and no requirement
- **THEN** the row of the document in Review shows `Requirements specification`, and it does not show `Spec delta`

#### Scenario: Current specification in Plan
- **WHEN** the workspace has the requirements specification `openspec/specs/app/gates/spec.md` with the baseline `Current`, and a user opens it from the Plan perspective
- **THEN** the UI shows the role `Requirements specification` and the baseline `Current`, and it does not show `Main Spec`

#### Scenario: Mockup data
- **WHEN** a user opens Review with the mockup data
- **THEN** the reading packet names the kind of each of its EARS documents `Requirements specification`, and no row shows `Spec Delta`

### Requirement: Baseline word in the label of a collection
WHEN the UI shows a label for the requirements specifications that have the baseline `current`, the UI SHALL use the word `current` for the baseline, such as `Current specifications`. The UI SHALL NOT use the word `main` for the baseline in a label of Plan, Build or Review.

#### Scenario: Specifications view of Plan
- **WHEN** the workspace has 9 requirements specifications with the baseline `current`, and a user opens the `Specifications` view of Plan
- **THEN** the title of the list is `Current specifications (9)`

#### Scenario: Summary of the Plan board
- **WHEN** the workspace has 9 requirements specifications with the baseline `current`, and a user opens the board of Plan
- **THEN** the summary shows `9 current specification(s)`

#### Scenario: Landing page of Review
- **WHEN** the workspace has 2 requirements specifications with the baseline `current`, and a user opens the landing page of Review
- **THEN** the title of their section is `Current specifications (2)`

#### Scenario: Link from Build
- **WHEN** a user opens Build for a live workspace that has requirements specifications with the baseline `current`
- **THEN** the link to Review has the text `Browse current specifications in Review`

### Requirement: Rendered design and local links
WHEN a reviewer opens a Markdown proposal or design in Structured or Preview mode, the UI SHALL display its available local images with alternative text and offer controls for linked HTML pages. WHEN the reviewer opens an HTML design or attachment, the UI SHALL offer a rendered Preview and a line-numbered, inert Source view inside Review.

#### Scenario: Static design offline
- **WHEN** a reviewer opens a standalone HTML design with inline styles, SVG figures, table of contents links and disclosure controls while offline
- **THEN** the reviewer can read the styled design, follow its fragment links, expand details and inspect the HTML source

#### Scenario: Open a linked mockup
- **WHEN** the reviewer activates the interactive mockup link in the proposal with the keyboard
- **THEN** the mockup opens within the selected change with the file name, revision and return control visible

### Requirement: Isolated interaction
WHEN a reviewer opens an HTML preview, the UI SHALL keep page content separate from the application and keep scripts inactive until the reviewer explicitly starts permitted interaction. WHILE interaction is active, the host SHALL prevent access to application state, workspace operations, external requests and real review actions.

#### Scenario: Simulated decision
- **WHEN** the reviewer starts the sample prototype, selects the architecture decision and approves the sample revision
- **THEN** the prototype shows its local response while the real review status, approvals, comments and sign-off remain unchanged

#### Scenario: Switch of revision
- **WHEN** the reviewer opens a different revision of the same page
- **THEN** the previous interaction stops and the new revision requires its own start action

### Requirement: Fallback for a page that cannot render
IF the host cannot provide an isolated interactive preview, the page requires scripts that are disabled or rendering fails, THEN the UI SHALL explain the limitation, show available static captures with their descriptions and offer permitted source and a return control without leaving an empty preview.

#### Scenario: Script-dependent prototype
- **WHEN** interaction is unavailable for a page whose body is populated by a script
- **THEN** the reviewer can open the supplied screen captures and read the HTML source without running the script

#### Scenario: No fallback image
- **WHEN** an image is missing and a prototype cannot start
- **THEN** the UI shows the image description and the reason, and the original document remains readable

### Requirement: Return and comment context
WHEN the reviewer returns from an attachment, the UI SHALL restore the selected item, document, reading mode, position and keyboard focus. WHEN the reviewer comments on a preview, the UI SHALL bind the comment to the reviewed file and revision and retain the referring document and any selected source anchor.

#### Scenario: Back from a mockup
- **WHEN** a reviewer opens a prototype halfway through a design and returns
- **THEN** focus returns to the invoking link at the earlier position and the current sign-off target is unchanged

#### Scenario: Updated prototype
- **WHEN** a comment belongs to an earlier prototype revision and the page has changed
- **THEN** the reviewer can identify the earlier revision and the comment is not silently applied to the new rendering

### Requirement: Interaction controls
WHILE a reviewer uses an interactive preview, the UI SHALL keep Reset, Close, Source and the file identity outside the page. WHEN the reviewer closes the preview, leaves the item or loses permission, the UI SHALL end interaction and discard its state. WHEN the reviewer resets the preview, the UI SHALL start a new instance only if the same revision and permission are still valid.

#### Scenario: Open without starting
- **WHEN** a reviewer opens the linked example before selecting Start interactive preview
- **THEN** the UI shows the file and revision, the captures and a Source control without running the example

#### Scenario: Reset a sample decision
- **WHEN** the reviewer resets the example after approving ADR-08
- **THEN** the example returns to its initial state and no real decision exists for that action

#### Scenario: Permission withdrawn
- **WHEN** the host withdraws permission for interaction during the example
- **THEN** the page stops and the reviewer can return to the referring document without starting another instance

#### Scenario: Close and reopen
- **WHEN** the reviewer closes an interactive example and opens it again
- **THEN** the preview starts in static mode and has no previous interaction state

### Requirement: Scope of Delivery
WHEN a user opens Delivery, the UI SHALL allow browsing plans across the suite without selecting a repository, request tracked run activity for the selected run context and SHALL offer the same explicit discovery and return controls as Home. WHEN the user changes project, the UI SHALL reset discovery and discard the prior selection.

#### Scenario: Discover another branch
- **WHEN** a user inspects a discovered run without a workspace and selects Add workspace
- **THEN** the UI offers the branch in the binding flow and registers nothing until confirmation

### Requirement: Demand for visible data
WHEN a user launches, switches workspace or navigates, the UI SHALL request only missing or invalidated data needed by the visible view, open panels and explicit actions. The UI SHALL keep usable same-workspace content visible during refresh, indicate stale data and offer retry on failure.

#### Scenario: Cold Intents board
- **WHEN** a user opens Intents with no optional panels
- **THEN** the UI requests intent and required shell settings without requesting knowledge, dictionary, comments, products, full scores, sources or problems for hidden consumers

#### Scenario: Review and return
- **WHEN** the user opens a document, then returns to an unchanged board with a valid snapshot
- **THEN** Review requests its missing document dependencies and the board renders without another full intent request

#### Scenario: Late success or failure
- **WHEN** an old request completes after switching from A to B and back to A with a newer request
- **THEN** only the current request may update the view, pending state or error

#### Scenario: Cold shortcut
- **WHEN** a user invokes dictionary search before opening Knowledge
- **THEN** the UI loads the dictionary for the search and displays results or an actionable error without loading other hidden views

### Requirement: Trigger history in Delivery
WHEN a user opens run activity in Delivery, the UI SHALL show the authorized timeline of events, reasons, trigger revisions, policy decisions, actors, inputs, outputs, outcomes and follow-up actions for that run. The UI SHALL link accessible artifacts and definitions and withhold protected details.

#### Scenario: Budget review
- **WHEN** the owner follows an Off plan review from Today
- **THEN** Delivery selects the matching project and run and shows the budget crossing, review and verdict in order

#### Scenario: No audit access
- **WHEN** a user can read the run but lacks audit permission
- **THEN** the run remains visible and the UI explains that history is restricted without displaying protected details

### Requirement: One workflow in Process

The UI SHALL offer Workflow, Automation and Improvements in Processes and open Workflow from the existing Plan workflow name.

#### Scenario: Inspect Review and return

- **WHEN** a user opens Workflow from Plan, selects Review, switches diagrams and returns to Plan
- **THEN** switching representations retains stage selection. Back restores project, workspace, original change, Plan view, active edits and focus. Existing problem links open the correct destination.

### Requirement: Keyboard and narrow layouts

The UI SHALL provide one keyboard-operable control per stage with an accessible full label, visible focus and a readable name at narrow widths.

#### Scenario: A long stage has no short name

- **WHEN** a long stage has no short name
- **THEN** labels do not overlap. Selection reveals full wording and the contract. Dismissal restores focus. Zero counters, duplicate chips, renderer branding and repeated headings are absent.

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
