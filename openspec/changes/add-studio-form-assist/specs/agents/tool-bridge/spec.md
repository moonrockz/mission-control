# Spec Delta

## ADDED Requirements

### Requirement: Product form assistance across hosted modes
WHEN a registered workspace starts a read-only form turn, the server SHALL supply the same bounded evidence and answer contract in each permitted hosted mode, enforce the existing workspace and policy limits and accept a final answer only through form verification.

#### Scenario: Restricted agent without MCP
- **WHEN** MCP is off and the agent has no shell or filesystem tools
- **THEN** the agent receives the packet over standard input and can return a form answer in the final envelope's `final_structured_json` string with `final_answer` null and an empty call list
- **AND** a requested write is denied even if it names the bound product

#### Scenario: Only a complete bridge answer qualifies
- **WHEN** a restricted provider returns bare form JSON, competing answer channels, a malformed envelope or an invalid structured string
- **THEN** the server rejects the answer before converting the turn to a completed result, even if the text alone would parse

#### Scenario: Private form input
- **WHEN** the provider launches in either mode or automatic fallback repeats the request
- **THEN** form content, user instructions and evidence reach the provider through standard input and are absent from process arguments, environment variables and schema files

#### Scenario: MCP attachment
- **WHEN** MCP connects or automatic attachment falls back to the hosted JSON bridge
- **THEN** the same form answer is subject to the same field and preview checks in either mode
- **AND** failed required attachment terminates the turn without suggestions

#### Scenario: An invalid answer cannot become a trusted result
- **WHEN** the designated answer is malformed, oversized or absent, even if another text fragment looks like a valid form result
- **THEN** the turn exposes no reviewable suggestions and the caller receives a diagnostic
