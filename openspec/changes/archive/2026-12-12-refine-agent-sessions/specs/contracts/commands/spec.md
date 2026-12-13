## ADDED Requirements

### Requirement: Session labels for history
The contracts SHALL allow a session summary to carry an optional short target label that identifies a file, finding or dictionary graph without including prompt text.

#### Scenario: Existing summary
- **WHEN** a client reads a session summary without a target label
- **THEN** the client can still display the action and session identifier

### Requirement: Optional model and effort choices
The contracts SHALL accept optional model and effort overrides on both `start_agent_session` and `send_agent_turn`, treat absent or null overrides as defaults and reject malformed choices. The contracts SHALL allow provider replies to supply model suggestions with supported effort levels and the levels for the provider default.

#### Scenario: Older clients and providers
- **WHEN** a decoder receives a start request with only a model override, a follow-up without overrides or a provider reply without options
- **THEN** the start keeps its model, the follow-up uses defaults and the provider offers no explicit effort levels

#### Scenario: Round trip and reject unknown input
- **WHEN** the codecs run on native, JS, wasm and wasm-gc
- **THEN** model identifiers and the effort values `Low`, `Medium` and `High` round trip on both requests and in provider options
- **AND** a request with an unknown effort value fails to decode
