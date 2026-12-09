# Spec Delta

## MODIFIED Requirements

### Requirement: Pure view function of the server
The server SHALL make each resource view with one pure function that takes the text of a document and a prepared context: the subject, the provider registry, the classifiers with their origins, the project lexicon and the facts of the caller. The pure function SHALL read no file. The server SHALL call that function for `read_resource_view`, and for each other operation of the server that needs the view of a text that the operation already has.

#### Scenario: Function without a workspace folder
- **WHEN** a test gives the function the text of a spec delta and a context without a project lexicon, and no workspace folder exists
- **THEN** the function gives the view of that text, with the fingerprint of that text

#### Scenario: Same text and same context
- **WHEN** a caller gives the function the same text and the same context two times, and each provider of the context gives equal outlines for equal texts
- **THEN** the two views are equal

#### Scenario: Context with the provider of an extension
- **WHEN** a test gives the function the text `Fixes\nNo crash on start.`, the subject `releases/1.4.tnote` and a context whose provider registry has a provider for `tnote` that a test double answers, and no workspace folder exists
- **THEN** the function gives a view with a section `Fixes` and a paragraph inside it

### Requirement: Bounded reads for a resource view
The server SHALL read each file that it needs for a resource view, which is the document, the project lexicon `openspec/ears.yaml`, the binding log and the file of the extension that is the structure provider of the document, with a read that checks that the real path of the file is in the workspace and that the file is not larger than the limit of that read, before it reads the content.

#### Scenario: Lexicon that is a link out of the workspace
- **WHEN** `openspec/ears.yaml` is a symbolic link to a file outside the workspace, and a client invokes `read_resource_view` for a specification
- **THEN** the server reads no content of that file, and the reply has a problem that names `openspec/ears.yaml`

#### Scenario: Module that is a link out of the workspace
- **WHEN** `extensions/team-notes.wasm` is a symbolic link to a file outside the workspace, the permit is `allow`, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the server reads no content of that file, and the reply has no part and one problem of the kind no outline that names `team-notes` and the path

## ADDED Requirements

### Requirement: Structure providers of a workspace
The server SHALL make the view of a document with the provider registry of its workspace: the Markdown provider and the structure provider of each extension that the committed project configuration files of the workspace declare with a structure declaration. A request for the view of a document whose provider in that registry is the provider of an extension SHALL be a use of that extension, and the server SHALL read the file of an extension for a view only for such a request.

#### Scenario: View of a release note
- **WHEN** the committed project configuration of a workspace declares `team-notes` as the structure provider for `tnote`, the user file has `extensions.project = "allow"`, the server is the server of the native release form of the command, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the reply has the section `Fixes` and its paragraph as parts, and no problem

#### Scenario: Classifier of the rule plan on a part of the extension
- **WHEN** the same workspace names a rule pack with a classifier rule that gives the fact `type: Fix` to each paragraph, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the paragraph part of the reply has the fact `type: Fix` with the origin of the policy root

#### Scenario: Markdown document of the same workspace
- **WHEN** a client invokes `read_resource_view` for `docs/guide.md` in that workspace
- **THEN** the server reads no content of the file of `team-notes`, and the reply has the outline of the Markdown provider

#### Scenario: Markdown document and a declaration that names the extension of Markdown
- **WHEN** the structure declaration of `team-notes` names the file extensions `tnote` and `md`, the permit is `allow`, and a client invokes `read_resource_view` for `docs/guide.md`
- **THEN** the server reads no content of the file of `team-notes`, and the reply has the outline of the Markdown provider and no problem

#### Scenario: Structure declaration in a local override file
- **WHEN** only the file `mission-control.local.toml` of a workspace has the structure declaration of `team-notes` for `tnote`, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the server reads no content of the file of `team-notes`, and the reply has no part and no problem

### Requirement: Call port of a view request
The server SHALL use a new call port of an extension for each request for a view, and SHALL NOT use that call port for a different request.

#### Scenario: Guest that counts its calls
- **WHEN** the guest of `team-notes` adds the number of its earlier calls to the title of each section, and a client invokes `read_resource_view` for `releases/1.4.tnote` two times with no change of the file
- **THEN** the two replies have equal parts and equal titles

### Requirement: Document whose extension gives no outline
IF the structure provider of an extension returns an error for a document, THEN the server SHALL reply with a view without parts and with a problem of the kind no outline, which names the extension and the cause, and SHALL NOT refuse the command.

#### Scenario: Workspace without the permit
- **WHEN** the program that starts the server gives the permit `deny`, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the server reads no content of the file of `team-notes`, and the reply has no part and one problem of the kind no outline that names `team-notes` and the permit `extensions.project`

#### Scenario: Server without a host
- **WHEN** the server is the server of the wasm form of the command, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the reply has no part and one problem of the kind no outline that names `team-notes` and says that the program has no host

#### Scenario: Text that the extension refuses
- **WHEN** the guest of `team-notes` reports the error `line 3: no heading` for `releases/1.5.tnote`
- **THEN** the reply has no part and one problem of the kind no outline that names `team-notes` and `line 3: no heading`, and a later request for `releases/1.4.tnote` has its parts

### Requirement: Document of a refused structure declaration
IF no provider of the registry of a workspace has the file extension of a document, and a structure declaration that the registry refused names that file extension, THEN the server SHALL reply with a view without parts and with a problem of the kind no outline, which names the extension of that declaration and the reason of the refusal.

#### Scenario: Declaration that also names the extension of Markdown
- **WHEN** the structure declaration of `team-notes` names the file extensions `tnote` and `md`, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the server reads no content of the file of `team-notes`, and the reply has no part and one problem of the kind no outline that names `team-notes`, `md` and the Markdown provider

#### Scenario: File of a format that no declaration names
- **WHEN** no structure declaration of the workspace names `csv`, and a client invokes `read_resource_view` for `data/table.csv`
- **THEN** the reply has no part and no problem
