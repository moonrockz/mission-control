# Spec Delta

## ADDED Requirements

### Requirement: Default weights of the OpenSpec rules
The OpenSpec profile SHALL give the rule `openspec-requirement-no-shall` the default weight 12 and the rule `openspec-requirement-no-scenario` the default weight 8. The profile SHALL declare, as the scored parts of these two rules, the parts with the fact `type: Requirement` in each specification and in each spec delta. The profile SHALL give each other rule of the OpenSpec checks the default weight zero.

#### Scenario: Requirement without a scenario
- **WHEN** a spec of a live change has the requirement `Hide status` with no scenario
- **THEN** the finding of `openspec-requirement-no-scenario` has 8 points and is on the part of `Hide status`

#### Scenario: Requirement without faults
- **WHEN** a spec of a live change has the requirement `Show status` with `SHALL` and one scenario
- **THEN** the two rules select the part of `Show status` and the part has the score 100

#### Scenario: Requirement of a main specification
- **WHEN** the specification `openspec/specs/app/status/spec.md` has the requirement `Show status` with `SHALL` and one scenario
- **THEN** the two rules select the part of `Show status` and the part has the score 100

#### Scenario: Finding in a declared part
- **WHEN** `openspec-requirement-no-shall` reports the requirement `Hide status` on its heading line
- **THEN** the line is the line where the part of `Hide status` starts, and the finding is on that part

#### Scenario: Check without a weight
- **WHEN** `openspec-requirement-not-ears` reports a sentence
- **THEN** the finding has zero points

### Requirement: OpenSpec quality rules
The OpenSpec profile SHALL give a rule set `openspec-quality` that reports each OpenSpec document with fewer than three lines of text, each OpenSpec document without a paragraph of prose, each spec delta without a requirement, and each tasks document without a task. The profile SHALL keep the rule set out of the OpenSpec checks. The rule set SHALL NOT select a document of an archived change.

#### Scenario: Short document
- **WHEN** a document of a live change has fewer than three lines of text
- **THEN** `openspec-document-too-short` reports one finding on the document

#### Scenario: Document without a summary
- **WHEN** a document of a live change has headings and lists and no paragraph of prose
- **THEN** `openspec-document-no-summary` reports one finding on the document

#### Scenario: Spec delta without a requirement
- **WHEN** a spec delta of a live change has no requirement
- **THEN** `openspec-spec-no-requirements` reports one finding on the document

#### Scenario: Tasks document without a task
- **WHEN** the tasks document of a live change has no checklist item
- **THEN** `openspec-tasks-no-items` reports one finding on the document

#### Scenario: Archived change
- **WHEN** a change is archived
- **THEN** the rules of `openspec-quality` select none of its documents

#### Scenario: Validation without the rule set
- **WHEN** a caller validates an OpenSpec tree with the OpenSpec checks only
- **THEN** the report has no finding of a rule of `openspec-quality`

### Requirement: Weights of the OpenSpec quality rules
The OpenSpec profile SHALL give the rules `openspec-document-too-short`, `openspec-document-no-summary`, `openspec-spec-no-requirements` and `openspec-tasks-no-items` the default weights 15, 8, 25 and 20. The profile SHALL give `openspec-spec-no-requirements` the severity error and each other rule of `openspec-quality` the severity warning.

#### Scenario: Points of a short document
- **WHEN** `openspec-document-too-short` reports a finding and no layer changed its weight
- **THEN** the finding has 15 points and the severity warning

#### Scenario: Error finding of an empty spec delta
- **WHEN** `openspec-spec-no-requirements` reports a finding and no layer changed the rule
- **THEN** the finding has 25 points and the severity error
