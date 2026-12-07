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

### Requirement: Build channel
The contracts SHALL give the channel of the build as a channel value: `stable`, `insiders` or `nightly`. The channel of a build from the repository SHALL be `stable`.

#### Scenario: Channel of a release
- **WHEN** a caller asks the contracts for the channel of the build
- **THEN** the value is `stable`

### Requirement: One operation for the UI and the CLI
WHEN the CLI calls an app command, the server SHALL use the same definition, the same checks and the same operation as for a call from the UI.

#### Scenario: Same refusal
- **WHEN** a user adds a path that does not exist in the UI and then with `mission-control project add`
- **THEN** both give the same message

### Requirement: Shared app commands
The contracts SHALL give one typed definition of each command and each event that the server and the UI exchange, including workspace inspection, lifecycle mutation (`create_workspace`, `rename_workspace`, `reset_workspace`, `delete_workspace`), intent, dictionary, SDLC, and comments (`list_workspace_comments`, `read_document_text`, `add_comment`, `set_thread_state`, `attach_resource`, `convert_notes_log`) commands plus the `workspaces_changed` event.

#### Scenario: JSON form
- **WHEN** the server writes a reply as JSON and the UI reads it
- **THEN** the value is equal to the value that the server had

#### Scenario: Workspace reply round-trip
- **WHEN** the server encodes a `ProjectWorkspaces` reply (`Empty`, `Populated`, or `Unavailable`) as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Invalid populated default rejected on decode
- **WHEN** a caller decodes a `Populated` workspace set whose default workspace ID is not a member of the workspace list
- **THEN** JSON decoding fails with a validation error

#### Scenario: Workspace sources reply round-trip
- **WHEN** the server encodes a `WorkspaceSources` reply containing an in-tree source, a resolved mount, a refused mount, and a config problem as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Workspace intent reply round-trip
- **WHEN** the server encodes a `WorkspaceIntent` reply containing live intent items, reading packet documents, requirement deltas, tasks, and diagnostics as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Workspace dictionary reply round-trip
- **WHEN** the server encodes a `WorkspaceDictionary` reply containing named graphs, SKOS concepts, audit findings, and problems as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Workspace SDLC reply round-trip
- **WHEN** the server encodes a `WorkspaceSdlc` reply containing rollup score, workflow configuration, document scorecards, and Rego gate checks as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Workspace mutation reply round-trip
- **WHEN** the server encodes a `WorkspaceMutation` reply as JSON and a client decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Workspace notes reply round-trip
- **WHEN** the server encodes a `WorkspaceComments` reply containing a bound document `openspec/changes/archive/2026-12-06-add-thing/proposal.md` with a `"Resolved"` range thread carrying `TextQuoteSelector` and `TextPositionSelector`, a detached resource with last path `openspec/changes/add-thing/proposal.md` and candidate files, a detached resource with no last path, a log problem, and each `notes_log` case (`NoNotesLog`, `NotesLogFound`, `NotesLogBlocked`) as JSON, and the UI decodes it
- **THEN** the decoded value equals the server value, and `notes_log` is a bare string

#### Scenario: Document text command and reply round-trip
- **WHEN** the UI encodes a `read_document_text` request for workspace `"main"` and path `"openspec/changes/add-thing/proposal.md"`, the server decodes it, and the server encodes a `DocumentText` reply with fields `text` and `fingerprint` (`"fnv1a64:9f3c0a17b2d44e01"`) as JSON and the UI decodes it
- **THEN** both the decoded request and the decoded `DocumentText` reply equal their original values

#### Scenario: Notes command request union encoding round-trip
- **WHEN** the UI encodes a `list_workspace_comments` request, `add_comment` targets `{"Document":{"path":"openspec/changes/add-thing/proposal.md"}}`, `{"Range":{"path":"openspec/changes/add-thing/proposal.md","start":412,"end":432,"exact":"SHALL be at least 80"}}`, and `{"Reply":{"comment":"urn:mc:comment:01jf2m00000000000000000003"}}`, `set_thread_state` states `"Open"` and `"Resolved"`, an `attach_resource` request, and a `convert_notes_log` request as JSON, and the server decodes them
- **THEN** each decoded value equals the original value and each union uses the `{"ConstructorName":{...}}` wrapper or bare string encoding with no `"kind"` or `"type"` discriminator

### Requirement: Diagnostics contract commands and events
The contracts SHALL define typed `list_diagnostics` command and `diagnostic_recorded` event payloads (`DiagnosticSource`, `DiagnosticSeverity`, `DiagnosticEntry`, `DiagnosticsSnapshot`) that round-trip losslessly through JSON across all targets.

#### Scenario: Diagnostics snapshot and entry round-trip
- **WHEN** the server encodes a `DiagnosticsSnapshot` containing `DiagnosticEntry` records across `RpcCommand`, `ServerEvent`, and `AuthSession` sources and the UI decodes it
- **THEN** the decoded snapshot equals the original value

### Requirement: Activity monitor contract commands
The contracts SHALL define typed `list_activity`, `stop_instance`, and `instance_launch_link` commands and their request/response DTOs (`ActivityMonitorSnapshot`, `StopInstanceRequest`, `StopInstanceResult`, `LaunchInstanceLinkRequest`, `LaunchInstanceLinkResult`) that round-trip losslessly through JSON across all targets.

#### Scenario: Activity monitor snapshot and instance control round-trip
- **WHEN** the server encodes an `ActivityMonitorSnapshot`, `StopInstanceResult`, and `LaunchInstanceLinkResult` and the UI decodes them
- **THEN** each decoded value equals the original value
