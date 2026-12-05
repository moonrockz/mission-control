# Tasks

## 1. Live inspector state, messages, and Escape/history wiring (`moonbase-wry.2`, `UI-1`, `UI-3`)

- [ ] 1.1 Add `live_inspector_open : Bool`, `live_inspector_trigger : String?`, `LiveIntentOpened(String, String)`, `CloseLiveInspector`, and `LivePacketOpened(String, Int32)` to the web UI model and shortcut handler (clearing on perspective/workspace/settings/disconnect transitions and recording `NavHistory` on `LivePacketOpened`), and verify open, re-open, Escape dismissal, focus restoration, and Review jump transitions with unit tests.

## 2. Live Change & Gate Inspector view across Plan and Build (`moonbase-wry.2`, `UI-2`)

- [ ] 2.1 Render `live_change_inspector` inside live `Plan` (Board, State Machine, BPMN 2.0) and `Build` perspectives with live scorecards, Rego gate checks, clickable packet artifact rows, and `Open Reading & Review Packet →`, wire live cards/rows/stage chips to `LiveIntentOpened`, rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, and verify unit tests pass.

## 3. End-to-end browser verification (`moonbase-wry.2`)

- [ ] 3.1 Add a Playwright browser test in `tests/launch-browser/launch.spec.cjs` verifying that clicking a live change card in `Plan` and a row in `Build` opens the live Change & Gate Inspector, clicking a specific artifact opens `Review` at that document, Back returns to `Plan`/`Build`, and `Escape` dismisses the inspector and restores focus; verify with `mise run check` and `mise run test:browser`.

## Workflow follow-up

- Run `code-review` against `CODING_STANDARDS.md` and `AGENTS.md`, open PR, sync and archive `live-change-navigation`, and close `moonbase-wry.2`.
