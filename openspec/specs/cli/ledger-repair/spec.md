# cli/ledger-repair Specification

## Purpose

Check and repair the private ledger records of a project from a terminal or a script, with the same data and the same limits as the repair screen.

## Requirements

### Requirement: Check command
WHEN a user runs `mission-control ledger check`, the command SHALL give the same result as the check of the server as text or versioned JSON. The command SHALL exit with 0 for good records and with 1 for a record that is damaged or possibly newer.

#### Scenario: Damaged record in a script
- **WHEN** record 12 is damaged and a script runs `ledger check --format jsonl`
- **THEN** the output has the file, the position, the reason and the possible choices, and the exit code is 1

#### Scenario: Other ledger command
- **WHEN** a user runs `ledger links` and a record is damaged
- **THEN** the message names `mission-control ledger check`

### Requirement: Repair commands
WHEN a user runs `ledger repair preview`, the command SHALL give the preview and its digest and SHALL change nothing. WHEN a user runs `ledger repair confirm` with that digest and the same choices, the command SHALL make exactly that repair. The choice for one record SHALL be an option of both commands. The preview SHALL print the full command for its confirmation.

#### Scenario: Wrong digest
- **WHEN** the digest is not the digest of the current files and choices
- **THEN** the command changes nothing, says that the preview is old and exits with 1

#### Scenario: Server runs
- **WHEN** a Mission Control server of the same version has the same project open and a user repairs it in the terminal
- **THEN** the view shows the repaired records after its next read, with no restart

### Requirement: Undo command
WHEN a user runs `ledger repair undo` with the identifier of a repair, the command SHALL apply the rules of the undo of the server. The check SHALL list the repairs and their copies.

#### Scenario: Find the identifier
- **WHEN** a user runs `ledger check` after a repair
- **THEN** the output has the identifier, the time and the person of that repair
