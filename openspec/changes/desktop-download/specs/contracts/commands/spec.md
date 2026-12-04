# Spec Delta

## MODIFIED Requirements

### Requirement: Command tree
The contracts SHALL list the commands as a tree: the noun `kb` with the verbs `validate`, `rules list`, `rules show`, `rules check`, `rules test`, `profiles list` and `profiles show`, the noun `config` with the verb `show`, the noun `project` with the verbs `add`, `remove`, `list` and `show`, the command `desktop`, which also has the verbs `install` and `update`, and the single commands `web`, `status`, `stop`, `serve`, `help` and `version`.

#### Scenario: Help lists the nouns
- **WHEN** the CLI prints its help text
- **THEN** the text lists `kb`, `config`, `project`, `web`, `desktop`, `status`, `stop`, `serve`, `help` and `version`

#### Scenario: Command with verbs
- **WHEN** a caller parses the command paths `desktop`, `desktop install`, `desktop update` and `desktop upgrade`
- **THEN** the results are the command that opens the window, the install command, and two times the update command, whose CLI path is `desktop update`
