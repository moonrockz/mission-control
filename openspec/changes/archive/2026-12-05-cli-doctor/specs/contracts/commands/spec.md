# contracts/commands Delta Specification

## MODIFIED Requirements

### Requirement: Command tree
The contracts SHALL list the commands as a tree covering the `kb`, `config`, `project`, and `workspace` nouns (including `workspace create`, `rename`, `reset`, and `delete`), the `desktop` command with `install` and `update`, and the single commands `web`, `status`, `stop`, `serve`, `doctor`, `help`, and `version`.

#### Scenario: Help lists the nouns
- **WHEN** the CLI prints its help text
- **THEN** the text lists `kb`, `config`, `project`, `workspace`, `web`, `desktop`, `status`, `stop`, `serve`, `doctor`, `help` and `version`

#### Scenario: Command with verbs
- **WHEN** a caller parses the command paths `desktop`, `desktop install`, `desktop update` and `desktop upgrade`
- **THEN** the results are the command that opens the window, the install command, and two times the update command, whose CLI path is `desktop update`

#### Scenario: Workspace commands
- **WHEN** a caller parses the command paths `workspace list`, `workspace show`, `workspace sources`, `workspace create`, `workspace rename`, `workspace reset`, and `workspace delete`
- **THEN** the Proton IDs are `mission-control.workspace.list`, `mission-control.workspace.show`, `mission-control.workspace.sources`, `mission-control.workspace.create`, `mission-control.workspace.rename`, `mission-control.workspace.reset`, and `mission-control.workspace.delete`

#### Scenario: Doctor command
- **WHEN** a caller parses the command path `doctor`
- **THEN** the result is `Doctor` with CLI path `doctor` and Proton ID `mission-control.doctor`
