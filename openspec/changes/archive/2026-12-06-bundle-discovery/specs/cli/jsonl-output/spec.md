# Spec Delta

## MODIFIED Requirements

### Requirement: Workspace source records
WHEN `mission-control workspace sources` succeeds and the format is `jsonl`, the command SHALL write one `workspace.source` record per composed source, including each knowledge bundle, and one `workspace.source.problem` record per configuration problem. Each `workspace.source` record and each `workspace.source.problem` record SHALL conform to the `0.2` JSON Schema of its type.

#### Scenario: Workspace source record conforms to schema
- **WHEN** `mission-control workspace sources --format jsonl` emits a `workspace.source` record
- **THEN** the record matches the `workspace.source/0.2` JSON Schema

#### Scenario: Workspace source problem record conforms to schema
- **WHEN** `mission-control workspace sources --format jsonl` emits a `workspace.source.problem` record for a malformed config file, an invalid mount name, an invalid bundle entry or a discovery limit
- **THEN** the record matches the `workspace.source.problem/0.2` JSON Schema

#### Scenario: Bundle record
- **WHEN** `mission-control workspace sources --format jsonl` runs in a workspace with the OKF bundle `kb/finance`
- **THEN** the command writes a `workspace.source` record with `origin_kind` `bundle`, the bundle kind `okf`, the OKF version `0.3` and the strategy `okf-scan`
