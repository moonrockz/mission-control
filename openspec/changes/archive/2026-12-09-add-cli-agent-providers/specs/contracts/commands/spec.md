# Spec Delta

## ADDED Requirements

### Requirement: Agent CLI command tree
The contracts SHALL include the `agent` noun in the command tree with the verbs `agent providers`, `agent start`, `agent send`, `agent sessions`, `agent show`, and `agent cancel`, mapping to Proton IDs `mission-control.agent.providers`, `mission-control.agent.start`, `mission-control.agent.send`, `mission-control.agent.sessions`, `mission-control.agent.show`, and `mission-control.agent.cancel`.

#### Scenario: Agent command paths parse to typed commands
- **WHEN** a caller parses `agent providers`, `agent start`, `agent send`, `agent sessions`, `agent show`, and `agent cancel`
- **THEN** each path parses to its typed `Agent` command variant with CLI path `agent <verb>` and Proton ID `mission-control.agent.<verb>`

### Requirement: Agent session contract commands, watermarks, and events
The contracts SHALL define typed commands `list_agent_providers` (with `effective_allowed_mutations`), `list_agent_sessions`, `read_agent_session` (with `last_committed_sequence`), `start_agent_session` and `send_agent_turn` (with optional `client_request_id` and `start_sequence`), and `cancel_agent_session`, plus the `agent_session_event` event, using constructor-wrapper union encoding on all four targets.

#### Scenario: Agent session DTOs and watermarked replies round-trip through JSON
- **WHEN** the server encodes `AgentProviderStatus` (with `effective_allowed_mutations`), `AgentSessionSummary`, `AgentSessionDetail` (with `last_committed_sequence`), `StartAgentSessionRequest` (with `client_request_id`), `SendAgentTurnRequest`, and `AgentSessionEvent` as JSON and a client decodes them
- **THEN** every decoded value equals the original value and no union uses `"kind"` or `"type"` discriminator fields

### Requirement: Versioned agent CLI JSONL wire contract
The contracts SHALL define four-target codecs for the `v: "0.1.0"` agent CLI JSONL records (`agent.provider`, `agent.session`, `agent.event`, `agent.turn.result`, `agent.error`) using constructor-wrapper payload union encoding, preserving non-ASCII text and embedded newlines, and mapping terminal statuses (`Completed`, `Failed`, `Cancelled`, `Interrupted`) to deterministic CLI exit codes.

#### Scenario: Independent literal JSONL fixtures decode identically across all targets
- **WHEN** a test decodes literal `v: "0.1.0"` JSONL fixtures containing non-ASCII text, embedded newlines, cancellation, unknown record types, and a stream truncated before `agent.turn.result`
- **THEN** all known fixtures decode to the exact expected typed records on `wasm`, `wasm-gc`, `js`, and `native`, unknown records are handled cleanly, and truncation without `agent.turn.result` is reported as an incomplete stream error
