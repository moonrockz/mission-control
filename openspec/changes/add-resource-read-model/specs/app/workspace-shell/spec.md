# Spec Delta

## MODIFIED Requirements

### Requirement: Structured EARS specification reader
WHERE a user views a specification or spec-delta document in `Review` Structured mode, the UI SHALL display, from the facts of the resource view of the document, numbered requirement cards (`R1`…`Rn`), EARS pattern badges, highlighted clauses and modals, aligned `WHEN`/`THEN` scenario grids, and a Reading Companion EARS pattern breakdown.

#### Scenario: Render EARS requirements and scenarios in Review
- **WHEN** a user opens a specification in `Review` Structured mode
- **THEN** the main pane displays numbered EARS-highlighted requirement cards and aligned scenario grids alongside the Reading Companion pattern breakdown

#### Scenario: Pattern badge from a fact
- **WHEN** the resource view of a specification has the fact `ears-pattern: event-driven` about the requirement `Score floor`
- **THEN** the card of `Score floor` has the badge `Event-driven`, and the UI did not parse the text of the requirement
