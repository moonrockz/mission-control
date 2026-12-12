# app/tool-dispatch Specification

## Purpose

Serve policy-gated tool discovery, schema inspection, and structured tool invocation over authenticated loopback HTTP JSON body endpoints handled in the server's front-door listener and backed by the canonical command handlers.

## Requirements

### Requirement: Authenticated front-door JSON body tool endpoints
The server SHALL intercept `POST /api/tools/list`, `POST /api/tools/describe`, and `POST /api/tools/call` in its front-door loopback listener, SHALL enforce same-site and authentication checks before reading request bytes, SHALL accept `Content-Length` and chunked JSON bodies up to 1 MiB with maximum JSON nesting depth 32 and a read timeout, and SHALL answer with `Connection: close` and structured error envelopes.

#### Scenario: Unauthenticated tool call is refused before reading the body
- **WHEN** a client sends `POST /api/tools/list` without valid server authentication
- **THEN** the server responds with HTTP 403 and executes no tool handler

#### Scenario: Oversized Content-Length or chunked body is rejected with 413
- **WHEN** an authenticated client sends `POST /api/tools/call` with a body larger than 1 MiB using either `Content-Length` or `Transfer-Encoding: chunked`
- **THEN** the server responds with HTTP 413 and structured error code `PayloadTooLarge`

#### Scenario: Large valid payload above 32 KiB succeeds including on a second request
- **WHEN** an authenticated client sends a valid 64 KiB JSON body to `POST /api/tools/call`, or sends a tool request after an earlier HTTP request on a reused TCP connection
- **THEN** the server handles the request and returns a structured JSON reply without hitting the 32 KiB query-string limit of `/control/call`

### Requirement: Explicit policy gating, HTTP status mapping, and read-only guarantees
WHEN a caller sends a tool request with explicit DTO fields (`allow_writes` defaulting to `false`), the server SHALL derive caller surface solely from the authenticated credential, SHALL refuse `InternalRpcOnly` and `DestructiveMutation` tools with HTTP 422 (`ToolNotExposed`) and unpermitted writes with HTTP 422 (`PolicyDenied`), SHALL map `BadRequest` and schema failures to HTTP 400 (`ValidationError`), and SHALL guarantee `ReadOnly` tools modify no workspace files.

#### Scenario: Internal RPC command cannot be called via the tool endpoint
- **WHEN** a client sends `POST /api/tools/call` for `stop_app`, `save_config_file`, or `apply_agent_proposal`
- **THEN** the server responds with HTTP 422, error code `ToolNotExposed`, and does not invoke the command

#### Scenario: Mutation call with default allow_writes is refused with HTTP 422
- **WHEN** an authenticated caller sends `POST /api/tools/call` for `add_dictionary_concept` with `allow_writes` omitted or `false`
- **THEN** the server responds with HTTP 422, error code `PolicyDenied`, and writes nothing to disk

#### Scenario: Exposed read-only tool leaves workspace files unchanged
- **WHEN** an authenticated caller invokes every `ReadOnly` exposed tool against a workspace
- **THEN** each call returns `{ "ok": true, "tool": ..., "result": ... }` and leaves all workspace files unchanged (with server bookkeeping limited to `list_workspaces`, `list_agent_sessions`, and `read_agent_session`)
