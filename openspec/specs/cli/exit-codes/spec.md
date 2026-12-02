# cli/exit-codes Specification

## Purpose
Give the exit codes of the `mission-control` command as typed values, so that each outcome has one documented code.

## Requirements

### Requirement: Exit codes
The `mission-control` command SHALL exit with 0 for success, 1 for a failure and 2 for a usage error, and its command result SHALL carry the exit code as an exit code value from 0 to 255. A failed validation, a failed rule pack check, a failed rule pack test and an error during a run SHALL each be a failure.

#### Scenario: Unknown command
- **WHEN** a user runs `mission-control nope`
- **THEN** the command prints the unknown command message and exits with 2

#### Scenario: Failed validation
- **WHEN** a user runs `mission-control kb validate docs` and the report has an error
- **THEN** the command exits with 1

#### Scenario: Error during a run
- **WHEN** the command cannot read a file of a bundle during `kb validate`
- **THEN** the command prints a message that names the file and exits with 1
