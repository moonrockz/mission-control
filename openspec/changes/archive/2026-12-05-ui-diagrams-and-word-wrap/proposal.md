# Proposal

## Why

Mission Control renders OpenSpec designs, specifications, Markdown documents, and structured code across Review, Knowledge, and Workflow Studio. Previously, long lines in code viewers required horizontal scrolling without a wrap option, and fenced Mermaid, PlantUML, and BPMN diagrams appeared as raw source code rather than interactive visuals. Users need a persistent word-wrap toggle for code viewers and an interactive diagram viewer with Fit framing, zoom, pan, lightbox, fullscreen, and isolated new-tab support.

## What Changes

- Add a persistent word-wrap preference (`NoWrap` default, `Wrap` optional) stored in browser storage and toggled from every code viewer and editor toolbar.
- Render OpenSpec `Purpose` narrative sections alongside requirement cards in Structured Review mode, and render fenced `mermaid`, `plantuml`, and `bpmn` blocks as SVG images via `moonrockz/diagrams` in both Structured and Preview modes.
- Diversify generic flowchart, state, and swimlane node colors across the WCAG AA archify palette families without mutating `<text>` labels.
- Add per-diagram zoom controls (`Fit`, `100%`, `-`/`+` stepping from the measured Fit size, range slider clamped to `10%..300%`), a full-viewport lightbox overlay (auto-cleared on route/settings/disconnect transitions), Fullscreen toggle, CSP-isolated new-tab HTML viewer, mouse drag-to-pan, and keyboard spatial navigation (`Arrow`, `Shift+Arrow`, `PageUp/Down`, `Home/End`, `+`, `-`, `0`, `Esc`).
- Fall back cleanly to a diagnostic banner plus syntax-highlighted source viewer when a fenced diagram cannot be rendered.

### Out of Scope

- Editing Mermaid/PlantUML/BPMN diagrams visually via drag-and-drop canvas manipulation.
- Server-side SVG rasterization or image export (all diagram rendering runs client-side in `apps/web`).

## Capabilities

### New Capabilities

<!-- No new capability directories; this change extends app/ui. -->

### Modified Capabilities

- `app/ui`: Add requirements for persistent code word-wrap, fenced diagram rendering and fallback, interactive diagram zoom/pan/lightbox/fullscreen/new-tab controls, and OpenSpec Purpose section display in Review.

## Tracking

Implemented and merged in pull request #69 (`fix/live-workspace-views`).

## Impact

- Published modules affected:
  - `moonrockz/mission-control-web` (`apps/web`)
  - `moonrockz/mission-control-server` (`pkgs/server/ui/bundle.mbt` compiled web bundle)
- Test suites updated: `apps/web/code_viewer_wbtest.mbt`, `apps/web/markdown_view_wbtest.mbt`, `tests/launch-browser/launch.spec.cjs`.
