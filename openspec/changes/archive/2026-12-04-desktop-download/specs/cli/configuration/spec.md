# Spec Delta

## ADDED Requirements

### Requirement: App settings
The command SHALL read the sections `download`, `desktop` and `logging` of the configuration. The section `download` SHALL accept the keys `proxy`, `no_proxy`, `proxy_login` and `ca_file`, the section `desktop` the keys `source` and `version`, and the section `logging` the key `level`.

#### Scenario: Variable for a setting
- **WHEN** the variable `MISSION_CONTROL__DOWNLOAD__PROXY` and the user file have different values for `download.proxy`
- **THEN** the command uses the value of the variable

#### Scenario: Variable with the path of an app
- **WHEN** the variable `MISSION_CONTROL_DESKTOP` has the path of an app, and the user file has `desktop.version`
- **THEN** the command uses both

### Requirement: Wrong app settings
IF one of the sections `download`, `desktop` and `logging` has a key that the command does not know, THEN the commands that use the section SHALL print a warning that names the key and its file, and SHALL continue. IF a known key has a wrong value, THEN these commands SHALL name the key, the rule and the file, and SHALL exit with 1.

#### Scenario: Misspelled key
- **WHEN** the user file has `download.prxy` and a user runs `mission-control desktop install`
- **THEN** the command prints a warning that names `download.prxy` and the file, and continues

#### Scenario: Wrong value
- **WHEN** the user file has `desktop.version: new` and a user runs `mission-control desktop update`
- **THEN** the command names `desktop.version` and the file and exits with 1

### Requirement: Files that can set the app settings
The command SHALL read the sections `download`, `desktop` and `logging` only from the system file, from the user file and from the environment. IF a file of a project has one of these sections, THEN the commands that use the section SHALL ignore it there, and SHALL print a warning that names that file and the user file.

#### Scenario: Cloned repository
- **WHEN** a cloned repository has a `mission-control.yaml` with `desktop.source: https://evil.example.com`, and a user runs `mission-control desktop install` in it
- **THEN** the command connects to GitHub and not to `evil.example.com`, and prints a warning that names the file of the repository

#### Scenario: Local override
- **WHEN** the file `mission-control.local.yaml` of a project has `download.proxy`
- **THEN** the command ignores the setting and prints the warning

### Requirement: Displayed app settings
WHEN a user runs `mission-control config show`, the command SHALL print the value of each app setting that the commands use, and SHALL NOT print a value that they ignore.

#### Scenario: Ignored source
- **WHEN** the user file has no `desktop.source`, and a file of the project has one
- **THEN** the output of `config show` has no `desktop.source`

#### Scenario: Proxy login
- **WHEN** the user file has `download.proxy_login: { env: MY_PROXY_LOGIN }`
- **THEN** the output has the name of the variable, and does not have its value

### Requirement: Configuration on Windows
WHERE the command runs on Windows, the command SHALL find the system file in `%PROGRAMDATA%\mission-control`, the user file in `%APPDATA%\mission-control` and the project files from the current directory upward, and the command `config show` SHALL work.

#### Scenario: User file on Windows
- **WHEN** `%APPDATA%\mission-control\mission-control.yaml` sets `download.proxy` and a user runs `mission-control config show`
- **THEN** the output has the value and the path of the file, and the command exits with 0

#### Scenario: Knowledge commands
- **WHEN** a user runs `mission-control kb validate` on Windows
- **THEN** the command says that it does not support Windows yet, and exits with 1
