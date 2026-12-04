# cli/logging Specification

## Purpose
Keep a log of what the command did to the machine, so that a person can find the cause of a failed installation later, without a password or a token in the log.

## Requirements

### Requirement: Log file
WHEN a user runs `desktop install` or `desktop update`, the command SHALL write its steps to a log file in the folder `logs` below the base folder. The log SHALL have the time and the level of each step, the version, the source, the proxy, and the cause of each failure.

#### Scenario: Failed installation
- **WHEN** the proxy refuses the connection during `mission-control desktop install`
- **THEN** the log has the address of the proxy and the cause, and the command prints the path of the log

#### Scenario: Command through moonx
- **WHEN** a user runs `desktop install` with the wasm build of the command
- **THEN** the log has the same steps as with the native build

### Requirement: Log level
WHERE the setting `logging.level` has the value `trace`, `debug`, `information`, `warning`, `error` or `critical`, the log file SHALL have the steps of that level and of each higher one. WHERE no file sets the level, the command SHALL use `information`.

#### Scenario: Only failures
- **WHEN** `logging.level` is `error` and an installation succeeds
- **THEN** the command writes no line to the log

### Requirement: Log on the terminal
WHERE a user gives `--verbose` to `desktop install` or `desktop update`, the command SHALL write each step of the level `debug` and higher to standard error also.

#### Scenario: Search for a problem
- **WHEN** a user runs `mission-control desktop install --verbose --format jsonl`
- **THEN** standard error has the steps, and standard output has records only

### Requirement: Secrets in the log
The command SHALL NOT write a password, a proxy login or the query of an address to a log or to its output.

#### Scenario: Address with a token
- **WHEN** a source sends the command to an address with a token in its query
- **THEN** the log has the host and the path of the address, and does not have the token

### Requirement: Size of the log
The command SHALL start a new log file each day and after 10 MB, and SHALL keep the 31 newest files. The command SHALL remove no other file from the folder.

#### Scenario: Old files
- **WHEN** the folder has 31 log files and the command starts a new one
- **THEN** the oldest log file is gone, and each file with another name stays

### Requirement: Log that cannot be written
IF the command cannot write its log, THEN the command SHALL print one warning with the path and the cause, and SHALL continue. WHEN an earlier run ended in a crash or with Ctrl+C, the next run SHALL write its log.

#### Scenario: Run after Ctrl+C
- **WHEN** a user stops `mission-control desktop install` with Ctrl+C and runs it again
- **THEN** the log has the steps of the second run

#### Scenario: Folder without write access
- **WHEN** the folder `logs` cannot be changed
- **THEN** the command prints one warning and installs the app
