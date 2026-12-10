# Spec Delta

## ADDED Requirements

### Requirement: Wrapper union encoding in JSONL records
WHEN a JSONL record embeds a contract discriminated union, the command SHALL encode that union in wrapper form according to the union encoding rule in `CODING_STANDARDS.md` and SHALL advance the record compatibility line before `1.0.0`. The repository SHALL retain each earlier compatibility-line JSON Schema file unchanged.

#### Scenario: Workspace record uses wrapper position on line 0.2
- **WHEN** `mission-control workspace list --format jsonl` emits a `workspace` record
- **THEN** the line has `"v":"0.2.0"`, encodes `position` in wrapper form (`"Unversioned"` or `{"OnLine":{"line":...,"revision":...}}`), matches the `workspace/0.2` JSON Schema, and `apps/cli/schemas/workspace/0.1.json` remains unchanged

#### Scenario: Project record uses constructor-name folder state on line 0.2
- **WHEN** `mission-control project list --format jsonl` emits a `project` record
- **THEN** the line has `"v":"0.2.0"`, encodes `folder` as `"Present"` or `"Missing"`, matches the `project/0.2` JSON Schema, and `apps/cli/schemas/project/0.1.json` remains unchanged

#### Scenario: Older compatibility-line record refused on input
- **WHEN** the JSONL reader reads a `workspace` line with `"v":"0.1.0"` or a `workspace.source.problem` line with `"v":"0.2.0"`
- **THEN** the reader refuses the line with an unsupported version error naming the record type and version

## MODIFIED Requirements

### Requirement: Workspace source records
WHEN `mission-control workspace sources` succeeds and the format is `jsonl`, the command SHALL write one `workspace.source` record per composed source, including each knowledge bundle, and one `workspace.source.problem` record per configuration problem. Each `workspace.source` record and each `workspace.source.problem` record SHALL conform to the `0.3` JSON Schema of its type, with embedded contract unions encoded in wrapper form.

#### Scenario: Workspace source record conforms to schema
- **WHEN** `mission-control workspace sources --format jsonl` emits a `workspace.source` record
- **THEN** the line has `"v":"0.3.0"`, encodes `location` and `refusal` in wrapper form without `kind` discriminator fields, and matches the `workspace.source/0.3` JSON Schema

#### Scenario: Workspace source problem record conforms to schema
- **WHEN** `mission-control workspace sources --format jsonl` emits a `workspace.source.problem` record for a malformed config file, an invalid mount name, an invalid bundle entry or a discovery limit
- **THEN** the line has `"v":"0.3.0"`, encodes `problem` in wrapper form with no top-level `kind` or `limit_kind` field, and matches the `workspace.source.problem/0.3` JSON Schema

#### Scenario: Bundle record
- **WHEN** `mission-control workspace sources --format jsonl` runs in a workspace with the OKF bundle `kb/finance`
- **THEN** the command writes a `workspace.source` record on version `0.3.0` with `origin_kind` `bundle`, the bundle kind `okf`, the OKF version `0.3`, the strategy `okf-scan`, and wrapper-encoded `location` `{"Subpath":"kb/finance"}`
