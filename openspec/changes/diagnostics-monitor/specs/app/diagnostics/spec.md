## Purpose

Give users and developers real-time visibility into Mission Control server RPCs, push events, authentication outcomes, and web UI actions through a bounded, redacted in-app Diagnostics Monitor without leaving the browser or desktop window.

## ADDED Requirements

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
WHEN an authenticated view invokes `list_diagnostics`, the server SHALL return a `DiagnosticsSnapshot` containing recent server entries, active view count, and instance metadata. WHEN a server RPC executes, a broadcast event fires, or an authentication attempt completes, the server SHALL publish `diagnostic_recorded` to connected views without self-recording `list_diagnostics` or `diagnostic_recorded`.

#### Scenario: RPC invocation emits a live diagnostic entry
- **WHEN** an authenticated view calls `list_projects`
- **THEN** the server records an `RpcCommand` entry with duration and success status, includes it in `list_diagnostics`, and pushes `diagnostic_recorded` without triggering a recursive diagnostic event

#### Scenario: Unauthenticated request refused
- **WHEN** a client calls `list_diagnostics` without a valid session cookie and view key
- **THEN** the server refuses the request with status 403

### Requirement: In-app Diagnostics Monitor UI
The UI SHALL provide a status-bar Diagnostics control (showing live error count when errors exist) and a toggleable Diagnostics Monitor panel that merges live server entries with a bounded client ring buffer of UI actions, RPC calls, and connection transitions. The panel SHALL support filtering by source/severity, text search, pausing and resuming live updates, and clearing client entries.

#### Scenario: Open Diagnostics from the status bar and observe live actions
- **WHEN** a user opens the Diagnostics Monitor from the status bar and switches perspectives or reloads workspace sources
- **THEN** the monitor displays both the client UI action and the resulting server RPC entries with timestamps, source badges, and durations

#### Scenario: Filter errors and pause live stream
- **WHEN** a user selects the `Errors` filter or activates `Pause` in the Diagnostics Monitor
- **THEN** the `Errors` filter shows only error-severity entries and `Pause` freezes the visible list until `Resume` is activated
