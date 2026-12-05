# Tasks

## 1. Shared diagnostics wire contract (`moonbase-wry.3`, `DIAG-1`)

- [x] 1.1 Add `DiagnosticSource`, `DiagnosticSeverity`, `DiagnosticEntry`, and `DiagnosticsSnapshot` in `pkgs/contracts/app/diagnostics.mbt` and register `list_diagnostics` and `diagnostic_recorded` in `pkgs/contracts/app/commands.mbt`, and verify JSON round-trip and invalid-payload rejection tests across all four targets (`moon test pkgs/contracts`).

## 2. Pure server diagnostic ring buffer and QuickCheck laws (`moonbase-wry.3`, `DIAG-2`)

- [x] 2.1 Implement pure immutable `DiagnosticLog` (bounded capacity, monotonic IDs, summary truncation, closed auth event tags) in `pkgs/server/core/diagnostics.mbt`, and verify ring-buffer eviction, ordering, immutability, and redaction invariants with unit tests and QuickCheck laws in `tests/launch-laws/diagnostics_wbtest.mbt`.

## 3. Server RPC instrumentation and live broadcast (`moonbase-wry.3`, `DIAG-1`)

- [x] 3.1 Instrument `App::call`, `App.publish`, and `Site` auth/session handlers in `pkgs/server/operations.mbt` and `pkgs/server/site.mbt` (excluding `list_diagnostics` and `diagnostic_recorded` from self-recording), register `list_diagnostics`, and verify snapshot retrieval, live push events, loop prevention, and 403 auth guard in `pkgs/server` tests.

## 4. Web UI Diagnostics Monitor drawer and E2E verification (`moonbase-wry.3`, `DIAG-3`, `DIAG-4`)

- [x] 4.1 Add the pure bounded client diagnostic buffer, `list_diagnostics`/`diagnostic_recorded` subscription, status-bar `Diagnostics` trigger, Command Palette toggle, and filterable/searchable/pausable Diagnostics Monitor drawer in `apps/web`, rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, and verify with web unit tests.
- [x] 4.2 Add a Playwright browser scenario in `tests/launch-browser/launch.spec.cjs` opening the Diagnostics Monitor from the status bar, observing live client actions and server RPCs, filtering errors, pausing/resuming, and confirming no access code/view key appears in diagnostic text; verify with `mise run check` and `mise run test:browser`.

## Workflow follow-up

- Run `code-review` against `CODING_STANDARDS.md` and `AGENTS.md`, open PR, sync and archive `diagnostics-monitor`, and close `moonbase-wry.3`.
