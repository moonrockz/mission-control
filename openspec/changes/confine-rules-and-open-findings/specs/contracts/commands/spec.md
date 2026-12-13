## ADDED Requirements

### Requirement: Rule selection in the plan
The server SHALL include the effective selection and its layer history in `read_rule_plan`.

#### Scenario: No settings
- **WHEN** no layer sets a scope
- **THEN** the reply indicates all targets and no exclusions

### Requirement: Read workspace source
WHEN an authorized client invokes `read_workspace_source` with a workspace reference and relative file path, the server SHALL return text only for a permitted regular UTF-8 file without NUL inside that workspace, up to the smaller of the workspace text limit and 1048576 bytes. IF access, containment, type, encoding or size checks fail, THEN the server SHALL return a refusal without file contents.

#### Scenario: Outside link
- **WHEN** the path resolves outside the workspace
- **THEN** the server refuses the request without reading the file

#### Scenario: Oversize file
- **WHEN** the file exceeds the limit by one byte
- **THEN** the server returns no partial text
