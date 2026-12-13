## ADDED Requirements

### Requirement: Recent activity in the active workspace
WHEN a client lists sessions for a workspace, the server SHALL return only sessions for that workspace in descending order of their last event in the global log at the time of the list scan.

#### Scenario: Activity on an older session
- **WHEN** A and B belong to the active workspace, C belongs to another workspace and events occur in order A, B, A, C
- **THEN** the list contains A followed by B exactly once each, including after a restart

### Requirement: Resolve model and effort before submission
WHEN the server receives a new start or follow-up, the server SHALL validate model and effort against the selected provider, use its configured model or CLI default when the model is absent, and refuse unsupported explicit effort before committing a turn. The server SHALL preserve idempotent replay and existing mutation limits.

#### Scenario: Provider no longer offers the effort
- **WHEN** a new request asks for High after the selected model loses that option
- **THEN** the server explains the refusal and starts no turn

#### Scenario: A previous request already succeeded
- **WHEN** the client resends a committed request with its original request ID after provider options change
- **THEN** the server returns the original result without starting another turn

#### Scenario: Custom model with default effort
- **WHEN** the client sends a valid custom model identifier with no effort
- **THEN** the provider receives that identifier and no effort override
