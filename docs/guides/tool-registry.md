# Tool Registry and CLI Tool Mode

Mission Control exposes its server operations through a canonical **Tool registry** (`pkgs/contracts/app/tool_registry.mbt`). Every server contract command has a registered `ToolSpec` with a three-axis classification (`effect`, `scope`, and fail-closed `exposure`), a typed `ParamSchema`, and a request adapter.

Use `mission-control tool` whenever a developer, script, or shell-capable AI agent needs to discover, inspect, and invoke Mission Control tools without Model Context Protocol (MCP).

> [!NOTE]
> A **Tool** (`mission-control tool`) is a registered, policy-gated Mission Control server operation. It is distinct from the separate `mission-control-tools` (`apps/tools`) repository factory binary.

## Commands

### `mission-control tool list`

Lists tools exposed to external callers. By default, only `ReadOnly` tools are listed.

```sh
# Human-readable table of read-only tools
mission-control tool list

# Versioned JSONL stream (v: "0.1.0", record key "tool.summary")
mission-control tool list --format jsonl

# Filter by namespace or tag, and opt in to WorkspaceMutation tools
mission-control tool list --namespace products --allow-writes --format jsonl
mission-control tool list --tag preview --format jsonl
```

Options:

- `--tag TAG`: Filter tools by tag.
- `--namespace NAME`: Filter tools by namespace (`products`, `dictionary`, `documents`, `scorecard`, `rules`, `problems`, `sdlc`, `sources`, `intent`, `knowledge`, `comments`, `workspaces`, `projects`, `runs`, `profiles`, `agents`, `reviews`, `work`, `workflows`, `decisions`, `server`).
- `--allow-writes`: Include `WorkspaceMutation` tools in the listing.
- `--instance NAME`: Target a specific Mission Control server instance.
- `--format text|jsonl`: Output as a text table (default) or `v: "0.1.0"` `tool.summary` JSONL records.

### `mission-control tool describe <TOOL_ID>`

Prints the Draft 2020-12 JSON Schema or TypeScript declaration for one exposed tool.

```sh
# Plain JSON Schema on stdout
mission-control tool describe read_scorecard

# Versioned JSONL record (v: "0.1.0", record key "tool.description")
mission-control tool describe read_scorecard --schema json --format jsonl

# Deterministic TypeScript declaration for code-generation workflows
mission-control tool describe read_scorecard --schema ts
```

Options:

- `--schema json|ts`: Schema format — `json` (default) or `ts`.
- `--instance NAME`: Target a specific server instance.
- `--format text|jsonl`: Print the schema directly (default) or wrap it in one `tool.description` JSONL record.

### `mission-control tool call <TOOL_ID>`

Invokes one exposed tool over the authenticated loopback HTTP JSON endpoint (`POST /api/tools/call`, supporting request bodies up to 1 MiB).

```sh
# Inline JSON arguments (workspace resolved from current working directory)
mission-control tool call read_document_text --json-arg '{"path":"README.md"}'

# Pipe larger JSON payloads over stdin and emit a v: "0.1.0" tool.result record
printf '{"path":"README.md"}' | mission-control tool call read_document_text --stdin --format jsonl

# Explicitly select a workspace and opt in to WorkspaceMutation
printf '{"pref_label":"Release Gate","definition":"A policy check before release.","alt_labels":[]}' \
  | mission-control tool call add_dictionary_concept --stdin --workspace main --allow-writes --format jsonl
```

Options:

- `--json-arg JSON`: Inline JSON object arguments (cannot be combined with `--stdin`).
- `--stdin`: Read the JSON object arguments from standard input.
- `--workspace WORKSPACE`: Workspace URN, short ID, name, or folder path. When omitted on a `WorkspaceScoped` tool, the CLI resolves the current working directory against registered workspaces.
- `--allow-writes`: Required to invoke `WorkspaceMutation` tools. Without it, the server refuses with `PolicyDenied` (HTTP 422, exit code 1) and writes nothing.
- `--instance NAME`: Target a specific server instance.
- `--format text|jsonl`: Print formatted JSON (default) or emit one `v: "0.1.0"` `tool.result` JSONL record on stdout.

## Three-Axis Classification and Exposure Model

All 83 server contract commands are registered in the canonical **Tool registry** in the exact order of `server_commands`, classified along three orthogonal axes:

- **Effect:** `ReadOnly`, `WorkspaceMutation`, `DestructiveMutation`, or `AdminOrControl`.
- **Scope:** `WorkspaceScoped`, `ProjectScoped`, or `InstanceScoped`.
- **Exposure:**
  - `HostedAndExternal` (26 tools): 21 `ReadOnly` workspace inspection/preview tools (including `read_rule_plan` and `read_rule_definition`) and 5 `WorkspaceMutation` authoring tools (`add_dictionary_concept`, `save_product_resource`, `archive_product_resource`, `restore_product_resource`, `bin_product_resource`).
  - `ExternalOnly` (24 tools): 14 `ReadOnly` server/project/run/work/review/decision/agent inspection tools (including `list_workspace_work`, `list_workspace_reviews`, and `read_workspace_decision`) and 10 `WorkspaceMutation` tools (`adopt_intent`, `materialize_intent`, `apply_intent_reconcile`, `save_workspace_workflow`, `add_comment`, `set_thread_state`, `attach_resource`, `convert_notes_log`, `create_workspace`, `rename_workspace`).
  - `InternalRpcOnly` (33 commands): Administrative, UI-chrome, workspace-binding, trusted-writer review submission (`submit_review_response`), destructive (`purge_product_trash`, `reset_workspace`, `delete_workspace`), and agent-control commands (`start_agent_session`, `send_agent_turn`, `cancel_agent_session`, `apply_agent_proposal`, `save_config_file`, `stop_app`). Never callable through `/api/tools/*` or `mission-control tool`.

## Older Running Servers

If `mission-control tool` connects to an older running server that does not implement `/api/tools/*`, the server responds with plain HTTP 404. The CLI detects this, reports both the CLI version and the running server version, and tells you to stop the older server (`mission-control stop`) and retry.

## Opt-In Stdio MCP Adapter (`mission-control mcp`)

External MCP clients and isolated hosted sessions can invoke the exact same **Tool registry** over newline-delimited JSON-RPC 2.0 on standard input and output:

```sh
# Fail-closed ReadOnly MCP adapter (default)
mission-control mcp

# Permit WorkspaceMutation tools explicitly
mission-control mcp --allow-writes

# Progressive 3-tool discovery surface (mc_tool_search, mc_tool_describe, mc_tool_call)
mission-control mcp --progressive

# Bind a default workspace or target a specific server instance
mission-control mcp --instance dev --workspace /path/to/repo
```

Flags:

- `--read-only` (default) / `--allow-writes`: Fail-closed effect gate (`ReadOnly` by default; `InternalRpcOnly` and `DestructiveMutation` are never exposed).
- `--progressive`: Advertises three compact discovery tools (`mc_tool_search`, `mc_tool_describe`, `mc_tool_call`) instead of expanding all tools in `tools/list`.
- `--workspace WORKSPACE`: Default workspace ID or folder path for `WorkspaceScoped` tools.
- `--instance NAME`: Server instance to connect to (conflicts with `--hosted-token-env`).
- `--hosted-token-env VAR` and `--server-url URL`: Hosted-session mode reading a turn-scoped `X-Mission-Control-Tool-Token` from environment variable `VAR` and rejecting any non-loopback `--server-url`.

All JSON-RPC protocol frames go strictly to standard output (enforcing a 1 MiB per-line limit and returning `-32601` for unknown methods and `-32700` for malformed JSON without exiting); diagnostics go strictly to standard error.

## Hosted Agent Tool Modes (`[agents] mcp_mode`)

Mission Control hosted AI agent sessions support both isolated MCP Mode and shell-free **Hosted Non-MCP Mode** over the exact same permitted tool matrix (`ReadOnly` and `IsolatedWorktree` expose only `ReadOnly` `HostedAndExternal` tools; `WorkspaceWrite` also permits `WorkspaceMutation` tools).

Configure `mcp_mode` exclusively in trusted (`System` or `User`) configuration (untrusted `Project` / `Local` repository files cannot override it):

```toml
[agents]
mcp_mode = "auto" # "off" | "auto" (default) | "required"

[agents.providers.claude]
mcp_mode = "auto"
```

- **`auto` (default):** On native builds with a registered workspace and an MCP-capable Claude CLI (`--mcp-config` + `--allowedTools`), the server mints a turn-scoped capability token (`max_calls = 32`), writes an ephemeral `0600` MCP config pointing to the running native binary, and verifies `mission-control` reaches `status == "connected"` in Claude's `system` init frame. If an enterprise managed allowlist blocks custom MCP servers (`mcp_servers: []`), the server aborts the probe cleanly (never recording a user cancellation), caches the blocked state, records a diagnostic, and completes the turn through **Hosted Non-MCP Mode**.
- **`off`:** Skips MCP completely and runs **Hosted Non-MCP Mode** directly — delivering the compact tool catalog in the user prompt over stdin and running up to 4 batched JSON rounds (up to 8 calls per round, 32 KiB total result cap per round, `Final`-only on round 4) via `--resume`.
- **`required`:** Fails closed with a clear refusal if `mission-control` MCP cannot reach `connected` status or if the session targets an unregistered folder.
