# `moonrockz/mission-control-agents`

Pure four-target (`wasm`, `wasm-gc`, `js`, `native`) domain model, event-sourced
actor/mediator runtime, and fail-closed CLI dialects for AI agent enlistment in
Mission Control.

## Packages

- `core`: Validated opaque identifiers (`ProviderId`, `ModelFamily`,
  `ModelVersion`, `ModelDescriptor`, `SessionId`, `TurnId`,
  `ProposalId`, `ActionId`, `ClientRequestId`, `ExternalSessionHandle`,
  `TurnOwner`, `WorktreeBinding`), `MutationPolicy` / `CapabilitySet` policy
  ceilings, exact-cost `Usage` (`moonrockz/numerics`) with cumulative-to-delta
  normalization, `SubjectRef`, `Proposal` / `ProposalAdmissionState`,
  `VerificationReport`, open-closed `AgentAction` (+ `GeneralAction`) and
  `AgentProvider` traits, the pure `moonrockz/eventing` `AgentSession`
  `Decider`, watermarked `SessionSummaryView` / `SessionTranscriptView`
  projections, `session_event_codec()`, and versioned `ModelDescriptor` JSON
  codecs.
- `model_policy`: Pure four-target five-level monotonic model selection policy
  evaluator (`workspace -> workflow_chain -> stage -> step -> run_chain`).
  Validates candidate descriptors through a trusted `ModelCatalog` (capped at
  `256` unique entries, rejecting conflicting metadata), parses declarative
  YAML policies (`default` exact `(provider, id)` selectors, glob `allow` /
  fail-closed `exclude` via `moonrockz/rego/pattern`, `different-family-from`,
  `different-model-from`, and `64 KiB`-capped `rego` escape hatches with
  mandatory `strict_builtin_errors = true` and one shared aggregate VM
  `StepBudget`), provides pure update-time `check_narrowing_compatible`, and
  returns either an immutable `ApprovedModelSelection` or a fail-closed
  `BlockedActionItem` accompanied by a five-level `ModelAuditRecord`
  (`Evaluated | Blocked | NotEvaluated`) with versioned JSON DTO codecs.
  Downstream runtime enforcement wiring `ApprovedModelSelection` into live
  workflow step dispatch and `TurnRequest` creation is owned by Change 3
  (`add-live-workflow-runs`).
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
- `providers/common` (`native+wasm`): Fail-closed executable discovery
  (`AbsoluteExecutable`, rejecting relative/empty `PATH` segments and Windows
  CWD lookups), explicit child environment allowlist (`inherit_env=false`,
  never forwarding `MISSION_CONTROL_*`), trusted `extra_args` security-flag
  sanitizer, bounded 1 MiB pre-parse stdout line framer (`StreamLineTooLarge`,
  `StreamInvalidUtf8`, `StreamMalformedJson`), bounded 16 KiB stderr buffer,
  closed child stdin, and cross-platform process-tree teardown (3s POSIX
  `SIGTERM` / Windows `SIGBREAK` grace window followed by descendant process-tree
  termination).
- `providers/claude` (`native+wasm`): `ClaudeCliProvider` implementing
  `AgentProvider` + `run_turn_with_cancel`, probing `--version` and `--help`
  for all 6 isolation/streaming flags (`--restricted`, `--strict-mcp-config`,
  `--disable-slash-commands`, `--tools`, `--output-format`,
  `--include-partial-messages`) before launching.
- `providers/codex` (`native+wasm`): `CodexCliProvider` implementing
  `AgentProvider` + `run_turn_with_cancel`, probing `exec`/`--help` flags,
  gating `IsolatedWorktree` on `--worktree`, capturing `WorktreeBinding`, and
  cleaning up private temporary JSON output-schema files unconditionally.

## Verification

```sh
moon test \
  pkgs/agents/core \
  pkgs/agents/model_policy \
  pkgs/agents/runtime \
  pkgs/agents/dialects/claude \
  pkgs/agents/dialects/codex \
  tests/agents-laws \
  tests/agents-acceptance \
  tests/model-policy-laws \
  tests/model-policy-acceptance \
  --target all --deny-warn
moon test \
  pkgs/agents/providers/common \
  pkgs/agents/providers/claude \
  pkgs/agents/providers/codex \
  --target native --deny-warn
moon test \
  pkgs/agents/providers/common \
  pkgs/agents/providers/claude \
  pkgs/agents/providers/codex \
  --target wasm --deny-warn
```
