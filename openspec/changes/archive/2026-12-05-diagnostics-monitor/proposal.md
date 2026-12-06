# Proposal

## Why

When users or developers inspect live workspace loading, RPC calls, authentication events, or UI actions in Mission Control, there is currently no in-app way to see what the application and server are doing in real time. Troubleshooting slow loads, refused RPCs, WebSocket reconnects, or workspace refresh events requires tailing `server.log` from a terminal. Users need an in-app **Diagnostics Monitor** that streams live server and client events, RPC timings, and UI actions safely without ever exposing secrets or tokens.

## What Changes

- **Shared App Contract (`pkgs/contracts/app`):**
  - Add typed diagnostics DTOs (`DiagnosticSource`, `DiagnosticSeverity`, `DiagnosticEntry`, `DiagnosticsSnapshot`) and Activity Monitor DTOs (`InstanceRuntimeState`, `RunningInstanceEntry`, `ConnectedClientEntry`, `ActivityMonitorSnapshot`, `StopInstanceRequest`, `StopInstanceResult`, `LaunchInstanceLinkRequest`, `LaunchInstanceLinkResult`).
  - Add server RPCs `list_diagnostics`, `list_activity`, `stop_instance`, `instance_launch_link` and push event `diagnostic_recorded : Event[DiagnosticEntry]`.
- **Pure Bounded Ring Buffer & Redaction Core (`pkgs/server/core`):**
  - Add an immutable bounded `DiagnosticLog` ring buffer (default capacity 200 entries) with monotonic sequence IDs and strict secret-redaction guarantees so access codes, server secrets, link tokens, and session view keys never enter diagnostic records.
- **Server Instrumentation & Activity Monitor (`pkgs/server`):**
  - Record structured diagnostic entries for RPC command invocations (name, duration in ms, ok/refused/error status), server push broadcasts (`projects_changed`, `workspaces_changed`, `project_shown`, `app_stopping`), and session/auth lifecycle events (`session_redeemed`, `session_rejected`, `code_issued`, `code_locked_out`, `link_issued`) while excluding `list_diagnostics`, `list_activity`, and `diagnostic_recorded` from self-recording to prevent feedback loops.
  - Register `list_diagnostics`, `list_activity`, `stop_instance`, and `instance_launch_link`, expose browser/desktop view counts in `/control/status`, and publish `diagnostic_recorded` to authenticated connected views.
- **Web UI Live Diagnostics Monitor & Activity Monitor (`apps/web`):**
  - Capture client-side UI actions, perspective/route transitions, dialog/inspector/palette interactions, RPC dispatches/results, and connection state transitions with real browser wall-clock timestamps (`Date.now()`) in a bounded pure client ring buffer merged non-destructively with live server entries.
  - Add a toggleable, vertically resizable (`160`–`720px` horizontal splitter with pointer drag, keyboard steps, and double-click reset) and maximizable **Diagnostics** drawer reachable from a status-bar quick trigger (showing live error count) and the Command Palette (`Open Diagnostics` / `Close Diagnostics`).
  - Provide two sub-tabs inside the drawer:
    - **Events**: source and severity filter chips (`All`, `RPC`, `Events`, `Actions`, `Auth`, `Errors`), text search, `Live` / `Paused` status with `+N new` queued counter, Pause/Resume, Refresh snapshot, and Clear client log.
    - **Activity**: discovers all running local Mission Control server instances (with version, view breakdown, clickable authenticated browser launch links with popup-blocker fallback, and graceful Stop with inline confirmation for the current server) plus live connected Desktop/Browser views on the current server.
  - Rebuild and commit `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`.

### Out of Scope

- Writing diagnostic streams to disk or adding an external OpenTelemetry/Prometheus exporter.
- Exposing unauthenticated diagnostic endpoints (all diagnostic data stays behind the authenticated session cookie + view key boundary).
- Refactoring `apps/web/` package layout (handled by `modularize-web-ui`).

## Capabilities

### New Capabilities

- `app/diagnostics`: Bounded, redacted server and client diagnostic event capture (`list_diagnostics`, `diagnostic_recorded`), resizable/maximizable in-app Diagnostics Monitor UI with realtime reactive updates, and an Activity Monitor tab (`list_activity`, `stop_instance`, `instance_launch_link`) for inspecting, launching browser clients for, and stopping local server instances.

### Modified Capabilities

- `contracts/commands`: Add `list_diagnostics`, `list_activity`, `stop_instance`, `instance_launch_link`, and `diagnostic_recorded` to the typed shared app commands and events.
- `app/command-palette`: Add `Open Diagnostics` / `Close Diagnostics` to the command palette.

## Tracking

Tracked by Beads feature **`moonbase-wry.3`** under epic **`moonbase-wry`** (*Live workspace UX, change navigation, and diagnostics monitor*).

## Impact

- **Published modules affected:**
  - `moonrockz/mission-control-contracts` (`pkgs/contracts/app`): new `diagnostics.mbt`, updated `commands.mbt`, JSON round-trip tests.
  - `moonrockz/mission-control-server` (`pkgs/server/core`, `pkgs/server`): new pure `core/diagnostics.mbt`, server instrumentation in `operations.mbt`/`site.mbt`, regenerated `pkgs/server/ui/bundle.mbt`.
  - `moonrockz/mission-control-web` (`apps/web`): client diagnostic ring buffer, Diagnostics drawer view, status-bar trigger, command palette action, and unit tests.
- **Unpublished test suites affected:**
  - `tests/launch-laws/`: QuickCheck property-based laws for bounded ring-buffer eviction, ordering, and secret redaction.
  - `tests/launch-browser/launch.spec.cjs`: end-to-end Playwright test verifying live RPC/action/event capture, filtering, pause/resume, and secret absence in the Diagnostics UI.
