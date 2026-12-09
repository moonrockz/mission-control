# Spec Delta

## ADDED Requirements

### Requirement: Authoring CLI paths and backward-compatible start request
The contracts SHALL add `agent actions` (`mission-control.agent.actions`) and `agent apply` (`mission-control.agent.apply`) to the command tree, and SHALL extend `StartAgentSessionRequest` with optional `action` and `target` (`AgentActionTarget` including server-resolvable `FindingRef`) fields that default to `General` and `Workspace` when decoding Wave A requests or session logs.

#### Scenario: Wave A start request decodes with default General action
- **WHEN** a decoder reads a JSON `StartAgentSessionRequest` produced by Wave A without `action` or `target` fields
- **THEN** decoding succeeds with `action = General` and `target = Workspace`

#### Scenario: Authoring CLI command paths parse to typed commands
- **WHEN** a caller parses `agent actions` and `agent apply`
- **THEN** they parse to `AgentActions` (`mission-control.agent.actions`) and `AgentApply` (`mission-control.agent.apply`)

### Requirement: Authoring action RPCs, typed apply reply, and proposal lifecycle events
The contracts SHALL define `list_agent_actions`, `apply_agent_proposal`, typed `ApplyAgentProposalReply` (`Applied`, `StaleConflict`, `BlockedByVerification`, `AlreadyApplied`, `NotFound`, `OutOfScope`), four-target authoring DTOs (including `FindingRef` and exact string-encoded decimal `ScoreDelta`), and `(turn_id, proposal_id)`-scoped `VerificationAttached`, `ProposalApplyStarted`, and `ProposalApplied` wire events using constructor-wrapper union encoding.

#### Scenario: Proposal lifecycle events and typed ApplyAgentProposalReply round-trip through JSON
- **WHEN** the server encodes `VerificationAttached` (with `turn_id`, `proposal_id`, and `ScoreDelta` `before = "92.5"`, `after = "93.75"`, `delta = "1.25"`), `ProposalApplied`, and each `ApplyAgentProposalReply` variant (`Applied`, `StaleConflict`, `BlockedByVerification`, `OutOfScope`) as JSON and a client decodes them
- **THEN** every decoded value equals the server value with exact decimal precision preserved and constructor-wrapper union encoding
