# Spec Delta

## ADDED Requirements

### Requirement: Structure declaration of an extension
The command SHALL accept the key `structure` in the declaration of an extension, with the key `media_type`, which has one media type, and the key `file_extensions`, which has a list of one or more file extensions of ASCII letters and digits with no dot. IF the key `structure` has no `media_type`, has no `file_extensions`, has another key or has a value that is not valid, THEN the command SHALL report a finding that names the key and its file, and SHALL NOT use the declaration of that extension.

#### Scenario: Valid structure declaration
- **WHEN** the project file has `kb.extensions.team-notes` with `file = "extensions/team-notes.wasm"` and `structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }`
- **THEN** the configuration has the extension `team-notes` as the structure provider of `text/x-team-notes` for the file extension `tnote`

#### Scenario: File extension with a dot
- **WHEN** the structure declaration of `team-notes` has `file_extensions = [".tnote"]`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.structure.file_extensions` and the project file, and the configuration has no extension `team-notes`

#### Scenario: Empty list of file extensions
- **WHEN** the structure declaration of `team-notes` has `file_extensions = []`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.structure.file_extensions`, and the configuration has no extension `team-notes`

#### Scenario: Structure key in a bundle
- **WHEN** the root `index.md` of the bundle `team-x` has `x-mission-control: { extensions: { team-notes: { file: notes.wasm, structure: { media_type: text/x-team-notes, file_extensions: [tnote] } } } }`
- **THEN** the command reports a finding that names `x-mission-control.extensions`, and no structure provider comes from the bundle

### Requirement: Files that can make an extension a structure provider
The command SHALL use the key `structure` of a declaration only from a project file. IF the system file, the user file or the local override file has the key `structure` in a declaration, THEN the command SHALL report a finding that names the key and its file and says that the key has an effect only in a project file, and SHALL use no structure provider from that key.

#### Scenario: Structure key in the user file
- **WHEN** the user file has `kb.extensions.team-notes` with `file = "/opt/ext/team-notes.wasm"` and `structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.structure` and the user file, and the configuration has the extension `team-notes` with no structure provider

#### Scenario: Structure key in the local override file
- **WHEN** the project file declares `team-notes` with a file, and the file `mission-control.local.toml` sets `kb.extensions.team-notes.structure`
- **THEN** the command reports a finding that names the key and the local override file, and `team-notes` is the structure provider of no media type

### Requirement: Structure key of a declaration with its file outside the project
IF a project file has the key `structure` of a declaration and the last file that sets the key `file` of that declaration is the system file or the user file, THEN the command SHALL report a finding that names the key `structure` and the file of the key `file`, and SHALL use no structure provider from that key.

#### Scenario: Structure key in a project file and the key file in the user file
- **WHEN** the user file has `kb.extensions.team-notes` with `file = "/opt/ext/team-notes.wasm"`, and the project file has `kb.extensions.team-notes` with only `structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.structure` and the user file, and `team-notes` is the structure provider of no media type

### Requirement: Structure declaration that names a taken media type or file extension
IF the structure declaration of an extension names a media type or a file extension, in ASCII lower case, that the Markdown provider names or that the structure declaration of an extension with an earlier name names, THEN the command SHALL report a finding that names the key, the value and the provider that has it, and SHALL use no structure provider of that extension. The command SHALL compare only the structure declarations of the project files.

#### Scenario: Extension that asks for Markdown files
- **WHEN** the structure declaration of `team-notes` has `media_type = "text/markdown"` or has `file_extensions = ["MD"]`
- **THEN** the command reports a finding that names the key, the value and the Markdown provider, and each Markdown file keeps the outline of the Markdown provider

#### Scenario: Two extensions for one file extension
- **WHEN** the structure declarations of `alpha-notes` and `team-notes` in the project file each name the file extension `tnote`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.structure.file_extensions`, `tnote` and `alpha-notes`, and `alpha-notes` is the structure provider for `tnote`

#### Scenario: Earlier name in the user file
- **WHEN** the user file has a structure declaration of `alpha-notes` for `tnote`, and the project file has a structure declaration of `team-notes` for `tnote`
- **THEN** the command reports the finding for the key of the user file, reports no finding that `tnote` is taken, and `team-notes` is the structure provider for `tnote`

### Requirement: Structure declarations in validation
The command SHALL treat a structure declaration as no use of its extension, and SHALL call no structure provider of an extension. WHILE each document of a validation is a Markdown file of a bundle, the command SHALL read no file of an extension for its structure declaration.

#### Scenario: Validation of a project with a structure declaration
- **WHEN** the project file declares `team-notes` as the structure provider for `tnote`, the project has the file `releases/1.4.tnote`, and a user runs `mission-control kb validate`
- **THEN** the command reads no content of the file of `team-notes`, and reports no finding about `team-notes` or about `releases/1.4.tnote`
