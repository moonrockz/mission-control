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

## ADDED Requirements

### Requirement: Delivery convergence subcommand
The tools CLI SHALL provide `factory converge [--base <ref>] [--max-lines <n>] [--max-commits <n>] [--json]`. WHEN a user runs `factory converge`, the tools CLI SHALL read only the Git repository of the current folder, and SHALL not read, create or change the ledger store, the `factory-ledger` branch or the owner policy of the repository. The subcommand SHALL accept no storage option (`--repo`, `--storage`, `--branch`, `--store-path`).

#### Scenario: Repository without a ledger
- **WHEN** a user runs `mission-control-tools factory converge` in a repository that has no `factory-ledger` branch and no `.dev/factory` folder
- **THEN** the tools CLI prints the report, and the repository still has no `factory-ledger` branch, no `.dev/factory` folder and no change to its files

#### Scenario: Ledger settings of the repository that are not valid
- **WHEN** a user runs `mission-control-tools factory converge` in a repository whose `.config` is a symbolic link, or whose `.config/factory-owners.json` is not valid
- **THEN** the tools CLI prints the report and exits with `0`

#### Scenario: Storage option
- **WHEN** a user runs `mission-control-tools factory converge --storage local`
- **THEN** the tools CLI prints usage to standard error and exits with `2`

### Requirement: Usage of the delivery convergence subcommand
The usage of the tools CLI SHALL list `factory converge` with its four options. WHEN a user runs `mission-control-tools factory help`, the tools CLI SHALL print that usage. IF `factory` has no subcommand, THEN the usage error SHALL name `converge` among the factory commands.

#### Scenario: Help lists the subcommand
- **WHEN** a user runs `mission-control-tools factory help`
- **THEN** the tools CLI prints its usage, which lists `factory converge` with its four options, and exits with `0`

#### Scenario: Factory group without a subcommand
- **WHEN** a user runs `mission-control-tools factory`
- **THEN** the tools CLI prints a usage error that names `converge` among the factory commands, and exits with `2`

#### Scenario: Unknown option of the subcommand
- **WHEN** a user runs `mission-control-tools factory converge --head topic`
- **THEN** the tools CLI prints the unknown option `--head` and its usage, which lists `factory converge`, to standard error, and exits with `2`

### Requirement: Real-binary smoke check of factory converge
WHEN the tools release workflow smoke-checks a native binary, the smoke check SHALL run `mission-control-tools factory converge` in a temporary repository with isolated Git settings, with `GIT_ATTR_NOSYSTEM=1`, and with one `PATH` key whose only folder has `git` and no `moon` or `moonx` program, and SHALL check the text report, the JSON report and the exit codes 0 and 1. The smoke check SHALL not use `mise`.

#### Scenario: Converge smoke round-trip
- **WHEN** the smoke check makes a branch with one commit that adds 3 requirement lines, and runs the binary with `--base main` and then with `--base main --max-lines 2 --json`
- **THEN** the first run exits with `0` and reports 3 requirement lines, and the second run exits with `1` and prints one JSON line with `"exceeded":[{"LineBudget":{"lines":3,"budget":2}}]`

#### Scenario: MoonBit on the path of the smoke check
- **WHEN** the `PATH` that the smoke check makes for the binary has a folder with a `moon` or `moonx` program
- **THEN** the smoke check fails before it runs the binary
