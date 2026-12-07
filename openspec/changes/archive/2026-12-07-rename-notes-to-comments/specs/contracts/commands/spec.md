# Spec Delta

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

