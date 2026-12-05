# Spec Delta

## MODIFIED Requirements

### Requirement: Command tree
The contracts SHALL list the commands as a tree: the noun `kb` with the verbs `validate`, `rules list`, `rules show`, `rules check`, `rules test`, `profiles list` and `profiles show`, the noun `config` with the verb `show`, the noun `project` with the verbs `add`, `remove`, `list` and `show`, the noun `workspace` with the verbs `list` and `show`, the command `desktop`, which also has the verbs `install` and `update`, and the single commands `web`, `status`, `stop`, `serve`, `help` and `version`.

#### Scenario: Help lists the nouns
- **WHEN** the CLI prints its help text
- **THEN** the text lists `kb`, `config`, `project`, `workspace`, `web`, `desktop`, `status`, `stop`, `serve`, `help` and `version`

#### Scenario: Command with verbs
- **WHEN** a caller parses the command paths `desktop`, `desktop install`, `desktop update` and `desktop upgrade`
- **THEN** the results are the command that opens the window, the install command, and two times the update command, whose CLI path is `desktop update`

#### Scenario: Workspace commands
- **WHEN** a caller parses the command paths `workspace list` and `workspace show`
- **THEN** the Proton IDs are `mission-control.workspace.list` and `mission-control.workspace.show`

### Requirement: Shared app commands
The contracts SHALL give one typed definition of each command and each event that the server and the UI exchange, including workspace commands (`list_workspaces` and `open_workspace`) and the `workspaces_changed` event. Each definition SHALL have a name, and a request type with a reply type or a payload type.

#### Scenario: JSON form
- **WHEN** the server writes a reply as JSON and the UI reads it
- **THEN** the value is equal to the value that the server had

#### Scenario: Workspace reply round-trip
- **WHEN** the server encodes a `ProjectWorkspaces` reply (`Empty`, `Populated`, or `Unavailable`) as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Invalid populated default rejected on decode
- **WHEN** a caller decodes a `Populated` workspace set whose default workspace ID is not a member of the workspace list
- **THEN** JSON decoding fails with a validation error
