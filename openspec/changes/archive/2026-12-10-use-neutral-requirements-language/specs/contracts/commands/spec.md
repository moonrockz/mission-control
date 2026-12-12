# Spec Delta

## ADDED Requirements

### Requirement: Wire form of the role of a requirements specification
The contracts SHALL encode the role of a requirements specification as the wrapper object `{"RequirementsSpecification": "Proposed"}` or `{"RequirementsSpecification": "Current"}`. IF the JSON of a role is the string `SpecDelta` or the string `MainSpec`, THEN the contracts SHALL fail the decode with an error that names that string.

#### Scenario: Round trip of the two baselines
- **WHEN** the server encodes a reading packet document with the role of a requirements specification and the baseline `Proposed`, and a second document with the baseline `Current`, and the UI decodes them
- **THEN** the JSON of the roles is `{"RequirementsSpecification":"Proposed"}` and `{"RequirementsSpecification":"Current"}`, and each decoded value equals the server value

#### Scenario: Role string of an earlier version
- **WHEN** a client decodes a reading packet document whose role is the string `SpecDelta`
- **THEN** the decode fails with an error that names `SpecDelta`

### Requirement: Wire form of the change of a requirement
The contracts SHALL encode the change of a requirement as the member `change`: the string `Added`, `Modified` or `Removed`, or the wrapper object `{"Renamed": {"from": <earlier title>}}`. The contracts SHALL write no member `change` for a requirement that has no change, and SHALL read a requirement without that member, or with the value `null`, as a requirement that has no change. The contracts SHALL write no member `kind` for a requirement.

#### Scenario: Modified requirement
- **WHEN** the server encodes the requirement `Score floor` with the change `Modified` and no scenario
- **THEN** the JSON has the members `change` with the value `Modified`, `title`, `text` and `scenarios`, and no member `kind`

#### Scenario: Requirement without a change
- **WHEN** the server encodes a requirement that has no change, and the UI decodes it
- **THEN** the JSON has no member `change`, and the decoded requirement has no change

#### Scenario: Null change
- **WHEN** a client decodes a requirement whose member `change` is `null`
- **THEN** the decoded requirement has no change

#### Scenario: Renamed requirement
- **WHEN** the server encodes the requirement `Score floor` with the change `Renamed` and the earlier title `Minimum score`, and the UI decodes it
- **THEN** the member `change` of the JSON is `{"Renamed":{"from":"Minimum score"}}`, and the decoded value equals the server value

#### Scenario: Renamed string of an earlier version
- **WHEN** a client decodes a requirement whose member `change` is the string `Renamed`
- **THEN** the decode fails with an error that names `Renamed`

### Requirement: Member kind of an earlier version
IF the JSON of a requirement has the member `kind`, THEN the contracts SHALL fail the decode with an error that names the member `kind` and the member `change`.

#### Scenario: Requirement of an earlier version
- **WHEN** a client decodes a requirement with the member `kind` and the value `Modified`, and no member `change`
- **THEN** the decode fails with an error that names `kind` and `change`, and the client gets no requirement without a change

#### Scenario: Requirement in a reading packet document
- **WHEN** a client decodes a reading packet document that has one requirement with the member `kind`
- **THEN** the decode of the document fails with an error that names `kind`

## MODIFIED Requirements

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
- **WHEN** the server encodes a `WorkspaceIntent` reply containing live intent items, reading packet documents, requirements, tasks, and diagnostics as JSON and the UI decodes it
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
