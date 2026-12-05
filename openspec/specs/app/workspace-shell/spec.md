# app/workspace-shell Specification

## Purpose

Give users one calm adaptive workspace shell that moves cleanly across Plan, Build, Review, and Knowledge activities over live Mission Control projects, with Back and Forward history, full-page Settings, Workflow Studio preview, and clear indication when preview mockup data is active.

## Requirements

### Requirement: Activity perspectives
WHILE a project is open, the UI SHALL let the user switch between `Plan`, `Build`, `Review`, and `Knowledge` from the top bar via pointer, `1`/`2`/`3`/`4` shortcuts, or Left/Right arrow keys in the tablist, keeping the open project and active item across switches.

#### Scenario: Switch from Plan to Review
- **WHEN** a user opens a project in `Plan`, selects a workflow item, and selects `Review`
- **THEN** the UI shows the reading packet for that item and keeps the same open project

#### Scenario: Switch from Review to Build
- **WHEN** a user resolves a review finding in `Review` and selects `Build`
- **THEN** the `Build` pipeline reflects the updated scorecard and gate state for that item

#### Scenario: Perspective keyboard shortcuts
- **WHEN** no dialog or text input has focus and a user presses `1`, `2`, `3`, or `4`
- **THEN** the UI switches to `Plan`, `Build`, `Review`, or `Knowledge` respectively

#### Scenario: Arrow-key navigation inside the perspective tablist
- **WHEN** focus is on the active perspective tab and the user presses `ArrowRight` or `ArrowLeft`
- **THEN** the UI moves focus and activates the next or previous perspective tab while associating it with the perspective tabpanel

### Requirement: Plan perspective workflow views
WHILE the `Plan` perspective is active for an open project, the UI SHALL stretch stage board lanes to fill vertical canvas height, SHALL switch between the board, state-machine, and BPMN previews without inert buttons, and SHALL restore focus to the trigger when closing the gate inspector.

#### Scenario: Open and dismiss the gate inspector
- **WHEN** a user selects a workflow card on the `Plan` board and then presses `Escape` or clicks the inspector close button
- **THEN** the gate inspector opens on selection, closes without changing the open project, and returns focus to the triggering control

#### Scenario: Switch between board and diagram previews
- **WHEN** a user selects `State Machine` or `BPMN 2.0` in `Plan`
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
WHEN the user navigates between open projects, perspectives, or review documents, the UI SHALL record each step in immutable history, SHALL let the user move back and forward without intercepting `Alt+Arrow` while typing, and SHALL fall back to the default workspace if a restored workspace URN no longer exists.

#### Scenario: Navigate back across perspectives
- **WHEN** a user switches from `Plan` to `Review` and selects the Back control
- **THEN** the UI returns to `Plan` and enables the Forward control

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
WHILE an open project reports zero workspaces (`Empty`) or an unavailable store (`Unavailable`), the UI SHALL display a clear guided state in the main area instead of perspective tabs while keeping Settings accessible. WHILE a repository is `Empty`, the guided state SHALL include an `Add project…` control and a branch-neutral Git worktree hint.

#### Scenario: Bare repository with zero workspaces
- **WHEN** a user opens a bare Git project that has zero workspaces
- **THEN** the main area shows a guided empty-workspace state with an `Add project…` control, a branch-neutral `git worktree add` example, and Settings access

#### Scenario: Unavailable repository store
- **WHEN** a user opens a project whose repository store is unavailable
- **THEN** the main area shows the unavailable reason and any remembered workspace paths

### Requirement: Non-overlapping top-bar workspace switcher
WHILE a project is open at any viewport width from 320 px to 1440 px, the UI SHALL shrink the top-bar project title and workspace branch pill cleanly so the rollup grade badge stays visible, the switcher never overlaps the perspective tabs, and the `Settings` control stays inside the viewport.

#### Scenario: Long project and branch names across desktop and mobile widths
- **WHEN** an open project has a long title and branch name at 320 px, 390 px, 1000 px, or 1440 px
- **THEN** the workspace switcher truncates with ellipsis, keeps the rollup grade badge visible, does not overlap the perspective tabs, and keeps `Settings` inside the viewport

### Requirement: Accessible selection semantics
The UI SHALL expose programmatic selection state (`aria-pressed`, `aria-current`, `aria-expanded`, or `aria-selected`) on all workspace shell view switches, reading packet items, companion tabs, settings navigation controls, and project tree disclosures so assistive technologies identify every active control.

#### Scenario: Inspect selected state on shell mode switches
- **WHEN** a user activates `BPMN 2.0` in `Plan`, `Preview` in `Review`, or `Workflow Studio` in `Settings`
- **THEN** the active control exposes its selected ARIA state and inactive siblings expose the unselected state

### Requirement: Live workspace mounts inspection
WHEN the active workspace changes to a populated workspace or the user opens Settings -> `Mounts & Workspaces`, the UI SHALL request `list_workspace_sources` from the server and SHALL display live in-tree sources, configured mounts, trust tiers, origins, refusal reasons, and configuration problems inside Settings -> `Mounts & Workspaces` with a live rail count badge.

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
