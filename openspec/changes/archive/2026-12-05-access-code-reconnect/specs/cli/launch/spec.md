## ADDED Requirements

### Requirement: Token command
WHEN a user runs `mission-control token`, the command SHALL find or start the server of the instance, SHALL request a single-use 8-digit access code from `POST /control/code`, SHALL copy the code to the system clipboard unless `--no-copy` is set, and SHALL exit with 0.

#### Scenario: Generate and copy an access code
- **WHEN** a user runs `mission-control token`
- **THEN** the command prints an `XXXX-XXXX` code, copies it to the clipboard when available, and exits with 0

#### Scenario: Skip clipboard with --no-copy
- **WHEN** a user runs `mission-control token --no-copy`
- **THEN** the command prints the `XXXX-XXXX` code without touching the system clipboard and exits with 0

### Requirement: Token output formats
WHILE the format is `text`, the `token` command SHALL write the `XXXX-XXXX` access code alone on one line of standard output and SHALL write each other message to standard error. WHILE the format is `json`, the `token` command SHALL write a JSON object containing `instance`, `version`, `address`, `code`, `expires_in_seconds`, and `copied` to standard output.

#### Scenario: Script reads the code in text mode
- **WHEN** a script reads the standard output of `mission-control token --no-copy`
- **THEN** the output is one line that has only the `XXXX-XXXX` access code

#### Scenario: Script reads JSON output
- **WHEN** a script runs `mission-control token --no-copy --format json`
- **THEN** standard output contains one JSON object with the `code`, `expires_in_seconds`, and `copied` fields
