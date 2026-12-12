# Proposal

## Why

Mission Control derives runs from Git branches, OpenSpec change folders, and pull requests. That read-only view shows commits, tasks, and health, but it has no durable record of which workflow a work item follows, which stage or step is active, how a campaign, wave, change, or nested sub-workflow relate in a hierarchy, which model-policy narrowing applies to the run, or which provider and model executed each step. Storing live execution state inside Git would pollute commit history and cause merge conflicts across parallel worktrees.

Example: a team starts a live campaign run `lr-campaign-1` bound to workflow `product-lifecycle`, creates a child wave run `lr-wave-a`, and starts a child change run `lr-change-3` on branch `feat/live-runs` with a structured run-level model-policy layer excluding `*-preview*`. When an agent executes step `design`, the server composes the full model-policy stack (`workspace -> workflow_chain -> stage -> step -> parent_run_chain -> run`), runs `evaluate_model_policy`, and appends the authoritative step-execution audit record to a private JSONL event store outside Git. If no allowed model is available, the server records a fail-closed blocked action item. `mission-control run list` still reads Git in read-only mode and overlays the live workflow binding, stage, parent link, and blocked count on the branch run.

This change is Change 3 of the Project 3 (issue #117) campaign. It builds on Change 1 (`add-workflow-nesting-and-roles`, `EffectiveWorkflow`), Change 2 (`add-workflow-model-policy`, `PolicyLayer`, `evaluate_model_policy`, `check_narrowing_compatible`), the existing event-sourcing store pattern (`moonrockz/eventing` and `moonrockz/eventing-jsonl/core`), and the batched Git+PR run derivation in `pkgs/server/runs/` and `pkgs/server/core/runs_plan.mbt`.

## What Changes

- **Event-sourced live run store outside Git**: Add a pure live-run decider, versioned event codec (`schema_version: 1`, constructor-wrapper JSON unions), and projections in `pkgs/server/runs/`, backed by an open `LiveRunStore` trait in `pkgs/server/` with incremental stream reads (`stream_version`, `read_stream_from`) and a project-scoped exclusive lock (`with_project_lock`). Provide a default local JSONL adapter using `@jsonl_core.JsonlStore[PrivateOsFileSystem]` with private permissions (`0700`/`0600`), collision-free per-project stream directories, torn-tail recovery, and a pre-open real-path containment check refusing any store path inside a Git repository.
- **Workflow bindings and run hierarchy**: Bind each live run to Change 1's resolved `EffectiveWorkflow` (pinning its workflow digest on `RunStarted`), validate workflow names, enabled stages/steps, declared transitions (including exit gates such as `ready`), and declared `SubWorkflow` children. Enforce consistent binding rules (`Campaign` requires an explicit target; `Wave`, `Change`, or `SubWorkflow` with `parent_run_id` may omit explicit targets; `SubWorkflow` requires `parent_run_id` and `parent_stage_id`) and acyclic parent/child relationships protected by project-scoped serialization.
- **Authoritative model-policy narrowing and audit trail**: Store Change 2's structured `PolicyLayer` on live runs, enforce monotonic narrowing via `check_narrowing_compatible`, dynamically propagate parent-run narrowing to subsequent child step evaluations via `parent_run_chain`, and always invoke `evaluate_model_policy` server-side during step recording (never trusting client-supplied resolutions or audit traces). Append authoritative `ModelAuditRecord` events and fail-closed `BlockedActionItem` events with explicit resolution events.
- **Enrichment of read-only Git+OpenSpec+PR run derivation**: Keep the batched read-only `list_runs` derivation and parked-branch fast path unchanged on Git. Overlay matching live run bindings, parent/child references, active stage/step, blocked counts, and latest model-audit summary onto derived `Run` items, and expose the project live run list (including container runs with no Git branch) on `RunsReport`.
- **Shared contract commands and CLI extensions**: Add shared server contract commands (`start_live_run`, `advance_live_run`, `record_run_step`, `show_live_run`, `list_run_audit`) and a `live_run_changed` event in `pkgs/contracts/app/`. Extend `mission-control run` with `start`, `advance`, `record-step` (supplying step and candidate context for authoritative server-side evaluation), `show`, and `audit` subcommands, and enrich `mission-control run list` text and JSONL output.

Out of scope:

- Team-shared remote live-state database or synchronization (open question `shared-state-for-a-team`; prepared via the open `LiveRunStore` trait only).
- Implementing workflow nesting/roles YAML parsing (`add-workflow-nesting-and-roles`, Change 1) or the model-policy evaluator library (`add-workflow-model-policy`, Change 2); Change 3 consumes their contracts directly.
- SDD intent sync (`add-intent-sync`).
- Automated triggers and alerts (Project 4, issue #118) and trial tunes or improvement loop (Project 5, issue #119).
- New web UI or desktop views for live workflow run boards.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/runs`: add durable event-sourced live workflow runs outside Git behind an open store trait with real-path Git-containment enforcement, collision-free per-project stream naming, project-scoped cross-stream serialization, incremental projection reads, versioned schema v1 JSONL envelopes, `EffectiveWorkflow` binding and transition/gate validation, Change 2 `PolicyLayer` narrowing and authoritative server-side `evaluate_model_policy` step auditing, fail-closed blocked action items, shared contract commands, and non-destructive enrichment of read-only `list_runs` derivation.
- `cli/run`: add `mission-control run start`, `advance`, `record-step`, `show`, and `audit` subcommands over the shared server contract, and enrich `mission-control run list` text and JSONL output with live workflow run overlays and live-only runs.

## Tracking

- Campaign: GitHub issue #117 (Project 3), Change 3 (`add-live-workflow-runs`).
- Confirmed design decisions: 0002 (workflow binding and run hierarchy), 0004 (shared contract commands for CLI and server/UI), 0005 (event-sourced live state outside Git), and 0022 level 5 (run-level model narrowing and authoritative step audit trail).
- Beads issue IDs: none yet; add Beads issue IDs to each story group in `tasks.md` when created.

## Impact

Published modules affected:

- `moonrockz/mission-control-contracts`: new live-run wire DTOs, structured `PolicyLayer` wire DTOs, optional `live` overlay on `Run`, live run summaries on `RunsReport`, new `RunCommand` verbs, new server contract commands, and `live_run_changed` event.
- `moonrockz/mission-control-server`: pure live-run decider, versioned v1 codec, projections, key encoding, `EffectiveWorkflow` transition checks, `PolicyLayer` stack composition, and overlay merge in `pkgs/server/runs/`; pure real-path containment rules in `pkgs/server/core/`; open `LiveRunStore` trait, shared `PrivateOsFileSystem` JSONL store adapter with per-project locks, `LiveRunService`, command handlers, and `list_runs` enrichment in `pkgs/server/`; regenerated `pkgs/server/ui/bundle.mbt`.
- `moonrockz/mission-control-cli`: request parsing, usage text, text/JSONL rendering, and command handlers for `mission-control run start`, `advance`, `record-step`, `show`, `audit`, and enriched `list`.
- `moonrockz/mission-control-web`: re-compiled and re-bundled because it imports `moonrockz/mission-control-contracts/app`; no UI behavior change.

Tests and verification:

- Acceptance suites in `tests/runs-acceptance/` covering live run lifecycle, hierarchy, cross-stream concurrency, real-path Git containment, multi-project isolation, cross-change model policy and workflow enforcement, overlay enrichment, and CLI subcommands.
- Property-based laws in `tests/runs-laws/` covering decider determinism, event replay idempotence, hierarchy acyclicity, injective collision-free key encoding, schema v1 JSON round-trips, and read-only Git preservation.
