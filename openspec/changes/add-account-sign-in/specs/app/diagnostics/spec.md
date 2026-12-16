# Spec Delta

## MODIFIED Requirements

### Requirement: Server diagnostics RPC and live push stream

WHEN an authorized personal operator invokes `list_diagnostics`, the server SHALL return a `DiagnosticsSnapshot` with recent entries, active view count and instance metadata. It SHALL deliver RPC, broadcast and authentication events via `diagnostic_recorded` only to authorized personal operators without recording diagnostic reads or pushes. It SHALL deny shared clients operator snapshots and events.

#### Scenario: RPC invocation emits a live diagnostic entry
- **WHEN** an authorized personal operator calls `list_projects`
- **THEN** the server records an `RpcCommand` entry with duration and success status, includes it in `list_diagnostics`, and pushes `diagnostic_recorded` without triggering a recursive diagnostic event

#### Scenario: Unauthenticated request refused
- **WHEN** a client calls `list_diagnostics` without a valid session cookie and view key
- **THEN** the server refuses the request with status 403

#### Scenario: Operator traffic

- **WHEN** a shared user or app administrator requests process activity or subscribes to diagnostic events
- **THEN** the server returns no process, peer, connection or host event data

### Requirement: Diagnostics Activity Monitor tab

WHERE a verified operator uses a personal instance, the Diagnostics Monitor SHALL provide an `Activity` tab backed by `list_activity`, `stop_instance` and `instance_launch_link` for authorized instances and views. The UI SHALL stop permitted peers immediately and ask for confirmation before stopping the current server. WHERE the client uses shared access, the server SHALL refuse these operations and the UI SHALL hide the tab.

#### Scenario: Stop a peer server instance and guard stopping the current server
- **WHEN** an authorized personal operator activates `Stop` on a peer server instance versus the current server instance in the `Activity` tab
- **THEN** the peer server stops via `stop_instance` and refreshes the list, whereas stopping the current server prompts for inline confirmation before calling `stop_instance`

#### Scenario: Shared administrator

- **WHEN** a shared administrator calls `list_activity` or `stop_instance` directly
- **THEN** the server discloses no operator or peer information and stops no instance

### Requirement: Launch web client from Activity Monitor

WHEN a verified personal operator selects a permitted personal server's address in `Activity`, the server SHALL issue a short-lived local link through `instance_launch_link`. The UI SHALL check and open it or offer a fallback if blocked. The system SHALL exclude the token from diagnostics and require verified launch for explicit sign-in. The server SHALL refuse link requests from shared sessions and for shared targets.

#### Scenario: Launch a connected browser client from Activity Monitor
- **WHEN** an authorized personal operator opens the `Activity` tab in Diagnostics and clicks a permitted personal server's address link
- **THEN** the server mints a short-lived authenticated loopback launch URL, the UI validates that it is a local loopback URL, and opens a new connected browser tab without recording the token in diagnostics

#### Scenario: Shared target

- **WHEN** an operator asks Activity Monitor for a link to a shared instance
- **THEN** the server refuses and directs the operator to verified shared launch
