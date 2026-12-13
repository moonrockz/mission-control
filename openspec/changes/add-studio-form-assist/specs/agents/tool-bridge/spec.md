# Spec Delta

## ADDED Requirements

### Requirement: Product form assistance across hosted modes
WHEN a registered workspace starts a read-only form turn, the server SHALL supply the same bounded evidence and answer contract in each permitted hosted mode, enforce the existing workspace and policy limits and accept a final answer only through form verification.

#### Scenario: Restricted agent without MCP
- **WHEN** MCP is off and the agent has no shell or filesystem tools
- **THEN** the agent receives the packet over standard input and can return a form answer in the bridge's `final_answer` string without a tool call
- **AND** a requested write is denied even if it names the bound product

#### Scenario: MCP attachment
- **WHEN** MCP connects or automatic attachment falls back to the hosted JSON bridge
- **THEN** the same form answer is subject to the same field and preview checks in either mode
- **AND** failed required attachment terminates the turn without suggestions

#### Scenario: An invalid answer cannot become a trusted result
- **WHEN** the designated answer is malformed, oversized or absent, even if another text fragment looks like a valid form result
- **THEN** the turn exposes no reviewable suggestions and the caller receives a diagnostic
