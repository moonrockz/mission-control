# tooling/dry-assessment Specification

## Purpose

Help an engineer find reusable code and help a reviewer decide whether a change introduces avoidable duplication.

## Requirements

### Requirement: Change attribution
WHEN the factory compares a candidate with a base revision, the assessment SHALL distinguish new and expanded duplication from unchanged, moved or removed matches and identify the matching resources and affected uses.

#### Scenario: Existing debt
- **WHEN** a change adds a third implementation to a pair already present on the base
- **THEN** the finding identifies the third implementation as new and retains the pair as evidence

#### Scenario: Move without a new copy
- **WHEN** one implementation moves with no change to the number or extent of matches
- **THEN** the move contributes no new duplication penalty

#### Scenario: Only the candidate has complete references
- **WHEN** the base lookup fails and the candidate returns three calls
- **THEN** the assessment keeps the structural findings and reports the change in calls as unknown without a penalty for new calls

### Requirement: Evidence for reuse
WHEN the assessment reports a possible duplicate, the report SHALL separate confidence in the match from confidence in reuse and show the evidence, contrary facts and missing checks for each conclusion.

#### Scenario: Shared component
- **WHEN** changed code repeats a public UI component with compatible inputs, behavior, target and dependency direction
- **THEN** the finding links to that component, the repeated code and the evidence for using it

#### Scenario: Missing dependency evidence
- **WHEN** a helper matches but no evidence permits a dependency for the required targets
- **THEN** the report withholds a direct reuse recommendation

#### Scenario: Intentional parity
- **WHEN** a Scala implementation satisfies the same contract as a MoonBit port source with no permitted dependency
- **THEN** the report recognizes the parity evidence and does not require importing the MoonBit implementation

### Requirement: Reproducible change score
WHEN the assessment has the evidence required by the selected rubric, the factory SHALL report a score from 0 to 100, its versioned inputs, contributions, exclusions and coverage independently of the gate. IF required inputs are missing, THEN the factory SHALL mark the score incomplete and identify the gaps.

#### Scenario: One implementation on three targets
- **WHEN** the same source and symbol contribute to JVM, JavaScript and native builds
- **THEN** the assessment counts one implementation with three target observations and gives the same result in any provider order

#### Scenario: Unsupported language
- **WHEN** a required provider cannot examine a changed source file
- **THEN** the report identifies that file as unassessed and does not award full credit for the gap

### Requirement: Report-only trial
WHEN a user requests the DRY trial, the factory SHALL identify each finding, cite the affected uses and matching implementations, and suggest an action without blocking delivery.

#### Scenario: A new helper repeats an accessible implementation
- **WHEN** the candidate adds a matching helper with three callers
- **THEN** the report identifies the helper, the existing implementation and the three uses and the finding does not cause a failure

#### Scenario: Default checks
- **WHEN** a team runs default validation
- **THEN** the draft check does not run
