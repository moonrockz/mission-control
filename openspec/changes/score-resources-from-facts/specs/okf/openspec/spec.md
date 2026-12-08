# Spec Delta

## ADDED Requirements

### Requirement: Default weights of the OpenSpec rules
The OpenSpec profile SHALL give the rule `openspec-requirement-no-shall` the default weight 12, the rule `openspec-requirement-no-scenario` the default weight 8, and each other rule of the OpenSpec checks the default weight zero. The two checks SHALL read the requirements from the projection of the resource view. The profile SHALL declare, as their scored parts, the parts of the requirements that the checks read: of a specification, and of the `ADDED` and `MODIFIED` sections of a spec delta.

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

#### Scenario: Removed requirement is not a scored part
- **WHEN** a spec delta has the requirement `Hide status` with `SHALL` and no scenario in its section `ADDED Requirements` and the requirement `Old status` in its section `REMOVED Requirements`, and only the two requirement rules are scoring rules
- **THEN** the spec delta has one scored part, the part of `Hide status` with the score 92, and the spec delta has the score 92

#### Scenario: Section that a pack names a requirement
- **WHEN** a classifier rule of a pack that the configuration names gives the fact `type: Requirement` to the section `Notes` of a spec delta
- **THEN** the section `Notes` is not a scored part of the two rules, because the two checks do not read it

#### Scenario: Requirement heading inside a list item
- **WHEN** a specification has the heading `### Requirement: Example` inside a list item, and no scenario for it
- **THEN** neither rule reports `Example`, and the specification has no scored part for it

#### Scenario: Check without a weight
- **WHEN** `openspec-requirement-not-ears` reports a sentence
- **THEN** the finding has zero points

### Requirement: OpenSpec quality rules
The OpenSpec profile SHALL give a rule set `openspec-quality` that reports each OpenSpec document with fewer than three lines of text, each OpenSpec document without a paragraph of prose, each spec delta that has no requirement, no rename and no incomplete rename, and each tasks document without a task. The profile SHALL keep the rule set out of the OpenSpec checks. The rule set SHALL NOT select a document of an archived change.

#### Scenario: Short document
- **WHEN** a document of a live change has fewer than three lines of text
- **THEN** `openspec-document-too-short` reports one finding on the document

#### Scenario: Document without a summary
- **WHEN** a document of a live change has headings and lists and no paragraph of prose
- **THEN** `openspec-document-no-summary` reports one finding on the document

#### Scenario: Spec delta without a requirement
- **WHEN** a spec delta of a live change has only the heading `## ADDED Requirements`
- **THEN** `openspec-spec-no-requirements` reports one finding on the document

#### Scenario: Spec delta with only a rename
- **WHEN** a spec delta of a live change has only a section `RENAMED Requirements` with one complete pair of a `FROM:` line and a `TO:` line
- **THEN** `openspec-spec-no-requirements` reports no finding on the document

#### Scenario: Spec delta with only an incomplete rename
- **WHEN** a spec delta of a live change has only a section `RENAMED Requirements` with a `FROM:` line and no `TO:` line
- **THEN** `openspec-spec-no-requirements` reports no finding on the document, and the OpenSpec check `openspec-rename-incomplete` reports the rename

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
