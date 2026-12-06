# Design

## Context

See [proposal.md](proposal.md) for motivation. Live workspaces render real OpenSpec items (`WorkspaceIntent`) and Rego/DocumentScorer evaluations (`WorkspaceSdlc`) in `Plan` and `Build`, while the right-hand `.mc-float-sheet` gate inspector (`gate_inspector`) was only wired to the legacy `MockupWorkspace` state (`ItemSelected` / `CloseInspector`). Live change cards and rows emit `LiveIntentSelected(item.id)`, which updates `selected_live_intent` in `Model` without opening any sheet or changing perspective.

## Goals / Non-Goals

**Goals:**
- Give every live change card (`Plan` Board), stage chip (`State Machine` / `BPMN 2.0`), and pipeline row (`Build`) an immediate, deterministic visual response: opening the live Change & Gate Inspector sheet.
- Make jumping from any live change or packet artifact into `Review` one click away, with full Back/Forward history support and proper focus restoration on Escape/Close.
- Keep `Model` transitions pure and compatible with the modularized `apps/web/` package layout from `modularize-web-ui`.

**Non-Goals:**
- Mutating OpenSpec change files or performing stage transitions from the inspector.
- Replacing the Review sidebar's multi-change picker or Main Specifications toggle.

## Decisions

The interaction flow below connects [UI-1](#ui-1-explicit-live-inspector-state-and-focus-restoration), [UI-2](#ui-2-live-change-and-gate-inspector-sheet), and [UI-3](#ui-3-atomic-cross-perspective-navigation-with-history).

### Live Change Selection & Navigation Flow

```mermaid
sequenceDiagram
  participant User
  participant View as Plan / Build View
  participant Model as Pure Model
  participant Review as Review Perspective

  User->>View: Click live change card or row
  View->>Model: LiveIntentOpened(item_id, trigger_id)
  Model-->>View: selected_live_intent = Some(id), live_inspector_open = true
  View-->>User: Show live Change & Gate Inspector (.mc-float-sheet)
  User->>View: Click artifact (or "Open Reading & Review Packet ->")
  View->>Model: LivePacketOpened(item_id, doc_idx)
  Model-->>Review: live_review_target = ActiveChangePacket, perspective = Review, push NavHistory
  Review-->>User: Render change packet at doc_idx (Back returns to Plan/Build)
```

### UI-1. Explicit live inspector typestate, pinning, and focus restoration

Model inspector visibility and docking as pure discriminated unions on `Model`:
- `LiveInspector { LiveInspectorClosed; LiveInspectorOpen(item_id~ : String, trigger~ : FocusTarget) }` (eliminating invalid `(false, Some(id))` pairs).
- `InspectorDock { Floating; Pinned }` toggled via `InspectorDockToggled` (`#mc-inspector-pin`). When `Pinned`, the inspector renders inline beside the main perspective stage (`.mc-perspective-stage.inspector-pinned`) and remains open across `Plan` ↔ `Build` perspective switches.
- Clicking any live change card/row in `Plan` or `Build` emits `LiveIntentOpened(item_id, trigger_id)` which sets `selected_live_intent = Some(item_id)` and opens the inspector (even when `item_id` was already selected, so re-clicking after closing always re-opens the sheet).
- `CloseLiveInspector` (triggered by Close button or `Escape` in `shortcut_msg(DismissOverlay)`) closes the inspector and emits `Focus(LiveItemTrigger(trigger_id))` (falling back to `KeepFocus`).
- Switching project/workspace, opening Settings, or terminal connection transitions (`Restarted` / `Stopped`) always close the live inspector.

### UI-2. Live Change & Gate Inspector sheet

Reuse the existing `.mc-float-sheet` right-hand drawer styling (extended with `.mc-float-sheet.pinned` when docked) to render `live_change_inspector(model, intent, emit)` in `apps/web/chrome/shell.mbt`, triggered from `apps/web/plan/view.mbt` and `apps/web/build/view.mbt`:
- Header: live rollup grade badge (`A`–`F` + numeric score when `WireItemEvaluation` is loaded, or `Live` pill), workflow stage label, change title, monospace slug, Pin toggle button (`#mc-inspector-pin`), and Close button (`aria-label="Close change inspector"`).
- Body:
  - Task progress summary (`completed/total tasks`) and origin path.
  - Reading Packet artifact list: each `WirePacketDocument` rendered as an interactive role-colored button (`on_click=emit(LivePacketOpened(item.id, idx))`) showing step number, role/title, and summary so users can jump straight to `proposal.md`, `design.md`, `spec.md`, or `tasks.md`.
  - Live Rego transition gate checks (`eval.gates`) with pass/fail status indicators and policy rule details, plus top scorecard findings if present.
- Footer: primary button `Open Reading & Review Packet →` (`on_click=emit(LivePacketOpened(item.id, 0))`).

### UI-3. Atomic cross-perspective navigation, Specifications catalog, EARS reader, and reconnect recovery

- `LivePacketOpened(item_id, doc_idx)` performs one atomic pure transition: sets `selected_live_intent = Some(item_id)`, `live_review_target = ActiveChangePacket`, `selected_live_doc = doc_idx`, closes the inspector, clears picker state, switches to `Review`, and pushes `NavTarget` onto `model.history`.
- **Dedicated `Plan → Specifications` view (`PlanView::Specs`):** separates committed main specifications from the `Plan` board, adding `plan_specs_query`, `SpecsPanelColumns { OneCol; TwoCols; ThreeCols }`, and `SpecsLayout { SmallCards; DataGrid; CardPanels(SpecsPanelColumns) }` in `apps/web/state/shell_types.mbt`, rendered with semantic domain and metric SVG glyphs from the closed `@assets.Icon` catalog (`apps/web/assets/icons.mbt`) in `apps/web/plan/view.mbt`.
- **Structured Specification Sheet (`apps/web/review/ears_view.mbt`):** parses requirement prose with `moonrockz/ears` (`@ears.parse_block(text, dialects=[@ears.openspec_dialect()])`) plus lossless lexical fallback to render numbered `R1`…`Rn` cards, EARS pattern pills, highlighted clauses/modals, aligned `WHEN`/`THEN` scenario grids, and a Reading Companion EARS Patterns breakdown.
- **Reading Packet Selector & Hover Popover:** enhances `apps/web/review/live.mbt` with role-colored step indicators, category/task chips, inline progress bars, and `SidebarHoverTarget` (`HoveredPacketDoc(Int32)`, `HoveredMainSpec(Int32)`) measured in `apps/web/browser/dom.mbt` and rendered in `apps/web/chrome/workspace_lifecycle.mbt`.
- **Reconnect Recovery & Staged Loading:** `Model::clear_in_flight_loads()` resets stuck `Loading` flags on disconnect so `ConnectionChanged(Connected)` re-triggers `ensure_active_sources()`, paired with `@rui.spinner` and determinate 4-stage `@rui.progress` loading cards (`apps/web/ui/components.mbt`).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Live inspector could stay open over a newly switched workspace whose intent no longer contains `selected_live_intent`. | `show`, `show_workspace`, `HashChanged`, and `apply_history` always reset `live_inspector_open = false`, and the view guards on `intent.items.find_first(i => i.id == id)`. |
| `Escape` key ordering could conflict with dialogs or the diagram lightbox overlay. | Keep existing `DismissOverlay` priority: modal dialogs > diagram lightbox > Settings > live inspector. |
