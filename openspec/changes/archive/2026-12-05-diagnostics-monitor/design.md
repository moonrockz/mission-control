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
- Register `list_diagnostics`, `list_activity`, `stop_instance`, and `instance_launch_link` in `server_commands`, plus `diagnostic_recorded` as a typed `@proton_contract.Event[DiagnosticEntry]`.
- Add `pkgs/contracts/app/activity.mbt` defining `InstanceRuntimeState`, `RunningInstanceEntry`, `ConnectedClientEntry`, `ActivityMonitorSnapshot`, `StopInstanceRequest`, `StopInstanceResult`, `LaunchInstanceLinkRequest`, and `LaunchInstanceLinkResult`.
- Instrumentation sits once in `App::call` (measuring `now()` before/after handler execution) and `Site` auth handlers. `list_diagnostics`, `list_activity`, and `diagnostic_recorded` are explicitly excluded from recording/re-broadcasting so inspecting diagnostics or refreshing activity never causes an infinite feedback loop.

### DIAG-2. Pure immutable `DiagnosticLog` ring buffer and redaction

Add `pkgs/server/core/diagnostics.mbt`:
- `DiagnosticLog` is a pure immutable struct with a smart-constructed positive `capacity` (default `200`), `next_id : Int64`, and `entries : ReadOnlyArray[@app.DiagnosticEntry]`.
- `DiagnosticLog::record(...) -> (DiagnosticLog, @app.DiagnosticEntry)` assigns the next monotonic sequence ID, truncates overly long summaries (e.g. `<= 240` chars), appends the entry, and drops oldest entries beyond `capacity`.
- Auth diagnostic helpers accept only structured status enums (`CodeIssued`, `SessionRedeemed`, `InvalidToken`, `LockedOut`) — never raw token/code/secret strings — enforcing secret redaction by construction.
- Verify ring-buffer capacity, monotonic ID ordering, immutability, and truncation invariants with QuickCheck laws in `tests/launch-laws/diagnostics_wbtest.mbt`.

### DIAG-3. Client action buffer and merged timeline

In `apps/web/state/diagnostics.mbt` (Layer 3, pure) and `apps/web/connection/rpc.mbt` (Layer 5), keep a pure bounded `ClientDiagnosticLog` (capacity `200`, verified by QuickCheck laws in `tests/web-laws/laws_wbtest.mbt`) updated in `step` with real browser wall-clock timestamps (`@browser.now_millis()` injected into `@state.step`) for meaningful high-signal events (avoiding noisy per-keystroke input spam like `PaletteTyped` or `ReviewChangeQueryTyped`):
- Records `ConnectionChanged`, `ConnectionFailed`, `ActionChosen`, `CallFailed`, `WorkspaceMutated`, `WorkspaceMutationFailed`, `LiveIntentOpened`/`LivePacketOpened`, inspector/dialog/settings/view interactions, and `ReconnectOpened`/`ReconnectSubmitted`/`ReconnectFailed` (omitting raw credentials).
- Merges server entries (loaded on opening Diagnostics via `list_diagnostics` using a non-destructive merge/deduplicate by `id` so concurrent `diagnostic_recorded` pushes are never dropped) with client entries sorted newest-first using pure `lower_case` (`moonbit-community/casefold`) for case-insensitive search.
- When paused (`DiagnosticsStream::Paused(frozen)`), incoming entries still accumulate in the ring buffer while the header displays a `Paused` pill and `+N new` queued count until `Resume` returns to `Live`.

### DIAG-4. Resizable, maximizable Diagnostics drawer and Activity Monitor tab

- Add a compact `Diagnostics` button to the bottom status bar (always enabled, even when disconnected, showing an error badge count when `error_count > 0`) and `Open Diagnostics` / `Close Diagnostics` in the Command Palette.
- Model drawer sizing with `DiagnosticsHeight` (`160`–`720px`, default `280px`) and `DiagnosticsLayout { Docked(DiagnosticsHeight); Maximized(restore~ : DiagnosticsHeight) }`:
  - Top horizontal splitter (`#mc-diagnostics-splitter`, bound in `apps/web/browser/splitter.mbt`) supports pointer drag, keyboard resize (`ArrowUp`/`ArrowDown` ±16px, `Shift` ±48px, `Home`/`End`, `Enter`/`0` reset), and double-click height reset.
  - Maximize button (`#mc-diag-maximize`) and header double-click toggle full-stage maximize (marking `.mc-shell-body` `inert` while maximized) and restore the prior docked height cleanly.
- Provide two sub-tabs (`DiagnosticsTab { EventStream; ActivityMonitor }`):
  - **Events**: connection state, active views count, total count, error badge, `Live`/`Paused` pill (`+N new`), Pause/Resume, Refresh snapshot, Clear client log, source/severity filter pills (`All`, `RPC`, `Events`, `Actions`, `Auth`, `Errors`), instant text filter, and monospace tabular feed.
  - **Activity**: calls `list_activity` to list all discovered local server instances (`Running`, `Silent`, `NewerFormat`) and connected Desktop/Browser views on the current server. Each running server renders a clickable loopback address link (`instance_launch_link` RPC minting a short-lived authenticated browser URL validated via `LocalLaunchUrl::parse`, opened in a new tab with a clickable fallback link if popup-blocked) and a `Stop` action (`stop_instance` RPC — immediate for peer servers, inline `Confirm stop` / `Cancel` for the current server).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| High-frequency typing messages (`PathTyped`, `DictQueryChanged`) could flood the client ring buffer. | Capture only semantic transitions (actions, RPCs, connection/auth changes, mutations, failures) and skip per-keystroke typing messages. |
| Broadcast of `diagnostic_recorded` could recurse infinitely if `App.publish` records every event. | Skip recording whenever event name is `diagnostic_recorded` or command name is `list_diagnostics`. |
| Accidentally logging raw tokens or paths with sensitive query params. | Auth diagnostics accept closed enum tags only, never raw header/query values; property tests verify secret strings never appear. |
