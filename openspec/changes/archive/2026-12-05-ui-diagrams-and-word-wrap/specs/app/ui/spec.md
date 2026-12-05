## ADDED Requirements

### Requirement: Persistent code word wrap
The UI SHALL give each code viewer and code editor a word-wrap control that defaults to unwrapped lines (`NoWrap`). WHEN the user toggles word wrap, the UI SHALL update every code viewer immediately and SHALL keep the choice in browser storage for the next page of the same browser. IF browser storage holds an unknown word-wrap value, THEN the UI SHALL fall back to `NoWrap`.

#### Scenario: Toggle word wrap and reload
- **WHEN** a user activates the word-wrap toggle on a code viewer and reloads the page
- **THEN** code viewers stay wrapped after the reload

#### Scenario: Unknown stored word-wrap value
- **WHEN** browser storage holds an unrecognized word-wrap string
- **THEN** the UI loads with word wrap turned off

### Requirement: Fenced diagram rendering
WHEN the UI renders Markdown in Structured or Preview mode, the UI SHALL render fenced `mermaid`, `plantuml`, and `bpmn` blocks as SVG images encoded in `data:image/svg+xml` URIs, with an expandable source viewer and Copy control. IF a fenced diagram fails to parse or render, THEN the UI SHALL show a diagnostic notice and the syntax-highlighted source block instead of an empty frame.

#### Scenario: Render Mermaid and PlantUML blocks
- **WHEN** a specification or design document contains fenced `mermaid` and `plantuml` blocks in Structured or Preview mode
- **THEN** the UI displays rendered SVG images for both blocks and hides raw source inside an expandable disclosure

#### Scenario: Fallback on invalid diagram source
- **WHEN** a document contains an invalid fenced `mermaid` block
- **THEN** the UI shows a render error banner together with the syntax-highlighted source code

#### Scenario: Source mode keeps raw Markdown
- **WHEN** a user switches a document with fenced diagrams to `Source` reading mode
- **THEN** the UI shows line-numbered raw Markdown without rendered diagram cards

### Requirement: Interactive diagram zoom, pan, and lightbox
The UI SHALL frame each rendered diagram card to fit its container by default (`Fit`), SHALL give per-diagram zoom controls (`-`, range slider, `+`, `Fit`, and `100%`) clamped between 10% and 300% per document, and SHALL support mouse drag-to-pan and keyboard spatial navigation when zoomed. WHEN the user opens a diagram lightbox overlay, the UI SHALL provide Fullscreen and New Tab controls, and SHALL close the overlay on Escape, route or settings navigation, or terminal connection loss.

#### Scenario: Step zoom from Fit and pan inside lightbox
- **WHEN** a user opens a diagram lightbox, zooms in past the container width, drags the canvas, and presses `Home`, `0`, and `Escape`
- **THEN** the canvas scrolls during drag, returns to origin on `Home`, resets to `Fit` on `0`, and closes on `Escape`

#### Scenario: Open diagram in a CSP-isolated new tab
- **WHEN** a user activates `Open diagram in new tab` on a rendered diagram
- **THEN** the browser opens a standalone `blob:` HTML document with `Content-Security-Policy: default-src 'none'; img-src data:; style-src 'unsafe-inline'` displaying the diagram as an `<img>` element

#### Scenario: Close lightbox on server restart
- **WHEN** a diagram lightbox is open and the server connection ends (`Restarted` or `Stopped`)
- **THEN** the UI clears the lightbox overlay so the disconnected status and reconnect controls stay reachable

### Requirement: Structured specification narrative sections
WHEN the UI displays an OpenSpec specification in Structured Review mode, the UI SHALL render `Purpose` and other narrative sections (including any embedded fenced diagrams) alongside the requirement cards rather than omitting prose outside `## Requirements`.

#### Scenario: Display Purpose section with embedded diagram
- **WHEN** a user opens a Main Specification that contains a `## Purpose` section with a fenced `mermaid` diagram in Structured mode
- **THEN** the UI renders the `Purpose` section card and its SVG diagram above the requirement cards
