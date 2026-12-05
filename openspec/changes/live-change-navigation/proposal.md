# Proposal

## Why

In live workspaces, clicking a change card on the `Plan` board, a stage chip in `State Machine` or `BPMN 2.0`, or a pipeline row in `Build` currently only updates `selected_live_intent` without opening an inspector or navigating to `Review`. As a result, clicking a change gives almost no visible response (and does nothing at all if that change was already selected), leaving users unable to inspect live scorecards/Rego gates or jump directly into a change's reading packet from `Plan` or `Build`.

## What Changes

- Add an on-demand **Live Change & Gate Inspector** right-hand sheet (`.mc-float-sheet`) for live `Plan` (Board, State Machine, BPMN 2.0) and `Build` perspectives:
  - Opens whenever the user clicks a live change card, pipeline row, or populated workflow diagram stage chip.
  - Displays live metadata (title, slug, workflow stage, task progress), live DocumentScorer grade/score and Rego transition gate checks (`WireItemEvaluation`), clickable reading-packet artifact rows, and a primary `Open Reading & Review Packet →` button.
  - Dismisses cleanly on `Escape`, Close button click, or perspective/workspace/connection transitions, restoring focus to the triggering card or row.
- Add atomic **open-in-Review** navigation (`LivePacketOpened(item_id, doc_idx)`):
  - Clicking `Open Reading & Review Packet →` or any artifact row inside the Live Change Inspector selects that active change (`live_review_target = ActiveChangePacket`), focuses the chosen document index, switches to `Review`, closes the inspector, and pushes an entry onto Back/Forward `NavHistory` so Back returns to `Plan` or `Build`.
- Ensure clicking a Main Specification card in `Plan` continues to open `MainSpecifications` at that spec index and pushes navigation history cleanly.
- Rebuild and commit `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`.

### Out of Scope

- Mutating OpenSpec files, writing review approvals to disk, or executing workflow stage transitions from the live inspector.
- Refactoring `apps/web/` package boundaries (handled by `modularize-web-ui`).

## Capabilities

### New Capabilities

<!-- Extends app/workspace-shell with live change inspection and cross-perspective navigation. -->

### Modified Capabilities

- `app/workspace-shell`: Add requirements for opening and dismissing the Live Change & Gate Inspector on live change selection in `Plan` and `Build`, and jumping directly from a live change or its artifacts into `Review` with Back/Forward history support.

## Tracking

Tracked by Beads feature **`moonbase-wry.2`** under epic **`moonbase-wry`** (*Live workspace UX, change navigation, and diagnostics monitor*).

## Impact

- **Published modules affected:**
  - `moonrockz/mission-control-web` (`apps/web`): `live_inspector_open` state, `LivePacketOpened` message and history recording, live `.mc-float-sheet` inspector view, Escape shortcut wiring, and unit tests.
  - `moonrockz/mission-control-server` (`pkgs/server/ui/bundle.mbt`): regenerated UI bundle.
- **Unpublished test suites affected:**
  - `tests/launch-browser/launch.spec.cjs`: end-to-end Playwright verification of clicking live change cards/rows across `Plan` and `Build`, inspecting Rego gates, jumping to `Review` on a specific artifact, and navigating Back.
