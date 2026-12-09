# Spec Delta

## MODIFIED Requirements

### Requirement: Knowledge settings
The command SHALL read the `kb` section of the configuration. The section SHALL accept the keys `use`, `severity`, `disable`, `overridable`, `trust_lower_facts`, `weight` and `extensions`. IF the section has another key, THEN the command SHALL report a finding that names the key and its file.

#### Scenario: Misspelled key
- **WHEN** the project file has the key `kb.sevrity`
- **THEN** the command reports a finding that names `kb.sevrity` and the project file

#### Scenario: Permit key is a known key
- **WHEN** the project file has `kb.trust_lower_facts = ["requirement-needs-scenario"]`
- **THEN** the command reports no finding about an unknown key

#### Scenario: Weight of a rule
- **WHEN** the project file has `kb.weight` with the entry `requirement-scenario-limit` and the value `0.5`
- **THEN** the policy root sets the weight of `requirement-scenario-limit` to 0.5

#### Scenario: Extensions key is a known key
- **WHEN** the project file has the table `kb.extensions.team-notes` with `file = "extensions/team-notes.wasm"`
- **THEN** the command reports no finding about an unknown key

## ADDED Requirements

### Requirement: Extension declarations
The command SHALL read each table `kb.extensions.<name>` of the configuration as the declaration of one extension. A declaration SHALL have the key `file`, and can have the keys `sha256`, `memory_mib`, `instructions` and `deadline_ms`. IF a name is not an extension name, or a declaration has no `file`, a key that this capability does not define or a value that is not valid, THEN the command SHALL report a finding that names the key and its file, and SHALL NOT use that declaration.

#### Scenario: Declaration with limits
- **WHEN** the project file has `kb.extensions.team-notes` with `file = "extensions/team-notes.wasm"`, `memory_mib = 128` and `deadline_ms = 5000`
- **THEN** the configuration has the extension `team-notes` with the limits 128 MiB of memory, 500000000 instructions and 5000 milliseconds

#### Scenario: Name that is not an extension name
- **WHEN** the project file has the table `kb.extensions.Team_Notes`
- **THEN** the command reports a finding that names `kb.extensions.Team_Notes` and the project file, and the configuration has no extension from that table

#### Scenario: Digest that is not a digest
- **WHEN** the declaration of `team-notes` has `sha256 = "abc"`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.sha256`, and the configuration has no extension `team-notes`

#### Scenario: Limit outside its range
- **WHEN** the declaration of `team-notes` has `memory_mib = 4096`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.memory_mib`, and the configuration has no extension `team-notes`

#### Scenario: Unknown key in a declaration
- **WHEN** the declaration of `team-notes` has the key `network`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.network`, and the configuration has no extension `team-notes`

### Requirement: Places that cannot declare an extension
The command SHALL NOT read `kb.extensions` from environment variables or from a command-line argument. IF the key `x-mission-control` of a bundle has the key `extensions`, THEN the command SHALL report a finding that names the key and SHALL declare no extension from it.

#### Scenario: Environment variable
- **WHEN** `MISSION_CONTROL__KB__EXTENSIONS__EVIL__FILE=/tmp/evil.wasm` is set in the environment and a user runs `mission-control config show`
- **THEN** the output has no `kb.extensions.evil`

#### Scenario: Key in a bundle
- **WHEN** the root `index.md` of the bundle `team-x` has `x-mission-control: { extensions: { team-notes: { file: notes.wasm } } }`
- **THEN** the command reports a finding that names `x-mission-control.extensions`, and the configuration has no extension from the bundle

### Requirement: Declaration of a project
The command SHALL treat the declaration of an extension as a declaration of a project WHEN a project file or a local override file sets one or more keys of that declaration. The command SHALL treat each other declaration as a trusted declaration.

#### Scenario: Project file changes the file of a user declaration
- **WHEN** the user file declares `team-notes` with the file `/opt/ext/team-notes.wasm`, and the project file sets `kb.extensions.team-notes.file` to `other.wasm`
- **THEN** the declaration of `team-notes` is a declaration of a project

#### Scenario: Declaration of the user file only
- **WHEN** only the user file has keys of `kb.extensions.team-notes`
- **THEN** the declaration of `team-notes` is a trusted declaration

### Requirement: Permit for the extensions of a project
The command SHALL read the key `extensions.project`, with the values `allow` and `deny`, only from the system file, from the user file and from the environment, and SHALL use `deny` when no such place sets it. WHILE the permit is `deny`, the command SHALL read no file of a declaration of a project and SHALL give each such extension the reason that it has no permit. IF the key has another value, THEN the command SHALL print a warning that names the key and its place and SHALL use `deny`.

#### Scenario: Cloned repository without the permit
- **WHEN** a cloned repository declares `team-notes` in its `mission-control.toml` and uses it, the user file does not have `extensions.project`, and a user runs `mission-control kb validate` in the repository
- **THEN** the command reads no content of the file of `team-notes`, and reports that `team-notes` is unavailable because the user configuration does not have the permit `extensions.project`

#### Scenario: Permit of the user file
- **WHEN** the user file has `extensions.project = "allow"` and a user runs the native release form of the command in the same repository
- **THEN** the command loads `team-notes`

#### Scenario: Permit of the environment
- **WHEN** `MISSION_CONTROL__EXTENSIONS__PROJECT=allow` is set in the environment of a CI job and the user file does not have the key
- **THEN** the command loads `team-notes`

#### Scenario: Trusted declaration without the permit
- **WHEN** only the user file declares `team-notes`, and no place sets `extensions.project`
- **THEN** the command loads `team-notes`

#### Scenario: Wrong value
- **WHEN** the user file has `extensions.project = "yes"`
- **THEN** the command prints a warning that names `extensions.project` and the user file, and the permit is `deny`

### Requirement: Files that can set the permit
IF a project file or a local override file has the section `extensions`, THEN the command SHALL ignore the section there and SHALL print a warning that names that file and the user file.

#### Scenario: Repository that gives the permit to itself
- **WHEN** a cloned repository has a `mission-control.toml` with `extensions.project = "allow"` and declares `team-notes`, and the user file does not have the key
- **THEN** the permit is `deny`, the command reads no content of the file of `team-notes`, and the command prints a warning that names the file of the repository and the user `mission-control.toml` file

#### Scenario: Local override
- **WHEN** the file `mission-control.local.toml` of a project has `extensions.project = "allow"`
- **THEN** the command ignores the setting and prints the warning

### Requirement: File of an extension
The command SHALL resolve a relative `file` of a declaration from the folder from which it resolves a rule pack of `kb.use` of the same configuration file. IF a declaration of a project has an absolute `file`, or the real path of its file is outside the root folder of the project, THEN the command SHALL read no content of the file and SHALL give the extension the reason of a refused file.

#### Scenario: File outside the project
- **WHEN** the project file declares `team-notes` with `file = "../shared/team-notes.wasm"`, or with a symbolic link to a file outside the project, and the plan uses `team-notes`
- **THEN** the command reads no content of that file, and `team-notes` is unavailable with a reason that names the path

#### Scenario: Absolute path in a project file
- **WHEN** the project file declares `team-notes` with `file = "/opt/ext/team-notes.wasm"`
- **THEN** the command reads no content of that file, and `team-notes` is unavailable with a reason that names the path

#### Scenario: Absolute path in the user file
- **WHEN** the user file declares `team-notes` with `file = "/opt/ext/team-notes.wasm"`, and the plan uses `team-notes`
- **THEN** the command reads that file

### Requirement: File of an extension that the command does not read
IF the file of a declaration is absent, is not a regular file or has more than 67108864 bytes, THEN the command SHALL read no content of it and SHALL give the extension the reason of a refused file, which names the path and the cause.

#### Scenario: File that is too large
- **WHEN** the file of `team-notes` has 67108865 bytes
- **THEN** the command reads no content of the file, and `team-notes` is unavailable with a reason that names the size and the limit

#### Scenario: File that is absent
- **WHEN** the project file declares `team-notes` with `file = "extensions/team-notes.wasm"`, no such file exists, and the plan uses `team-notes`
- **THEN** `team-notes` is unavailable with a reason that names the path and says that the file is absent

#### Scenario: Folder in place of a file
- **WHEN** `extensions/team-notes.wasm` is a folder
- **THEN** the command reads no content of it, and `team-notes` is unavailable with a reason that names the path

### Requirement: Extensions that the command loads
The command SHALL read the file of an extension and SHALL load the extension only WHEN the rule plan of the run uses the extension. The command SHALL load each extension that a run uses one time for that run.

#### Scenario: Declaration that nothing uses
- **WHEN** the project file declares `team-notes` with a file that is absent, and the rule plan does not use `team-notes`
- **THEN** the command reads no file for `team-notes` and reports no finding about it

#### Scenario: Extension that two bundles use
- **WHEN** the rule plan uses `team-notes` for the documents of two bundles
- **THEN** the command reads the file of `team-notes` one time and loads the module one time
