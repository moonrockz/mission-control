# Spec Delta

## MODIFIED Requirements

### Requirement: Record types
The command SHALL write these record types: `finding`, `summary`, `rule`, `profile`, `test`, `setting`, `web.ready`, `desktop.started`, `server.status`, `server.stopped`, `desktop.installed`, `project`, `project.removed`, the `dictionary.*` types, the `tool.*` types (`tool.summary`, `tool.description`, `tool.result`), and `error` for a failure of the command.

#### Scenario: Summary is last
- **WHEN** `kb validate` completes in JSONL mode
- **THEN** the last line of standard output is a `summary` record

#### Scenario: Records of a dictionary command
- **WHEN** `dictionary audit docs --format jsonl` completes with one finding
- **THEN** standard output has one `dictionary.finding` record and then one `dictionary.audit` record, and no `finding` record and no `summary` record

#### Scenario: Records of a tool command
- **WHEN** `mission-control tool list --format jsonl` completes with exposed tools
- **THEN** standard output emits one `v: "0.1.0"` `tool.summary` record per tool matching the `tool.summary/0.1` JSON Schema
