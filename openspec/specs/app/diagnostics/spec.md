# app/diagnostics Specification

## Purpose

Give users and developers real-time visibility into Mission Control server RPCs, push events, authentication outcomes, and web UI actions through a bounded, redacted in-app Diagnostics Monitor without leaving the browser or desktop window.

## Requirements

### Requirement: Bounded server diagnostic ring buffer
The server SHALL maintain a bounded in-memory ring buffer of recent diagnostic entries (default capacity 200) with monotonically increasing sequence IDs, timestamps, source categories, severities, names, summaries, and optional RPC durations. WHEN the buffer exceeds its capacity, the server SHALL evict the oldest entries while preserving chronological order.

#### Scenario: Oldest entries evict cleanly at capacity
- **WHEN** the server records more than 200 diagnostic events
- **THEN** the buffer retains exactly the newest 200 entries in strictly increasing sequence order

### Requirement: Diagnostic secret redaction
The server and the web UI SHALL NEVER include raw server secrets, 8-digit access codes, link tokens, session cookies, or view keys in any diagnostic entry name or summary.

#### Scenario: Access code redemption omits credential values
- **WHEN** a client issues an 8-digit access code via `POST /control/code` and redeems it via `POST /session/redeem`
- **THEN** the recorded diagnostic entries show the event outcomes without containing the access code, server secret, or returned view key

### Requirement: Server diagnostics RPC and live push stream
WHEN an authenticated view invokes `list_diagnostics`, the server SHALL return a `DiagnosticsSnapshot` containing recent server entries, active view count, and instance metadata. WHEN a server RPC executes, a broadcast event fires, or an authentication attempt completes, the server SHALL publish `diagnostic_recorded` to connected views without self-recording `list_diagnostics`, `list_activity`, `list_process_activity`, or `diagnostic_recorded`.

#### Scenario: RPC invocation emits a live diagnostic entry
- **WHEN** an authenticated view calls `list_projects`
- **THEN** the server records an `RpcCommand` entry with duration and success status, includes it in `list_diagnostics`, and pushes `diagnostic_recorded` without triggering a recursive diagnostic event

#### Scenario: Unauthenticated request refused
- **WHEN** a client calls `list_diagnostics` without a valid session cookie and view key
- **THEN** the server refuses the request with status 403

### Requirement: In-app Diagnostics Monitor UI
The UI SHALL provide a status-bar Diagnostics control (showing live error count when errors exist) and a toggleable Diagnostics Monitor drawer that merges live server entries non-destructively with a wall-clock-timestamped bounded client ring buffer. The drawer SHALL support source/severity filtering, text search, pausing and resuming live updates with a queued-count indicator, and clearing client entries.

#### Scenario: Open Diagnostics from the status bar and observe live actions
- **WHEN** a user opens the Diagnostics Monitor from the status bar and switches perspectives or reloads workspace sources
- **THEN** the monitor displays both the client UI action and the resulting server RPC entries in realtime with wall-clock timestamps, source badges, and durations

#### Scenario: Filter errors and pause live stream
- **WHEN** a user selects the `Errors` filter or activates `Pause` in the Diagnostics Monitor
- **THEN** the `Errors` filter shows only error-severity entries and `Pause` freezes the visible list while showing queued new entries until `Resume` is activated

### Requirement: Diagnostics drawer resizing and maximize
The Diagnostics Monitor drawer SHALL provide a top horizontal resizing splitter (`160`–`720px`) supporting pointer drag, keyboard adjustments, and double-click height reset, plus a Maximize toggle that expands the drawer across the main stage and restores the prior docked height on exit.

#### Scenario: Resize and maximize Diagnostics drawer
- **WHEN** a user drags or adjusts the Diagnostics horizontal splitter or activates the Maximize toggle
- **THEN** the drawer resizes within clamped bounds (`160`–`720px`) or expands to fill the main stage while preserving the previous docked height on restore

### Requirement: Diagnostics Activity Monitor tab
The Diagnostics Monitor SHALL provide an `Activity` tab backed by `list_activity`, `stop_instance`, and `instance_launch_link` that lists local Mission Control server instances and connected Desktop or Browser views on the current server. WHEN a user activates `Stop` on a running server instance, the UI SHALL stop peer servers immediately and SHALL require inline confirmation before stopping the current server.

#### Scenario: Stop a peer server instance and guard stopping the current server
- **WHEN** a user activates `Stop` on a peer server instance versus the current server instance in the `Activity` tab
- **THEN** the peer server stops via `stop_instance` and refreshes the list, whereas stopping the current server prompts for inline confirmation before calling `stop_instance`

### Requirement: Launch web client from Activity Monitor
WHEN a user activates a running server's address link in the `Activity` tab, the server SHALL mint a short-lived authenticated loopback launch URL via `instance_launch_link` and the UI SHALL validate it and open a new browser client tab (or show a clickable fallback link if popup-blocked) without recording the token in diagnostics.

#### Scenario: Launch a connected browser client from Activity Monitor
- **WHEN** a user opens the `Activity` tab in Diagnostics and clicks a running server instance's address link
- **THEN** the server mints a short-lived authenticated loopback launch URL, the UI validates that it is a local loopback URL, and opens a new connected browser tab without recording the token in diagnostics

### Requirement: Bottom drawer state in the browser
WHEN a user opens or closes the bottom drawer, selects one of its tabs, or changes its docked height, the UI SHALL keep that state in the storage of the browser. WHEN the page loads, the UI SHALL restore the open or closed state, the selected tab and the docked height, and SHALL show the drawer docked. IF the storage has no valid state, THEN the UI SHALL show the drawer closed with the default height.

#### Scenario: Reload keeps the drawer
- **WHEN** a user opens the drawer on `Problems`, drags its height to 400 pixels, and reloads the page
- **THEN** the drawer is open on `Problems` with a height of 400 pixels

#### Scenario: Maximized drawer after a reload
- **WHEN** a user maximizes the drawer from a docked height of 400 pixels and reloads the page
- **THEN** the drawer is open and docked with a height of 400 pixels

#### Scenario: Stored value that is not valid
- **WHEN** the storage of the browser has the text `tall` for the height and no other state of the drawer
- **THEN** the drawer is closed, and it opens with the default height of 280 pixels

#### Scenario: Stored height out of range
- **WHEN** the storage of the browser has a height of 5,000 pixels
- **THEN** the drawer opens with a height of 720 pixels

### Requirement: Diagnostics control with the Problems tab
WHEN a user activates the status-bar Diagnostics control while the drawer shows the `Problems` tab, the UI SHALL keep the drawer open and SHALL show the diagnostics tab that the user selected last, or `Events` when the user selected none. WHEN a user activates the control while the drawer shows `Events` or `Activity`, the UI SHALL close the drawer.

#### Scenario: From Problems to Events
- **WHEN** the drawer shows `Problems`, the user selected no diagnostics tab before, and the user activates the Diagnostics control
- **THEN** the drawer stays open and shows `Events`

#### Scenario: From Problems to Activity
- **WHEN** a user selects `Activity`, then `Problems`, and then activates the Diagnostics control
- **THEN** the drawer shows `Activity`

#### Scenario: Close from a diagnostics tab
- **WHEN** the drawer shows `Events`, and a user activates the Diagnostics control
- **THEN** the drawer closes

### Requirement: Diagnostics calls only for the diagnostics tabs
WHEN the UI connects to the server while the drawer shows the `Problems` tab, the UI SHALL NOT invoke `list_diagnostics` or `list_activity`. WHEN a user then selects `Events` or `Activity`, the UI SHALL invoke the command of that tab.

#### Scenario: Reconnect with the drawer on Problems
- **WHEN** the drawer shows `Problems`, the connection to the server is lost, and the UI connects again
- **THEN** the UI invokes `list_workspace_problems` for the open workspace, and does not invoke `list_diagnostics`

#### Scenario: Reconnect with the drawer on Events
- **WHEN** the drawer shows `Events`, the connection to the server is lost, and the UI connects again
- **THEN** the UI invokes `list_diagnostics`

### Requirement: Independent access to servers and processes

WHEN either list grows beyond the available height, the UI SHALL keep server instances and supervised processes independently reachable without scrolling through the other list.

#### Scenario: Many servers and workers

- **WHEN** the operator scrolls to the last worker or server in a wide drawer
- **THEN** the other pane stays visible at its own scroll position

#### Scenario: Narrow drawer

- **WHEN** the operator reaches the end of either list in a narrow drawer
- **THEN** the controls for Servers & clients and Processes remain visible and switch panes without a new request

### Requirement: Supervised activity on the current server

WHEN a user views Activity, the UI SHALL show the current server's analysis mode, slot bounds, membership, live process count, ready, busy and retiring counts, queue depth and each observed slot or hosted provider child. WHERE the supervisor reports them, the UI SHALL show membership revision, blocked producers, refusals and deadline expiries.

#### Scenario: Lazy start and retirement

- **WHEN** an analysis slot starts its first child and later retires it
- **THEN** the same slot goes from idle to starting, shows the child PID during its lifetime, and returns to idle without a PID

#### Scenario: A workspace read waits

- **WHEN** an interactive read runs while a batch read waits
- **THEN** Activity shows the running operation, priority, opaque workspace reference, time in progress and one queued call

#### Scenario: The pool grows under load

- **WHEN** a second workspace causes a spare worker to join while the first read is running
- **THEN** Activity shows the new membership and revision, keeps the first workspace on its executing slot and reports queued calls separately from blocked producers

#### Scenario: Recovery

- **WHEN** the supervisor backs off or escalates after unexpected exit
- **THEN** Activity shows the observed restart count, labels approximate recovery timing and removes a reaped PID even when the replacement has already started

#### Scenario: A hosted turn ends

- **WHEN** a hosted provider child exits or its turn is cancelled and reaped
- **THEN** the next snapshot omits that child and retains other live children

#### Scenario: No process pool

- **WHEN** the server uses cooperative analysis
- **THEN** Activity shows in-process analysis without inventing a slot, PID or resource measurement

### Requirement: Bounded process refresh

WHILE Activity is open and connected, the UI SHALL sample local process activity with at most one automatic request outstanding and at least two seconds between automatic samples. WHEN the drawer closes, the tab changes or the connection ends, the UI SHALL stop sampling and discard obsolete results.

#### Scenario: Saturated worker pool

- **WHEN** all analysis slots are occupied
- **THEN** the local snapshot requires no worker call or peer discovery and creates no diagnostic events

#### Scenario: Older server

- **WHEN** a server does not support the process command
- **THEN** the UI reports unavailable process data, stops automatic retries and keeps server and client controls available
