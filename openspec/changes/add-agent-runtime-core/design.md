# Design

## Context

Mission Control is a four-target MoonBit monorepo (`wasm`, `wasm-gc`, `js`, `native`) that separates pure domain logic from I/O boundaries. The workspace currently pins `moonrockz/moon-lander-*@0.17.0` across `pkgs/server`, `apps/cli`, and `tests`. `moonrockz/moon-lander` `0.20.0` publishes `moon-lander-runtime`, `moon-lander-mediator`, `moon-lander-actors`, `moon-lander-eventing`, `moon-lander-config`, `moon-lander-logging`, and `moon-lander-logging-hosting-async` on all four targets, built on `moonrockz/eventing@0.1.0`.

This design covers Change 1 (`add-agent-runtime-core`) of the AI Agent Enlistment campaign. It establishes the pure `pkgs/agents` module, the event-sourced `AgentSession` decider and watermarked projections, the `moon-lander@0.20.0` actor/mediator runtime, and the pure `claude` and `codex` CLI dialect builders and stream parsers.

## Goals / Non-Goals

**Goals:**
- Keep all session state transitions, capability checks, usage delta normalization, proposal admission states, action context packets, and CLI dialect parsing pure and testable across all four targets (`wasm`, `wasm-gc`, `js`, `native`).
- Use opaque, validated domain wrapper types (`ProviderId`, `SessionId`, `TurnId`, `ClientRequestId`, `TurnOwner`, `MutationPolicy`, `CapabilitySet`, `Usage`, `SubjectRef`, `ExternalSessionHandle`, `WorktreeBinding`) with smart constructors and zero primitive obsession.
- Model every agent session as an append-only event stream via `moonrockz/eventing@0.1.0` (`Decider`, `View`, `EventStore` trait) hosted through `moon-lander-eventing@0.20.0` with exact scope ownership, post-commit mediator publication, and state-and-cursor projection recovery.
- Guarantee every active turn settles with at most one terminal outcome—including completion racing cancellation, stale callbacks, and server crash recovery (`RecoverOrphanedTurn` -> `TurnInterrupted`).
- Define empirically verified, fail-closed `claude` (2.1.x) and `codex` (0.174.x) CLI dialect builders and stream classifiers with honest per-provider streaming granularity.

**Non-Goals:**
- Spawning real OS processes, discovering binaries on `PATH`, or reading filesystem configuration (`add-cli-agent-providers`).
- Implementing a filesystem `EventStore` adapter (handled upstream in `moonrockz/eventing-jsonl` and wired in `add-cli-agent-providers`).
- Implementing a `moonbitlang/workflow` `Runner` adapter (published `workflow@0.11.1` targets `native+wasm` only and excludes interrupted spend from core totals; any concrete adapter belongs in a future `native+wasm` integration change).
- Implementing concrete Mission Control authoring context packers or OKF/RDF/Rego verifiers (`add-agent-authoring-actions`).
- Adding SignalR hub routes, contract RPC commands, CLI flags, or Rabbita UI views (`add-cli-agent-providers` and `add-agent-web-ui`).

## Decisions

Follow one worked journey: a caller starts an interactive session with `ProviderId("codex")` under `MutationPolicy::ReadOnly` with a `ClientRequestId`, sends turn 1 ("Inspect the document outline"), receives streamed item-start/update/completed activity, a `thread.started` external handle, and a cumulative usage snapshot normalized to turn delta `100`, then sends follow-up turn 2 ("Draft a clearer purpose section") where a retryable top-level `error` precedes `turn.completed` (cumulative `300`, normalized turn delta `200`, session total `300`), and later recovers cleanly if the runtime restarts mid-turn.

### CORE-1. Dedicated `pkgs/agents` module and Moon-Lander 0.20.0 alignment

Create workspace module `pkgs/agents` (`moonrockz/mission-control-agents`) with four-target packages:
- `pkgs/agents/core`: zero-I/O domain types, open `AgentProvider` and `AgentAction` traits, `AgentSession` decider, and watermarked `SessionProjection` views.
- `pkgs/agents/runtime`: `moon-lander-eventing@0.20.0`, `moon-lander-actors@0.20.0`, and `moon-lander-mediator@0.20.0` wiring (`SessionRuntime`, `DeciderActor`, `ProjectionActor`, post-commit `EventPublisher`, mediator `Sender`/`Topic`).
- `pkgs/agents/dialects/claude` and `pkgs/agents/dialects/codex`: pure argv builders and JSONL line classifiers translating CLI events into normalized `AgentStreamItem` values.

Upgrade **all** direct Moon-Lander dependencies across `pkgs/server/moon.mod`, `apps/cli/moon.mod`, and `tests/moon.mod` (`moon-lander-config`, `moon-lander-logging`, `moon-lander-logging-hosting-async`, `moon-lander-core`) to `0.20.0`, verified by `moon tree --json` so no `0.17.0` modules remain mixed into the dependency graph.

### CORE-2. Opaque validated domain wrappers, granularity, and capability-tiered `MutationPolicy`

Represent every identity, policy, and capability as a validated wrapper or closed discriminated union:
- `ProviderId` (lowercase ASCII `a-z0-9-`, non-empty, length <= 64), `SessionId`, `TurnId`, `ClientRequestId` (optional caller idempotency key), `ExternalSessionHandle`, `TurnOwner` (`instance_id : String`, `run_nonce : String`), and `WorktreeBinding` (`checkout_root : String`, `base_workspace : String`).
- `MutationPolicy`: `ReadOnly | WorkspaceWrite | IsolatedWorktree`. Every session defaults to `ReadOnly`. `StartSession` checks the requested policy against both the provider's declared `CapabilitySet` and the caller's effective policy ceiling (`UnsupportedMutationPolicy`).
- `CapabilitySet`: immutable wrapper describing `stream_granularity : StreamGranularity` (`TokenDeltas | ItemUpdates | CompletedOnly`), `resume : Bool`, `structured_output : Bool`, `allowed_mutations : ReadOnlyArray[MutationPolicy]`, and `transport : ProviderTransport` (`LocalCli | LocalServer | RemoteApi | Custom(String)`).
- `Usage` and `UsageReportScope`: owned value type (`input_tokens`, `cached_input_tokens`, `output_tokens`, `cost_usd : @numerics.Decimal?`, `unaccounted_reason : String?`) paired with `UsageReportScope::TurnDelta | CumulativeSessionSnapshot`. When a provider reports cumulative session totals (as Codex `0.174.0` does on resumed threads), the decider subtracts the session's last committed cumulative baseline to compute the true per-turn delta; if a reported cumulative counter drops below the prior baseline (reset/compaction), the decider records a typed `UsageBaselineReset` note / `unaccounted_reason` rather than negative or double-counted tokens.
- `SubjectRef`: typed target reference (`Workspace | DocumentPath | ResourceId | PartRange | FindingRef | DictionaryTarget | RulePackTarget`).
- `ProposalAdmissionState`: `PendingVerification | Eligible | BlockedByVerification(String) | Applying | Applied | Stale | Superseded`, tied to `(turn_id, proposal_id, content_digest)`.

### CORE-3. Event-sourced `AgentSession` decider, ownership, crash recovery, and projections

Model each session as an append-only event stream (`moonrockz/eventing@0.1.0`) where the event log is the sole authoritative state.

#### AgentSession state machine

```mermaid
stateDiagram-v2
  [*] --> Ready: SessionStarted
  Ready --> Running: TurnSubmitted (TurnOwner + ClientRequestId)
  Running --> Running: StreamChunk / ToolActivity / ExternalHandleCaptured / WorktreeBound / ProposalRecorded
  Running --> Ready: TurnCompleted (single terminal for TurnId)
  Running --> Failed: TurnFailed (single terminal for TurnId)
  Running --> Cancelling: CancelRequested
  Cancelling --> Ready: TurnCancelled (or TurnCompleted racing cancel)
  Cancelling --> Failed: TurnFailed (racing cancel)
  Running --> Ready: TurnInterrupted (RecoverOrphanedTurn on dead owner)
  Cancelling --> Ready: TurnInterrupted (RecoverOrphanedTurn on dead owner)
  Failed --> Running: TurnSubmitted (retry / follow-up)
  Ready --> Ready: VerificationAttached / ProposalApplyStarted / ProposalApplied
  Failed --> Failed: VerificationAttached / ProposalApplyStarted / ProposalApplied
  Ready --> Closed: SessionClosed
  Failed --> Closed: SessionClosed
```

- **Single terminal outcome per `TurnId`:** Both `Running` and `Cancelling` admit `CompleteTurn`, `FailTurn`, `CompleteCancel`, or `RecoverOrphanedTurn` (when the recorded `TurnOwner` is no longer live). Once any terminal event commits for `TurnId`, any late stream callback or duplicate terminal command for that `TurnId` is rejected with `StaleTurn`.
- **Idempotency via `ClientRequestId`:** Repeating `StartSession` or `SubmitTurn` with a previously committed `ClientRequestId` returns the existing `SessionId` / `TurnId` without creating a duplicate turn or spawning a second provider process.
- **Proposal lifecycle events:** `ProposalRecorded`, `VerificationAttached` (carrying explicit `turn_id` and `proposal_id` so late verification for Turn A attaches to Turn A even after Turn B starts), `ProposalApplyStarted`, and `ProposalApplied` transition `ProposalAdmissionState` deterministically.
- **Watermarked projections (`View`):** `SessionSummaryView` and `SessionTranscriptView` carry `last_committed_sequence : Int64` and fold every event idempotently by sequence (`event_sequence <= last_committed_sequence` is skipped), guaranteeing exact equivalence with a full replay even if a catch-up batch is re-delivered after a checkpoint save failure.

### CORE-4. `moon-lander@0.20.0` actor, hosting, and post-commit mediator handoff

Align `pkgs/agents/runtime` directly with the verified `moon-lander-eventing@0.20.0` and `moonrockz/eventing@0.1.0` interfaces:

#### Runtime scope ownership and post-commit fan-out

```mermaid
sequenceDiagram
  participant Caller
  participant Med as Mediator Sender (Sender + middleware)
  participant Reg as SessionRegistryActor (in actor runtime Scope)
  participant Actor as DeciderActor (in actor runtime Scope)
  participant Store as EventStore (trait)
  participant Pub as OrderedPublisherActor (version-ordered)
  participant Topic as Mediator Topic (live subscribers)
  participant Proj as ProjectionActor (in actor runtime Scope)

  Caller->>Med: SessionEnvelope (CorrelationId, CausationId)
  Med->>Reg: Single-flight lookup/spawn DeciderActor
  Med->>Actor: Serialized mailbox dispatch
  Actor->>Store: Append SessionEvents (ExpectedVersion)
  Store-->>Actor: Committed StreamEvents (with global & stream seq)
  Actor-->>Med: Accepted(committed_events, state_after)
  Med->>Pub: Publish committed batch in strict version order
  Pub->>Topic: Deliver committed batch (PublishFailurePolicy)
  Med->>Proj: Wake catch-up ProjectionActor
```

- **Explicit scope ownership:** `SessionRuntime` owns an actor-runtime `Scope` (`moon-lander-actors/runtime`) hosting a single-flight session registry actor (`ServiceRef`) for `DeciderActor::spawn`, an ordered post-commit publisher actor, and the `ProjectionActor` catch-up worker (`moon-lander-eventing/actors`). (`moon-lander-eventing/hosting`'s `EventingScope` targets `HostBuilder` services; hosting `ProjectionActor` directly on `Scope` aligns with `TestClock` and `wasm-gc`'s virtual driver.)
- **Ordered post-commit publication:** Instead of relying on `DeciderActor`'s pre-reply single-event `EventFanOut`, the `moon-lander-mediator/async` `Sender` pipeline hands committed batches to an ordered publisher actor that buffers by per-session stream version and delivers batches through a composable `moon-lander-mediator/async` `Topic` under an explicit `PublishFailurePolicy` (isolating slow or failing subscribers without rolling back committed events or stalling the decider mailbox).
- **State-and-cursor projection recovery invariant:**
  - When a `ProjectionActor` holds in-memory `SessionSummaryView` / `SessionTranscriptView` state, the public `SessionRuntime::start` constructor **always** pairs the empty in-memory view with a fresh ephemeral `CheckpointStore` at position `0` (making empty-view + nonzero-checkpoint states unrepresentable) so `CatchUpRunner` replays the full authoritative log on restart.
  - Durable projection checkpoints are permitted **only** when view state and checkpoint position are persisted and restored atomically together; idempotent sequence watermarks prevent duplicate text or spend if a checkpoint save fails after view application.
- **Four-target async testing including `wasm-gc`:** Use `moon-lander-runtime`'s virtual driver (`moonrockz/moon-lander-runtime/driver`) inside a synchronous `wasm-gc` test entrypoint so actor serialization, mediator fan-out, and projection restart scenarios execute on all four targets (`wasm`, `wasm-gc`, `js`, `native`) without real sleeps.

### CORE-5. Provider-neutral open `AgentProvider` and `AgentAction` traits

- `AgentProvider` (open trait): exposes `descriptor() -> ProviderDescriptor` (id, display name, `CapabilitySet`) and `async run_turn(TurnRequest, (AgentStreamItem) -> Unit) -> TurnOutcome` carrying structured output JSON, observed external handle/worktree binding, effective working directory, and `Usage`. Cancellation uses MoonBit structured async task cancellation rather than a separate token parameter.
- `AgentAction` (open trait): declares `id() -> ActionId`, `title()`, `default_mutation_policy()`, and pure `build_context(ActionInput) -> ContextPacket raise ContextPackError`. Built-in `GeneralAction` ships in `pkgs/agents/core`; action-specific target selectors and proposal extractors are layered by `add-agent-authoring-actions`.

### CORE-5b. Pure invariant verification assessment (`declare` / `moon prove`)

The pure core invariants (`Usage::normalize_against_baseline` non-negative telescoping and regression detection, `AgentSession` single-terminal transition and `TurnId` uniqueness guards, watermarked projection overlap idempotency, and `session_event_codec` lossless round-trips) are verified with QuickCheck property laws (`tests/agents-laws/`), Gherkin acceptance suites (`tests/agents-acceptance/`), and two-sided boundary unit tests across all four targets. Formal compiler contracts (`declare` / `moon prove`) are not added here because these invariants span multi-step event folds, `Map`/`ReadOnlyArray` state updates, and decimal string parsing outside the decidable arithmetic fragment where `moon prove` adds stronger guarantees than seeded QuickCheck + exhaustive unit tests.

### CORE-6. Empirically verified `claude` (2.1.x) and `codex` (0.174.x) pure CLI dialects

Both dialects are pure four-target packages tested against recorded fixtures, with strict positional prompt separation (`--`) and fail-closed isolation flags verified against local `claude 2.1.339` and `codex 0.174.0`:

- **Claude Code dialect (`pkgs/agents/dialects/claude`):**
  - Advertises `StreamGranularity::TokenDeltas`, `resume = true`, `structured_output = true`, `allowed_mutations = [ReadOnly, WorkspaceWrite]`.
  - Fail-closed startup flags on every invocation: `["-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages", "--restricted", "--strict-mcp-config", "--disable-slash-commands"]` (`--restricted` ignores user/project/local settings and project hooks, disables plugin language servers, removes shell/code-execution tools, and confines file tools to the working directory; `--strict-mcp-config` skips all MCP servers; `--disable-slash-commands` skips project skills/commands).
  - Tool allow-list:
    - `ReadOnly`: `--tools Read,Glob,Grep` (explicit minimal read-only allow-list; excludes `Edit`, `Write`, `MultiEdit`, `NotebookEdit`, `EnterWorktree`, `Bash`, `WebFetch`).
    - `WorkspaceWrite`: `--tools Read,Glob,Grep,Edit,Write,MultiEdit,NotebookEdit --permission-mode acceptEdits`.
    - `IsolatedWorktree`: rejected with `UnsupportedMutationPolicy` (until host-managed worktree creation is provided).
  - Resume & schema & prompt: `--resume <handle>` on follow-up turns, `--model <name>` when set, `--json-schema <text>` when structured output is requested, followed unconditionally by `--` and the positional prompt argument (preventing variadic flags or leading-hyphen prompts from misparsing).
  - Classifier: handles `system.init` -> `ExternalHandleCaptured`, `stream_event` partial deltas -> `TextDeltaRecorded` / `ReasoningDeltaRecorded` (reconciled by message/content-block index against the final `assistant` block so text is never duplicated), `tool_use` / `tool_result` -> `ToolActivityRecorded`, and `result` -> `TurnCompleted` / `TurnFailed` extracting `structured_output` when present, `result` text, `Usage` (`UsageReportScope::TurnDelta`), and exact `cost_usd : @numerics.Decimal?`.

- **Codex dialect (`pkgs/agents/dialects/codex`):**
  - Advertises `StreamGranularity::ItemUpdates`, `resume = true`, `structured_output = true`, `allowed_mutations = [ReadOnly, WorkspaceWrite, IsolatedWorktree]`.
  - Initial turn argv: `["exec", "-s", "<read-only|workspace-write>", "-C", "<cwd>", "--skip-git-repo-check", "--ignore-rules", "--json", ...optional "--worktree" for IsolatedWorktree, optional "-m <model>", optional "--output-schema <schema_file>", "--", "<prompt>"]`.
  - Resumed turn argv (verified against `codex 0.174.0`, which rejects `-s`, `-C`, and `--worktree` after `resume`): `["exec", "-s", "<read-only|workspace-write>", "-C", "<effective_cwd>", "--skip-git-repo-check", "--ignore-rules", "--json", ...optional "-m <model>", optional "--output-schema <schema_file>", "resume", "<handle>", "--", "<prompt>"]`.
  - For `IsolatedWorktree` follow-up turns, `effective_cwd` MUST be the previously captured `WorktreeBinding.checkout_root` (omitting `--worktree`); if no valid `WorktreeBinding` exists, the dialect refuses with `WorktreeBindingUnavailable` rather than silently resuming in the source checkout.
  - Classifier: handles `thread.started` -> `ExternalHandleCaptured`, `item.started` / `item.updated` / `item.completed` (emitting live tool/command start and completion activity plus final `agent_message`), `turn.completed` -> `Usage` tagged `UsageReportScope::CumulativeSessionSnapshot` (with `cached_input_tokens` capped at `input_tokens`), `turn.failed` -> `TurnFailed`. Top-level `error` events are buffered as non-terminal diagnostics (`StreamNotice`) because Codex `0.174.0` emits `error` on retryable stream hiccups before recovering to `turn.completed`; a buffered `error` only produces `TurnFailed` if the stream terminates without `turn.completed`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Upstream `claude` or `codex` CLI flags or JSONL schemas drift in future versions | Probe required flags (`--restricted`, `--strict-mcp-config`, `--tools`, `exec -s ... resume`) during provider discovery and fail closed when unsupported; pin real recorded transcript fixtures and update fixtures + classifiers together. |
| Upgrading all direct `moon-lander-*` packages from `0.17.0` to `0.20.0` across server, CLI, and tests may require call-site updates | Perform the full workspace upgrade first in Task 1.1 and verify single-version resolution via `moon tree --json` plus all existing server/CLI tests. |
| Coalescing high-frequency `stream_event` text deltas vs. exact replay fidelity | Coalesce consecutive text deltas into bounded `TextChunkRecorded` durable events while keeping monotonically increasing `SessionSequence` numbers and message-block reconciliation so live and replayed transcripts match byte-for-byte. |

## Migration Plan

Additive workspace module `pkgs/agents` plus aligned `moon-lander@0.20.0` dependency bump across `pkgs/server`, `apps/cli`, and `tests`. No existing persisted files or wire formats change.
