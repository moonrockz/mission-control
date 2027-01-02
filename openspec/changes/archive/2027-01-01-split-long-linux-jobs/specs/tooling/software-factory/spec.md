# Spec Delta

## ADDED Requirements

### Requirement: Split job in the factory metrics
WHEN a part of a split CI job fails or gets no machine, the metrics script SHALL count it under the canonical label of the whole job, such as `Test (native)`.

#### Scenario: Window with both forms of a job
- **WHEN** the window has a failure of `Test (native)` from before the split and a failure of the part `suites` from after the split
- **THEN** `failed_jobs` has one entry `Test (native)` with 2 total failures, and no entry `other`

#### Scenario: Different part passed later
- **WHEN** the part `suites` fails in attempt 1, and in attempt 2 the part `modules` passes and the part `suites` fails again
- **THEN** the failure of attempt 1 does not count as recovered

#### Scenario: Failed part that did not run again
- **WHEN** both parts fail in attempt 1, and in attempt 2 only the part `modules` runs again and passes
- **THEN** the failures of attempt 1 do not count as recovered
