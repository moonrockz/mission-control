# tools/managed-bundles Specification Delta

## ADDED Requirements

### Requirement: Install and repair policies

The managed-bundles engine SHALL support three explicit install policies: `Strict` (refusing line-ending drift, local edits, and edited retired files before any write), `SafeRepair` (restoring missing files, normalizing CRLF-only managed files to LF, updating unchanged files, and deleting unchanged or CRLF-only retired files while still refusing local edits and edited retired files), and `ForceRepair` (also overwriting local edits and deleting edited retired files).

#### Scenario: Safe repair normalizes CRLF without overwriting local edits

- **WHEN** `plan_install` runs with `SafeRepair` on a repository where file A has CRLF-only line-ending drift, retired file R has CRLF-only line-ending drift, and file B matches its recorded digest
- **THEN** the plan schedules writing canonical LF bytes for file A and deleting file R and succeeds

#### Scenario: Safe repair refuses local edit

- **WHEN** `plan_install` runs with `SafeRepair` on a repository where file A has non-CRLF local edits
- **THEN** the engine raises `LocalEdit` for file A and plans no writes or deletes

#### Scenario: Force repair overwrites local edit

- **WHEN** `plan_install` runs with `ForceRepair` on a repository where file A has local edits and retired file R has local edits
- **THEN** the plan schedules writing canonical LF bytes for file A and deleting file R

### Requirement: Shared bundle writer compatibility

WHEN Mission Control writes `.config/factory.lock.json` or `openspec/extensions.lock.json`, the managed-bundles engine SHALL record `"tool": "moonrockz/mission-control"` and its version in the existing lock format. The managed-bundles engine SHALL accept locks written by either `moonrockz/mission-control` or `moonrockz/mission-control-tools` during snapshot checks.

#### Scenario: Tools CLI snapshot check accepts lock written by mission-control

- **WHEN** `mission-control` installs the factory bundle and writes `.config/factory.lock.json` with `"tool": "moonrockz/mission-control"`
- **THEN** `mission-control-tools factory check` verifies the recorded digests and exits with 0
