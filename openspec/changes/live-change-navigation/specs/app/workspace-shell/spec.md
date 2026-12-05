## ADDED Requirements

### Requirement: Live change inspector in Plan and Build
WHEN a user selects a live change card on the `Plan` board, a populated stage chip in `Plan` diagram views, or a live pipeline row in `Build`, the UI SHALL open a live Change & Gate Inspector sheet displaying that change's stage, task progress, live scorecard grade, Rego gate checks, and reading-packet artifacts. WHEN the user activates Close or presses `Escape`, the UI SHALL dismiss the inspector and SHALL return focus to the triggering control.

#### Scenario: Click a live change card in Plan opens the inspector
- **WHEN** a live workspace has active OpenSpec changes and a user clicks a change card on the `Plan` board
- **THEN** the live Change & Gate Inspector sheet opens showing that change's title, live Rego gate checks, and packet artifacts

#### Scenario: Click a live pipeline row in Build opens the inspector
- **WHEN** a user switches to `Build` and clicks a live change pipeline row
- **THEN** the live Change & Gate Inspector sheet opens for that change and closes cleanly on `Escape`

#### Scenario: Re-selecting the already focused change re-opens a closed inspector
- **WHEN** a user closes the live Change & Gate Inspector and clicks the same change card again
- **THEN** the live Change & Gate Inspector opens again instead of ignoring the click

### Requirement: Jump from live change inspector to Review packet
WHEN a user activates `Open Reading & Review Packet →` or selects a specific artifact inside the live Change & Gate Inspector, the UI SHALL close the inspector, SHALL record the navigation step in history, SHALL switch to the `Review` perspective, and SHALL display that active change's packet at the chosen document.

#### Scenario: Open a specific artifact directly in Review
- **WHEN** a user clicks a change card in `Plan` and selects `design.md` inside the live Change & Gate Inspector
- **THEN** the UI closes the inspector, switches to `Review` focused on that change's `design.md`, and enables Back navigation to return to `Plan`

#### Scenario: Open the reading packet from Build
- **WHEN** a user clicks a change row in `Build` and activates `Open Reading & Review Packet →`
- **THEN** the UI switches to `Review` displaying that change's first packet document even if Main Specifications were previously open
