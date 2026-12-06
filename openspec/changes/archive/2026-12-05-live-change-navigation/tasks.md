# Tasks

## 1. Live inspector state, messages, and Escape/history wiring (`moonbase-wry.2`, `UI-1`, `UI-3`)

- [x] 1.1 Add `LiveInspector { LiveInspectorClosed; LiveInspectorOpen(item_id~ : String, trigger~ : FocusTarget) }`, `InspectorDock { Floating; Pinned }`, `LiveIntentOpened(String, String)`, `CloseLiveInspector`, and `LivePacketOpened(String, Int32)` to the web UI model and shortcut handler (clearing on workspace/settings/disconnect transitions, preserving pinned inspector across `Plan` ↔ `Build`, and recording `NavHistory` on `LivePacketOpened`), and verify open, re-open, pin, Escape dismissal, focus restoration, and Review jump transitions with unit tests.

## 2. Live Change & Gate Inspector, Plan Specifications views, and EARS Review reader (`moonbase-wry.2`, `UI-2`, `UI-3`)

- [x] 2.1 Render `live_change_inspector` inside live `Plan` (Board, State Machine, BPMN 2.0) and `Build` perspectives with live scorecards, Rego gate checks, pin-to-secondary-sidebar docking (`InspectorDock`), role-colored clickable packet artifact rows, and `Open Reading & Review Packet →`, wire live cards/rows/stage chips to `LiveIntentOpened`, and verify unit tests pass.
- [x] 2.2 Add dedicated `Plan → Specifications` view (`Cards`, `Grid`, and `1/2/3`-column `Panels`) with domain/metric SVG glyphs, structured `@ears` specification sheet + Reading Packet selector upgrade with hover popovers in `Review`, and reconnect load recovery with staged loading progress indicators; rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle` and verify unit tests pass.

## 3. End-to-end browser verification (`moonbase-wry.2`)

- [x] 3.1 Add a Playwright browser test in `tests/launch-browser/launch.spec.cjs` verifying that clicking a live change card in `Plan` and a row in `Build` opens the live Change & Gate Inspector, clicking a specific artifact opens `Review` at that document, Back returns to `Plan`/`Build`, and `Escape` dismisses the inspector and restores focus; verify with `mise run check` and `mise run test:browser`.

## Workflow follow-up

- Run `code-review` against `CODING_STANDARDS.md` and `AGENTS.md`, open PR, sync and archive `live-change-navigation`, and close `moonbase-wry.2`.
