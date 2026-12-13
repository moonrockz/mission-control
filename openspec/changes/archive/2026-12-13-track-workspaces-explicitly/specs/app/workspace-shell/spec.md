# Spec Delta

## MODIFIED Requirements

### Requirement: Zero and unavailable workspace states
WHILE an open project reports zero workspaces (`Empty`) or an unavailable store (`Unavailable`), the UI SHALL display a clear guided state in the main area instead of perspective tabs while keeping Settings accessible. WHILE a repository is `Empty`, the guided state SHALL include an `Add project…` control and Add workspace, Discover repository activity and a branch-neutral Git worktree hint.

#### Scenario: Bare repository with zero workspaces
- **WHEN** a user opens a bare Git project that has zero workspaces
- **THEN** the main area shows a guided empty-workspace state with an `Add project…` control, a branch-neutral `git worktree add` example, and Settings access

#### Scenario: Unavailable repository store
- **WHEN** a user opens a project whose repository store is unavailable
- **THEN** the main area shows the unavailable reason and registered workspace paths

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

### Requirement: Reconnect workspace load recovery and staged progress
WHEN a WebSocket connection drops while workspace telemetry loads are in flight and subsequently reconnects, the UI SHALL clear interrupted loading states and SHALL resume only the reads required by visible views while presenting staged loading progress indicators.

#### Scenario: Resume interrupted workspace loads after reconnect
- **WHEN** a workspace load is interrupted by a reconnect transition and the connection returns to `Connected`
- **THEN** the UI re-issues only the interrupted RPCs still needed by the visible view and transitions cleanly to ready state without remaining stuck on `Loading`

### Requirement: Delivery lists the runs
WHILE `Delivery` is selected, the list column SHALL show the tracked active runs of the open project by default in the order of Home, each with its name, its branch or `On the base` for a run with no branch, its kind and its health, and then the folder of parked runs of `app/home`. WHEN a user selects a run whose branch has a peer workspace, the UI SHALL open that workspace in `Delivery`.

#### Scenario: Run with a workspace
- **WHEN** a user selects the run of `feat/shell-home` and a peer workspace has that branch
- **THEN** the UI opens that workspace and keeps `Delivery` selected

#### Scenario: Run without a workspace
- **WHEN** a user selects a discovered run whose branch has no registered workspace
- **THEN** the UI marks the run and shows its numbers, and the open workspace does not change

#### Scenario: Parked runs in Delivery
- **WHEN** the open project has 4 tracked active runs and 24 tracked parked runs, and the browser has no kept choice of the folder
- **THEN** the list column shows 4 runs and the closed folder `Parked (24)`

## ADDED Requirements

### Requirement: Scope of Delivery
WHEN a user opens Delivery, the UI SHALL request tracked activity for the open project only and SHALL offer the same explicit discovery and return controls as Home. WHEN the user changes project, the UI SHALL reset discovery and discard the prior selection.

#### Scenario: Discover another branch
- **WHEN** a user inspects a discovered run without a workspace and selects Add workspace
- **THEN** the UI offers the branch in the binding flow and registers nothing until confirmation

### Requirement: Demand for visible data
WHEN a user launches, switches workspace or navigates, the UI SHALL request only missing or invalidated data needed by the visible view, open panels and explicit actions. The UI SHALL keep usable same-workspace content visible during refresh, indicate stale data and offer retry on failure.

#### Scenario: Cold Intent board
- **WHEN** a user opens Intent with no optional panels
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
