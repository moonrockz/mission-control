# app/workspace-shell Specification

## Purpose

Give users one calm adaptive workspace shell that moves cleanly across Plan, Build, and Review activities over live Mission Control projects, with Back and Forward history, full-page Settings, Workflow Studio preview, and clear indication when preview mockup data is active.

## Requirements

### Requirement: Activity perspectives
WHILE a project is open, the UI SHALL let the user switch between three activity perspectives (`Plan`, `Build`, and `Review`) from the top bar and keep the open project and active preview item across perspective switches.

#### Scenario: Switch from Plan to Review
- **WHEN** a user opens a project in `Plan`, selects a workflow item, and selects `Review`
- **THEN** the UI shows the reading packet for that item and keeps the same open project

#### Scenario: Switch from Review to Build
- **WHEN** a user resolves a review finding in `Review` and selects `Build`
- **THEN** the `Build` pipeline reflects the updated scorecard and gate state for that item

#### Scenario: Perspective keyboard shortcuts
- **WHEN** no dialog or text input has focus and a user presses `1`, `2`, or `3`
- **THEN** the UI switches to `Plan`, `Build`, or `Review` respectively

### Requirement: Plan perspective workflow views
WHILE the `Plan` perspective is active for an open project, the UI SHALL show a full-width SDLC workflow view that switches between a stage board, a state-machine diagram preview, and a BPMN diagram preview, and SHALL open an on-demand gate inspector when the user selects a workflow item.

#### Scenario: Open and dismiss the gate inspector
- **WHEN** a user selects a workflow card on the `Plan` board and then presses `Escape`
- **THEN** the gate inspector opens on selection and closes on `Escape` without changing the open project

#### Scenario: Switch between board and diagram previews
- **WHEN** a user selects `State Machine` or `BPMN 2.0` in `Plan`
- **THEN** the main canvas shows the corresponding diagram preview for the active workflow preset

### Requirement: Build perspective pipeline
WHILE the `Build` perspective is active for an open project, the UI SHALL group workflow items by stage with artifact progress, scorecard grade, and gate readiness, and SHALL open a slide-over gate inspector when the user selects a row.

#### Scenario: Advance an item after resolving gates
- **WHEN** a user opens an item in `Build`, resolves its open preview gates, and selects the advance control
- **THEN** the item moves to the next workflow stage in both `Build` and `Plan`

### Requirement: Review perspective reader
WHILE the `Review` perspective is active for an open project, the UI SHALL show a narrative reading packet outline, a readable document canvas with `Structured`, `Preview`, and `Source` modes, inline clickable dictionary terms, and a reading companion with concept peek and scorecard review sign-off.

#### Scenario: Inspect a dictionary term in prose
- **WHEN** a user selects a highlighted dictionary term in the `Review` document canvas
- **THEN** the reading companion shows the concept definition, source graph, and constraint summary without leaving the document

#### Scenario: Switch document reading modes
- **WHEN** a user selects `Preview` or `Source` in `Review`
- **THEN** the reading canvas displays the prose preview or line-numbered source text for the active document

### Requirement: Back and Forward navigation history
WHEN the user navigates between open projects, perspectives, or review documents, the UI SHALL record each step in an immutable navigation history and SHALL let the user move back and forward with top-bar arrows and `Alt+Left` or `Alt+Right`.

#### Scenario: Navigate back across perspectives
- **WHEN** a user switches from `Plan` to `Review` and selects the Back control
- **THEN** the UI returns to `Plan` and enables the Forward control

#### Scenario: Navigate forward
- **WHEN** the Forward control is enabled and a user presses `Alt+Right`
- **THEN** the UI moves forward to the previously visited target

### Requirement: Full-page settings and workflow studio
WHEN the user opens Settings from the top bar or command palette, the UI SHALL display a full-page settings overlay with a `Back to Workspace` control, project-scoped workflow preset selection with canned defaults, and a Workflow Studio preview for inspecting and editing stage artifact contracts and diagram sources.

#### Scenario: Select a canned workflow preset for the open project
- **WHEN** a user opens Settings for the active project and selects a different canned workflow preset
- **THEN** the effective project configuration preview updates and returning to the workspace applies that preset to the active project

#### Scenario: Add a stage in Workflow Studio
- **WHEN** a user opens `Workflow Studio` in Settings and toggles the Security Gate stage
- **THEN** both the live diagram preview and the generated Mermaid, BPMN, and YAML source previews update immediately

#### Scenario: Close Settings with Escape
- **WHEN** the full-page Settings overlay is open and a user presses `Escape`
- **THEN** the Settings overlay closes and returns to the active workspace perspective

### Requirement: Live workspace switching
WHILE an open project has one or more workspaces, the UI SHALL display its peer workspaces in the primary sidebar (expanding multi-workspace projects and keeping single-workspace projects as one row), in the top-bar Workspace Pill, and in the command palette. WHEN the user selects a peer workspace, the UI SHALL call `open_workspace` and SHALL update the URL hash to `#/projects/<project-urn>/workspaces/<workspace-urn>` while keeping `#/projects/<project-urn>` valid.

#### Scenario: Switch between Git worktree workspaces in the UI
- **WHEN** an open Git project has two peer workspaces and a user selects the second workspace in the sidebar or command palette
- **THEN** the UI switches the active workspace, updates the URL hash to its URN, and keeps the open project

#### Scenario: Single-workspace project collapses cleanly
- **WHEN** an open project has exactly one workspace
- **THEN** the primary sidebar shows one project row without a redundant nested workspace list

#### Scenario: Hash names a missing workspace
- **WHEN** a user loads `#/projects/urn:mc:proj:payments-a1b2c3d4/workspaces/urn:mc:ws:missing-00000000` and that project has populated workspaces
- **THEN** the UI falls back to the project's default workspace and updates the URL hash

### Requirement: Zero and unavailable workspace states
WHILE an open project reports zero workspaces (`Empty`) or an unavailable store (`Unavailable`), the UI SHALL display a clear guided state in the main area instead of perspective tabs while keeping Settings accessible.

#### Scenario: Bare repository with zero workspaces
- **WHEN** a user opens a bare Git project that has zero workspaces
- **THEN** the main area shows a guided empty-workspace state explaining how to attach a checkout and keeps Settings accessible

#### Scenario: Unavailable repository store
- **WHEN** a user opens a project whose repository store is unavailable
- **THEN** the main area shows the unavailable reason and any remembered workspace paths
