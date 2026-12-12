# cli/tool Specification

## Purpose

Provide non-MCP CLI tool mode (`mission-control tool list`, `tool describe`, and `tool call`) aligned with `cli/jsonl-output` so developers, scripts, and shell-capable AI agents can discover, inspect, and invoke Mission Control tools in environments where MCP servers are restricted or unavailable.

## Requirements

### Requirement: CLI tool discovery and schema description
WHEN a user runs `mission-control tool list` or `mission-control tool describe <id>`, the CLI SHALL call `/api/tools/list` or `/api/tools/describe` over the launcher's body-sending client, SHALL filter `list` by `--tag`, `--namespace`, and `--allow-writes` (defaulting to `ReadOnly`), SHALL support `--schema json|ts` on `describe`, and SHALL emit human text or versioned `0.1.0` JSONL records (`tool.summary`, `tool.description`) per `--format text|jsonl`.

#### Scenario: List read-only tools as versioned JSONL
- **WHEN** a user runs `mission-control tool list --format jsonl`
- **THEN** standard output emits one `v: "0.1.0"` `tool.summary` record per exposed `ReadOnly` tool and omits `InternalRpcOnly` and mutation tools

#### Scenario: Describe a tool as JSON Schema or TypeScript
- **WHEN** a user runs `mission-control tool describe read_scorecard --schema json --format jsonl` and `mission-control tool describe read_scorecard --schema ts`
- **THEN** the first emits one `v: "0.1.0"` `tool.description` record with the JSON Schema and the second prints a TypeScript declaration to stdout

### Requirement: CLI tool invocation and stream output
WHEN a user runs `mission-control tool call <id>`, the CLI SHALL read arguments from `--json-arg` or `--stdin` (default `{}`), SHALL resolve `WorkspaceScoped` context from `--workspace` or cwd when omitted, SHALL require `--allow-writes` for `WorkspaceMutation`, SHALL emit text or one `v: "0.1.0"` `tool.result` record on stdout, and SHALL write errors to stderr in `text` mode or as an `error` record on stdout in `jsonl` mode.

#### Scenario: Call a workspace-scoped read-only tool via stdin
- **WHEN** a user pipes `{"path": "README.md"}` into `mission-control tool call read_document_text --stdin --format jsonl` inside a registered project folder
- **THEN** the CLI resolves the current workspace, sends `POST /api/tools/call`, emits one `v: "0.1.0"` `tool.result` record on stdout, and exits with status 0

#### Scenario: Mutation tool requires explicit write opt-in
- **WHEN** a user runs `mission-control tool call add_dictionary_concept --stdin --format jsonl` without `--allow-writes`
- **THEN** the server refuses with `PolicyDenied`, standard output ends with an `error` record naming `PolicyDenied`, and the CLI exits with status 1

### Requirement: Older running server 404 guidance
IF a `mission-control tool` command contacts a running older server that answers plain HTTP 404 on `/api/tools/*`, THEN the CLI SHALL report the CLI version, the running server version, and the `mission-control stop` restart command, and SHALL exit with status 1.

#### Scenario: Older running server returning 404 explains how to restart
- **WHEN** `mission-control tool list` contacts an older running server that answers plain HTTP 404 on `/api/tools/list`
- **THEN** the CLI reports the CLI version, the running server version, and the `mission-control stop` restart command, and exits with status 1
