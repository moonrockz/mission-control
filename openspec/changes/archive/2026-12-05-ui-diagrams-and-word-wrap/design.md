# Design

## Context

See [proposal.md](proposal.md) for motivation. `apps/web` is a Rabbita (`js`-only) single-page application bundled into `pkgs/server/ui/bundle.mbt`. Its code viewer uses `moonbitlang/editor` + `bobzhang/codemirror-lang`, and its Markdown renderer parses headings, lists, code fences, and inline syntax purely in MoonBit.

## Goals / Non-Goals

**Goals:**
- Render fenced `mermaid`, `plantuml`, and `bpmn` diagrams purely in MoonBit (`moonrockz/diagrams`) without executing third-party diagram scripts or injecting raw `innerHTML`.
- Keep all zoom, pan-key mapping, word-wrap storage, and SVG post-processing logic pure, clamped, and unit-tested.
- Isolate standalone new-tab diagram views from Mission Control's origin with a strict Content-Security-Policy.

**Non-Goals:**
- Interactive drag-and-drop diagram authoring.
- Server-side diagram rendering.

## Decisions

The pipeline below illustrates how Markdown documents flow through [UI-1](#ui-1-pure-svg-rendering-via-data-uris-and-csp-isolated-new-tab), [UI-2](#ui-2-clamped-zoom-measured-fit-stepping-and-spatial-pan-mapping), and [UI-3](#ui-3-persisted-wordwrap-domain-type).

### Diagram Rendering Pipeline

```mermaid
flowchart LR
  MD[Markdown Fenced Block] --> Classify[DiagramFenceKind::of_fence]
  Classify --> Render[moonrockz/diagrams SVG]
  Render --> Diversify[diversify_diagram_node_colors]
  Diversify --> URI[svg_data_uri]
  URI --> Card[Inline Card & Lightbox img]
  URI --> Tab[CSP-Isolated New-Tab HTML Blob]
```

### UI-1. Pure SVG rendering via `data:` URIs and CSP-isolated new tab

- Every rendered SVG is percent-encoded into a `data:image/svg+xml;charset=utf-8,...` URI and displayed inside an `<img src="...">` element rather than injected with `innerHTML`. This eliminates inline SVG script execution and satisfies MoonBit's `--deny-warn` XSS checks.
- `diversify_diagram_node_colors` scans balanced `<g>`/`</g>` node groups (`flowchart-node`, `state-node`, `swimlane-node`) and rewrites only `fill="..."` and `stroke="..."` attributes across `diagrams-svg`'s WCAG AA archify families, leaving `<text>` labels untouched.
- Opening a diagram in a new tab creates a `text/html;charset=utf-8` Blob containing `<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">` and an `<img>` element, then revokes the object URL after 60 seconds.
- **Alternatives considered:** Opening a raw `image/svg+xml` Blob tab was rejected because a same-origin SVG document could execute scripts in Mission Control's origin.

### UI-2. Clamped zoom, measured-Fit stepping, and spatial pan mapping

- `ZoomPercent` is a smart-constructed value clamped to `10..=300`, wrapped by `DiagramZoom` (`Fit | Percent(ZoomPercent)`). Per-diagram zoom state is keyed with a document-scoped prefix (`sanitize_svg_id_prefix(doc.path)`) so zoom choices never bleed across documents.
- Stepping `+` or `-` out of `Fit` measures the rendered image width against its parsed SVG natural width (`parse_svg_dimensions`, supporting XML prologs and signed/comma-separated `viewBox`) so `+` always grows and `-` always shrinks the visible diagram.
- Keyboard pan and zoom mapping (`DiagramPanAction::of_key`) is pure and ignores `Ctrl`/`Meta`/`Alt` browser shortcuts.
- `DiagramOverlay` stores `(id, kind, source, zoom)` without cached SVG so switching Light/Dark/System appearance re-renders the open overlay live, and `Model::end`, route changes, and Settings clear `diagram_overlay`.

### UI-3. Persisted `WordWrap` domain type

- `WordWrap` (`NoWrap | Wrap`) parses `"on"`/`"off"` from `localStorage` with safe fallback to `NoWrap` and propagates via `data-word-wrap` on `.mc-shell-root` plus toolbar toggles across all code viewers and Workflow Studio editors.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Large diagrams rendered on every update could slow typing in unrelated dialogs. | Diagrams only render inside active Review/Knowledge document views, and `DiagramOverlay` renders only when open. |
| Browser popup blockers may block programmatic `window.open` on new-tab clicks. | Opening via a synchronous synthetic `<a target="_blank" rel="noopener noreferrer">` click inside the user gesture handler works reliably across Chromium, WebKit, and Firefox. |
