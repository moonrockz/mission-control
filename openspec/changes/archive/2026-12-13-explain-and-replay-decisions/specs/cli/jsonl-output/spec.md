# Spec Delta

## MODIFIED Requirements

### Requirement: Record types
The command SHALL write these record types: `finding`, `summary`, `rule`, `profile`, `test`, `setting`, `web.ready`, `desktop.started`, `server.status`, `server.stopped`, `desktop.installed`, `project`, `project.removed`, the `dictionary.*` types, the `tool.*` types (`tool.summary`, `tool.description`, `tool.result`), `dry.report`, `decision.replay`, and `error` for a failure of the command.

#### Scenario: Summary is last
- **WHEN** `kb validate` completes in JSONL mode
- **THEN** the last line of standard output is a `summary` record

#### Scenario: Records of a dictionary command
- **WHEN** `dictionary audit docs --format jsonl` completes with one finding
- **THEN** standard output has one `dictionary.finding` record and then one `dictionary.audit` record, and no `finding` record and no `summary` record

#### Scenario: Records of a tool command
- **WHEN** `mission-control tool list --format jsonl` completes with exposed tools
- **THEN** standard output emits one `v: "0.1.0"` `tool.summary` record per tool matching the `tool.summary/0.1` JSON Schema

#### Scenario: Source assessment
- **WHEN** `mission-control dry --format jsonl` assesses a collection
- **THEN** the command emits a single `v: "0.1.0"` record matching the `dry.report/0.1` schema with a format 1 assessment, coverage and a change score from 0 to 100 or null

#### Scenario: Invalid assessment
- **WHEN** a reader receives a `dry.report` with an empty assessment, an unknown assessment format or a score outside the range
- **THEN** it rejects the record

#### Scenario: Decision replay record
- **WHEN** `mission-control decision evaluate --format jsonl` or `mission-control decision replay --format jsonl` completes
- **THEN** standard output emits a `v: "0.1.0"` `decision.replay` record matching the `decision.replay/0.1` JSON Schema with `policy_digest`, `input_digest`, `allow`, `verification`, mandatory checks, advisory checks, and canonical input
