# Spec Delta

## MODIFIED Requirements

### Requirement: Factory command group and exit codes
The tools CLI SHALL provide a `factory` command group alongside `openspec` and `version`. WHEN arguments name an unknown subcommand, unknown option, or malformed domain identifier, the tools CLI SHALL print usage or parse diagnostics to standard error and exit with `2` before performing storage I/O. WHEN a domain rule rejects a command, storage fails, or `factory converge` finds an exceeded budget or a Git error, the tools CLI SHALL report the typed reason and exit with `1`.

#### Scenario: Unknown factory subcommand
- **WHEN** a user runs `mission-control-tools factory unknown`
- **THEN** the tools CLI prints usage to standard error and exits with `2` without touching the ledger store

#### Scenario: Domain rejection returns exit code 1
- **WHEN** a user runs `mission-control-tools factory close-finding` with evidence that does not address the finding
- **THEN** the tools CLI prints `EvidenceDoesNotAddressFinding` and exits with `1`

#### Scenario: Exceeded budget returns exit code 1
- **WHEN** a user runs `mission-control-tools factory converge` on a branch whose requirement lines after the last delivery commit are more than the line budget
- **THEN** the tools CLI prints the report, names the line budget, and exits with `1`

#### Scenario: Missing subcommand names both kinds
- **WHEN** a user runs `mission-control-tools factory`
- **THEN** the message names the bundle verbs `install` and `check`, `converge`, and each ledger subcommand, and the command exits with `2`

## ADDED Requirements

### Requirement: Bundle verbs apart from ledger subcommands
The tools CLI SHALL treat `install` and `check` after `factory` as bundle verbs that take no change identifier, open no ledger store, and refuse the ledger options `--storage`, `--branch` and `--store-path` with exit code 2, and the help text SHALL list the bundle verbs and the ledger subcommands in two separate sections.

#### Scenario: Ledger option on a bundle verb
- **WHEN** a user runs `mission-control-tools factory check --storage local`
- **THEN** the command prints `unknown option '--storage'` and the usage to standard error and exits with `2`

#### Scenario: Change named like a bundle verb
- **WHEN** a user runs `mission-control-tools factory open install --base-branch main`
- **THEN** the command opens the ledger of the change `install`, because a change identifier comes after the subcommand

#### Scenario: Help sections
- **WHEN** a user runs `mission-control-tools factory help`
- **THEN** the output has a section for the factory bundle with `install` and `check` and a section for the factory ledger with the ledger subcommands
