# Design

## Context

`add-agent-runtime-core` provides the pure `AgentSession` decider (with `TurnOwner`, `ClientRequestId`, `RecoverOrphanedTurn`, cumulative usage normalization, and watermarked projections), the `moon-lander@0.20.0` actor/mediator runtime, and the pure fail-closed `claude` and `codex` dialect parsers. Mission Control's server (`pkgs/server`) builds on `native` and `wasm`, launches background servers with `SIGINT` ignored (`pkgs/server/start.mbt:335`), resolves local control calls over authenticated HTTP (`pkgs/server/running.mbt`), enforces config trust tiers in `pkgs/server/core/mount_config.mbt`, resolves user data paths through `BaseFolder::of_env`, and fans out events over SignalR in `pkgs/server/hub.mbt`.

This design covers Change 2 (`add-cli-agent-providers`) of Wave A: running real `claude` and `codex` CLIs safely behind `AgentProvider`, resolving trust-tiered `[agents]` configuration, persisting session streams through `moonrockz/eventing-jsonl`, and exposing cursor-ordered live streaming over both SignalR and authenticated local HTTP for the CLI.

## Goals / Non-Goals

**Goals:**
- Enforce fail-closed startup isolation on Claude Code (`--restricted`, `--strict-mcp-config`, `--disable-slash-commands`, `--tools`) and verified resume/sandbox ordering on Codex (`exec -s ... -C ... --ignore-rules --json resume <handle>`), refusing launch if the installed binary cannot enforce the requested mode.
- Eliminate workspace-influenced execution hazards: pin resolved absolute executables (no Windows CWD lookup or relative `PATH` entries), resolve `context_paths` via physical `real_path` containment at point of use, build child environments from an explicit allowlist (`inherit_env=false`), and reject security-sensitive overrides in trusted `extra_args`.
- Bound stdout line framing (`<= 1 MiB` per line) **before** JSON decoding so oversized or unterminated child output cannot exhaust server memory or stall concurrent RPCs.
- Guarantee deterministic process-tree cleanup across POSIX (`SIGTERM` + descendant tree `SIGKILL`, bypassing inherited `SIGINT` ignore) and Windows (`SIGBREAK` + `%SystemRoot%\System32\taskkill.exe /PID <pid> /T /F` + `TerminateProcess`) during caller cancel, `stop_app`, and `SIGTERM`.
- Deliver gap-free, duplicate-free live streaming to both SignalR views and CLI clients from one authoritative committed cursor (`SessionSequence`), with `TurnOwner` arbitration and crash recovery across shared-storage instances.
- Specify an exact versioned CLI JSONL wire contract (`v: "0.1.0"`) testable against literal fixtures on all four targets.

**Non-Goals:**
- Concrete authoring actions or OKF/RDF/Rego/Rubric verification (`add-agent-authoring-actions`).
- Web or desktop UI components (`add-agent-web-ui`).
- Implementing `moonrockz/eventing-jsonl` inside Mission Control (wired directly via `moonrockz/eventing` store traits from the published `moonrockz/eventing-jsonl` module).

## Decisions

Follow one worked journey: a user runs `mission-control agent start --provider claude --workspace /work/repo "Review docs"`. The server verifies the pinned absolute `claude` binary supports `--restricted --strict-mcp-config --tools`, validates `MutationPolicy::ReadOnly` against the provider's effective allowed policies, starts the session with `client_request_id` and `TurnOwner`, returns `(session_id, turn_id, start_sequence)` to the CLI, and spawns `claude` with an allowlisted environment and closed stdin. The CLI immediately opens `GET /api/agents/sessions/<id>/stream?after=<start_sequence - 1>` using the server's local auth header and streams every committed event in sequence order to stdout until the terminal event arrives.

### PROV-1. Fail-closed `native+wasm` CLI provider runners, bounded framing, and process-tree cancellation

Implement `ClaudeCliProvider` (`pkgs/agents/providers/claude`) and `CodexCliProvider` (`pkgs/agents/providers/codex`) using `moonbitlang/async/process`:

#### Streaming CLI turn lifecycle

```mermaid
sequenceDiagram
  participant Actor as DeciderActor (TurnOwner)
  participant Prov as CliProvider (claude/codex)
  participant Proc as Child Process Group / Job
  participant Frame as Bounded Line Framer (<=1 MiB)
  participant Dial as Pure Dialect Classifier
  participant Stream as EventStore -> SignalR & CLI NDJSON

  Actor->>Prov: run_turn(TurnRequest, resolved_exe, sink, cancel)
  Prov->>Dial: build_argv(request)
  Prov->>Proc: spawn(abs_exe, argv, cwd, inherit_env=false, allowlist_env, stdin=closed)
  loop Bounded bytes until LF (<= 1 MiB)
    Proc-->>Frame: chunk
    Frame->>Dial: validate UTF-8 + parse JSON + classify
    Dial-->>Actor: commit SessionEvent (monotonic SessionSequence)
    Actor->>Stream: post-commit publish (SignalR + HTTP NDJSON tail)
  end
  alt Cancel / stop_app / SIGTERM
    Actor->>Prov: cancel
    Prov->>Proc: POSIX SIGTERM / Win SIGBREAK (3s grace) -> process-tree kill
  end
  Proc-->>Prov: exit status + bounded stderr
  Prov-->>Actor: TurnOutcome (answer, structured_output, handle, effective_cwd, usage)
```

- **Fail-closed capability probing (`ProviderAvailability`):**
  - Resolve the executable to an absolute path once (mirroring `apps/cli/starter.mbt`: reject relative or empty `PATH` segments and never search the current working directory on Windows) and pass that exact resolved absolute path to both probe and turn spawn.
  - Probe `<abs_exe> --version` and `<abs_exe> --help` under a 3-second bounded timeout.
  - `Available(version, supported_mutations)` means **verified compatible CLI syntax and isolation flags** (NOT live cloud authentication, which is reported only at turn time):
    - `claude`: requires `--restricted`, `--strict-mcp-config`, `--disable-slash-commands`, `--tools`, `--output-format`, and `--include-partial-messages`; otherwise classified `Unusable("unsupported Claude CLI version or missing isolation flags")` and refused fail-closed.
    - `codex`: requires `exec`, `--json`, `-s`, `-C`, `--ignore-rules`, and `resume`; `IsolatedWorktree` is advertised only when `--worktree` is present and the runner captures/verifies the created worktree root (`effective_working_dir`) for `WorktreeBinding`.
  - Other variants: `NotFound`, `Disabled`, `Unusable(reason)` (including probe timeout).
- **Child environment allowlist & flag sanitization:**
  - Spawn with `inherit_env=false`, constructing the child environment strictly from an explicit host baseline allowlist (`PATH`, `HOME`/`USERPROFILE`, `TMPDIR`/`TEMP`/`TMP`, `LANG`/`LC_*`, `SystemRoot`/`COMSPEC` on Windows, provider auth vars such as `ANTHROPIC_API_KEY`/`OPENAI_API_KEY`/`CODEX_HOME`, plus explicitly configured trusted `env_passthrough` names). Never inherit `MISSION_CONTROL_*` secrets or arbitrary parent environment variables.
  - Validate trusted `extra_args` through a flag classifier covering aliases, `-c`/`--config` keys, and option values; refuse any override of launcher-owned security or wire-format flags (`--permission-mode`, `--dangerously-*`, `--sandbox`, `-s`, `--output-format`, `--tools`, `--restricted`, `--strict-mcp-config`, `--ignore-rules`, `--worktree`, `-C`).
- **Bounded pre-parse stdout framing:**
  - Read child stdout via a bounded incremental framer (not unbounded `read_until("\n")`) capping each line at `1_048_576` bytes before UTF-8 validation and JSON parsing.
  - If a line exceeds the cap, contains invalid UTF-8, or contains malformed JSON: record a bounded diagnostic, trigger clean child teardown, and settle the turn with a typed `Failed` outcome (`StreamLineTooLarge`, `StreamInvalidUtf8`, `StreamMalformedJson`) without blocking concurrent server RPCs.
- **Process-tree cancellation across platforms & background servers:**
  - Because `pkgs/server/start.mbt:335` launches background servers with `SIGINT` ignored (which child processes inherit on POSIX), use `SIGTERM` on POSIX and `SIGBREAK` on Windows for the 3-second graceful flush window (waking early when the child exits so recycled PIDs are never signalled), followed by pure-MoonBit process-tree termination (POSIX `/bin/ps` or `/usr/bin/ps` deepest-first descendant walk + `SIGKILL`, Windows `%SystemRoot%\System32\taskkill.exe /PID <pid> /T /F` + `TerminateProcess` with `inherit_env=false`) so descendant helpers holding stdout pipes cannot hang teardown on either `native` or `wasm` without C FFI stubs.
  - `pkgs/server/serve.mbt` drains `AgentService` (cancelling and reaping all owned agent process trees within the shutdown drain budget) before stopping the server.
- **Direct shared-store orchestration with incremental in-memory state:**
  - `pkgs/server/agents.mbt` drives the pure `@agents_core` decider and projection views directly over `moonrockz/eventing-jsonl` (wrapped with `PrivateOsFileSystem` enforcing `0o700`/`0o600` permissions and Windows retry-aware `replace_file`) rather than holding long-lived single-process actor caches, so multiple Mission Control instances sharing `<BaseFolder>/agents/sessions/` always arbitrate `TurnOwner` against the authoritative durable log. During an active local turn, `spawn_provider_turn` advances `LoadedSession` incrementally in memory per committed delta (reloading only on optimistic-concurrency conflict such as concurrent `CancelRequested`) to avoid $O(N^2)$ per-delta stream reloads.

### PROV-2. Trust-tiered `[agents]` configuration and storage placement

Extend `pkgs/server/core` with a pure `agents_config.mbt` loader built on `moon-lander-config@0.20.0`, reusing the isolated-layer `TrustTier` separation from `pkgs/server/core/mount_config.mbt`:

| Setting | Trusted (`System` / `User`) | Untrusted (`Project` / `Local`) |
| --- | --- | --- |
| `[agents] storage_dir`, `session_scope` (`shared` \| `instance`) | Allowed | Refused (diagnostic emitted) |
| `[agents] default_provider`, `max_mutation_policy` | Allowed | Refused (diagnostic emitted) |
| `[agents.providers.<id>] enabled`, `command`, `model`, `extra_args`, `env_passthrough`, `max_mutation_policy` | Allowed | Refused (diagnostic emitted) |
| `[agents] preferred_provider`, `context_paths` | Allowed | Allowed (advisory only: `preferred_provider` must be enabled in Trusted config; each `context_path` is resolved via physical `real_path` containment inside the workspace root at point of use) |

- **Effective allowed mutations:** `list_agent_providers(workspace_id?)` returns both `declared_capabilities` and `effective_allowed_mutations` (intersection of the provider's verified capabilities with the effective trusted `max_mutation_policy` ceiling for that provider/workspace).
- **Storage path resolution (pure in `pkgs/server/core`):**
  1. Trusted explicit `agents.storage_dir` (validated absolute `FolderPath`), else
  2. If `agents.session_scope == Instance`: `<BaseFolder>/instances/<instance>/agents/sessions/`, else
  3. Default (`agents.session_scope == Shared`): `<BaseFolder>/agents/sessions/` (honoring `MISSION_CONTROL_HOME`).

### PROV-3. Shared-store turn ownership, crash recovery, and unified cursor streaming

- **Turn ownership & cross-instance arbitration:**
  - Every `TurnSubmitted` commits `TurnOwner(instance_id, run_nonce)` where `run_nonce` is generated fresh per server process start.
  - When a second Mission Control instance reads a session from shared `<BaseFolder>/agents/sessions/`, it may inspect the transcript and tail committed events read-only. If a caller asks a non-owning instance to `cancel_agent_session` or `send_agent_turn` while a foreign `TurnOwner` is still live (verified via the owner instance's `server.lock` / `server.json`), the server refuses with typed `OwnedByOtherInstance(instance_id)`.
  - If the recorded `TurnOwner` belongs to a dead run (same instance with an older `run_nonce` after restart, or another instance whose lock is no longer held), the server commits `RecoverOrphanedTurn` -> `TurnInterrupted` once (optimistic concurrency arbitrates competing recoverers) before admitting new turns.
- **Unified committed cursor for SignalR and CLI streaming:**
  - Every persisted `SessionEvent` carries a monotonic per-session `sequence : Int64`. `read_agent_session` returns projected turns alongside `last_committed_sequence : Int64` (and optional committed events after a caller-supplied `after_sequence`).
  - `start_agent_session` and `send_agent_turn` accept `client_request_id : ClientRequestId?` for idempotency and immediately return `(session_id, turn_id, start_sequence)` once `TurnSubmitted` commits.
  - SignalR views receive committed `agent_session_event` envelopes `(session_id, sequence, payload)` over the existing authenticated local view hub (`Views::publish`).
  - CLI clients (`mission-control agent start` / `send`) subscribe to an authenticated local HTTP NDJSON endpoint `GET /api/agents/sessions/<session_id>/stream?after=<sequence>` (using the same instance auth header as local control requests) served by a front-door loopback TCP multiplexer in `pkgs/server/hub.mbt` (because SignalR's HTTP fallback buffers full `Bytes` replies), which writes true chunked HTTP/1.1 NDJSON frames immediately after each commit while splicing all other HTTP and SignalR WebSocket traffic to the internal SignalR server—eliminating the race between unary `start` and early/terminal events.

### PROV-4. Shared contracts (`pkgs/contracts`), CLI JSONL wire schema, and `doctor` checks

- Add `pkgs/contracts/app/agents.mbt` (four-target, standard constructor-wrapper union encoding):
  - Commands: `list_agent_providers`, `list_agent_sessions`, `read_agent_session`, `start_agent_session`, `send_agent_turn`, `cancel_agent_session`.
  - Event: `agent_session_event` (`session_id`, `sequence`, `turn_id?`, typed event payload).
- Add the `agent` noun to `pkgs/contracts/contract.mbt`: `agent providers`, `agent start`, `agent send`, `agent sessions`, `agent show`, `agent cancel` (`mission-control.agent.*`).
- **Versioned CLI JSONL contract (`--format jsonl`, `v: "0.1.0"`):**
  - Every line is a JSON object with `"v":"0.1.0"` and `"record"` identifying the record kind, using constructor-wrapper encoding for payload unions:
    - `agent.provider`: `{ "v": "0.1.0", "record": "agent.provider", "provider": <AgentProviderStatus> }`
    - `agent.session`: `{ "v": "0.1.0", "record": "agent.session", "session": <AgentSessionSummary> }`
    - `agent.event`: `{ "v": "0.1.0", "record": "agent.event", "session_id": "...", "sequence": 1, "event": <AgentSessionEventPayload> }`
    - `agent.turn.result`: `{ "v": "0.1.0", "record": "agent.turn.result", "session_id": "...", "turn_id": "...", "status": "Completed"|"Failed"|"Cancelled"|"Interrupted", "usage": <Usage?> }` (guaranteed final record on normal/failed/cancelled stream completion)
    - `agent.error`: `{ "v": "0.1.0", "record": "agent.error", "code": "...", "message": "..." }`
  - Exit codes: `0` when `agent.turn.result.status == "Completed"` (or query succeeds), `1` on `Failed` / `Interrupted` / `agent.error`, `130` (or documented cancellation code) on `Cancelled`.
- **Reconciled `mission-control doctor` checks:**
  - `agents.config`: `pass` when trusted config is valid and no untrusted keys were refused; `warn` when untrusted repo-local `[agents]` keys were refused; `fail` when trusted `[agents]` config has syntax or validation errors.
  - `agents.providers`: `pass` when at least one enabled built-in provider probes `Available`; `warn` when zero providers are `Available` (including `NotFound` or `Unusable`); `pass` (with info summary) when all providers are explicitly `Disabled` in trusted config. Update the existing `cli/doctor` all-pass scenario precondition to state that at least one compatible provider is available (or all providers are explicitly disabled).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| `moonrockz/eventing-jsonl` is still being implemented upstream on `grogu` | Keep `pkgs/server` coded strictly against `moonrockz/eventing` store traits so all server/CLI/provider tests run immediately against in-memory `EventStore`; gate Wave A `Strict` landing on `eventing-jsonl` passing competing-append, torn-batch, private-permission (`0600`), and safe stream-ID tests. |
| Cross-platform process-tree killing differs between POSIX (`pgid`) and Windows (Job Objects) | Isolate process-group/job-object teardown behind a small OS-specific runner helper and include real executable planted-provider cancellation tests in `tests/launch-acceptance` (run by `.github/workflows/smoke-tests.yml` on Linux, macOS, and Windows). |
| Tight child environment allowlist might omit a custom enterprise proxy or credential env var | Document standard baseline allowlist (`HTTPS_PROXY`, `HTTP_PROXY`, `NO_PROXY`, `SSL_CERT_FILE`, provider auth vars) and let trusted `[agents.providers.<id>] env_passthrough` add site-specific variable names cleanly. |

## Migration Plan

Additive change. Existing servers and workspaces without `[agents]` config auto-discover `claude` and `codex` on `PATH` and create `<BaseFolder>/agents/sessions/` with private permissions lazily on the first session.
