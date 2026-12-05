# Design

## Context

See [proposal.md](proposal.md) for motivation. Mission Control communicates between `pkgs/server` and `apps/web` over a Proton WebSocket hub (`pkgs/contracts/app/commands.mbt`) where every server RPC runs through `App::call` in `pkgs/server/operations.mbt` and every push event runs through `App.publish`. Because all RPCs and events already traverse single centralized dispatch boundaries on both server and client, adding structured observability requires minimal plumbing and zero per-handler boilerplate.

## Goals / Non-Goals

**Goals:**
- Provide real-time visibility into both server-side (RPCs, push broadcasts, auth outcomes, server lifecycle) and client-side (UI actions, RPC dispatches/failures, connection state transitions) activity in one chronological Diagnostics Monitor.
- Keep memory strictly bounded via pure immutable ring buffers on both server and client.
- Guarantee by construction that secrets, access codes, link tokens, and view keys are never captured in diagnostic payloads.
- Prevent infinite event loops when `diagnostic_recorded` itself is broadcast or `list_diagnostics` is queried.

**Non-Goals:**
- Persistent log storage on disk or external telemetry exporters (OpenTelemetry/Syslog).
- Unauthenticated `/diagnostics` HTTP endpoints.

## Decisions

The data flow below shows how server and client events converge across [DIAG-1](#diag-1-typed-diagnostics-wire-contract-and-non-recursive-capture), [DIAG-2](#diag-2-pure-immutable-diagnosticlog-ring-buffer-and-redaction), [DIAG-3](#diag-3-client-action-buffer-and-merged-timeline), and [DIAG-4](#diag-4-non-intrusive-diagnostics-drawer-and-status-bar-trigger).

### Diagnostics Data Flow

```mermaid
flowchart LR
  RPC[App::call RPC Dispatch] --> Filter{Skip list_diagnostics & diagnostic_recorded}
  Auth[Site Auth / Session Events] --> Log[Pure DiagnosticLog Ring Buffer]
  Evt[App.publish Broadcasts] --> Filter
  Filter --> Log
  Log --> Push[Event: diagnostic_recorded]
  Log --> Snap[RPC: list_diagnostics]
  Push --> Web[apps/web Merged Timeline]
  Snap --> Web
  UI[Client Actions & Connection Events] --> ClientBuf[Client Ring Buffer]
  ClientBuf --> Web
  Web --> Drawer[Diagnostics Monitor Drawer]
```

### DIAG-1. Typed diagnostics wire contract and non-recursive capture

Add `pkgs/contracts/app/diagnostics.mbt` defining:
- `DiagnosticSource`: `ServerLifecycle | RpcCommand | ServerEvent | AuthSession | ClientAction | ClientConnection`
- `DiagnosticSeverity`: `Info | Warn | Error`
- `DiagnosticEntry`: `{ id : Int64, timestamp_ms : UnixMillis, source : DiagnosticSource, severity : DiagnosticSeverity, name : String, summary : String, duration_ms : Int32?, ok : Bool }`
- `DiagnosticsSnapshot`: `{ instance : InstanceName, version : @contracts.Version, active_views : Int32, capacity : Int32, entries : ReadOnlyArray[DiagnosticEntry] }`
- Register `list_diagnostics` in `server_commands` and `diagnostic_recorded` as a typed `@proton_contract.Event[DiagnosticEntry]`.
- Instrumentation sits once in `App::call` (measuring `now()` before/after handler execution) and `Site` auth handlers. Both `list_diagnostics` and `diagnostic_recorded` are explicitly excluded from recording/re-broadcasting so inspecting diagnostics never causes an infinite feedback loop.

### DIAG-2. Pure immutable `DiagnosticLog` ring buffer and redaction

Add `pkgs/server/core/diagnostics.mbt`:
- `DiagnosticLog` is a pure immutable struct with a smart-constructed positive `capacity` (default `200`), `next_id : Int64`, and `entries : ReadOnlyArray[@app.DiagnosticEntry]`.
- `DiagnosticLog::record(...) -> (DiagnosticLog, @app.DiagnosticEntry)` assigns the next monotonic sequence ID, truncates overly long summaries (e.g. `<= 240` chars), appends the entry, and drops oldest entries beyond `capacity`.
- Auth diagnostic helpers accept only structured status enums (`CodeIssued`, `SessionRedeemed`, `InvalidToken`, `LockedOut`) — never raw token/code/secret strings — enforcing secret redaction by construction.
- Verify ring-buffer capacity, monotonic ID ordering, immutability, and truncation invariants with QuickCheck laws in `tests/launch-laws/diagnostics_wbtest.mbt`.

### DIAG-3. Client action buffer and merged timeline

In `apps/web/state/diagnostics.mbt` (Layer 3, pure) and `apps/web/connection/rpc.mbt` (Layer 5), keep a pure bounded `ClientDiagnosticLog` (capacity `200`, verified by QuickCheck laws in `tests/web-laws/laws_wbtest.mbt`) updated in `step` for meaningful high-signal events (avoiding noisy per-keystroke input spam like `PaletteTyped` or `ReviewChangeQueryTyped`):
- Records `ConnectionChanged`, `ConnectionFailed`, `ActionChosen`, `CallFailed`, `WorkspaceMutated`, `WorkspaceMutationFailed`, `LiveIntentOpened`/`LivePacketOpened`, and `ReconnectOpened`/`ReconnectSubmitted`/`ReconnectFailed` (omitting raw credentials).
- Merges server entries (loaded once on opening Diagnostics via `list_diagnostics`, then appended live via `diagnostic_recorded` deduplicated by `id`) with client entries sorted newest-first using pure `lower_case` (`moonbit-community/casefold`) for case-insensitive search.
- When `paused == true`, incoming entries still accumulate in the ring buffer (so nothing is lost) while the rendered view in `apps/web/chrome/diagnostics.mbt` holds a frozen snapshot until `Resume`.

### DIAG-4. Non-intrusive Diagnostics drawer and status-bar trigger

- Add a compact `Diagnostics` button to the bottom status bar (always enabled, even when disconnected, showing an error badge count when `error_count > 0`) and `Open Diagnostics` / `Close Diagnostics` in the Command Palette.
- Opening Diagnostics reveals a resizable/collapsible bottom drawer (or overlay sheet on narrow viewports) with:
  - Summary header: connection state, active views count, total captured count, error count, Pause/Resume, Refresh snapshot, Clear, and Close (`Esc` closes when no modal dialog or diagram overlay is open).
  - Filter strip: source/severity pills (`All`, `RPC`, `Events`, `Actions`, `Auth`, `Errors`) + instant text filter.
  - Monospace tabular feed showing relative/wall time, severity dot, source pill, event/command name, duration badge (`12 ms`), and summary text.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| High-frequency typing messages (`PathTyped`, `DictQueryChanged`) could flood the client ring buffer. | Capture only semantic transitions (actions, RPCs, connection/auth changes, mutations, failures) and skip per-keystroke typing messages. |
| Broadcast of `diagnostic_recorded` could recurse infinitely if `App.publish` records every event. | Skip recording whenever event name is `diagnostic_recorded` or command name is `list_diagnostics`. |
| Accidentally logging raw tokens or paths with sensitive query params. | Auth diagnostics accept closed enum tags only, never raw header/query values; property tests verify secret strings never appear. |
