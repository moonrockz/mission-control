## ADDED Requirements

### Requirement: Session provenance display
WHILE viewing a session transcript or session list, the UI SHALL render compact latest-committed-provenance metadata (the recorded model label when present and the context-preparation badge for `FreshContext`, `InheritedContext`, or `UnknownContext`) using existing semantic theme tokens with at least 4.5:1 text contrast across normal, hover, and selected states in all 8 themes and appearances, without exposing private reasoning text or raw proof references in visible badges.

#### Scenario: List and transcript stay synchronized across model changes
- **WHEN** client A lists a session with model A and receives live events or equal-watermark detail reads after a follow-up turn commits provenance with model B
- **THEN** both the session list card (and its search matching) and the transcript header show model B and the latest context-preparation badge without reordering unrelated activity or letting older snapshots overwrite newer metadata
- **AND** sessions without `provenance` render cleanly without empty placeholders

#### Scenario: Form assist labels and contrast across all themes
- **WHEN** two `assist-form` sessions with distinct `target_label` values and committed provenance render in `Moonrockz`, `Minimal`, `Warm Editorial`, and `Cobalt` across `Light` and `Dark` appearances
- **THEN** each session card shows its `target_label`, `Assist form` action, model label when present, and context-preparation badge
- **AND** badge text maintains at least 4.5:1 contrast against normal, hover, and selected surfaces
