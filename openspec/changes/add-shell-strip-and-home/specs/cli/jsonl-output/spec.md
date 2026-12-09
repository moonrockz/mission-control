# Spec Delta

## ADDED Requirements

### Requirement: Delivery run record type
WHEN the `run list` command writes JSONL, the command SHALL write one record of the type `delivery.run`, version `0.1.0`, for each run.

#### Scenario: Run record
- **WHEN** `run list` completes in JSONL mode for a project with three runs
- **THEN** standard output has three lines, each an object with the keys `v` and `delivery.run` only

#### Scenario: Not a reserved key
- **WHEN** a reader parses a `delivery.run` line
- **THEN** the reader finds the record key `delivery.run`, which is not one of the reserved keys `v`, `seq`, `ts`, `run` and `src`
