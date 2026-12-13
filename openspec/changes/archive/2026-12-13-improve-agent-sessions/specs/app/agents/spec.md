## ADDED Requirements

### Requirement: Hosted session orientation
WHEN preparing a hosted turn, the server SHALL supply deterministic Mission Control system context within the available byte budget, including project, workspace, available branch and workflow, action, mutation policy, supplied focus and pointers to permitted tools and project guidance as space permits.

#### Scenario: General session without advisory paths
- **WHEN** Claude or Codex receives a general turn with room for orientation and no advisory paths
- **THEN** it receives workspace orientation and guidance matching the actual tool transport

#### Scenario: Launch from a view
- **WHEN** a client supplies the optional view_context on a new session and the quoted value fits
- **THEN** the first turn receives the view as quoted data without changing the bound target or permissions
- **AND** older requests without the field still work

#### Scenario: Little space remains
- **WHEN** optional guidance exceeds the remaining UTF-8 byte budget
- **THEN** whole sections are omitted without truncating the user prompt or breaking Unicode
