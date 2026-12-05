# Spec Delta

## ADDED Requirements

### Requirement: Workspace mount settings
The command SHALL read `workspace.mounts` tables from system, user, project, and local TOML or YAML files, loading each trust tier separately without merging one mount across trust boundaries. Each entry SHALL require `kind`, `role`, and `path`, and accept optional `access` (default `read-only`). The command SHALL NOT read `workspace.mounts` from environment variables.

#### Scenario: Valid mount shown with origin file
- **WHEN** the user `mission-control.toml` defines `[workspace.mounts.org-kb]` with `kind = "folder"`, `role = "knowledge-base"`, and `path = "/org/pci-kb"`
- **THEN** `mission-control config show` prints `workspace.mounts.org-kb` with the user file as its origin

#### Scenario: Environment variable does not inject mounts
- **WHEN** `MISSION_CONTROL__WORKSPACE__MOUNTS__EVIL__PATH=/etc` is set in the environment and a user runs `mission-control config show`
- **THEN** the output contains no `workspace.mounts.evil` mount

### Requirement: Invalid workspace mount settings
IF a `workspace.mounts` entry has an unknown key, THEN the command SHALL print a warning naming the key, mount, and file and SHALL continue. IF a required key is missing or `role` or `access` has an invalid value, THEN the command SHALL name the key, rule, and file and exit with 1 in `config show`, and the server SHALL list the entry as `Refused(InvalidEntry)`.

#### Scenario: Unknown key inside mount entry warns and continues
- **WHEN** a user `mission-control.toml` defines `[workspace.mounts.org-kb]` with an unknown key `branch = "main"` and the user runs `mission-control config show`
- **THEN** the command prints a warning naming `workspace.mounts.org-kb.branch` and the file, and exits with 0

#### Scenario: Invalid role fails config show
- **WHEN** a project `mission-control.toml` defines `[workspace.mounts.shared]` with `role = "unknown"` and the user runs `mission-control config show`
- **THEN** the command names `workspace.mounts.shared.role` and the project file and exits with 1

### Requirement: Workspace mount trust display in configuration
WHEN a project or local file declares a mount with an absolute path or traversal or write access, the command SHALL mark that mount as refused with its origin file and refusal reason in `config show`.

#### Scenario: Refused project mount shown in config show
- **WHEN** a repository `mission-control.toml` declares `[workspace.mounts.host]` with `path = "/etc"` and a user runs `mission-control config show` inside the repository
- **THEN** the command displays `workspace.mounts.host` as refused (`AbsolutePath`) with the repository file as its origin
