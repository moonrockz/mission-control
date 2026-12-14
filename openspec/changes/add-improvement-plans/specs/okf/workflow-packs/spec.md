# Spec Delta

## MODIFIED Requirements

### Requirement: Built-in workflow packs
The library SHALL have the built-in workflow packs `openspec-sdlc-v1`, `regulated-bpmn-v1`, `lightweight-rfc-v1`, `lid-v1`, `product-lifecycle-v1` and `improvement-v1`. Each built-in pack SHALL parse as a definition, SHALL merge with no problem, and SHALL have tests that pass.

#### Scenario: Tests of each built-in pack
- **WHEN** a caller runs the tests of each built-in pack
- **THEN** each pack has at least one test, and no test reports a difference

### Requirement: Overarching product lifecycle workflow pack
The built-in pack `product-lifecycle-v1` SHALL define the six stages `intake`, `explore`, `refine`, `deliver`, `release`, and `improve` in that order, with one transition from each stage to the next stage. The transition from `refine` to `deliver` SHALL declare the exit gate `ready`, and the stage `deliver` SHALL reference built-in delivery sub-workflows. The stage `improve` SHALL declare `improvement-v1` as an optional sub-workflow.

#### Scenario: Product lifecycle stages and ready exit gate
- **WHEN** a caller merges `product-lifecycle-v1` with no other layer
- **THEN** the effective workflow has the six stages `intake`, `explore`, `refine`, `deliver`, `release`, and `improve`, the transition from `refine` to `deliver` has the gate `ready`, and the merge reports no problem

#### Scenario: Deliver stage nests built-in delivery workflows
- **WHEN** a caller inspects stage `deliver` and the normalized `children` table of `product-lifecycle-v1`
- **THEN** stage `deliver` references the built-in delivery presets in order and `children` holds each resolved built-in delivery workflow once

#### Scenario: Improve can start a plan
- **WHEN** a caller resolves the built-in lifecycle or the repository lifecycle
- **THEN** Improve accepts the improvement child and retains the release input and issue output

### Requirement: Supported events and actions
The library SHALL match the arguments of each event and action to its kind. The library SHALL support live run events, health and budget changes, pull request check changes, file changes and time, with actions `run_check`, `enlist_agent`, `create_action_item`, `open_issue` and `draft_improvement`.

#### Scenario: Budget review
- **WHEN** a rule selects entry into Off plan and names the delivery manager role
- **THEN** the result includes the transition and the role

#### Scenario: Missing target
- **WHEN** a file rule gives no path pattern or a check action supplies a shell string instead of a check ID
- **THEN** the library rejects the rule

#### Scenario: Draft a plan
- **WHEN** a rule specifies `draft_improvement` with a start mode, target and learning references
- **THEN** the parsed action retains those inputs and can request only a draft

#### Scenario: Invalid approval field
- **WHEN** a draft action includes a field to approve a trial
- **THEN** the library rejects the field and identifies its line
