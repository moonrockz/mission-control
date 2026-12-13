# app/agents Specification

## Purpose

Host durable, event-sourced AI agent sessions in the Mission Control server with trust-tiered `[agents]` configuration, user-level configurable storage, cross-instance turn ownership and crash recovery, cursor-ordered SignalR and authenticated HTTP NDJSON streaming, and `mission-control agent` CLI subcommands.

## Requirements

### Requirement: Trust-tiered agents configuration and physical path containment
The server SHALL load `[agents]` through isolated trust layers, SHALL restrict `storage_dir`, `session_scope`, `command`, `extra_args`, `env_passthrough`, `default_provider`, `max_mutation_policy`, and `mcp_mode` (`off`, `auto`, `required`, defaulting to `auto`) to trusted (`System`/`User`) layers, SHALL expose `effective_allowed_mutations`, SHALL verify untrusted `context_paths` by physical `real_path` inside the workspace root, and SHALL record diagnostics for refused untrusted keys.

#### Scenario: Untrusted repo config cannot override executable command
- **WHEN** a workspace `.mission-control.toml` sets `[agents.providers.codex] command = "/tmp/evil"`
- **THEN** the server ignores that override, retains the trusted or `PATH`-discovered absolute executable, and records a trust-tier diagnostic

#### Scenario: Untrusted repo config cannot override mcp_mode
- **WHEN** a workspace `.mission-control.toml` sets `[agents] mcp_mode = "required"`
- **THEN** the server ignores that override, retains the trusted `mcp_mode` setting, and records a trust-tier diagnostic

#### Scenario: Trusted user config selects per-provider mcp_mode
- **WHEN** trusted user config sets `[agents] mcp_mode = "auto"` and `[agents.providers.claude] mcp_mode = "off"`
- **THEN** hosted Claude sessions resolve `mcp_mode = Off` while other providers inherit `Auto`

#### Scenario: Untrusted repo config symlink context path escaping workspace is rejected
- **WHEN** a workspace `.mission-control.toml` lists a relative `context_paths` entry whose symlink resolves outside the workspace root
- **THEN** the server refuses to read that path and records a containment diagnostic

#### Scenario: Untrusted repo config may supply non-escalating advisory preferred provider
- **WHEN** a workspace `.mission-control.toml` sets `[agents] preferred_provider = "claude"` and `claude` is enabled in trusted configuration
- **THEN** the server records `claude` as the workspace's advisory preferred provider without escalating mutation ceilings

### Requirement: Configurable user-level session storage, turn ownership, and crash recovery
The server SHALL default durable session storage to `<BaseFolder>/agents/sessions/` (or `<BaseFolder>/instances/<instance>/agents/sessions/` for `session_scope = "instance"`, or trusted `storage_dir`) persisted via `moonrockz/eventing-jsonl` with private permissions, SHALL enforce `TurnOwner` arbitration across instances (`OwnedByOtherInstance`), and SHALL recover orphaned active turns via `RecoverOrphanedTurn` -> `TurnInterrupted`.

#### Scenario: Sessions persist and recover orphaned turns across server restarts
- **WHEN** a server commits `TurnSubmitted`, crashes before turn completion, and restarts against the same `MISSION_CONTROL_HOME`
- **THEN** the restarted server reconciles the orphaned turn to `TurnInterrupted`, preserves prior transcript history, and accepts a new follow-up turn

#### Scenario: Second instance refuses cancelling a live foreign-owned turn
- **WHEN** instance `stable` owns a running turn in shared storage and instance `dev` invokes `cancel_agent_session` for that session
- **THEN** instance `dev` refuses with `OwnedByOtherInstance("stable")` while allowing read-only session inspection

### Requirement: Cursor-ordered live streaming over SignalR and authenticated HTTP NDJSON
WHEN an active agent session commits events, the server SHALL publish cursor-ordered `agent_session_event` notifications (`session_id`, `sequence`, payload) to authenticated SignalR views AND SHALL serve an authenticated local HTTP NDJSON stream endpoint (`GET /api/agents/sessions/<session_id>/stream?after=<sequence>`) that replays committed events after the cursor and tails live commits through the turn's terminal event without gaps or duplicates.

#### Scenario: CLI stream endpoint delivers early events and recovers across cursor reconnect
- **WHEN** a client starts a turn against a planted CLI that emits immediately, reads from `after = start_sequence - 1`, disconnects at cursor `k`, and reconnects with `after = k`
- **THEN** the client receives the first record before process exit and receives every remaining event through the terminal event without gaps or duplicates

### Requirement: Agent CLI subcommands and versioned JSONL output
WHEN a user runs `mission-control agent` (`providers`, `start`, `send`, `sessions`, `show`, or `cancel`), the CLI SHALL invoke the shared server commands, SHALL stream live turn output over the authenticated NDJSON endpoint for `start` and `send`, and SHALL emit versioned `v: "0.1.0"` JSONL records (`agent.provider`, `agent.session`, `agent.event`, `agent.turn.result`, `agent.error`) when `--format jsonl` is selected.

#### Scenario: CLI lists discovered providers with effective capabilities
- **WHEN** a user runs `mission-control agent providers --format jsonl`
- **THEN** standard output emits one `agent.provider` JSONL record per provider with `v: "0.1.0"`, availability status, and `effective_allowed_mutations`

#### Scenario: CLI starts and resumes a multi-turn session with terminal record
- **WHEN** a user runs `mission-control agent start --provider codex --workspace . --format jsonl "Hello"` followed by `mission-control agent send <session-id> --format jsonl "Follow up"`
- **THEN** each invocation streams ordered `agent.event` records ending with one `agent.turn.result` record and exits with status 0

### Requirement: Recent activity in the active workspace
WHEN a client lists sessions for a workspace, the server SHALL return only sessions for that workspace in descending order of their last event in the global log at the time of the list scan.

#### Scenario: Activity on an older session
- **WHEN** A and B belong to the active workspace, C belongs to another workspace and events occur in order A, B, A, C
- **THEN** the list contains A followed by B exactly once each, including after a restart

### Requirement: Resolve model and effort before submission
WHEN the server receives a new start or follow-up, the server SHALL validate model and effort against the selected provider, use its configured model or CLI default when the model is absent, and refuse unsupported explicit effort before committing a turn. The server SHALL preserve idempotent replay and existing mutation limits.

#### Scenario: Provider no longer offers the effort
- **WHEN** a new request asks for High after the selected model loses that option
- **THEN** the server explains the refusal and starts no turn

#### Scenario: A previous request already succeeded
- **WHEN** the client resends a committed request with its original request ID after provider options change
- **THEN** the server returns the original result without starting another turn

#### Scenario: Custom model with default effort
- **WHEN** the client sends a valid custom model identifier with no effort
- **THEN** the provider receives that identifier and no effort override

### Requirement: Hosted session orientation
WHEN preparing a hosted turn, the server SHALL supply deterministic Mission Control system context within the available byte budget, including project, workspace, available branch and workflow, action, mutation policy, supplied focus and pointers to permitted tools and project guidance as space permits.

#### Scenario: General session without advisory paths
- **WHEN** Claude or Codex receives a general turn with room for orientation and no advisory paths
- **THEN** it receives workspace orientation and guidance matching the actual tool transport

#### Scenario: Launch from a view
- **WHEN** a client supplies the optional view_context on a new session and the quoted value fits
- **THEN** the first turn receives the view as quoted data without changing the bound target or permissions
- **AND** older requests without the field still work

#### Scenario: Little space remains
- **WHEN** optional guidance exceeds the remaining UTF-8 byte budget
- **THEN** whole sections are omitted without truncating the user prompt or breaking Unicode
