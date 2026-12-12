# Spec Delta: cli/kb-validate

## ADDED Requirements

### Requirement: Automatic OpenSpec tree discovery
WHEN a user runs `mission-control kb validate` on a workspace directory containing `openspec/`, on an `openspec/` directory, or on a file inside an `openspec/` tree without `--use openspec`, the command SHALL discover that OpenSpec tree and SHALL activate the built-in `openspec` profile for it.

#### Scenario: Validate openspec directory without --use flag
- **WHEN** a repository has an `openspec/` tree and no OKF bundle, and a user runs `mission-control kb validate openspec`
- **THEN** the command loads the `openspec/` tree with the built-in `openspec` profile active and reports OpenSpec findings

#### Scenario: Validate workspace root with openspec tree and no OKF bundle
- **WHEN** a repository has an `openspec/` tree and no OKF bundle, and a user runs `mission-control kb validate .` from the repository root
- **THEN** the command discovers `openspec/` under the target directory, activates the `openspec` profile, and reports findings for its documents

#### Scenario: Validate single OpenSpec file without --use flag
- **WHEN** a user runs `mission-control kb validate openspec/specs/status/spec.md` with no `--use` option and no configuration
- **THEN** the command loads the enclosing `openspec/` tree with the `openspec` profile active and reports findings for that specification only

#### Scenario: Repository with neither OKF bundle nor openspec tree
- **WHEN** a directory contains no OKF bundle and no `openspec/` tree, and a user runs `mission-control kb validate .`
- **THEN** the command prints a message stating that no OKF bundle or OpenSpec tree was found and exits with 2
