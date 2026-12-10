# Spec Delta

## MODIFIED Requirements

### Requirement: Install a project-local extension
WHEN a user installs html-design or moonrockz-design, the extension tool SHALL write the versioned schema, templates, license records and ownership lock into the selected repository, and the lock SHALL record format 2, the installed schema in `extension`, the tool module `moonrockz/mission-control-tools` and the tool version that wrote it.

#### Scenario: Fresh repository
- **WHEN** a user installs the bundle into a directory without OpenSpec
- **THEN** the project default schema is html-design and the schema files are present

#### Scenario: Lock records the tool
- **WHEN** mission-control-tools 0.1.0 installs the bundle
- **THEN** the lock has `"format": 2`, `"tool": "moonrockz/mission-control-tools"`, `"version": "0.1.0"` and one digest for each of the seven managed files

#### Scenario: Lock records the Markdown schema
- **WHEN** mission-control-tools 0.3.0 installs moonrockz-design
- **THEN** the lock has `"format": 2`, `"extension": "moonrockz-design"`, `"tool": "moonrockz/mission-control-tools"`, `"version": "0.3.0"` and one digest for each of the seven managed files of moonrockz-design

#### Scenario: html-design lock bytes stay the same
- **WHEN** mission-control-tools 0.3.0 installs html-design in a repository that mission-control-tools 0.2.0 installed
- **THEN** the new lock differs from the old lock only in the version value

### Requirement: Managed file set
The html-design bundle SHALL manage only `schema.yaml`, the four templates, `LICENSE` and `NOTICE` under `openspec/schemas/html-design/`, the moonrockz-design bundle SHALL manage only `schema.yaml`, the four templates, `LICENSE` and `NOTICE` under `openspec/schemas/moonrockz-design/`, and neither bundle SHALL manage a task script or a test feature in the consumer.

#### Scenario: Install into a fresh repository
- **WHEN** a user installs the bundle
- **THEN** the repository has no `scripts/openspec-ext.mbtx` and no `scripts/features/openspec_ext.feature`

#### Scenario: Files of the Markdown schema
- **WHEN** a user installs moonrockz-design
- **THEN** the lock records `schema.yaml`, `templates/design.md`, `templates/proposal.md`, `templates/spec.md`, `templates/tasks.md`, `LICENSE` and `NOTICE` under `openspec/schemas/moonrockz-design/`, and no other file

### Requirement: Portable Markdown design schema
The moonrockz-design schema SHALL define a narrative Markdown design and SHALL defer tracker, approval and landing rules to the consuming repository.

#### Scenario: Use the schema in another repository
- **WHEN** a consumer copies the schema directory into its project and selects moonrockz-design
- **THEN** OpenSpec resolves the schema and the design artifact uses `design.md`

#### Scenario: Install the schema with the tools CLI
- **WHEN** a consumer runs `mission-control-tools openspec install --schema moonrockz-design`
- **THEN** OpenSpec resolves the schema, the design artifact uses `design.md`, and `mission-control-tools openspec check --bundle` exits with 0

#### Scenario: Start a change in Mission Control
- **WHEN** a maintainer starts a new OpenSpec change in Mission Control
- **THEN** the change uses moonrockz-design

## ADDED Requirements

### Requirement: Same bytes as the source schema
The moonrockz-design bundle in the tools binary SHALL have the same bytes as the files under `openspec/schemas/moonrockz-design/` of the commit that built the binary.

#### Scenario: Schema text changes in Mission Control
- **WHEN** a maintainer changes `openspec/schemas/moonrockz-design/schema.yaml` and does not regenerate the embedded bundle
- **THEN** `mise run validate` fails and names the generated file
