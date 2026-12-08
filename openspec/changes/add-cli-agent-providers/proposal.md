# Proposal

## Why

After `add-agent-runtime-core`, Mission Control has a pure agent session core, actor/mediator runtime, and pure Claude Code / Codex dialects, yet users cannot run real `claude` or `codex` CLI sessions, persist session logs across restarts, configure agent providers safely, or stream live turns through the server and CLI. Without a fail-closed trust boundary, bounded streaming subprocess runners, cross-instance turn ownership, and an authenticated CLI stream transport, users cannot safely enlist installed agents from `mission-control` or inspect provider readiness in `mission-control doctor`.

Example: a user runs `mission-control agent providers` to see that `claude` and `codex` were resolved to absolute paths on `PATH` and passed capability probes, starts a read-only session with `mission-control agent start --provider codex --workspace . "Summarize the open specs"`, watches live cursor-ordered events stream over the authenticated server stream to stdout, sends a follow-up turn with `mission-control agent send <session-id> "Focus on contracts"`, and later reloads the full transcript from `<BaseFolder>/agents/sessions/` after restarting the server.

## What Changes

- Add native+wasm streaming process runners in `pkgs/agents/providers/claude` and `pkgs/agents/providers/codex` implementing `AgentProvider` over `moonbitlang/async/process`:
  - Fail-closed startup verification: probe resolved absolute executables (rejecting relative/CWD lookups and empty `PATH` segments) for required isolation and resume flags (`--restricted`, `--strict-mcp-config`, `--tools` on `claude`; `exec -s ... resume` on `codex`), pinning the resolved absolute path between probe and turn, and refusing launch if the binary cannot enforce the requested mode.
  - Explicit child environment allowlist (`inherit_env=false`, passing required OS/locale/home/auth variables plus trusted `env_passthrough` keys) and classified security-sensitive flag rejection on trusted `extra_args`.
  - Bounded pre-parse stdout line framing (capped at 1 MiB per line before JSON parsing, with typed failure on oversized/malformed/invalid-UTF-8 output), bounded stderr ring buffer, closed child stdin, and host-appropriate process-tree cancellation (`SIGTERM` on POSIX to bypass the background launcher's ignored `SIGINT`, `SIGBREAK` on Windows, with process-group/job-object teardown within a 3-second grace window).
  - Real `WorktreeBinding` capture for Codex `IsolatedWorktree` initial turns and verified reuse on resume (refusing resume if the bound checkout cannot be verified).
- Add trust-tiered `[agents]` configuration loading in `pkgs/server/core` using `moon-lander-config@0.20.0`:
  - Auto-discover built-in `claude` and `codex` binaries on `PATH` with zero required configuration.
  - Allow **trusted (`System` and `User`)** layers to enable/disable providers, override executable paths (`command`), set default models/profiles, configure `env_passthrough`, set `max_mutation_policy` ceilings, and configure session storage (`storage_dir` and `session_scope = "shared" | "instance"`).
  - Restrict **untrusted (`Project` and `Local`)** repo-local layers to non-escalating advisory hints (`preferred_provider` already enabled in Trusted config; workspace-contained `context_paths` verified by physical `real_path` at point of use) and emit typed diagnostics whenever an untrusted file attempts to set restricted keys.
- Wire durable event-sourced session storage in `pkgs/server` via `moonrockz/eventing-jsonl` (defaulting to `<BaseFolder>/agents/sessions/`, honoring `MISSION_CONTROL_HOME`, or `<BaseFolder>/instances/<instance>/agents/sessions/` when `session_scope = "instance"`, or a trusted `storage_dir`), enforcing per-turn `TurnOwner` ownership across instances and automatic `RecoverOrphanedTurn` -> `TurnInterrupted` reconciliation on restart.
- Host `SessionRuntime` in `pkgs/server` with clean server shutdown join/reap, bridging committed cursor-ordered `agent_session_event` envelopes both to SignalR (`Views::publish`) and to a new authenticated local NDJSON HTTP stream endpoint (`GET /api/agents/sessions/<id>/stream?after=<seq>`) so CLI clients stream live turns without gaps or duplicates.
- Add typed agent commands, effective allowed mutation policies, snapshot watermarks (`last_committed_sequence`), `client_request_id` idempotency, and a versioned CLI JSONL contract (`v: "0.1.0"`) to `pkgs/contracts`, register the `agent` CLI noun (`providers`, `start`, `send`, `sessions`, `show`, `cancel`), and extend `mission-control doctor` with `agents.config` and `agents.providers` checks.

Out of scope:

- Domain-specific authoring actions (`AuthorDocument`, `AuthorDataDictionary`, `AuthorRegoRule`, `ResolveFindings`) and OKF/RDF/Rego/Rubric post-turn verification (covered by `add-agent-authoring-actions`).
- Rabbita Web/Desktop UI views, drawers, and contextual triggers (covered by `add-agent-web-ui`).
- Non-CLI or additional agent providers (OpenSeek, Antigravity, Devin, Cursor, GitHub Copilot, Grok).
- Implementing `moonrockz/eventing-jsonl` itself (tracked upstream in `moonrockz/eventing`).

## Capabilities

### New Capabilities

- `agents/cli-providers`: Native and Wasm fail-closed streaming CLI provider runners for Claude Code and Codex, absolute executable resolution, environment allowlisting, bounded stdout framing, process-tree cancellation, and capability/flag probes.
- `app/agents`: Server-side agent session hosting with `TurnOwner` crash recovery, trust-tiered `[agents]` configuration and storage placement, authenticated NDJSON HTTP and SignalR cursor-ordered streaming, and `mission-control agent` CLI subcommands with versioned JSONL output.

### Modified Capabilities

- `contracts/commands`: Add the `agent` CLI noun and verbs, shared typed agent session RPC commands (with `client_request_id`, `effective_allowed_mutations`, and `last_committed_sequence`), the `agent_session_event` wire event, and versioned CLI JSONL record schemas.
- `cli/doctor`: Clarify the all-pass precondition and add `agents.config` and `agents.providers` diagnostic checks with explicit per-availability statuses.

## Tracking

- Campaign epic: `moonbase-wfh` (campaign flow approved; Wave A, change 2 of 4). Change issue: `moonbase-wfh.2` (depends on `moonbase-wfh.1`).
- External upstream dependency: `moonrockz/eventing-jsonl` (verified against competing-append, torn-batch, private-permission, and stream-ID gates before Wave A `Strict` landing).
- Adversarial review recorded: Codex `gpt-6.2-sol` (`reasoningEffort: high`) against base `9e70b894c61c`; all 10 findings (C1–C10) reconciled in this revision, with runtime/behavioral closure checks tracked as blocking tasks in `tasks.md`.

## Impact

- `moonrockz/mission-control-agents`: new `providers/claude` and `providers/codex` sub-packages (`native+wasm`), depending on `moonbitlang/async/process`.
- `moonrockz/mission-control-contracts`: new `agent` CLI command tree entries and typed RPC/JSONL DTOs in `pkgs/contracts/app/agents.mbt` (four-target).
- `moonrockz/mission-control-server`: `[agents]` trust-tier config parser in `pkgs/server/core`, `SessionRuntime` host, `eventing-jsonl` store wiring, authenticated `/api/agents/sessions/<id>/stream` endpoint, RPC handlers in `operations.mbt`, and SignalR bridge in `hub.mbt`.
- `moonrockz/mission-control-cli`: `mission-control agent ...` commands (streaming via local NDJSON endpoint) and `doctor` agent checks.
- `moonrockz/mission-control-tests`: cross-platform planted-binary lifecycle tests in `tests/launch-acceptance/` (exercised on Linux, macOS, and Windows in `smoke-tests.yml`), trust-tier config laws, contract/JSONL literal-fixture laws, and `doctor` acceptance scenarios.
- Dependencies between changes: requires `add-agent-runtime-core` in Wave A and archives immediately after it.
