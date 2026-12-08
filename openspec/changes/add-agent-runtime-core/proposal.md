# Proposal

## Why

Mission Control users author specifications, data dictionaries, and Rego policy rules across workspaces, yet Mission Control has no domain model or session runtime to enlist external AI coding agents such as Claude Code, Codex, OpenSeek, Antigravity, Devin, Cursor, GitHub Copilot, or Grok. Without a pure, provider-neutral session core and dialect layer, each CLI or future cloud provider would leak process details, ad-hoc JSON parsing, and mutable state straight into the server and UI.

Example: a user enlists Codex to review a workspace in read-only mode, watches live tool and text events arrive, sends a follow-up turn that resumes the Codex thread with the exact same sandbox and working root, and cancels or recovers an interrupted turn cleanly. With a pure event-sourced `AgentSession` decider, an open `AgentProvider` trait, and fixture-tested CLI dialects on `moon-lander@0.20.0`, Mission Control manages session state, delta-normalized token accounting, and capability negotiation identically across all four MoonBit targets before any subprocess runs.

## What Changes

- Add a new workspace module `pkgs/agents` (`moonrockz/mission-control-agents`) with a pure four-target core (`pkgs/agents/core`), a portable four-target runtime (`pkgs/agents/runtime`), and pure four-target CLI dialect packages (`pkgs/agents/dialects/claude`, `pkgs/agents/dialects/codex`).
- Define opaque, validated domain wrapper types in `pkgs/agents/core`: `ProviderId`, `SessionId`, `TurnId`, `ClientRequestId`, `TurnOwner`, `CapabilitySet` (declaring supported `MutationPolicy` modes and `StreamGranularity`), `MutationPolicy` (`ReadOnly`, `WorkspaceWrite`, `IsolatedWorktree`), `SubjectRef`, `AgentAction` open trait, `ContextPacket`, `VerificationReport`, `Usage` (with explicit `UsageReportScope`), `Proposal` (with replayable admission state), `ExternalSessionHandle`, and `WorktreeBinding`.
- Model `AgentSession` as a pure `moonrockz/eventing@0.1.0` `Decider` (`SessionCommand` -> `SessionEvent`) and `SessionProjection` read models (`SessionSummaryView`, `SessionTranscriptView`, carrying `last_committed_sequence` watermarks) supporting multi-turn conversation, live streaming, cancellation racing completion, orphaned-turn crash recovery (`RecoverOrphanedTurn` -> `TurnInterrupted`), per-turn delta normalization for cumulative provider usage snapshots, `ClientRequestId` idempotency, and proposal lifecycle transitions (`ProposalRecorded`, `VerificationAttached`, `ProposalApplyStarted`, `ProposalApplied`).
- Define a provider-neutral open `AgentProvider` trait returning normalized `TurnOutcome` (including optional `structured_output : Json?` and `effective_working_dir`), keeping any concrete `moonbitlang/workflow` `Runner` adapter out of this four-target core (deferred to a future `native+wasm` integration change).
- Wire `pkgs/agents/runtime` on `moonrockz/moon-lander-eventing@0.20.0`, `moonrockz/moon-lander-actors@0.20.0`, and `moonrockz/moon-lander-mediator@0.20.0`, with `SessionRuntime` owning an actor-runtime `Scope` for `DeciderActor::spawn`, hosting `ProjectionActor` workers inside `EventingScope` with explicit state-and-cursor recovery invariants, and using `decider_sender` + post-commit `EventPublisher` for ordered mediator fan-out.
- Implement pure four-target argv builders and JSONL stream dialect classifiers for `claude` (fail-closed `--restricted --strict-mcp-config --disable-slash-commands --tools ... --include-partial-messages -- <prompt>`, extracting `structured_output` and reconciling partial `stream_event` deltas with final blocks) and `codex` (options `-s <mode>`, `-C <dir>`, `--skip-git-repo-check`, `--ignore-rules`, `--json` placed before `resume <handle> -- <prompt>`, bound worktree reuse without `--worktree` on resume, buffered diagnostic `error` handling until terminal resolution, `item.started`/`item.updated`/`item.completed` activity, and cumulative-to-delta usage normalization).
- Align all direct Moon-Lander dependencies across `pkgs/server/moon.mod`, `apps/cli/moon.mod`, and `tests/moon.mod` (`moon-lander-config`, `moon-lander-logging`, `moon-lander-logging-hosting-async`, `moon-lander-core`) to `0.20.0` so the workspace resolves one Moon-Lander minor version.

Out of scope:

- Spawning real subprocesses, reading `PATH`, reading `moon-lander-config` `[agents]` files, or wiring `moonrockz/eventing-jsonl` (covered by `add-cli-agent-providers`).
- Shared SignalR/Proton RPC commands and CLI `mission-control agent` subcommands (covered by `add-cli-agent-providers`).
- Concrete Mission Control authoring actions (`AuthorDocument`, `AuthorDataDictionary`, `AuthorRegoRule`, `ResolveFindings`) and OKF/EARS/RDF/Rego/Rubric verification (covered by `add-agent-authoring-actions`).
- Web or desktop UI components (covered by `add-agent-web-ui`).
- Concrete `moonbitlang/workflow` `Runner` integration (`native+wasm` only) and non-CLI providers (OpenSeek, Antigravity, Devin, Cursor, GitHub Copilot, Grok).

## Capabilities

### New Capabilities

- `agents/core`: Pure four-target agent domain types, open `AgentProvider` and `AgentAction` traits, `AgentSession` event-sourced decider (including crash recovery, idempotency, usage normalization, and proposal admission state), and watermarked session projections.
- `agents/runtime`: Portable four-target session runtime hosting `DeciderActor`, `ProjectionActor` (with state-and-cursor consistency), and ordered post-commit mediator fan-out on `moon-lander@0.20.0`.
- `agents/cli-dialects`: Pure four-target fail-closed command builders and JSONL stream classifiers for Claude Code and Codex CLIs with recorded fixture coverage.

### Modified Capabilities

- None.

## Tracking

- Campaign epic: `moonbase-wfh` (campaign flow approved; Wave A, change 1 of 4). Change issue: `moonbase-wfh.1`.
- Adversarial review recorded: Codex `gpt-6.2-sol` (`reasoningEffort: high`) against base `9e70b894c61c`; all 12 findings reconciled in this revision, with runtime/behavioral closure checks tracked as blocking tasks in `tasks.md`.

## Impact

- `moonrockz/mission-control-agents` (new published module in `pkgs/agents`, added to `moon.work` and release publish lists): pure core, portable runtime, and pure CLI dialects building on `wasm`, `wasm-gc`, `js`, and `native`.
- `moonrockz/mission-control-server`, `moonrockz/mission-control-cli`, and `moonrockz/mission-control-tests`: upgrade all direct `moonrockz/moon-lander-*` dependencies from `0.17.0` to `0.20.0`.
- `moonrockz/mission-control-tests`: new `tests/agents-laws/` property-law suite and `tests/agents-acceptance/` BDD acceptance suite.
- Dependencies between changes: no dependency on Wave B/C of the classification/scoring campaign or on `moonrockz/eventing-jsonl`. Archives first in Wave A before `add-cli-agent-providers`.
