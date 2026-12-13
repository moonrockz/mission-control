# Spec Delta

## ADDED Requirements

### Requirement: Product form start and result contract
WHEN a caller uses `start_agent_session` for `AssistForm`, the contracts SHALL carry a versioned product form target with workspace, draft identity and revision, create or edit baseline, visible field values, deliberate clears and requested replacements, and expose a versioned, server-verified outcome on the corresponding completed turn.

#### Scenario: Typed round trip
- **WHEN** a client exchanges a create form or a sparse update with an expected fingerprint and reads the resulting session
- **THEN** all four targets preserve the constructor wrappers, Unicode values, revision, binding and distinctions between unchanged, cleared and requested fields
- **AND** the outcome distinguishes reviewable suggestions with source references, omissions and findings from no suggestions, missing input and refusal

#### Scenario: Old sessions and unsupported versions
- **WHEN** an older request or session lacks form fields
- **THEN** it retains its previous meaning
- **AND** an unsupported form version grants no ability to use a result

### Requirement: Bound assist retries and durable history
WHEN a form start supplies a client request ID, the server SHALL bind retries to the original input, preserve a single logical session across retries and prevent a different input from receiving the original result as its own.

#### Scenario: Connection lost during start
- **WHEN** concurrent identical starts or a retry after restart use the same request ID
- **THEN** they identify the same session and turn without a second provider invocation
- **AND** reusing that ID with another draft revision or requested field set fails

#### Scenario: Reading history
- **WHEN** a caller reads a completed form session after restart
- **THEN** the committed outcome remains associated with the original workspace, session, turn and draft revision
- **AND** neither the full start target nor the assembled evidence packet is stored as the session subject or user prompt

### Requirement: Conditional preview of selected values
WHEN a product preview request carries an assist precondition, the server SHALL require the original workspace binding and unchanged target state before returning a usable preview, with existing behavior preserved for ordinary previews.

#### Scenario: The selected fields change the destination
- **WHEN** a user excludes a proposed title that would have selected another bundle
- **THEN** the precondition applies to the actual selected destination including bundle existence, bootstrap state and document path

#### Scenario: A file changes during review
- **WHEN** the edited file changes or a creation path becomes occupied between the first preview and confirmation
- **THEN** the conditional preview reports a conflict and the user can refresh without changing the draft
