# Spec Delta

## MODIFIED Requirements

### Requirement: Command tree
The contracts SHALL list the commands as a tree covering the `kb`, `config`, `project`, `workspace`, `run`, `product`, `dictionary`, `agent`, and `tool` nouns (including `workspace` and `product` lifecycle verbs, `run list`, `dictionary` verbs, and `tool` verbs), the `desktop` command with `install` and `update`, and the single commands `web`, `token`, `status`, `stop`, `serve`, `mcp`, `doctor`, `help`, and `version`.

#### Scenario: Help lists the nouns
- **WHEN** the CLI prints its help text
- **THEN** the text lists `kb`, `config`, `project`, `workspace`, `run`, `product`, `dictionary`, `agent`, `tool`, `web`, `token`, `desktop`, `status`, `stop`, `serve`, `mcp`, `doctor`, `help` and `version`

#### Scenario: Command with verbs
- **WHEN** a caller parses the command paths `desktop`, `desktop install`, `desktop update` and `desktop upgrade`
- **THEN** the results are the command that opens the window, the install command, and two times the update command, whose CLI path is `desktop update`

#### Scenario: Workspace commands
- **WHEN** a caller parses the command paths `workspace list`, `workspace show`, `workspace sources`, `workspace create`, `workspace rename`, `workspace reset`, and `workspace delete`
- **THEN** the Proton IDs are `mission-control.workspace.list`, `mission-control.workspace.show`, `mission-control.workspace.sources`, `mission-control.workspace.create`, `mission-control.workspace.rename`, `mission-control.workspace.reset`, and `mission-control.workspace.delete`

#### Scenario: Doctor command
- **WHEN** a caller parses the command path `doctor`
- **THEN** the result is `Doctor` with CLI path `doctor` and Proton ID `mission-control.doctor`

#### Scenario: Run command
- **WHEN** a caller parses the command path `run list`
- **THEN** the result has the CLI path `run list` and the Proton ID `mission-control.run.list`

#### Scenario: Product command
- **WHEN** a caller parses the command paths `product list`, `product create`, `product update`, `product archive`, `product restore`, `product bin`, `product trash`, and `product purge`
- **THEN** the Proton IDs are `mission-control.product.list`, `mission-control.product.create`, `mission-control.product.update`, `mission-control.product.archive`, `mission-control.product.restore`, `mission-control.product.bin`, `mission-control.product.trash`, and `mission-control.product.purge`

#### Scenario: Token command
- **WHEN** a caller parses the command path `token`
- **THEN** the result has the CLI path `token` and the Proton ID `mission-control.token`

#### Scenario: Dictionary commands
- **WHEN** a caller parses the command paths `dictionary show`, `dictionary add`, `dictionary alias`, `dictionary deprecate`, `dictionary audit` and `dictionary format`
- **THEN** the Proton IDs are `mission-control.dictionary.show`, `mission-control.dictionary.add`, `mission-control.dictionary.alias`, `mission-control.dictionary.deprecate`, `mission-control.dictionary.audit` and `mission-control.dictionary.format`

#### Scenario: Dictionary noun without a verb
- **WHEN** a caller parses the command path `dictionary`
- **THEN** the parse raises the missing verb error with the noun `dictionary`, as it does for `kb`

#### Scenario: Tool commands parse with canonical Proton IDs
- **WHEN** a caller parses the command paths `tool list`, `tool describe`, and `tool call`
- **THEN** their Proton IDs are `mission-control.tool.list`, `mission-control.tool.describe`, and `mission-control.tool.call`

#### Scenario: Tool noun without a verb raises MissingVerb
- **WHEN** a caller parses the command path `tool`
- **THEN** the parse raises the missing verb error with the noun `tool`

#### Scenario: MCP command parses with canonical Proton ID
- **WHEN** a caller parses the command path `mcp`
- **THEN** the result is `Mcp` with CLI path `mcp` and Proton ID `mission-control.mcp`

### Requirement: Shared app commands
The contracts SHALL give one typed definition of each command and event that the server and the UI exchange, including workspace inspection and mutation, intent, dictionary, SDLC, product inspection, authoring, and lifecycle, and comments commands plus the `workspaces_changed` event.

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

## ADDED Requirements

### Requirement: Product authoring and lifecycle command contracts
The contracts SHALL define typed DTOs and constructor-wrapper JSON codecs for `preview_product_draft`, `save_product_resource`, `archive_product_resource`, `restore_product_resource`, `bin_product_resource`, and `purge_product_trash`, and SHALL decode legacy `ProductsReport`, `DeclaredProduct`, and `DeclaredComponent` JSON payloads that omit the new optional fields.

#### Scenario: Authoring and lifecycle payloads round-trip with union encoding
- **WHEN** a client encodes `SaveProductResourceRequest`, `ArchiveProductResourceRequest`, `RestoreProductResourceRequest`, `BinProductResourceRequest`, `PurgeProductTrashRequest`, and each variant of `ProductMutationReply` as JSON and the server decodes them
- **THEN** every decoded value equals its original value and every union uses constructor-wrapper or bare string encoding with no `"kind"` or `"type"` discriminator field

#### Scenario: Legacy ProductsReport JSON decodes with empty defaults
- **WHEN** a client decodes a `ProductsReport` JSON payload from an older server that omits `archived_products`, `archived_components`, `trashed_items`, `writable_bundles`, and `document_fingerprint`
- **THEN** decoding succeeds with empty lists for the new arrays and `None` for `document_fingerprint`
