## ADDED Requirements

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

## MODIFIED Requirements

### Requirement: Server diagnostics RPC and live push stream
WHEN an authenticated view invokes `list_diagnostics`, the server SHALL return a `DiagnosticsSnapshot` containing recent server entries, active view count, and instance metadata. WHEN a server RPC executes, a broadcast event fires, or an authentication attempt completes, the server SHALL publish `diagnostic_recorded` to connected views without self-recording `list_diagnostics`, `list_activity`, `list_process_activity`, or `diagnostic_recorded`.

#### Scenario: RPC invocation emits a live diagnostic entry
- **WHEN** an authenticated view calls `list_projects`
- **THEN** the server records an `RpcCommand` entry with duration and success status, includes it in `list_diagnostics`, and pushes `diagnostic_recorded` without triggering a recursive diagnostic event

#### Scenario: Unauthenticated request refused
- **WHEN** a client calls `list_diagnostics` without a valid session cookie and view key
- **THEN** the server refuses the request with status 403
