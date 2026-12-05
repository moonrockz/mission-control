# Spec Delta

## ADDED Requirements

### Requirement: Workspace source records
WHEN `mission-control workspace sources` succeeds and the format is `jsonl`, the command SHALL write one `workspace.source` record per composed source and one `workspace.source.problem` record per configuration problem, each conforming to its `0.1` JSON Schema.

#### Scenario: Workspace source record conforms to schema
- **WHEN** `mission-control workspace sources --format jsonl` emits a `workspace.source` record
- **THEN** the record matches the `workspace.source/0.1` JSON Schema

#### Scenario: Workspace source problem record conforms to schema
- **WHEN** `mission-control workspace sources --format jsonl` emits a `workspace.source.problem` record for a malformed config file or invalid mount name
- **THEN** the record matches the `workspace.source.problem/0.1` JSON Schema
