# Design

## Context

See [proposal.md](proposal.md) for motivation and scope. This change builds on Wave A Change 1 (`add-tool-registry-and-cli-tools`), which provides `ToolSpec`, `ParamSchema`, `ToolEffect`/`ToolScope`/`ToolExposure`, front-door `/api/tools/{list,describe,call}` endpoints, and `RunningServer::post_tool_json`.

Observed facts verified against the codebase and live installed CLIs (`claude 2.1.345`, `codex-cli 0.174.0`):

- **Claude `--restricted` MCP permissions:** Connecting a server via `--mcp-config` alongside `--restricted --strict-mcp-config` reaches `status: "connected"`, but every MCP tool call is refused unless `--allowedTools` explicitly names the permitted `mcp__mission-control__<tool>` tools.
- **Managed enterprise MCP allowlist behavior:** When managed policy excludes `mission-control`, Claude emits `mcp_servers: []` (the server is absent from `system` init, NOT listed with `"status": "failed"`) and exits `0`. Therefore `"status": "connected"` for `"mission-control"` is the **only** valid attachment signal.
- **Claude `--system-prompt-snapshot`:** Defaults to `on`, so resumed turns (`--resume`) ignore updated `--append-system-prompt` text. Dynamic tool catalogs for resumed bridge turns must be sent in the user prompt, not `--append-system-prompt`.
- **Provider structured-output JSON Schema constraints:** Both `claude --json-schema` and `codex --output-schema` require `"type": "object"` at the root (rejecting root `anyOf`), and Codex rejects open objects without explicit `properties` (`additionalProperties: false` required everywhere).
- **Linux and Windows argv size limits:** Passing tool results as a single positional CLI argument fails with `Argument list too long` at 128 KiB on Linux (and lower on Windows). Both `claude -p` and `codex exec -` accept prompts over stdin; `pkgs/agents/providers/common/common.mbt` currently closes child stdin immediately and needs stdin prompt delivery.
- **Codex ambient MCP and sandbox behavior:** Current `codex exec` flags load `~/.codex/config.toml` and `codex_apps` namespaces unless `--ignore-user-config --disable apps` is passed; Codex's `read-only` shell sandbox can still read files outside the workspace (including `server.json`), though loopback HTTP is blocked inside the sandbox.
- **Unregistered workspace sessions and `IsolatedWorktree`:** `agents.mbt:1473-1481` accepts unregistered absolute folder paths (which have no `ProjectId` / `WorkspaceRef`), and `IsolatedWorktree` sessions operate inside a separate Git worktree rather than the base workspace.

## Goals / Non-Goals

**Goals:**

- Expose an opt-in stdio-to-loopback MCP adapter (`mission-control mcp`) over `/api/tools/*` with fail-closed `ReadOnly` default, `--allow-writes`, `--workspace`, `--progressive`, `-32601` unknown-method replies, and `--hosted-token-env`.
- Protect hosted Claude sessions with typed turn-scoped capability tokens (`X-Mission-Control-Tool-Token`) bound to `(SessionId, TurnId, WorkspaceRef, max_effect, max_calls = 32)`, refusing `WorkspaceMismatch` strictly and revoking on turn exit.
- Support trusted-only `[agents] mcp_mode = "off" | "auto" | "required"` with `connected`-only attachment detection, clean `FallbackAbort` (never misclassified as user cancel), blocked-probe caching, and parity of permitted tools between MCP and Hosted Non-MCP modes.
- Provide a provider-compatible Hosted Non-MCP batched JSON tool-call bridge over stdin and `--resume` with `Final`-only last-round schema, user-prompt catalog delivery, 32 KiB total round result cap, `DiagnosticNotice` routing, and summed multi-round usage.
- Link all nine server-backed Command Palette actions to their canonical `ToolSpec` IDs.

**Non-Goals:**

- Studio Form Assist (Wave B `add-studio-form-assist`).
- Direct Codex MCP injection in Wave A (Codex runs Hosted Non-MCP Mode cleanly with ambient MCP hardened via `--ignore-user-config --disable apps` when probed).
- Mutating Mission Control tools inside `IsolatedWorktree` sessions (capped at `ReadOnly` until tool dispatch can target the isolated worktree checkout).
- Remote non-loopback HTTP/SSE MCP listeners or OAuth flows.

## Decisions

### Hosted Tool Execution Flow (MCP Mode vs. Hosted Non-MCP Fallback)

```mermaid
sequenceDiagram
  participant S as Mission Control Server
  participant T as Turn Token Table
  participant P as Hosted CLI Provider
  participant M as mission-control mcp (stdio)

  alt mcp_mode = auto or required AND native binary AND registered WorkspaceRef AND provider supports isolated MCP
    S->>T: Mint turn token (SessionId, TurnId, WorkspaceRef, max_effect, max_calls=32)
    S->>S: Write ephemeral mcp-config JSON (0600, absolute exe path, --allow-writes iff WorkspaceWrite)
    S->>P: Launch turn (--restricted --strict-mcp-config --mcp-config ... --allowedTools mcp__mission-control__*)
    P-->>S: system init event (mcp_servers[])
    alt mcp_servers contains mission-control with status == connected
      P->>M: tools/list & tools/call (stdio)
      M->>S: POST /api/tools/* (X-Mission-Control-Tool-Token)
      S->>T: Verify token, HostedAndExternal, WorkspaceMismatch, policy, call cap <= 32
      S-->>M: Tool result
      M-->>P: MCP tool result
    else mission-control absent or status != connected
      alt mcp_mode = auto
        S->>P: Trigger internal FallbackAbort (not user CancelRequested)
        S->>S: Cache ManagedMcpBlocked + record DiagnosticNotice
        S->>P: Run fresh Hosted Non-MCP bridge turn (stdin prompt, no --mcp-config)
      else mcp_mode = required
        S->>P: Trigger internal FallbackAbort; fail turn with MCP attachment refusal
      end
    end
    S->>T: Revoke turn token & delete ephemeral mcp-config
  else mcp_mode = off OR cached ManagedMcpBlocked OR Codex OR wasm server
    S->>P: Hosted Non-MCP Mode (stdin prompt + batched JSON bridge over --resume)
  end
```

### SEC-1. Typed Turn-Scoped Capability Tokens and Scope Limits

`pkgs/server/login.mbt` adds an in-memory `ToolTokens` table keyed by 32-byte random base64url tokens (`X-Mission-Control-Tool-Token`). Each grant stores typed domain values:

- `session_id : @agents_core.SessionId`
- `turn_id : @agents_core.TurnId`
- `workspace : @app.WorkspaceRef`
- `max_effect : ToolEffect` — `ReadOnly` when the turn's `MutationPolicy` is `ReadOnly` **or** `IsolatedWorktree`; `WorkspaceMutation` only when `MutationPolicy` is `WorkspaceWrite`
- `remaining_calls : Int32` — initialized to `32` (matching the bridge's `4 rounds × 8 calls` ceiling; calls beyond 32 fail with `PolicyDenied`)

Enforcement rules:

1. `X-Mission-Control-Tool-Token` is accepted **only** on `POST /api/tools/{list,describe,call}` and rejected (`403 Forbidden`) on `/control/*`, `/api/agents/*`, `/session/*`, and SignalR.
2. Only `HostedAndExternal` tools with `effect <= max_effect` are visible or callable.
3. For `WorkspaceScoped` tools: if the caller omits `workspace`, the server injects the token's bound `workspace`; if the caller passes a `workspace` that differs from the token's bound `workspace`, the server **refuses with HTTP 422 `WorkspaceMismatch`**.
4. The server revokes the token in a `defer` cleanup block when the turn completes, fails, aborts for fallback, or is cancelled.
5. **Unregistered absolute-folder sessions:** If a hosted session targets an unregistered folder with no registered `WorkspaceRef`, the server mints no workspace tool token, records a `DiagnosticNotice`, and runs the turn without workspace-scoped Mission Control tools (or fails closed if `mcp_mode = Required`).
6. **Threat-model boundary (explicit):** Passing `X-Mission-Control-Tool-Token` via an environment variable (and never passing `X-Mission-Control-Secret`) isolates the master secret for **Claude `--restricted`**, which confines file tools to the working directory. For **Codex**, its `read-only` shell sandbox can still read files outside the workspace (such as `server.json`), though loopback HTTP is blocked inside the sandbox; Codex therefore runs without MCP tokens in Wave A and this platform limit is documented in Risks.

### MCP-1. Stdio-to-Loopback MCP Adapter (`mission-control mcp`)

`mission-control mcp` runs a stdio JSON-RPC 2.0 MCP server (newline-delimited JSON on stdin/stdout; diagnostics strictly on stderr) forwarding tool requests to `/api/tools/*` via `RunningServer::post_tool_json` (or direct loopback HTTP in hosted-token mode).

Supported flags:

- `--instance <name>` — target server instance (default `stable`; connects via `find_or_start` unless `--hosted-token-env` is active).
- `--workspace <path|id>` — optional default workspace binding for `WorkspaceScoped` tools.
- `--read-only` (default) / `--allow-writes` — fail-closed effect ceiling (`allow_writes = false` by default; `allow_writes = true` only with `--allow-writes`). In hosted mode, the server's ephemeral MCP config generator passes `--allow-writes` if and only if the turn's effective `MutationPolicy` is `WorkspaceWrite`, guaranteeing identical permitted tool lists across MCP and Hosted Non-MCP modes.
- `--progressive` — Code-Mode-style compact surface exposing three tools (`mc_tool_search`, `mc_tool_describe`, `mc_tool_call`) instead of expanding all tools in `tools/list`.
- `--hosted-token-env <ENV_VAR>` and `--server-url <loopback-url>` — hosted-session mode reading the turn token strictly from the named environment variable and rejecting any non-loopback URL (`127.0.0.1` or `[::1]` only).

Protocol handling:

- Enforces a **1 MiB** per-line stdin frame cap; returns JSON-RPC `-32700` on malformed JSON or oversized lines without exiting.
- `initialize`: negotiates MCP protocol version (`2024-11-05` / `2025-03-26` / newer minor compatibility) and advertises `capabilities: { "tools": {} }` and `serverInfo: { "name": "mission-control", "version": "<ver>" }`.
- `notifications/initialized`: ignored with no response.
- `ping`: returns `{}`.
- `tools/list`: calls `POST /api/tools/list` (or returns `mc_tool_search`, `mc_tool_describe`, `mc_tool_call` under `--progressive`) and emits `StandardJsonSchema` object-root `inputSchema`.
- `tools/call`: calls `POST /api/tools/call` and returns MCP `content: [{ "type": "text", "text": "<json>" }]`, setting `isError: true` on structured tool errors.
- Any unknown JSON-RPC method (including `server/discover` sent by Claude before `initialize`) returns standard JSON-RPC `-32601 Method not found` without terminating the session.

### CFG-1. Trusted `[agents] mcp_mode`, Claude `--allowedTools`, and `connected`-Only Fallback

Extend `AgentsTrustedConfig` and `AgentProviderConfig` in `pkgs/server/core/agents_config.mbt` with `mcp_mode : AgentMcpMode` (`Off` | `Auto` | `Required`, defaulting to `Auto`), restricted strictly to `System`/`User` trusted layers (untrusted `Project`/`Local` overrides rejected with `AgentsConfigDiagnostic`).

Claude dialect and provider rules (`pkgs/agents/dialects/claude`, `pkgs/agents/providers/claude`):

1. `probe_claude` checks for `--mcp-config` and `--allowedTools` alongside existing required isolation flags.
2. When a `TurnRequest` supplies `mcp_config_path` and `allowed_mcp_tools : ReadOnlyArray[String]`, `build_args` passes `--restricted --strict-mcp-config --disable-slash-commands --mcp-config <path> --allowedTools <comma-joined-mcp__mission-control__*-names>` so Claude permits the exact turn-authorized Mission Control MCP tools and blocks all others.
3. The server resolves its **absolute native executable path** (same mechanism as `apps/cli/shell/starter.mbt:165-175`) when writing the ephemeral `0600` MCP config JSON under the instance's private directory (never bare `"mission-control"` on `PATH`). When running without a native CLI executable (such as wasm), isolated MCP is treated as unavailable.
4. `ClaudeStreamClassifier` parses `system` init's `mcp_servers` array forward-tolerantly and emits `McpServerStatusObserved(servers~)` (carrying the full observed server list, including empty `[]`).
5. **`connected`-only attachment rule:** Under `Auto` or `Required`, the server checks `McpServerStatusObserved` (or stream EOF if no init arrived). Only an entry `{ name == "mission-control", status == "connected" }` counts as attached. An empty `mcp_servers: []` (enterprise managed allowlist block), missing `"mission-control"`, or any non-`connected` status triggers an internal `FallbackAbort` signal (distinct from user `CancelRequested` so `TurnCancelled` is never committed and no aborted `external_handle` is persisted):
   - Under `Auto`: cache `(provider_id, provider_version, config_fingerprint) -> ManagedMcpBlocked` in server memory, record a redacted `DiagnosticNotice` via `App::record_diagnostic`, revoke the unused token, and immediately run the turn via **BRG-1** (Hosted Non-MCP Mode).
   - Under `Required`: revoke the token and fail the turn cleanly with a clear refusal naming MCP attachment failure.

Codex isolation rules (`pkgs/agents/dialects/codex`, `pkgs/agents/providers/codex`):

- `probe_codex` probes whether `codex exec --help` supports `--ignore-user-config` and `--disable`. When supported, `build_args` passes `--ignore-user-config --disable apps` so ambient user MCP servers and `codex_apps` connectors are excluded from hosted Codex turns.
- In Wave A, Codex always runs Hosted Non-MCP Mode under `Off` and `Auto`, and fails closed under `Required` (since isolated Codex MCP injection is out of scope for Wave A).

### BRG-1. Provider-Compatible Hosted Non-MCP Batched JSON Bridge (Stdin + `--resume`)

When a hosted session runs without MCP (`mcp_mode = Off`, managed-policy fallback under `Auto`, Codex, or wasm runtime) and has a bound `WorkspaceRef` with at least one permitted `HostedAndExternal` tool:

1. **Provider-compatible root-object JSON Schema:** Both Claude (`--json-schema`) and Codex (`--output-schema`) accept an object root with zero open objects:
   - Rounds `1..3`:
     ```json
     {
       "type": "object",
       "additionalProperties": false,
       "required": ["kind", "calls", "final_answer", "final_structured_json"],
       "properties": {
         "kind": { "type": "string", "enum": ["tool_calls", "final"] },
         "calls": {
           "type": "array",
           "maxItems": 8,
           "items": {
             "type": "object",
             "additionalProperties": false,
             "required": ["tool", "arguments_json"],
             "properties": {
               "tool": { "type": "string", "enum": ["<permitted_tool_id>", "..."] },
               "arguments_json": { "type": "string" }
             }
           }
         },
         "final_answer": { "type": ["string", "null"] },
         "final_structured_json": { "type": ["string", "null"] }
       }
     }
     ```
   - Final round (`round == 4`): emits a **`Final`-only schema** (`"kind": {"const": "final"}`, `"calls": {"maxItems": 0}`) so the model cannot return `tool_calls` on the last round.
   - Each call's `arguments_json` string is parsed server-side with `@json.parse(..., max_nesting_depth=32)` and validated against `ParamSchema` (plus `HostedAndExternal`, `MutationPolicy`, and `WorkspaceRef` binding). If a model ever returns >8 calls despite schema constraints, the server rejects excess calls with `PolicyDenied` / `ValidationError`.
2. **User-prompt catalog delivery (survives `--resume`):** Because Claude's `--system-prompt-snapshot` defaults to `on` and ignores updated `--append-system-prompt` on resumed turns, the server prepends the compact permitted tool catalog (names, one-line descriptions, parameter summaries, omitting bound `workspace`) to the **user prompt** of the first bridge round for that turn (not `--append-system-prompt`).
3. **Stdin prompt delivery + 32 KiB total round cap:** Extend `pkgs/agents/providers/common` (`run_streaming_cli`) to write prompts over child stdin (`claude -p` stdin mode; `codex exec ... -` stdin mode) so large tool result rounds never hit Linux (128 KiB) or Windows argv limits. Cap total serialized tool results across a bridge round at **32 KiB total** (fair per-call share with explicit truncation markers).
4. **Turn lifecycle integration (`pkgs/server/agents.mbt`):**
   - Route `DiagnosticNotice` items to `App::record_diagnostic` instead of discarding them.
   - Record `ToolActivityRecorded` (`Invoked` -> `Completed` / `Failed`) per bridge call in the durable `eventing-jsonl` session log.
   - Aggregate `Usage` across bridge rounds (`TurnDelta` summed for Claude; latest `CumulativeSessionSnapshot` for Codex).
   - Check user cancellation between rounds and inside each provider process.
   - Note on streaming: structured-output bridge mode streams `ToolActivityRecorded` live between rounds and emits `final_answer` upon `Final` (token-by-token raw JSON `input_json_delta` is not shown as prose).

### PAL-1. Command Palette Linkage to Canonical `ToolSpec` Metadata

All nine server-backed actions in `apps/web/state/actions.mbt` and `apps/web/chrome/palette.mbt` (`AddProject`, `RemoveProject`, `CreateWorkspaceAction`, `RenameWorkspaceAction`, `ResetWorkspaceAction`, `DeleteWorkspaceAction`, `RefreshProblems`, `OpenConfigEditor`, and `StopApp`) expose an explicit `tool_id() -> String?` mapping to their canonical `ToolSpec.id` (`add_project`, `remove_project`, `create_workspace`, `rename_workspace`, `reset_workspace`, `delete_workspace`, `list_workspace_problems`, `list_config_files`, and `stop_app`).

- A law in `tests/web-laws/` verifies that every non-`None` `tool_id()` exists in `@app.tool_registry` and requires a live server connection (`enabled(model)` is false when disconnected), while every UI-local action returns `tool_id() == None`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Codex's `read-only` shell sandbox can read local files outside the workspace (such as `server.json`). | Codex runs without MCP tokens in Wave A; loopback HTTP is sandbox-blocked; SEC-1 explicitly scopes file-read isolation guarantees to Claude `--restricted`. |
| Passing `--ignore-user-config` to Codex also ignores non-MCP user Codex preferences (such as model defaults). | Probe `--ignore-user-config` and `--disable`; allow trusted `[agents.providers.codex] model` and `extra_args` in Mission Control config to supply desired overrides explicitly. |
| Structured-output Hosted Non-MCP bridge buffers prose inside JSON until `Final`, reducing token-by-token prose streaming compared to live MCP. | Emit live `ToolActivityRecorded` updates between bridge rounds, keep live MCP as the fast path under `mcp_mode = "auto"`, and document the tradeoff. |
| Ephemeral `0600` MCP config files could remain after an abrupt crash. | Store exclusively inside the instance's private directory (never `/tmp`), pass the turn token via env var (never written into the JSON file), remove in `defer`, and sweep stale `mcp-*.json` files on server startup. |
| Windows argv/stdin behavior and `0600` private permissions are not exercised by default Linux CI. | Use stdin prompt piping (eliminating Windows argv limits) and run `ci:windows` / `ci:macos` labels on the Wave A integration PR. |
| Changing `apps/web/chrome` and `apps/web/state` requires regenerating `pkgs/server/ui/bundle.mbt`. | Run `mise run web:bundle` and `mise run test:browser` in Task Group 4. |

## Migration Plan

- Purely additive across contracts, agents, server, CLI, and web UI; depends on Change 1 (`add-tool-registry-and-cli-tools`) archiving first in Wave A.
- Existing `[agents]` configs without `mcp_mode` default to `Auto` with automatic managed-allowlist fallback and in-memory blocked-probe caching.
- Rollback: setting trusted `[agents] mcp_mode = "off"` switches hosted sessions cleanly to Hosted Non-MCP Mode (and user-prompt catalog delivery ensures even resumed sessions see the tool catalog immediately).
