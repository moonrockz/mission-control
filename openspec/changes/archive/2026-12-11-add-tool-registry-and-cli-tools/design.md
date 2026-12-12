# Design

## Context

See [proposal.md](proposal.md) for motivation and scope.

Observed constraints in the current codebase:

- `pkgs/contracts/app/commands.mbt` defines 55 server contract commands listed in `server_commands` and mapped 1:1 in `pkgs/server/operations.mbt`.
- `moonrockz/signalr`'s `ServerOptions::fallback` provides only `HttpRequest` (method, path, query, headers) and discards request bodies via `skip_request_body`. Consequently, `pkgs/server/hub.mbt` already runs a front-door loopback TCP listener (`HubServer::serve_frontend_client`) that intercepts `/api/agents/sessions/<id>/stream` directly before splicing other traffic to the internal SignalR server.
- `pkgs/server/running.mbt` keeps `RunningServer.secret` private and `RunningServer::send` sends bodyless requests only; `apps/cli/command/launcher.mbt` (`Launcher` trait) has no body-sending tool call method.
- `openspec/specs/cli/jsonl-output/spec.md` requires every `mission-control` command to accept `--format text` and `--format jsonl` with versioned (`v: "0.1.0"`) JSONL records and to exit 2 on unknown `--format` values.
- `openspec/specs/app/server/spec.md` requires a new CLI to reuse an already-running server of another version (which returns HTTP 404 for unknown routes).
- `pkgs/server/moon.pkg` targets `native+wasm`; `apps/cli/moon.pkg` targets `wasm` and `apps/cli/native` targets `native`.

## Goals / Non-Goals

**Goals:**

- Register 100% of the 55 server commands in `pkgs/contracts/app` with complete `(effect, scope, exposure)` metadata enforced by test.
- Provide a pure four-target `ParamSchema` DSL with bidirectional contract-wire property laws (covering scalar wrappers, nullable optional fields, and `Int64String` wire codecs), emitting `StandardJsonSchema`, `StrictStructuredOutput`, and TypeScript declarations (`.d.ts`).
- Intercept `POST /api/tools/{list,describe,call}` directly in the front-door TCP listener (`pkgs/server/hub.mbt`) with bounded 1 MiB JSON body reading, login-before-body-read, explicit wire DTOs, and a non-ambiguous HTTP status and error code table.
- Expose `mission-control tool list`, `describe`, and `call` in `apps/cli` aligned with `cli/jsonl-output` (`--format text|jsonl`, versioned `tool.*` records, `--schema json|ts` on `describe`) and clear older-server 404 guidance.

**Non-Goals:**

- MCP protocol framing, hosted turn-scoped capability tokens, hosted `[agents] mcp_mode`, and the Hosted Non-MCP JSON tool-call bridge (Change 2: `add-agent-tool-bridge-and-mcp`).
- Runtime Data Dictionary RDF enrichment and `AnyJson` custom-attribute schema nodes (deferred to Wave B `add-studio-form-assist`, where PR #171's product tools provide fields referencing `mc:` IRIs; Wave B will resolve `urn:mc:vocab#` IRIs strictly from the `Intrinsic` graph to block untrusted workspace prompt injection).
- Enforcing a security boundary against a local caller that already holds `X-Mission-Control-Secret`. In Change 1, `allow_writes` and exposure filtering prevent accidental mutations; Change 2 turns the same gate into an enforced security boundary for hosted sessions using turn-scoped capability tokens.

## Decisions

### Tool Dispatch Data Flow

```mermaid
flowchart LR
  Caller["CLI tool / RunningServer::post_tool_json"] -->|"POST /api/tools/* (JSON body)"| Front["Front-door TCP Listener (hub.mbt)"]
  Front --> Auth["Same-Site + Login Check (BEFORE body read)"]
  Auth --> Body["Bounded Body Reader (<= 1 MiB, timeout, CL/chunked)"]
  Body --> Policy["Tool Policy Gate (Credential Surface + Effect + Scope)"]
  Policy --> Validator["ParamSchema Validator + Workspace Injection"]
  Validator --> Adapter["ToolRequestAdapter::unwrap"]
  Adapter --> Ops["App::call (operations.mbt)"]
  Ops --> Resp["ToolCallReply / ToolError Envelope (Connection: close)"]
```

### REG-1. 100% Command Registration with Complete 3-Axis Classification

Every command in `server_commands` (`pkgs/contracts/app/commands.mbt`) has exactly one `ToolSpec` in `tool_registry : ReadOnlyArray[ToolSpec]` in identical canonical order.

Three orthogonal enums classify every command:

- `ToolEffect`:
  - `ReadOnly` — modifies no workspace files or user-authored workspace data. Idempotent server bookkeeping/recovery is permitted only for three named operations: `list_workspaces` (workspace metadata reconciliation in `App::list_workspaces`), `list_agent_sessions`, and `read_agent_session` (orphaned-turn and apply-recovery reconciliation in `pkgs/server/agents.mbt` / `agents_authoring.mbt`).
  - `WorkspaceMutation` — creates or edits governed workspace files/state.
  - `DestructiveMutation` — resets or deletes Git worktrees or removes files irreversibly.
  - `AdminOrControl` — server lifecycle, UI chrome state, project registration, global/user configuration, or agent session execution/approval control.
- `ToolScope`: `WorkspaceScoped` (requires `WorkspaceRef`), `ProjectScoped` (requires `ProjectId`), or `InstanceScoped` (server-wide or plain optional `workspace_id` filter).
- `ToolExposure`: `HostedAndExternal`, `ExternalOnly`, or `InternalRpcOnly`.

Complete 55-command classification table (enforced verbatim by unit test):

| Command | Effect | Scope | Exposure | Namespace |
| --- | --- | --- | --- | --- |
| `app_info` | `ReadOnly` | `InstanceScoped` | `ExternalOnly` | `server` |
| `list_projects` | `ReadOnly` | `InstanceScoped` | `ExternalOnly` | `projects` |
| `add_project` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `projects` |
| `open_project` | `AdminOrControl` | `ProjectScoped` | `InternalRpcOnly` | `projects` |
| `remove_project` | `AdminOrControl` | `ProjectScoped` | `InternalRpcOnly` | `projects` |
| `show_project` | `AdminOrControl` | `ProjectScoped` | `InternalRpcOnly` | `projects` |
| `list_workspaces` | `ReadOnly` | `ProjectScoped` | `ExternalOnly` | `workspaces` |
| `list_runs` | `ReadOnly` | `ProjectScoped` | `ExternalOnly` | `runs` |
| `list_products` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `products` |
| `preview_product_draft` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `products` |
| `save_product_resource` | `WorkspaceMutation` | `WorkspaceScoped` | `HostedAndExternal` | `products` |
| `archive_product_resource` | `WorkspaceMutation` | `WorkspaceScoped` | `HostedAndExternal` | `products` |
| `restore_product_resource` | `WorkspaceMutation` | `WorkspaceScoped` | `HostedAndExternal` | `products` |
| `bin_product_resource` | `WorkspaceMutation` | `WorkspaceScoped` | `HostedAndExternal` | `products` |
| `purge_product_trash` | `DestructiveMutation` | `WorkspaceScoped` | `InternalRpcOnly` | `products` |
| `list_profiles` | `ReadOnly` | `InstanceScoped` | `ExternalOnly` | `profiles` |
| `open_workspace` | `AdminOrControl` | `WorkspaceScoped` | `InternalRpcOnly` | `workspaces` |
| `list_workspace_sources` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `sources` |
| `list_workspace_intent` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `intent` |
| `list_workspace_dictionary` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `dictionary` |
| `list_workspace_knowledge` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `knowledge` |
| `add_dictionary_concept` | `WorkspaceMutation` | `WorkspaceScoped` | `HostedAndExternal` | `dictionary` |
| `evaluate_workspace_sdlc` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `sdlc` |
| `save_workspace_workflow` | `WorkspaceMutation` | `WorkspaceScoped` | `ExternalOnly` | `sdlc` |
| `list_workspace_comments` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `comments` |
| `read_document_text` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `documents` |
| `read_resource_view` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `documents` |
| `read_scorecard` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `scorecard` |
| `read_rule_plan` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `rules` |
| `list_workspace_problems` | `ReadOnly` | `WorkspaceScoped` | `HostedAndExternal` | `problems` |
| `add_comment` | `WorkspaceMutation` | `WorkspaceScoped` | `ExternalOnly` | `comments` |
| `set_thread_state` | `WorkspaceMutation` | `WorkspaceScoped` | `ExternalOnly` | `comments` |
| `attach_resource` | `WorkspaceMutation` | `WorkspaceScoped` | `ExternalOnly` | `comments` |
| `convert_notes_log` | `WorkspaceMutation` | `WorkspaceScoped` | `ExternalOnly` | `comments` |
| `create_workspace` | `WorkspaceMutation` | `ProjectScoped` | `ExternalOnly` | `workspaces` |
| `rename_workspace` | `WorkspaceMutation` | `WorkspaceScoped` | `ExternalOnly` | `workspaces` |
| `reset_workspace` | `DestructiveMutation` | `WorkspaceScoped` | `InternalRpcOnly` | `workspaces` |
| `delete_workspace` | `DestructiveMutation` | `WorkspaceScoped` | `InternalRpcOnly` | `workspaces` |
| `list_diagnostics` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `diagnostics` |
| `list_activity` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `activity` |
| `stop_instance` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `server` |
| `instance_launch_link` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `server` |
| `get_ui_config` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `config` |
| `save_ui_config` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `config` |
| `list_config_files` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `config` |
| `save_config_file` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `config` |
| `list_agent_providers` | `ReadOnly` | `InstanceScoped` | `ExternalOnly` | `agents` |
| `list_agent_actions` | `ReadOnly` | `InstanceScoped` | `ExternalOnly` | `agents` |
| `list_agent_sessions` | `ReadOnly` | `InstanceScoped` | `ExternalOnly` | `agents` |
| `read_agent_session` | `ReadOnly` | `InstanceScoped` | `ExternalOnly` | `agents` |
| `start_agent_session` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `agents` |
| `send_agent_turn` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `agents` |
| `cancel_agent_session` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `agents` |
| `apply_agent_proposal` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `agents` |
| `stop_app` | `AdminOrControl` | `InstanceScoped` | `InternalRpcOnly` | `server` |

Security rationale for specific reclassifications:

- `save_workspace_workflow` is `ExternalOnly` (never `HostedAndExternal`) because it can lower `min_scorecard` or disable `require_security_gate`, weakening gates that judge an agent's own output.
- `add_comment`, `set_thread_state`, `attach_resource`, and `convert_notes_log` are `ExternalOnly` because comment writes currently attribute the actor as `human:<git email>` (`comments_rules.mbt:161`) and `convert_notes_log` deletes the legacy notes log file on success.
- `list_agent_sessions` and `read_agent_session` are `ExternalOnly` because they read transcripts across workspaces and perform orphaned-turn/apply-recovery reconciliation.

### SCH-1. Direct Contract-Wire `ParamSchema`, `ToolRequestAdapter`, and Bidirectional Laws

`ParamSchema` in `pkgs/contracts/app/tool_schema.mbt` models MoonBit wire JSON directly:

- `String(description~, format~, enum_values~, rdf_term~)`
- `Integer(description~, min~, max~, rdf_term~)` — 32-bit JSON numbers (`Int32`)
- `Int64String(description~, min~, max~, rdf_term~)` — accepts either a base-10 integer JSON string (`"5"`) or an integral JSON number, matching `agent_req_int64` / `after_sequence` in `pkgs/contracts/app/agents.mbt`
- `Boolean(description~, rdf_term~)`
- `Array(description~, items~, rdf_term~)`
- `Object(description~, fields~, additional_properties~, rdf_term~)` where each `ParamField { name, schema, required }` treats `required == false` as accepting **both** key absence and JSON `null` (emitting `"type": ["<T>", "null"]` or `anyOf: [<S>, {"type": "null"}]` in JSON Schema so codecs that serialize `None` as `null`, such as `ListAgentProvidersRequest`, and codecs that omit `None`, such as `CreateWorkspace`, both validate cleanly)
- `TaggedUnion(description~, variants~, rdf_term~)` (`Unit(name~, description~)` -> JSON string `"Case"`, `Tagged(name~, description~, payload~)` -> single-key object `{"Case": ...}`)
- `WorkspaceContext(field_name~, description~)` — marks `WorkspaceRef` (`{ project, workspace }`) either as the root request (`field_name = None`) or as a named struct field (`field_name = Some("workspace")`)

Each `ToolSpec` also carries:

- `adapter : ToolRequestAdapter` — either `Identity` or `ScalarField(name~ : String)` (used for `list_workspaces` and `list_runs` with `name = "project"`). `adapter.wrap(wire_json)` produces the object-root tool JSON; `adapter.unwrap(tool_json)` produces the bare scalar wire JSON before calling `App::call`.
- `output_schema : ParamSchema?` — reserved optional slot for typed Code Mode return declarations.
- `rdf_term : String?` on schema nodes — reserved metadata slot for Wave B `Intrinsic`-first RDF enrichment.

Pure emitters and validator:

- `to_json_schema(spec, dialect=StandardJsonSchema | StrictStructuredOutput, omit_bound_workspace~ : Bool)` — always emits `"type": "object"` at the root.
- `to_typescript_decl(spec)` — emits a typed TypeScript declaration for the tool.
- `validate_tool_input(schema, json, max_depth~ : Int32 = 32)` — pure validator returning `Ok(())` or `Err(ToolValidationError { path, message })`.

Bidirectional property laws in `tests/tool-registry-laws/`:

1. **Forward law:** For all 34 exposed tools (including `None`, `Some`, and both scalar-wrapped commands), `validate_tool_input(spec.input_schema, spec.adapter.wrap(req.to_json()))` succeeds.
2. **Reverse law:** For all 34 exposed tools, every generated JSON value accepted by `validate_tool_input(spec.input_schema, value)` decodes cleanly with the command's `FromJson` after `spec.adapter.unwrap(value)` (catching required-vs-optional drift such as `alt_labels`).

### SRV-1. Front-Door HTTP Body Transport, Explicit Wire DTOs, and Error Mapping

Because `moonrockz/signalr`'s fallback handler discards HTTP bodies, `POST /api/tools/list`, `POST /api/tools/describe`, and `POST /api/tools/call` are intercepted directly in `pkgs/server/hub.mbt` inside `HubServer::serve_frontend_client` (alongside `/api/agents/sessions/<id>/stream`), dispatching to `Site::handle_tool_request` in `pkgs/server/tools.mbt` (see [Tool Dispatch Data Flow](#tool-dispatch-data-flow)).

Front-door HTTP transport rules (`pkgs/server/hub.mbt`):

1. Read HTTP headers up to 16 KiB with a 5-second timeout.
2. Enforce `is_same_site(req)` and credential check (`X-Mission-Control-Secret`, plus turn-scoped token in Change 2) **before reading any request body bytes**. Unauthenticated or cross-site requests receive HTTP `403` immediately with `Connection: close`.
3. Read the request body with a strict **1 MiB** (`1_048_576` bytes) cap and a 10-second body read timeout, supporting both `Content-Length` and `Transfer-Encoding: chunked`. Any body exceeding 1 MiB (by declared `Content-Length` or observed chunked byte count) returns HTTP `413` (`PayloadTooLarge`) and closes the connection.
4. Parse the body with `@json.parse(text, max_nesting_depth=32)` and send every `/api/tools/*` response with `Connection: close`.
5. To prevent a `/api/tools/*` request sent as the second request on a kept-alive connection from slipping into SignalR, non-WebSocket HTTP requests handled by the frontend listener inject `Connection: close` (or handle HTTP/1.1 requests sequentially before closing), verified by a socket-level second-request test.
6. `POST /control/call` remains body-free and unchanged for backwards compatibility.

Explicit wire DTOs in `pkgs/contracts/app/tool_wire.mbt`:

- `ToolListRequest { allow_writes : Bool (default false), namespace : String?, tag : String? }`
- `ToolDescribeRequest { tool : String, format : ToolSchemaFormat (JsonSchema | TypeScript) }`
- `ToolCallRequest { tool : String, arguments : Json (default {}), allow_writes : Bool (default false), workspace : WorkspaceRef? }`
- `ToolCallReply`: `Ok(tool~ : String, result~ : Json)` or `Err(tool~ : String, error~ : ToolError { code : ToolErrorCode, message : String, field : String? })`

Caller surface is derived **exclusively from the authenticated credential** (`X-Mission-Control-Secret` -> `ExternalCaller`; Change 2 adds `X-Mission-Control-Tool-Token` -> `HostedCaller`). In Change 1, `allow_writes` defaults to `false` as an accidental-mutation guardrail; it becomes a hard security boundary under Change 2's turn-scoped tokens.

Explicit HTTP status, error code, and CLI exit code mapping:

| Condition / `ToolErrorCode` | HTTP Status | CLI Exit Code | Notes |
| --- | --- | --- | --- |
| Auth failure / cross-site | `403 Forbidden` | `1` | Reserved strictly for auth/origin failure so `RunningServer` never confuses policy refusal with a wrong server on the port |
| `UnknownTool` | `404 Not Found` | `1` | Distinguishable from older-server plain 404 by `{"ok":false,"error":{"code":"UnknownTool",...}}` JSON envelope |
| `ValidationError` (incl. `App::call` `BadRequest`) | `400 Bad Request` | `2` | Includes `field` path when available |
| `WorkspaceRequired` | `400 Bad Request` | `2` | Missing `workspace` for a `WorkspaceScoped` tool |
| `PayloadTooLarge` | `413 Payload Too Large` | `1` | Body > 1 MiB or JSON depth > 32 |
| `ToolNotExposed` | `422 Unprocessable Entity` | `1` | `InternalRpcOnly` or `DestructiveMutation` |
| `PolicyDenied` | `422 Unprocessable Entity` | `1` | Mutation attempted with `allow_writes = false` or read-only token |
| `WorkspaceMismatch` | `422 Unprocessable Entity` | `1` | Caller-supplied `WorkspaceRef` conflicts with bound workspace |
| `Refusal` | `422 Unprocessable Entity` | `1` | Domain refusal from `App::call` |
| `InternalError` | `500 Internal Server Error` | `1` | Unexpected server error |

Client transport additions:

- `pkgs/server/running.mbt`: add public `RunningServer::post_tool_json(self, path : String, body : Json) -> ToolHttpReply raise ServerCallError` using `self.secret`, sending `Content-Length` + `Connection: close`, and distinguishing older-server non-JSON 404 (`OlderServerUnsupported`) from structured `ToolError` JSON replies.
- `apps/cli/command/launcher.mbt`: add `Launcher::post_tool_json(Self, ServerInfo, String, Json) -> ToolHttpReply raise LaunchFailure` so both real CLI binaries and in-memory test launchers use the same contract.

### CLI-1. Non-MCP CLI Tool Mode Aligned with `cli/jsonl-output`

Add `Command::Tool(List | Describe | Call)` and `Noun::Tool` to `pkgs/contracts/contract.mbt`, and implement them in `apps/cli`:

- Every subcommand supports the global `--format text|jsonl` option (`text` by default; any other `--format` exits with code `2` per `cli/jsonl-output`).
- `mission-control tool list [--tag <tag>] [--namespace <ns>] [--allow-writes] [--format text|jsonl]` — emits human table or `v: "0.1.0"` `tool.summary` JSONL records (one per tool).
- `mission-control tool describe <id> [--schema json|ts] [--format text|jsonl]` — emits JSON Schema or TypeScript declaration as plain text or one `v: "0.1.0"` `tool.description` JSONL record.
- `mission-control tool call <id> [--json-arg <json> | --stdin] [--workspace <path|id>] [--allow-writes] [--format text|jsonl]` — reads arguments (default `{}`), resolves `--workspace` or current working directory when the tool is `WorkspaceScoped` and `workspace` is omitted, invokes `POST /api/tools/call`, and emits formatted text or one `v: "0.1.0"` `tool.result` JSONL record on stdout.
- Error streams: in `text` mode, errors print to **stderr**; in `jsonl` mode, errors print one `v: "0.1.0"` `error` record to **stdout** per `cli/jsonl-output`.
- Older-server 404 handling: when the running server returns a non-tool HTTP 404 on `/api/tools/*`, the CLI prints a message naming the CLI version, the running server version (`server.version`), and the restart commands (`mission-control stop` then retry), and exits with code `1`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Keep-alive HTTP clients sending `/api/tools/*` as a second request on a connection initially routed to SignalR could bypass the frontend peek. | Enforce `Connection: close` on non-WebSocket frontend HTTP responses (or inspect per-request headers) and cover with a socket-level two-request test in `pkgs/server`. |
| New server commands added later could drift from `tool_registry` or accidentally be exposed. | Exact 1:1 test against `server_commands` plus complete 55-row classification snapshot test; new commands default to `InternalRpcOnly`. |
| `ParamSchema` could drift from `FromJson` codecs (such as nullable optionals or `Int64String`). | Bidirectional property laws (forward + reverse decode) across all 34 exposed tools on all 4 targets. |
| Three `ReadOnly` commands (`list_workspaces`, `list_agent_sessions`, `read_agent_session`) perform idempotent server bookkeeping/recovery. | Explicitly documented in `REG-1`, excluded from `HostedAndExternal` (`ExternalOnly`), and verified by a server before/after filesystem diff test. |
| Emitted TypeScript declarations are generated without running `tsc` inside MoonBit tests. | Keep the `.d.ts` grammar minimal and deterministic, and add a fixture check in `kits/typescript` or unit snapshot tests for emitted declarations. |

## Migration Plan

- Purely additive change: existing SignalR RPCs, `POST /control/call`, and domain CLI subcommands are unchanged.
- `.mission-control/dictionary/local.ttl` records `Tool` and `Tool registry` in canonical Turtle format.
- When a new CLI encounters an older running server without `/api/tools/*`, the CLI reports both versions and tells the user to restart the server.
- Rollback: removing `/api/tools/*` front-door interception and `Command::Tool` restores prior behavior with zero persisted state migration.
