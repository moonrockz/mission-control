# agents/tool-bridge Specification

## Purpose

Enable hosted Mission Control AI agent sessions to call workspace-pinned, policy-gated Mission Control tools safely in both MCP-enabled environments and MCP-restricted environments (including enterprise managed MCP allowlists and shell-free `--restricted` sessions).

## Requirements

### Requirement: Turn-scoped capability tokens for hosted tool calls
WHEN the server enables MCP for a hosted turn with a registered `WorkspaceRef`, the server SHALL mint an in-memory token (`X-Mission-Control-Tool-Token`) bound to `(SessionId, TurnId, WorkspaceRef, max_effect, max_calls = 32)` (capping `IsolatedWorktree` at `ReadOnly`), SHALL accept it only on `/api/tools/*` for `HostedAndExternal` tools, SHALL pass `--allow-writes` only for `WorkspaceWrite`, SHALL refuse cross-workspace calls with `WorkspaceMismatch`, and SHALL revoke it on turn exit.

#### Scenario: Turn token cannot access admin endpoints, another workspace, or mutations in IsolatedWorktree
- **WHEN** a caller sends `X-Mission-Control-Tool-Token` to `/control/call`, sends a mismatched `WorkspaceRef`, or invokes `add_dictionary_concept` in an `IsolatedWorktree` session
- **THEN** `/control/call` responds with HTTP 403, the mismatched workspace call fails with `WorkspaceMismatch`, and the `IsolatedWorktree` mutation fails with `PolicyDenied` without modifying the base workspace

#### Scenario: Turn token is rejected after turn completion or exceeding 32 calls
- **WHEN** a turn finishes or its token exceeds 32 tool calls and a caller invokes `/api/tools/call`
- **THEN** the expired token receives HTTP 403 and the 33rd call receives `PolicyDenied`

#### Scenario: Hosted MCP and Hosted Non-MCP expose identical tool lists per policy
- **WHEN** the server computes permitted tools for `ReadOnly`, `WorkspaceWrite`, and `IsolatedWorktree` turns in both MCP Mode and Hosted Non-MCP Mode
- **THEN** both modes expose the exact same permitted tool list for each mutation policy

### Requirement: Connected-only MCP attachment detection and fallback
WHEN trusted `[agents] mcp_mode` is `auto` or `required`, the server SHALL require `mission-control` with status `connected` in `system` init as the only valid attachment, SHALL abort an unattached probe via internal `FallbackAbort` (never `TurnCancelled`), and under `auto` SHALL cache the blocked status, record a `DiagnosticNotice`, and run Hosted Non-MCP Mode; under `required` it SHALL fail closed.

#### Scenario: Absent mission-control entry in init under auto mode falls back cleanly
- **WHEN** `mcp_mode = "auto"` and a hosted Claude turn emits `system` init with `mcp_servers: []` and exit code 0
- **THEN** the server aborts the probe without committing `TurnCancelled`, records a `DiagnosticNotice`, caches the blocked status, and completes the turn via Hosted Non-MCP Mode

#### Scenario: Absent mission-control entry under required mode fails closed
- **WHEN** `mcp_mode = "required"` and a hosted turn emits `system` init with `mcp_servers: []`
- **THEN** the server fails the turn with a clear refusal naming MCP attachment failure

### Requirement: Unregistered workspace handling for hosted tools
IF a hosted agent session targets an unregistered folder with no `WorkspaceRef`, THEN the server SHALL mint no workspace tool token, SHALL record a `DiagnosticNotice`, and SHALL run the turn without workspace tools (or fail closed when `mcp_mode` is `required`).

#### Scenario: Unregistered folder runs without tools under auto and refuses under required
- **WHEN** a hosted session starts for an unregistered absolute folder under `mcp_mode = "auto"` and under `mcp_mode = "required"`
- **THEN** `auto` records a diagnostic and runs without workspace tools, while `required` fails closed with a clear refusal

### Requirement: Provider-compatible Hosted Non-MCP batched JSON bridge
WHEN a hosted session runs in Hosted Non-MCP Mode with a `WorkspaceRef`, the server SHALL pass the tool catalog in the user prompt over stdin, SHALL enforce a root-object strict JSON Schema (`kind: "tool_calls" | "final"`, `arguments_json` per call, max 8 calls/round, `Final`-only on round 4), SHALL cap round results at 32 KiB total, SHALL enforce the policy gate in-process, SHALL record `ToolActivityRecorded`, and SHALL aggregate usage across rounds.

#### Scenario: Hosted Non-MCP agent batches two read-only calls over stdin and completes
- **WHEN** a `ReadOnly` hosted turn running with `mcp_mode = "off"` emits `tool_calls` for `list_workspace_dictionary` and `read_scorecard` and then `final` on the resumed turn
- **THEN** the server executes both tools pinned to the bound workspace, records `ToolActivityRecorded` for each, pipes bounded results (<= 32 KiB) over stdin on `--resume`, sums round usage, and completes with `final_answer`

#### Scenario: Hosted Non-MCP bridge refuses mutation call in ReadOnly session
- **WHEN** a `ReadOnly` hosted turn emits `tool_calls` containing `add_dictionary_concept`
- **THEN** the bridge returns `PolicyDenied` for that call without mutating workspace files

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
