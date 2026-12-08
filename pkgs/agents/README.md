# `moonrockz/mission-control-agents`

Pure four-target (`wasm`, `wasm-gc`, `js`, `native`) domain model, event-sourced
actor/mediator runtime, and fail-closed CLI dialects for AI agent enlistment in
Mission Control.

## Packages

- `core`: Validated opaque identifiers (`ProviderId`, `SessionId`, `TurnId`,
  `ProposalId`, `ActionId`, `ClientRequestId`, `ExternalSessionHandle`,
  `TurnOwner`, `WorktreeBinding`), `MutationPolicy` / `CapabilitySet` policy
  ceilings, exact-cost `Usage` (`moonrockz/numerics`) with cumulative-to-delta
  normalization, `SubjectRef`, `Proposal` / `ProposalAdmissionState`,
  `VerificationReport`, open-closed `AgentAction` (+ `GeneralAction`) and
  `AgentProvider` traits, the pure `moonrockz/eventing` `AgentSession`
  `Decider`, watermarked `SessionSummaryView` / `SessionTranscriptView`
  projections, and `session_event_codec()`.
- `runtime`: Portable `moon-lander@0.20.0` `SessionRuntime` hosting per-session
  `DeciderActor` instances inside an explicit actor-runtime `Scope`, a
  `ProjectionActor` paired with a zero-position checkpoint store on startup for
  authoritative replay, and ordered post-commit batch fan-out through
  `moon-lander-mediator/async` under an explicit `PublishFailurePolicy`.
- `dialects/claude`: Pure fail-closed Claude Code CLI argument builder
  (`--restricted`, `--strict-mcp-config`, `--disable-slash-commands`,
  `--include-partial-messages`, explicit `--tools` allow-lists, `--` prompt
  separator, rejecting `IsolatedWorktree`) and stateful `stream-json`
  classifier reconciling partial `stream_event` deltas with final `assistant`
  blocks without text duplication.
- `dialects/codex`: Pure fail-closed Codex CLI argument builder (placing `-s`,
  `-C`, `--skip-git-repo-check`, `--ignore-rules`, `--json` before
  `resume <handle> -- <prompt>`, binding `WorktreeBinding` without `--worktree`
  on resume, and refusing `IsolatedWorktree` resume without a binding) and
  stateful `--json` classifier with retryable `error` buffering,
  `CumulativeSessionSnapshot` usage tagging, and `cached_input_tokens` capping.

## Verification

```sh
moon test \
  pkgs/agents/core \
  pkgs/agents/runtime \
  pkgs/agents/dialects/claude \
  pkgs/agents/dialects/codex \
  tests/agents-laws \
  tests/agents-acceptance \
  --target all --deny-warn
```
