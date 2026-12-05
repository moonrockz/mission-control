## ADDED Requirements

### Requirement: Portable Markdown design schema

The moonrockz-design schema SHALL define a narrative Markdown design and SHALL defer tracker, approval and landing rules to the consuming repository.

#### Scenario: Use the schema in another repository

- **WHEN** a consumer copies the schema directory into its project and selects moonrockz-design
- **THEN** OpenSpec resolves the schema and the design artifact uses `design.md`

#### Scenario: Start a change in Mission Control

- **WHEN** a maintainer starts a new OpenSpec change in Mission Control
- **THEN** the change uses moonrockz-design
