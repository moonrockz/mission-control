# Spec Delta

## ADDED Requirements

### Requirement: Contextual form sessions
WHEN the user requests Assist form, the UI SHALL use the available provider, model and effort choices with read-only access fixed, keep unrelated conversation drafts intact and require an open product form to start a new request.

#### Scenario: No suitable provider
- **WHEN** the workspace is disconnected, unregistered or has no available provider supporting read-only operation
- **THEN** the UI explains the limitation, sends no start request and keeps manual editing available

#### Scenario: An unsent prompt already exists
- **WHEN** the user starts assistance from Studio and returns to the drawer
- **THEN** the prior selection and unsent prompt remain intact
- **AND** a generic composer cannot dispatch a targetless form action

### Requirement: Form session history and cancellation
WHEN the user views an assist session, the UI SHALL show its workspace-scoped history and status, allow cancellation of a running turn and omit follow-up, file application and historical merge controls.

#### Scenario: Recover after a disconnect
- **WHEN** a session ends during disconnection and the originating form is still open
- **THEN** the UI reconciles the committed result once with the matching pending turn and draft and ignores duplicate events
- **AND** a historical transcript alone cannot put suggestions into a different or reopened form

#### Scenario: Cancel from Sessions
- **WHEN** the user cancels the running assist turn in Sessions
- **THEN** Studio reflects the cancelled outcome without modifying the draft or another session
