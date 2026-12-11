# Spec Delta

## ADDED Requirements

### Requirement: Neutral name of a requirements specification
WHEN the UI shows the kind of a document that has the role of a requirements specification, the UI SHALL show `Requirements specification` and the baseline of the document as `Proposed` or `Current`. The UI SHALL NOT show `Spec Delta`, `Spec delta` or `Main Spec` as the kind of a document in Plan, Build, Review or the mockup data.

#### Scenario: Role of a proposed specification in Review
- **WHEN** a user opens the requirements specification `openspec/changes/add-thing/specs/app/gates/spec.md` of a live change in Review
- **THEN** the details of the document show the role `Requirements specification` and the baseline `Proposed`

#### Scenario: Proposed specification without a requirement
- **WHEN** the reading packet of a live change has a requirements specification with the baseline `Proposed` and no requirement
- **THEN** the row of the document in Review shows `Requirements specification`, and it does not show `Spec delta`

#### Scenario: Current specification in Plan
- **WHEN** the workspace has the requirements specification `openspec/specs/app/gates/spec.md` with the baseline `Current`, and a user opens it from the Plan perspective
- **THEN** the UI shows the role `Requirements specification` and the baseline `Current`, and it does not show `Main Spec`

#### Scenario: Mockup data
- **WHEN** a user opens Review with the mockup data
- **THEN** the reading packet names the kind of each of its EARS documents `Requirements specification`, and no row shows `Spec Delta`

### Requirement: Baseline word in the label of a collection
WHEN the UI shows a label for the requirements specifications that have the baseline `current`, the UI SHALL use the word `current` for the baseline, such as `Current specifications`. The UI SHALL NOT use the word `main` for the baseline in a label of Plan, Build or Review.

#### Scenario: Specifications view of Plan
- **WHEN** the workspace has 9 requirements specifications with the baseline `current`, and a user opens the `Specifications` view of Plan
- **THEN** the title of the list is `Current specifications (9)`

#### Scenario: Summary of the Plan board
- **WHEN** the workspace has 9 requirements specifications with the baseline `current`, and a user opens the board of Plan
- **THEN** the summary shows `9 current specification(s)`

#### Scenario: Landing page of Review
- **WHEN** the workspace has 2 requirements specifications with the baseline `current`, and a user opens the landing page of Review
- **THEN** the title of their section is `Current specifications (2)`

#### Scenario: Link from Build
- **WHEN** a user opens Build for a live workspace that has requirements specifications with the baseline `current`
- **THEN** the link to Review has the text `Browse current specifications in Review`

## MODIFIED Requirements

### Requirement: Structured EARS specification reader
WHERE a user views a requirements specification in `Review` Structured mode, the UI SHALL display, from the facts of the resource view of the document, numbered requirement cards (`R1`…`Rn`), EARS pattern badges, highlighted clauses and modals, aligned `WHEN`/`THEN` scenario grids, and a Reading Companion EARS pattern breakdown.

#### Scenario: Render EARS requirements and scenarios in Review
- **WHEN** a user opens a requirements specification in `Review` Structured mode
- **THEN** the main pane displays numbered EARS-highlighted requirement cards and aligned scenario grids alongside the Reading Companion pattern breakdown

#### Scenario: Pattern badge from a fact
- **WHEN** the resource view of a requirements specification has the fact `ears-pattern: event-driven` about the requirement `Score floor`
- **THEN** the card of `Score floor` has the badge `Event-driven`, and the UI did not parse the text of the requirement
