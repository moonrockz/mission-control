# Spec Delta: cli/kb-validate

## ADDED Requirements

### Requirement: Automatic OpenSpec tree discovery
WHEN a user runs `mission-control kb validate` on a directory containing a child `openspec/` tree, on an `openspec/` directory, or on a file inside an `openspec/` tree without `--use openspec`, the command SHALL discover that `openspec/` tree (checking a direct child `openspec/` before any enclosing `openspec/` ancestor) and SHALL activate the built-in `openspec` profile on the policy root layer.

#### Scenario: Validate openspec directory without --use flag
- **WHEN** a repository has an `openspec/` tree and no OKF bundle, and a user runs `mission-control kb validate openspec`
- **THEN** the command loads the `openspec/` tree with the built-in `openspec` profile active on the policy root layer and reports OpenSpec findings

#### Scenario: Validate workspace root with openspec tree and no OKF bundle
- **WHEN** a repository has an `openspec/` tree and no OKF bundle, and a user runs `mission-control kb validate .` from the repository root
- **THEN** the command discovers `openspec/` under the target directory, activates the `openspec` profile, and reports findings for its documents

#### Scenario: Non-openspec ancestor with specs and config is not treated as an OpenSpec tree
- **WHEN** an ancestor folder not named `openspec` contains `config.yaml` and `specs/`, and a user runs `mission-control kb validate .` in a child folder with no OKF bundle and no `openspec/` tree
- **THEN** the command does not treat that ancestor as an OpenSpec tree and exits with 2

#### Scenario: Validate single OpenSpec file without --use flag
- **WHEN** a user runs `mission-control kb validate openspec/specs/status/spec.md` with no `--use` option and no configuration
- **THEN** the command loads the enclosing `openspec/` tree with the `openspec` profile active and reports findings for that specification only

#### Scenario: Mixed workspace validates both OKF bundles and openspec
- **WHEN** a workspace contains both `kb/index.md` and `openspec/`, and a user runs `mission-control kb validate .` without `--use openspec`
- **THEN** the command validates both `kb` and `openspec` with the `openspec` profile active
