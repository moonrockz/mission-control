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

### UI-1. Explicit live inspector state and focus restoration

Add pure fields to `Model` (rather than conflating selection with visibility):
- `live_inspector_open : Bool` (defaults to `false`)
- `live_inspector_trigger : String?` (DOM element ID of the triggering card/row so closing restores focus cleanly without guessing)
- Clicking any live change card/row in `Plan` or `Build` emits `LiveIntentOpened(item_id, trigger_id)` which sets `selected_live_intent = Some(item_id)`, `live_inspector_open = true`, and records `trigger_id` (even when `item_id` was already selected, so re-clicking after closing always re-opens the sheet).
- `CloseLiveInspector` (triggered by Close button or `Escape` in `shortcut_msg(DismissOverlay)`) sets `live_inspector_open = false` and emits `FocusElementId(trigger_id)` (falling back to `KeepFocus`).
- Changing perspective, switching project/workspace, opening Settings, or terminal connection transitions (`Restarted` / `Stopped`) always clear `live_inspector_open = false`.

### UI-2. Live Change & Gate Inspector sheet

Reuse the existing `.mc-float-sheet` right-hand drawer styling (including narrow-viewport anchoring below the project strip so it never covers the header) to render `live_change_inspector(model, intent, emit)` in `apps/web/chrome/shell.mbt`, triggered from `apps/web/plan/view.mbt` and `apps/web/build/view.mbt`:
- Header: live rollup grade badge (`A`–`F` + numeric score when `WireItemEvaluation` is loaded, or `Live` pill), workflow stage label, change title, monospace slug, and Close button (`aria-label="Close change inspector"`).
- Body:
  - Task progress summary (`completed/total tasks`) and origin path.
  - Reading Packet artifact list: each `WirePacketDocument` rendered as an interactive button (`on_click=emit(LivePacketOpened(item.id, idx))`) showing step number, role/title, and summary so users can jump straight to `proposal.md`, `design.md`, `spec.md`, or `tasks.md`.
  - Live Rego transition gate checks (`eval.gates`) with pass/fail status indicators and policy rule details, plus top scorecard findings if present.
- Footer: primary button `Open Reading & Review Packet →` (`on_click=emit(LivePacketOpened(item.id, 0))`).

### UI-3. Atomic cross-perspective navigation with history

`LivePacketOpened(item_id, doc_idx)` performs one atomic pure transition:
- Sets `selected_live_intent = Some(item_id)`, `live_review_target = ActiveChangePacket`, `selected_live_doc = doc_idx`, `live_inspector_open = false`, `review_change_picker_open = false`, `review_change_query = ""`, and `perspective = Review`.
- Pushes the new `NavTarget` onto `model.history` whenever the perspective changed so Back (`Alt+Left` or top-bar Back) returns cleanly to `Plan` or `Build`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Live inspector could stay open over a newly switched workspace whose intent no longer contains `selected_live_intent`. | `show`, `show_workspace`, `HashChanged`, and `apply_history` always reset `live_inspector_open = false`, and the view guards on `intent.items.find_first(i => i.id == id)`. |
| `Escape` key ordering could conflict with dialogs or the diagram lightbox overlay. | Keep existing `DismissOverlay` priority: modal dialogs > diagram lightbox > Settings > live inspector. |
