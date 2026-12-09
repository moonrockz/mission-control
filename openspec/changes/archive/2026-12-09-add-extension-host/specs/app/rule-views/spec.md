# Spec Delta

## ADDED Requirements

### Requirement: Extensions of a workspace
The server SHALL read the declarations of the extensions of a workspace only from the committed project configuration files of that workspace, and SHALL treat each of them as a declaration of a project. The server SHALL take the permit `extensions.project` from the program that starts it, and SHALL NOT read the permit from a file of a workspace.

#### Scenario: Workspace that gives the permit to itself
- **WHEN** the committed project configuration of a workspace has `extensions.project = "allow"` and declares `team-notes`, the program that starts the server gives the permit `deny`, and a client invokes `read_rule_plan` for the workspace
- **THEN** the server reads no content of the file of `team-notes`, and the reply has a problem that names `team-notes` and says that it has no permit

#### Scenario: Declaration in a local override file
- **WHEN** only the file `mission-control.local.toml` of a workspace declares `team-notes`
- **THEN** the rule plan of the workspace has no declaration of `team-notes`

#### Scenario: Permit of the user file
- **WHEN** the user file has `extensions.project = "allow"`, a user starts the server with the native release form of the command, and the committed project configuration of a workspace declares and uses `team-notes`
- **THEN** the server loads `team-notes` for the rule plan of that workspace

#### Scenario: Permit of the environment
- **WHEN** `MISSION_CONTROL__EXTENSIONS__PROJECT=allow` is set in the environment of the native release form of `mission-control serve`, the user file does not have the key, and the committed project configuration of a workspace declares and uses `team-notes`
- **THEN** the server loads `team-notes` for the rule plan of that workspace

### Requirement: Bounded read of an extension file
The server SHALL read the bytes of the file of an extension with a bounded read inside the workspace, with the limit of 67108864 bytes, and only WHEN the permit is `allow` and a request has a use of the extension. IF the file is outside the workspace after the symbolic links are resolved, is not a regular file or is larger than the limit, THEN the server SHALL read no content of that file, and the extension SHALL be unavailable with the reason of a refused file.

#### Scenario: Link out of the workspace
- **WHEN** `extensions/team-notes.wasm` is a symbolic link to a file outside the workspace, and the rule plan uses `team-notes`
- **THEN** the server reads no content of that file, and the reply has a problem that names `team-notes` and the path

#### Scenario: Declaration that nothing uses
- **WHEN** the workspace declares `team-notes`, and the rule plan does not use it
- **THEN** the server reads no file for `team-notes`, and the reply has no problem about it

#### Scenario: Bytes that are not text
- **WHEN** the file of `team-notes` has bytes that are not valid UTF-8, as each WebAssembly module has, and the rule plan uses `team-notes`
- **THEN** the host gets bytes whose SHA-256 digest is equal to the digest of the file

### Requirement: Uses of an extension in the server
The server SHALL treat as a use of an extension a rule plan that uses it, and each other use that a requirement of this capability or of the capability `app/resource-views` states.

#### Scenario: Rule plan that uses an extension
- **WHEN** a client invokes `read_rule_plan` for a workspace whose rule plan uses `team-notes`, and the permit is `allow`
- **THEN** the server reads the file of `team-notes` for that request

### Requirement: Extensions of each rule plan read
The server SHALL load the extensions that a rule plan uses again for each rule plan that it makes, and SHALL NOT use the call port of an extension for two rule plans.

#### Scenario: Two rule plans of one workspace
- **WHEN** the server makes the rule plan of one workspace two times, and the guest of `team-notes` counts its calls in its memory
- **THEN** the guest starts its count from zero for each of the two rule plans

#### Scenario: Same findings as the command
- **WHEN** a workspace has two bundles, a rule of the policy root names an extension whose guest adds the number of its earlier calls to each message, and a user runs `mission-control kb validate` and a client reads the findings of the workspace from the server
- **THEN** the two programs give equal findings for each document
