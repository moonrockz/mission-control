## MODIFIED Requirements

### Requirement: Configuration files
The command SHALL find its configuration files at the standard system, user and project locations for `mission-control`, and SHALL merge them so that the more specific file wins. The command SHALL support TOML (`.toml`) and YAML (`.yaml`, `.yml`) at each location, with TOML overriding YAML. The project locations SHALL include `mission-control.toml`, `.mission-control/mission-control.toml` and `.config/mission-control/config.toml`, and YAML equivalents, found upward.

#### Scenario: Project file in the config directory
- **WHEN** `.config/mission-control/config.toml` in the repository root sets `kb.use = ["openspec"]` and a user runs `mission-control kb validate` in a subdirectory
- **THEN** the command runs the rules of the OpenSpec profile

#### Scenario: Local override
- **WHEN** `mission-control.toml` sets the severity of `concept-missing-title` to `warn` and `mission-control.local.toml` next to it sets it to `error`
- **THEN** the effective severity is `error`

#### Scenario: TOML overrides YAML at the same location
- **WHEN** `mission-control.yaml` sets `kb.severity.concept-missing-title` to `warn` and `mission-control.toml` in the same directory sets it to `error`
- **THEN** the effective severity is `error` and `mission-control config show` reports `mission-control.toml` as its origin

#### Scenario: Existing YAML configuration still loads
- **WHEN** `.config/mission-control/config.yaml` in the repository root sets `kb.use` to `[openspec]` and no TOML file is present
- **THEN** the command runs the rules of the OpenSpec profile

### Requirement: Files that can set the app settings
The command SHALL read the sections `download`, `desktop` and `logging` only from the system file, from the user file and from the environment. IF a file of a project has one of these sections, THEN the commands that use the section SHALL ignore it there, and SHALL print a warning that names that file and the user file, suggesting `mission-control.toml` when no user file exists yet.

#### Scenario: Cloned repository
- **WHEN** a cloned repository has a `mission-control.toml` with `desktop.source = "https://evil.example.com"`, and a user runs `mission-control desktop install` in it
- **THEN** the command connects to GitHub and not to `evil.example.com`, and prints a warning that names the file of the repository and the user `mission-control.toml` file

#### Scenario: Local override
- **WHEN** the file `mission-control.local.toml` of a project has `download.proxy`
- **THEN** the command ignores the setting and prints the warning

### Requirement: Configuration on Windows
WHERE the command runs on Windows, the command SHALL find the system file in `%PROGRAMDATA%\mission-control`, the user file in `%APPDATA%\mission-control` and the project files from the current directory upward, and the command `config show` SHALL work.

#### Scenario: User file on Windows
- **WHEN** `%APPDATA%\mission-control\mission-control.toml` sets `download.proxy` and a user runs `mission-control config show`
- **THEN** the output has the value and the path of the file, and the command exits with 0

#### Scenario: Knowledge commands
- **WHEN** a user runs `mission-control kb validate` on Windows
- **THEN** the command says that it does not support Windows yet, and exits with 1
