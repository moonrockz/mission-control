# contracts/commands Specification

## Purpose
Keep the commands and the version that the CLI, the web UI and the desktop shell share as typed values in one place.

## Requirements

### Requirement: Version value
The contracts SHALL give the workspace version as a version value with three non-negative integer parts and no leading zeros.

#### Scenario: Version text
- **WHEN** a caller renders the contract version
- **THEN** the text equals the version of the root `moon.mod`

### Requirement: Commands
The contracts SHALL parse a command path, which is a noun and a verb such as `kb validate` or a single word such as `version`, into a command value, and SHALL raise an unknown command error that names the input for any other path. Each command SHALL give its CLI path and its Proton ID.

#### Scenario: Unknown command
- **WHEN** a caller parses the command name `nope`
- **THEN** the parse raises the unknown command error with the name `nope`

#### Scenario: Proton ID
- **WHEN** the desktop shell asks the version command for its Proton ID
- **THEN** the ID is `mission-control.version`

#### Scenario: Noun and verb
- **WHEN** a caller parses the command path `kb validate`
- **THEN** the result is the validate command of the `kb` noun, its CLI path is `kb validate` and its Proton ID is `mission-control.kb.validate`

#### Scenario: Unknown verb
- **WHEN** a caller parses the command path `kb nope`
- **THEN** the parse raises the unknown command error with the path `kb nope`

### Requirement: Command tree
The contracts SHALL list the commands as a tree: the noun `kb` with the verbs `validate`, `rules list`, `rules show`, `rules check`, `rules test`, `profiles list` and `profiles show`, the noun `config` with the verb `show`, and the single commands `help` and `version`.

#### Scenario: Help lists the nouns
- **WHEN** the CLI prints its help text
- **THEN** the text lists `kb`, `config`, `help` and `version`
