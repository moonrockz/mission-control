# Spec Delta

## MODIFIED Requirements

### Requirement: Configuration on Windows
WHERE the command runs on Windows, the command SHALL find the system file in `%PROGRAMDATA%\mission-control`, the user file in `%APPDATA%\mission-control` and the project files from the current directory upward, and the commands `config show` and `kb` SHALL work.

#### Scenario: User file on Windows
- **WHEN** `%APPDATA%\mission-control\mission-control.toml` sets `download.proxy` and a user runs `mission-control config show`
- **THEN** the output has the value and the path of the file, and the command exits with 0

#### Scenario: Knowledge commands
- **WHEN** a user runs `mission-control kb validate docs` on Windows in `C:\code`, and `C:\code\docs` is a bundle with no finding
- **THEN** the command reports the documents of the bundle and exits with 0

#### Scenario: Project file of the knowledge commands on Windows
- **WHEN** `C:\code\mission-control.toml` has `kb.use = ["rules/notes.yaml"]`, and a user runs `mission-control kb rules list` on Windows in `C:\code\docs`
- **THEN** the output has the rules of `C:\code\rules\notes.yaml`, and the command exits with 0
