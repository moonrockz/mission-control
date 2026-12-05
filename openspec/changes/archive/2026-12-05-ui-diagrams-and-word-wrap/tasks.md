# Tasks

## 1. Persistent code word wrap

- [x] 1.1 Add the `WordWrap` domain type, storage round-trip, shell `data-word-wrap` attribute, and code viewer/editor toolbar toggles in `apps/web/code_viewer.mbt`, `apps/web/model.mbt`, and `apps/web/view.mbt`, and verify with `apps/web/code_viewer_wbtest.mbt`.

## 2. Fenced diagram rendering, zoom, pan, and lightbox

- [x] 2.1 Add `DiagramFenceKind`, `ZoomPercent`, `DiagramZoom`, `DiagramOverlay`, `DiagramPanAction`, `render_fenced_diagram`, `diversify_diagram_node_colors`, `parse_svg_dimensions`, `svg_data_uri`, and `standalone_diagram_tab_html` in `apps/web/diagram_view.mbt`, wire Structured/Preview Markdown rendering and OpenSpec `Purpose` sections in `apps/web/markdown_view.mbt` and `apps/web/view_intent.mbt`, and verify with `apps/web/markdown_view_wbtest.mbt`.
- [x] 2.2 Rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle` and verify word-wrap persistence, diagram rendering, zoom/pan/lightbox/new-tab, and Purpose section rendering across Chromium, WebKit, and Firefox in `tests/launch-browser/launch.spec.cjs` (`mise run test:browser`).

## Workflow follow-up

- Sync the `app/ui` delta spec into `openspec/specs/app/ui/spec.md` and archive this change.
