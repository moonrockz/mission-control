# Proposal

## Why

Once Mission Control has a canonical tool registry (`add-tool-registry-and-cli-tools`), hosted AI agent sessions and external MCP clients still cannot call Mission Control tools directly. Hosted `claude --restricted` sessions have no shell tool (so they cannot invoke `mission-control tool call`), enterprise managed configurations may silently exclude unapproved custom MCP servers even when `--mcp-config` is passed, and server-backed actions in the web Command Palette duplicate metadata separately from the canonical registry.

Example: A developer runs a hosted Mission Control agent session inside a corporate environment where managed Claude settings restrict allowed MCP servers. Under `[agents] mcp_mode = "auto"`, Mission Control mints a turn-scoped capability token, tries its isolated ephemeral MCP config (using explicit `--allowedTools`), observes that `mission-control` did not reach `connected` status in Claude's init stream, aborts the blocked probe cleanly, records a diagnostic, and runs the turn via the Hosted Non-MCP batched JSON tool-call bridge over stdin and `--resume` — executing the exact same workspace-pinned tools. Meanwhile, an external IDE or agent client that permits MCP runs `mission-control mcp` over stdio against the same registry.

## What Changes

- Add an opt-in stdio-to-loopback MCP server adapter (`mission-control mcp`) in `moonrockz/mission-control-contracts` and `moonrockz/mission-control-cli` speaking JSON-RPC 2.0 MCP (`initialize`, `notifications/initialized`, `ping`, `tools/list`, `tools/call`, and `-32601` for unknown methods such as `server/discover`) over `/api/tools/*`:
  - fails closed to `ReadOnly` tools by default unless `--allow-writes` is passed;
  - supports optional `--workspace <path|id>` default binding and `--progressive` mode (exposing a compact 3-tool Code-Mode discovery surface: `mc_tool_search`, `mc_tool_describe`, `mc_tool_call`);
  - supports `--hosted-token-env <VAR>` and `--server-url <loopback-url>` for server-spawned hosted MCP sessions, using the running server binary's absolute executable path and passing `--allow-writes` for `WorkspaceWrite` sessions so MCP and Non-MCP modes expose identical tool sets.
- Add in-memory turn-scoped capability tokens (`X-Mission-Control-Tool-Token`) in `moonrockz/mission-control-server` bound to typed `(@agents_core.SessionId, @agents_core.TurnId, @app.WorkspaceRef, max_effect, max_calls = 32)`, capped at `ReadOnly` for `IsolatedWorktree` sessions, accepted only on `/api/tools/*` for `HostedAndExternal` tools, and revoked on turn end.
- Add trusted-only `[agents] mcp_mode = "off" | "auto" | "required"` (default `"auto"`, with per-provider override under `[agents.providers.<id>]`) in `moonrockz/mission-control-server` (`pkgs/server/core/agents_config.mbt`), rejecting untrusted workspace overrides with a trust-tier diagnostic.
- Extend `moonrockz/mission-control-agents` (`pkgs/agents/core`, `pkgs/agents/dialects/claude`, `pkgs/agents/dialects/codex`, `pkgs/agents/providers/*`) to:
  - pass `--mcp-config <path>` and exact `--allowedTools mcp__mission-control__<tool>` entries in Claude while preserving `--restricted`, `--strict-mcp-config`, and `--disable-slash-commands`, and classify `system` init `mcp_servers` status (`connected` as the sole attachment success);
  - support piping prompts over stdin in `run_streaming_cli` so large bridge rounds never fail with `Argument list too long`;
  - isolate Codex ambient MCP namespaces (`--ignore-user-config --disable apps` when probed) while running Codex on Hosted Non-MCP Mode in Wave A.
- Add the Hosted Non-MCP batched JSON tool-call bridge in `moonrockz/mission-control-server` using a provider-compatible object-root JSON Schema (`kind: "tool_calls" | "final"`, `arguments_json` string per call, `Final`-only schema on the last round, catalog delivered in the user prompt so resumed Claude sessions see it regardless of `--system-prompt-snapshot`, 32 KiB total round result budget, `FallbackAbort` distinct from user cancel, `DiagnosticNotice` routing, and summed multi-round usage).
- Link all nine server-backed actions in `moonrockz/mission-control-web` (`apps/web/chrome`, `apps/web/state`) to their canonical `ToolSpec` IDs while keeping UI-local navigation and layout actions in web chrome.

Out of scope:

- The `ParamSchema` DSL, `ToolSpec` registry, front-door `/api/tools/*` endpoints, and `mission-control tool` CLI commands. Those are defined in Wave A Change 1 (`add-tool-registry-and-cli-tools`), which this change builds on.
- Studio Form Assist (`AuthoringAction::AssistForm` and Products Studio integration). That belongs to Wave B (`add-studio-form-assist`) after Wave A and PR #171 merge to `main`.
- Direct Codex MCP injection (`-c mcp_servers.*`), which can be added in a later change once isolated Codex MCP UX and approval rules are standardized.
- Allowing `IsolatedWorktree` sessions to execute `WorkspaceMutation` Mission Control tools (capped at `ReadOnly` until tool dispatch can target isolated worktree checkouts).
- Remote HTTP/SSE MCP hosting on non-loopback interfaces, OAuth authentication, or MCP resources/prompts/sampling callbacks.
- Migrating UI-local Command Palette navigation, view toggles, or keyboard shortcuts into the server tool registry.

## Capabilities

### New Capabilities

- `cli/mcp`: Opt-in stdio-to-loopback MCP server adapter (`mission-control mcp`) supporting fail-closed `ReadOnly` default, `--allow-writes`, `--workspace`, `--progressive` (`mc_tool_search`, `mc_tool_describe`, `mc_tool_call`), `-32601` unknown-method handling, and `--hosted-token-env` authentication.
- `agents/tool-bridge`: Hosted agent tool execution bridge covering turn-scoped capability tokens, ephemeral MCP injection with `connected`-only attachment verification and managed-allowlist fallback, and the bounded batched JSON tool-call bridge over stdin and `--resume` for Hosted Non-MCP Mode.

### Modified Capabilities

- `contracts/commands`: Add the `mcp` command to the canonical CLI command tree (preserving the `tool` noun and scenarios from `add-tool-registry-and-cli-tools`).
- `app/agents`: Add trusted-only `[agents] mcp_mode` configuration (`off`, `auto`, `required`, defaulting to `auto`) with per-provider override and untrusted override refusal.
- `agents/cli-dialects`: Support optional ephemeral `--mcp-config` paired with exact `--allowedTools` in Claude, classify `system` init `mcp_servers` attachment status, support stdin prompt piping, and harden Codex ambient MCP isolation (`--ignore-user-config --disable apps` when probed).
- `app/command-palette`: Link all nine server-backed Command Palette actions to their canonical `ToolSpec` identifiers while keeping UI-local navigation in web chrome.

## Tracking

This change is Change 2 of **Wave A** in the Tool Registry and Studio Form Assist campaign (**Campaign flow with landing waves**, owner-approved).

- Depends on Wave A Change 1 (`add-tool-registry-and-cli-tools`) in the same wave; archive Change 1 before Change 2.
- Adversarial review recorded on revision `3c3d807f` (Claude Opus 5.5, independent context, verified against live `claude 2.1.345`, `codex-cli 0.174.0`, and Linux container); all P0–P3 findings folded into this proposal, design, specs, and blocking tasks before implementation.
- Wave B (`add-studio-form-assist`) will build on Wave A and PR #171 after both merge to `main`.
- Tracked under beads campaign epic `moonbase-lyt` (task groups `moonbase-lyt.5` through `moonbase-lyt.9`).

## Impact

- Published modules affected:
  - `moonrockz/mission-control-contracts` (`pkgs/contracts`, `pkgs/contracts/app`): `Command::Mcp` CLI path definition, `AgentMcpMode`, and hosted tool-bridge envelope DTOs. Builds on all four targets.
  - `moonrockz/mission-control-agents` (`pkgs/agents/core`, `pkgs/agents/dialects/claude`, `pkgs/agents/dialects/codex`, `pkgs/agents/providers/common`, `pkgs/agents/providers/claude`, `pkgs/agents/providers/codex`): optional `mcp_config_path` and `allowed_mcp_tools` on `TurnRequest`, stdin prompt delivery in `run_streaming_cli`, Claude `--mcp-config` + `--allowedTools` + `McpServerStatusObserved`, and Codex `--ignore-user-config --disable apps` probing.
  - `moonrockz/mission-control-server` (`pkgs/server`, `pkgs/server/core`): typed turn-scoped capability token table in `login.mbt`, trusted `mcp_mode` parsing in `agents_config.mbt`, absolute self-executable resolution, ephemeral MCP config lifecycle, `connected`-only fallback detector with `FallbackAbort` and blocked-probe cache, `DiagnosticNotice` routing, and the Hosted Non-MCP batched JSON tool-call loop in `agents.mbt` / `agents_authoring.mbt`.
  - `moonrockz/mission-control-cli` (`apps/cli/request`, `apps/cli/command`): `mission-control mcp` stdio JSON-RPC 2.0 adapter and progressive discovery projector.
  - `moonrockz/mission-control-web` (`apps/web/chrome`, `apps/web/state`): server-backed Command Palette action linkage to `ToolSpec` metadata plus regenerated `pkgs/server/ui/bundle.mbt`.
- Test suites affected (`moonrockz/mission-control-tests`): property laws (`tests/cli-laws`, `tests/tool-registry-laws`, `tests/web-laws`), Gherkin acceptance tests (`tests/tool-registry-acceptance`), and real-process tests (`tests/launch-acceptance`), plus `mise run test:browser`.
- No changes to `moonrockz/mission-control-tools`, `moonrockz/okf`, `moonrockz/rdf`, or `moonrockz/rego`.
