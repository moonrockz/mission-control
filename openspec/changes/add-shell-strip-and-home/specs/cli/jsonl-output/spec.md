# Spec Delta

## ADDED Requirements

### Requirement: Run record type
WHEN the `run list` command writes JSONL, the command SHALL write the record type `run`, version `0.1.0`, with one record for each run.

#### Scenario: Run record
- **WHEN** `run list` completes in JSONL mode for a project with three runs
- **THEN** standard output has three `run` records, each with `"type":"run"`
