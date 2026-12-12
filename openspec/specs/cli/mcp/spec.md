# cli/mcp Specification

## Purpose

Provide an opt-in stdio-to-loopback Model Context Protocol (MCP) adapter (`mission-control mcp`) over the canonical Mission Control tool registry so external MCP clients and isolated hosted agent turns can discover and call policy-gated tools without adding a second listening port or duplicating server state.

## Requirements

### Requirement: Stdio JSON-RPC 2.0 MCP server over loopback tool dispatch
WHEN a client starts `mission-control mcp`, the CLI SHALL serve newline-delimited JSON-RPC 2.0 MCP messages on standard input and output (`initialize`, `notifications/initialized`, `ping`, `tools/list`, and `tools/call`), SHALL return `-32601` for unknown methods (such as `server/discover`), SHALL forward tool calls to `/api/tools/*`, SHALL write diagnostics only to stderr, and SHALL enforce a 1 MiB per-line frame limit.

#### Scenario: MCP initialize and tools/list return read-only exposed tools
- **WHEN** an MCP client sends `initialize`, `notifications/initialized`, and `tools/list` to `mission-control mcp` with default flags
- **THEN** standard output emits valid JSON-RPC responses advertising `tools` capability and listing only `ReadOnly` external/hosted tools with `"type": "object"` input schemas

#### Scenario: Unknown method and malformed JSON-RPC line do not crash the adapter
- **WHEN** an MCP client sends `server/discover` before `initialize`, followed by invalid JSON, followed by `ping`
- **THEN** the adapter returns JSON-RPC `-32601` for `server/discover`, `-32700` for the invalid JSON line, and `{}` for `ping`

### Requirement: Fail-closed mutation gating and progressive discovery mode
The `mission-control mcp` adapter SHALL default to `ReadOnly` tools (`allow_writes = false`) and SHALL permit `WorkspaceMutation` tools only when started with `--allow-writes`, SHALL never expose `InternalRpcOnly` or `DestructiveMutation` tools, and WHEN started with `--progressive` SHALL expose only `mc_tool_search`, `mc_tool_describe`, and `mc_tool_call`.

#### Scenario: Mutation call refused without --allow-writes
- **WHEN** an MCP client invokes `tools/call` for `add_dictionary_concept` against `mission-control mcp` without `--allow-writes`
- **THEN** the adapter returns an MCP tool result with `isError: true` and structured error code `PolicyDenied`

#### Scenario: Progressive mode advertises three discovery tools
- **WHEN** an MCP client calls `tools/list` against `mission-control mcp --progressive`
- **THEN** the returned tool list contains exactly `mc_tool_search`, `mc_tool_describe`, and `mc_tool_call`

### Requirement: Hosted turn-token authentication mode
WHEN `mission-control mcp` runs with `--hosted-token-env <VAR>` and `--server-url <URL>`, the adapter SHALL reject any non-loopback server URL, SHALL read the turn-scoped token from the named environment variable rather than command-line arguments, and SHALL authenticate requests solely with `X-Mission-Control-Tool-Token`.

#### Scenario: Non-loopback server URL is refused
- **WHEN** a caller launches `mission-control mcp --hosted-token-env MC_TOKEN --server-url http://example.com:8080`
- **THEN** the process exits non-zero with an error on stderr and makes no network request
