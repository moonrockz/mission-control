# Proposal

## Why

Mission Control operations live across separate surfaces: 55 contract commands in `pkgs/contracts/app/commands.mbt`, hand-wired CLI subcommands in `apps/cli`, Command Palette actions in `apps/web/chrome`, and authoring actions in `pkgs/server/core/agent_actions.mbt`. External tools and AI agents that work in MCP-restricted environments have no uniform, self-describing way to list, inspect, or call Mission Control operations, and the server control endpoint (`POST /control/call`) currently passes JSON inside URL query strings with a 32 KiB limit and refuses HTTP request bodies.

Example: An agent or script in a shell environment where MCP servers are forbidden wants to inspect the Data Dictionary and read a document scorecard for the current workspace. With a canonical tool registry and `mission-control tool`, the caller runs `mission-control tool list --format jsonl`, `mission-control tool describe read_scorecard --format jsonl`, and `mission-control tool call read_scorecard --stdin --format jsonl` through the exact same contract commands, validation checks, and diagnostics as the web UI.

This builds directly on Decision 0004 (*Each operation is a contract command*) and establishes the transport-agnostic tool registry foundation that Wave A Change 2 (`add-agent-tool-bridge-and-mcp`) and Wave B (`add-studio-form-assist`) build on.

## What Changes

- Add a pure, four-target `ParamSchema` DSL and `ToolSpec` registry in `moonrockz/mission-control-contracts` (`pkgs/contracts/app`) covering 100% of server contract commands (verified by test) with:
  - 3-axis classification: `ToolEffect` (`ReadOnly`, `WorkspaceMutation`, `DestructiveMutation`, `AdminOrControl`), `ToolScope` (`WorkspaceScoped`, `ProjectScoped`, `InstanceScoped`), and fail-closed `ToolExposure` (`HostedAndExternal`, `ExternalOnly`, `InternalRpcOnly`);
  - direct contract-wire parameter schemas (`String`, `Integer`, `Int64String`, `Boolean`, `Array`, `Object` with nullable optional fields, `TaggedUnion`, `WorkspaceContext`), an explicit `ToolRequestAdapter` (`Identity` or `ScalarField`), pure emitters for `StandardJsonSchema`, `StrictStructuredOutput`, and TypeScript declarations (`.d.ts`), and an in-process JSON input validator;
  - Code-Mode-ready metadata (`namespace`, `tags`, optional `output_schema`, optional `rdf_term` IRI slot, and structured `ToolErrorCode` values).
- Add server-side tool discovery, policy-gated dispatch over the existing `operations.mbt` handlers, bounded JSON POST body handling in the front-door TCP listener (`pkgs/server/hub.mbt`), authenticated loopback routes (`POST /api/tools/list`, `POST /api/tools/describe`, `POST /api/tools/call`), and a public body-sending client method on `RunningServer` in `moonrockz/mission-control-server`.
- Add the `tool` CLI noun (`mission-control tool list`, `mission-control tool describe <id>`, `mission-control tool call <id>`) in `moonrockz/mission-control-contracts` and `moonrockz/mission-control-cli`, following `cli/jsonl-output` (`--format text|jsonl` with versioned `0.1.0` `tool.*` JSONL records, plus `--schema json|ts` on `describe`, `--stdin`, `--workspace`, `--tag`, `--namespace`, and `--allow-writes`).
- Record `Tool` and `Tool registry` in `.mission-control/dictionary/local.ttl` (with `skos:scopeNote` distinguishing `Tool` from `mission-control-tools`).

Out of scope:

- The stdio MCP server adapter (`mission-control mcp`), turn-scoped hosted tool tokens, hosted `[agents] mcp_mode` configuration, the Hosted Non-MCP JSON tool-call bridge, and Command Palette linkage. Those belong to Wave A Change 2 (`add-agent-tool-bridge-and-mcp`).
- Runtime Data Dictionary RDF description enrichment and `AnyJson` custom-attribute schema nodes. No exposed Wave A command carries product lifecycle, owner, version, or open `x-*` fields; both move to Wave B (`add-studio-form-assist`) alongside PR #171's product authoring commands, where `urn:mc:vocab#` IRIs will resolve strictly from the `Intrinsic` graph to prevent untrusted workspace prompt injection.
- Studio Form Assist (`AuthoringAction::AssistForm` and Products Studio integration). That belongs to Wave B (`add-studio-form-assist`) once PR #171 (`feat/product-authoring-and-lifecycle`) lands on `main`.
- Fixing Issue #172 (`AuthorRegoRule` target picker and new rule pack UI). That ships as an independent standard-flow bugfix pull request.
- Embedding a JavaScript or WebAssembly code-execution sandbox inside the Mission Control server. External Code Mode hosts can consume our emitted JSON Schema and `.d.ts` stubs directly.
- Exposing server-admin, global/user config write, destructive worktree/trash purge, or agent session control commands (`stop_app`, `save_config_file`, `apply_agent_proposal`, `start_agent_session`, `delete_workspace`) to the tool surface. Those remain `InternalRpcOnly` on dedicated CLI subcommands and UI controls.

## Capabilities

### New Capabilities

- `contracts/tool-registry`: Pure typed `ParamSchema` DSL, request adapter, JSON Schema and TypeScript declaration emitters, input validation, and 100% `ToolSpec` command registration with 3-axis effect, scope, and exposure classification plus Code-Mode metadata.
- `app/tool-dispatch`: Server-side tool listing, description, workspace-scoped and policy-gated dispatch over canonical contract handlers, and authenticated HTTP JSON body endpoints (`/api/tools/list`, `/api/tools/describe`, `/api/tools/call`) handled in the front-door loopback listener.
- `cli/tool`: Non-MCP CLI tool mode (`mission-control tool list`, `tool describe`, `tool call`) with `--format text|jsonl`, `--schema json|ts`, `--stdin` payload input, workspace resolution, older-server 404 guidance, and structured error reporting.

### Modified Capabilities

- `contracts/commands`: Add the `tool` noun (`tool list`, `tool describe`, `tool call`) to the canonical CLI command tree.
- `cli/jsonl-output`: Add the versioned `0.1.0` `tool.*` JSONL record types (`tool.summary`, `tool.description`, `tool.result`) and their schema files.

## Tracking

This change is Change 1 of **Wave A** in the Tool Registry and Studio Form Assist campaign (**Campaign flow with landing waves**, owner-approved).

- **Wave A**: `add-tool-registry-and-cli-tools` (this change) and `add-agent-tool-bridge-and-mcp`.
- **Wave B** (scope note; OpenSpec authored after Wave A lands on `main`): `add-studio-form-assist` — durable `ReadOnly` `AuthoringAction::AssistForm` session with pre-packed workspace context, locked-field server invariant, `ProductProfile` preview validation, runtime `Intrinsic`-first RDF enrichment, and inline Products Studio per-field review (PR #171 is already merged on `main`).
- Adversarial review recorded on revision `3c3d807f` (Claude Opus 5.5, independent context); all P0–P3 findings folded into this proposal, design, specs, and blocking tasks before implementation; updated to include all 55 `server_commands` after rebasing onto `ae71928a` (PR #171).
- Tracked under beads campaign epic `moonbase-lyt` (task groups `moonbase-lyt.1` through `moonbase-lyt.4`).

## Impact

- Published modules affected:
  - `moonrockz/mission-control-contracts` (`pkgs/contracts`, `pkgs/contracts/app`): `ParamSchema`, `ToolRequestAdapter`, `ToolSpec`, `tool_registry`, emitters, validator, tool wire DTOs, and `Command::Tool` CLI path definitions. Zero new external dependencies; builds and tests on all four targets (`wasm`, `wasm-gc`, `js`, `native`).
  - `moonrockz/mission-control-server` (`pkgs/server`, `pkgs/server/core`): pure tool policy/projection helpers in `pkgs/server/core`; front-door bounded HTTP JSON body handling in `pkgs/server/hub.mbt`; `/api/tools/{list,describe,call}` handlers in `pkgs/server/tools.mbt` and `pkgs/server/site.mbt`; public body-sending method on `RunningServer` in `pkgs/server/running.mbt`.
  - `moonrockz/mission-control-cli` (`apps/cli/request`, `apps/cli/command`, `apps/cli/output`, `apps/cli/schemas`): `Launcher` body-sending tool method, `tool list`, `tool describe`, and `tool call` subcommands, and versioned `0.1.0` `tool.*` JSONL schemas.
- Test suites affected (`moonrockz/mission-control-tests`): new property-based law suite `tests/tool-registry-laws/` (4 targets), Gherkin acceptance suite `tests/tool-registry-acceptance/` (`native+wasm`, matching `pkgs/server`), `tests/cli-laws` (`tool.*` JSONL record schemas), and `tests/launch-acceptance` real-process scenarios.
- No changes to `moonrockz/mission-control-agents`, `moonrockz/mission-control-web`, `moonrockz/mission-control-desktop`, `moonrockz/mission-control-tools`, `moonrockz/okf`, or `moonrockz/rdf`.
