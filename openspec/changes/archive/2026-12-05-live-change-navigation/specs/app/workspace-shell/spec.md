## ADDED Requirements

### Requirement: Live change inspector in Plan and Build
WHEN a user selects a live change card on the `Plan` board, a populated stage chip in `Plan` diagram views, or a live pipeline row in `Build`, the UI SHALL open a live Change & Gate Inspector sheet displaying stage, task progress, scorecard grade, Rego gate checks, and packet artifacts. WHEN the user activates Close or presses `Escape`, the UI SHALL dismiss the inspector and SHALL return focus to the triggering control.

#### Scenario: Click a live change card in Plan opens the inspector
- **WHEN** a live workspace has active OpenSpec changes and a user clicks a change card on the `Plan` board
- **THEN** the live Change & Gate Inspector sheet opens showing that change's title, live Rego gate checks, and packet artifacts

#### Scenario: Click a live pipeline row in Build opens the inspector
- **WHEN** a user switches to `Build` and clicks a live change pipeline row
- **THEN** the live Change & Gate Inspector sheet opens for that change and closes cleanly on `Escape`

#### Scenario: Re-selecting the already focused change re-opens a closed inspector
- **WHEN** a user closes the live Change & Gate Inspector and clicks the same change card again
- **THEN** the live Change & Gate Inspector opens again instead of ignoring the click

### Requirement: Pin live change inspector to secondary sidebar
The live Change & Gate Inspector SHALL provide a Pin toggle that docks the inspector inline as a secondary sidebar pane. WHILE the inspector is pinned, the UI SHALL keep the inspector open across `Plan` and `Build` perspective switches.

#### Scenario: Pin inspector to secondary sidebar across Plan and Build
- **WHEN** a user opens the live Change & Gate Inspector, activates the Pin button, and switches between `Plan` and `Build`
- **THEN** the inspector remains docked inline beside the perspective content instead of closing on the perspective switch

### Requirement: Jump from live change inspector to Review packet
WHEN a user activates `Open Reading & Review Packet →` or selects a specific artifact inside the live Change & Gate Inspector, the UI SHALL close the inspector, SHALL record the navigation step in history, SHALL switch to the `Review` perspective, and SHALL display that active change's packet at the chosen document.

#### Scenario: Open a specific artifact directly in Review
- **WHEN** a user clicks a change card in `Plan` and selects `design.md` inside the live Change & Gate Inspector
- **THEN** the UI closes the inspector, switches to `Review` focused on that change's `design.md`, and enables Back navigation to return to `Plan`

#### Scenario: Open the reading packet from Build
- **WHEN** a user clicks a change row in `Build` and activates `Open Reading & Review Packet →`
- **THEN** the UI switches to `Review` displaying that change's first packet document even if Main Specifications were previously open

### Requirement: Dedicated Plan Specifications catalog view
The UI SHALL provide a dedicated `Specifications` sub-view in `Plan` with live filtering, semantic domain and metric SVG glyphs, and three layouts (`Cards`, `Grid`, and `Panels` with `1`, `2`, or `3` columns). WHEN a user selects any specification in `Plan`, the UI SHALL open it in `Review` and SHALL push navigation history.

#### Scenario: Switch Specifications layouts and panel columns
- **WHEN** a user opens `Plan` → `Specifications` and switches between `Cards`, `Grid`, and `Panels` with `1`, `2`, or `3` columns
- **THEN** the specifications catalog updates to the selected layout with domain glyphs and remembers the last chosen panel column count

### Requirement: Structured EARS specification reader
WHERE a user views a specification or spec-delta document in `Review` Structured mode, the UI SHALL parse requirements with the EARS grammar and SHALL display numbered requirement cards (`R1`…`Rn`), EARS pattern badges, highlighted clauses and modals, aligned `WHEN`/`THEN` scenario grids, and a Reading Companion EARS pattern breakdown.

#### Scenario: Render EARS requirements and scenarios in Review
- **WHEN** a user opens a specification in `Review` Structured mode
- **THEN** the main pane displays numbered EARS-highlighted requirement cards and aligned scenario grids alongside the Reading Companion pattern breakdown

### Requirement: Reading Packet selector hover popover
WHEN a user hovers over or focuses a Reading Packet document or Main Specification entry in the Review sidebar, the UI SHALL display a floating viewport-positioned detail popover summarizing its role, path, summary, progress, or requirement titles without clipping.

#### Scenario: Hover a Reading Packet item shows detail popover
- **WHEN** a user hovers over a document in the Review Reading Packet selector
- **THEN** a floating detail popover appears beside the selector summarizing that document without clipping inside the scroll container

### Requirement: Reconnect workspace load recovery and staged progress
WHEN a WebSocket connection drops while workspace telemetry loads are in flight and subsequently reconnects, the UI SHALL clear interrupted loading states and SHALL resume fetching workspace sources, OpenSpec intent, dictionary, and SDLC evaluations while presenting staged loading progress indicators.

#### Scenario: Resume interrupted workspace loads after reconnect
- **WHEN** a workspace load is interrupted by a reconnect transition and the connection returns to `Connected`
- **THEN** the UI re-issues the interrupted workspace RPCs and transitions cleanly to ready state without remaining stuck on `Loading`
