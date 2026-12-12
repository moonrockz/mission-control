# Design

## Context

See [proposal.md](proposal.md) for motivation and scope.

Observed repository state that shapes this design:

- **Read-only run derivation**: `pkgs/server/core/runs_plan.mbt` and `pkgs/server/list_runs.mbt` derive `ProjectRuns` in batched, read-only Git phases (`base_ref_plan`, `base_time_plan`, `candidate_plan`, `RunCandidates::park`, `branch_batch_plan`, `final_facts_plan`, `assemble_run_facts`, `fold_runs`). Parked branches never run `git log`, `git ls-tree`, or `git show`. `App::list_runs` in `pkgs/server/operations.mbt` caches GitHub pull requests for 60 seconds and reads Git on each call.
- **Event-sourced private JSONL storage**: `pkgs/server/agents_store.mbt` implements `PrivateOsFileSystem` for `@jsonl_core.JsonlStore[PrivateOsFileSystem]` using `moonrockz/eventing` and `moonrockz/eventing-jsonl/core` with `0700`/`0600` permissions, Tier-1 `@async.Mutex` plus Tier-2 OS advisory `File::lock`, `PerStream` layout, `RepairTornTail` recovery, and `Data` sync.
- **Instance local state and paths**: `BaseFolder::of_env` in `pkgs/server/core/base_folder.mbt:70` honors `MISSION_CONTROL_HOME` over platform defaults, so an environment override or symlink can point `<InstanceFolder>/runs/` inside a Git repository unless checked physically. `FolderPath::contains` in `pkgs/server/core/folder_path.mbt` handles Windows case-folding, upper-case drive letters, `\\?\` verbatim prefixes, and `\\server\share` UNC paths.
- **Project identifiers**: `ProjectId` in `pkgs/contracts/app/project.mbt:142` validates `urn:mc:proj:<nss>` where `<nss>` (`ProjectId::short_id()`) contains 1..128 lowercase `[a-z0-9-]` characters including hyphens.
- **Campaign seams**: Change 1 (`add-workflow-nesting-and-roles`) provides resolved `EffectiveWorkflow` with `stage_steps`, `StageTransition` exit `gate` (including `ready`), and `nested_workflows` in `pkgs/okf/workflows/`. Change 2 (`add-workflow-model-policy`) provides `PolicyLayer`, `evaluate_model_policy`, `check_narrowing_compatible`, `ModelAuditRecord`, and `BlockedActionItem` in `pkgs/agents/model_policy/`. Both modules are already dependencies of `pkgs/server/moon.mod` and compile on all four MoonBit targets.

## Goals / Non-Goals

**Goals:**

- Persist live workflow run state and audit events outside Git with real-path containment checks, crash recovery, private permissions, collision-free per-project stream naming, project-scoped cross-stream locking, incremental reads, and versioned schema v1 JSONL envelopes behind `LiveRunStore`.
- Bind live runs to Change 1's `EffectiveWorkflow` (pinning workflow digest) and evaluate step model selection authoritatively server-side through Change 2's `PolicyLayer`, `check_narrowing_compatible`, and `evaluate_model_policy`.
- Keep all live-run domain logic (decider, projections, key codecs, schema v1 event codecs, hierarchy and transition checks, and Git+live overlay merge) pure and target-independent inside `pkgs/server/runs/` and `pkgs/server/core/`.
- Preserve exact read-only Git behavior, parked-branch fast paths, and backward-compatible wire payloads when no live runs exist.
- Expose one shared server contract for CLI, web UI, and desktop shell, plus ergonomic `mission-control run` CLI verbs.

**Non-Goals:**

- Implementing a remote/team-shared database backend (the open `LiveRunStore` trait prepares that seam without committing to a remote storage engine).
- Re-implementing workflow pack parsing (Change 1) or model-policy glob/Rego evaluation (Change 2).
- Redesigning `apps/web` screens (only re-bundling `pkgs/server/ui/bundle.mbt` after contract DTO updates).

## Decisions

Follow one worked example across the five decisions: project `payments` runs a campaign `lr-campaign-1` bound to `product-lifecycle` (pinned digest `sha256:...`), child wave `lr-wave-a`, and child change `lr-change-3` bound to `standard-flow`, branch `feat/live-runs`, and change `add-live-workflow-runs`. `lr-change-3` attaches a structured `PolicyLayer` excluding `*-preview*`. When an agent calls `record-step` for step `design`, the server composes `workspace -> workflow_chain -> stage -> step -> parent_run_chain -> run`, calls `evaluate_model_policy`, and records the authoritative `ModelAuditRecord`. When step `review` has an unavailable default, the server appends a fail-closed `BlockedActionItem` until resolved, and `list_runs` overlays the live run on `feat/live-runs`.

### LRUN-1. Event-sourced live run store outside Git behind an open store trait

**Constraint**: Live run state must never enter a Git repository even under `MISSION_CONTROL_HOME` overrides or symlinks (decision 0005). Cross-stream parent/child operations must serialize atomically, stream naming must be collision-free across hyphens and case-insensitive filesystems, incremental projection caching must work through the open trait, and persisted JSONL formats must evolve safely.

**Choice**: Define an open async trait `pub(open) trait LiveRunStore` in `pkgs/server/` with six operations:

- `with_project_lock(project_id, body) -> Unit raise LiveRunStoreError` (exclusive project-scoped serialization boundary; alternate/remote backends implement it via a project-scoped distributed lock or serializable transaction)
- `append(project_id, run_id, expected_version, events) -> Int64 raise LiveRunStoreError`
- `stream_version(project_id, run_id) -> Int64? raise LiveRunStoreError` (returns `None` when absent, or latest committed sequence number)
- `read_stream_from(project_id, run_id, from_version : Int64) -> ReadOnlyArray[StoredLiveRunEvent] raise LiveRunStoreError` (returns every committed event with `sequence >= from_version` in ascending order; full read passes `from_version = 1L`)
- `list_project_runs(project_id) -> ReadOnlyArray[LiveRunId] raise LiveRunStoreError`
- `close() -> Unit`

Provide `JsonlLiveRunStore` as the default implementation under `<InstanceFolder>/runs/` (added via `InstanceFolder::runs_dir()` in `pkgs/server/core/base_folder.mbt`), reusing `PrivateOsFileSystem` from `pkgs/server/agents_store.mbt` (`0700`/`0600` permissions, `PerStream` layout, `RepairTornTail` recovery, `Data` sync):

- **Pre-open real-path Git containment check**: Before creating any directory (`mkdir_all`) or writing any lock or stream file, resolve the physical `RealPath` (`@fs.realpath`) of the nearest existing ancestor of `<InstanceFolder>/runs/`, rejoin any not-yet-created suffix segments on the host `@core.Platform`, and pass the resolved `FolderPath` plus resolved registered project workspace roots to pure `check_store_outside_git` in `pkgs/server/core/`. Walk every ancestor directory up to filesystem root probing for `.git` (directory or file, covering regular repositories and linked worktrees) and compare against every registered workspace/bare-repo root via `FolderPath::contains` (handling Windows case-folding, upper-case drive letters, `\\?\` verbatim paths, and `\\server\share` UNC paths). If the resolved store falls inside any Git repository or workspace root, refuse immediately with typed `LiveRunStoreError::StoreInsideGitRepository(store_path~, git_root~)` and write zero bytes.
- **Injective collision-free stream naming and crash-consistent enumeration**:
  - Isolate each project in its own directory `<InstanceFolder>/runs/projects/p_<project_short_id>/`. `ProjectId::short_id()` is strictly lowercase `[a-z0-9-]` (1..128 chars), and the `p_` prefix avoids Windows reserved device names (`con`, `nul`, `aux`, `com1`..`lpt9`), keeping max directory name length 130 bytes.
  - Validate `LiveRunId` as 1..64 characters from `[A-Za-z0-9_-]` starting with `[A-Za-z0-9]`. Encode each run stream name inside the project store as `r_<encode_run_key(run_id)>` using a bijective lowercase-only escape (`a-z`, `0-9`, `-` literal; `_` -> `__`; `A`..`Z` -> `_<lowercase>`), with exact inverse `decode_run_key`. This guarantees zero collisions across hyphens (`a` + `b-c` vs `a-b` + `c`), max lengths (max 130 chars, well under 255-byte limits including `.jsonl.recover.<seq>.tmp`), and case-insensitive filesystems (`RunA` vs `runa` on Windows/macOS). Also provide a pure bijective composite key codec `p<proj_len>:<project_short_id>/r<run_len>:<encoded_run_id>` for flat alternate backends.
  - `list_project_runs(project_id)` lists only `<InstanceFolder>/runs/projects/p_<project_short_id>/`, ignores `project.lock` and temporary recovery files (`*.tmp`, `*.recover.*`), decodes each stream name via `decode_run_key`, skips zero-event uncommitted streams, and returns sorted `ReadOnlyArray[LiveRunId]`.
- **Project-scoped exclusive serialization**: `JsonlLiveRunStore::with_project_lock` acquires a per-project Tier-1 `@async.Mutex` and Tier-2 OS advisory exclusive `File::lock` on `<InstanceFolder>/runs/projects/p_<project_short_id>/project.lock`. Every cross-stream operation—parent completion, parent cancellation, child creation, parent `PolicyNarrowed` updates, and `record_run_step` (which reads `parent_run_chain`)—executes inside `with_project_lock`, re-reading current stream state under the lock before deciding and appending with `@eventing.ExpectedVersion`.
- **Consistency under concurrent appends**: `stream_version` and `read_stream_from` observe only complete committed frames. When a concurrent append advances a stream between `stream_version` and `read_stream_from(project_id, run_id, cached_version + 1L)`, `read_stream_from` returns every committed event through the latest committed tail so the projection cache advances monotonically without gaps or duplicates.
- **Persistent-format evolution and union encoding**: Every persisted JSONL envelope has the shape `{"schema_version": 1, "sequence": <int64>, "recorded_at": "<iso8601>", "event": <LiveRunEvent>}`. All discriminated unions use constructor-wrapper JSON encoding per `CODING_STANDARDS.md`: payload variants encode as `{"ConstructorName": { ... }}` and payloadless variants as `"ConstructorName"`, matching exact MoonBit constructor names with no `"kind"` or `"type"` field. Optional fields absent from older v1 envelopes decode with explicit defaults (`None` / `[]`). Any complete JSON envelope with `schema_version != 1` MUST fail closed with `LiveRunStoreError::UnsupportedEventSchemaVersion(stream~, sequence~, found~, supported=1)` while leaving the raw JSONL file untouched on disk (never treated as a torn tail and never truncated).

**Alternatives considered**:

- *Per-stream optimistic concurrency without a project lock*: rejected; parent completion (`stream A`) and child creation (`stream B`) would both pass per-stream version checks and leave an active child under a completed parent.
- *Flat stream ID `live-run-<project>-<run-id>`*: rejected; hyphens in both `ProjectId::short_id()` and `LiveRunId` cause cross-project collisions (`a` + `b-c` vs `a-b` + `c`).
- *Storing JSONL logs under `.mission-control/runs/` inside Git*: rejected; violates decision 0005 and dirties worktrees.

### LRUN-2. Pure live run decider, workflow bindings, and acyclic hierarchy

**Constraint**: Domain rules must compile and pass property laws on all four targets (`wasm`, `wasm-gc`, `js`, `native`) with immutable public values and zero I/O (decision 0002), and must enforce Change 1's `EffectiveWorkflow` structure consistently.

**Choice**: Add pure live-run domain modules inside `pkgs/server/runs/`:

- **Smart-constructed identifiers**: `LiveRunId` (1..64 chars, `[A-Za-z0-9_-]`, starting with `[A-Za-z0-9]`), `WorkItemRef`, `ProductRef`, `ActionItemId`, `ActorRef`, `WorkflowDigest`, reusing Change 1's `EffectiveWorkflow`, `StageId`, `StepId`, `GateId`, and `@app.WireWorkflowName`, `@app.WireStageId`, `@app.LineName`, `@app.ChangeName`, `@app.ProjectId`.
- **Discriminated unions and consistent binding rules**:
  - `LiveRunLevel`: `Campaign | Wave | Change | SubWorkflow`
  - `LiveRunStatus`: `Active | Blocked | Completed | Cancelled` (see [Live run lifecycle](#live-run-lifecycle))
  - `RunBinding`: smart-constructed immutable binding enforcing one exact rule across server and CLI:
    1. `Campaign` MUST carry at least one explicit target (`branch`, `change`, `work_item`, or `product`) and MUST have `parent_run_id = None`.
    2. `Wave` or `Change` with `parent_run_id = Some(_)` MAY omit explicit targets (inheriting project and lineage context from its parent); with `parent_run_id = None`, it MUST carry at least one explicit target.
    3. `SubWorkflow` MUST carry both `parent_run_id = Some(_)` AND `parent_stage_id = Some(_)` matching a declared nested child workflow on that parent stage, and MAY omit explicit targets.
- **Change 1 `EffectiveWorkflow` binding and transition enforcement**:
  - On `start_live_run`, the server loads the project's resolved `EffectiveWorkflow` (from Change 1), verifies that the requested `workflow` exists, verifies that the initial `stage` (and optional `step`) exists and is enabled in that `EffectiveWorkflow`, and pins a deterministic `workflow_digest` on `RunStarted`.
  - For `SubWorkflow`, the decider verifies that `parent_stage_id` is an enabled stage on the parent run's bound `EffectiveWorkflow` AND that the child `workflow` is listed in `parent_stage.nested_workflows`; otherwise it rejects with `UndeclaredSubWorkflow`.
  - On `advance_live_run`, stage/step transitions are validated against the bound `EffectiveWorkflow`: the target stage (and optional step) must exist and be enabled, moving to a different stage must match a declared `StageTransition` (else `InvalidStageTransition`), and crossing a gated transition (such as `refine -> deliver` with `gate: ready`) requires explicit `gate_satisfied = Some(gate_id)` matching the transition gate (else `GateNotSatisfied`).
- **Hierarchy enforcement**: Inside `with_project_lock`, `LiveRunService` builds a pure `HierarchyContext` (parent projected state, parent bound `EffectiveWorkflow`, ancestor chain, and direct open child count) and invokes `LiveRunDecider::decide`:
  1. Parent exists in the same project and is not `Completed` or `Cancelled`.
  2. Valid nesting pairs: `Campaign -> Wave`, `Campaign -> Change`, `Wave -> Change`, and any non-terminal parent with `parent_stage_id` -> declared `SubWorkflow`.
  3. Acyclicity: `run_id` never appears in parent's ancestor chain (parent links are immutable after `RunStarted`).
  4. Completion guard: `CompleteRun` is rejected with `OpenChildrenRemain` when any direct child is `Active` or `Blocked`.

#### Live run lifecycle

```mermaid
stateDiagram-v2
    [*] --> Active : RunStarted (pins workflow_digest)
    Active --> Active : StageAdvanced / PolicyNarrowed / StepExecutionRecorded
    Active --> Blocked : StepBlocked
    Blocked --> Blocked : StepBlocked / BlockedActionResolved (open > 0)
    Blocked --> Active : BlockedActionResolved (open == 0)
    Active --> Completed : RunCompleted (no open children)
    Active --> Cancelled : RunCancelled
    Blocked --> Cancelled : RunCancelled
    Completed --> [*]
    Cancelled --> [*]
```

**Failure and recovery**: Any invalid command returns `Err(LiveRunRejection)` with zero emitted events. Because `LiveRunDecider::evolve` is a total pure fold over `LiveRunEvent`, replaying a recovered stream after a crash deterministically reproduces exact state, pinned workflow digest, hierarchy links, active `PolicyLayer`, and open blocked action items.

**Alternatives considered**:

- *Allowing arbitrary unvalidated workflow names or stage jumps*: rejected; breaks Change 1's `EffectiveWorkflow` guarantees, bypasses the `ready` exit gate, and permits undeclared `SubWorkflow` spawning.
- *Allowing reparenting after creation*: rejected; complicates cycle checks and audit history.

### LRUN-3. Authoritative server-side model policy, dynamic parent narrowing, and audit trail

**Constraint**: Decision 0022 requires five-level monotonic narrowing with globs, cross-step rules, optional Rego policies, authoritative audit traces, and fail-closed blocking. Clients must never forge model resolutions or audit traces.

**Choice**: Integrate directly with Change 2 (`pkgs/agents/model_policy`) with zero duplicate matcher logic:

- **Structured `PolicyLayer` storage**: Store Change 2's structured `PolicyLayer` (exact provider/family/version/id glob `ModelMatcher`s, optional `default`, cross-step rules `different-family-from` / `different-model-from`, and optional Rego policy reference) on `RunStarted` (initial run layer) and `PolicyNarrowed` (updated run layer).
- **Full stack composition order**: For any live run step evaluation, the server composes the ordered policy stack:
  `workspace -> workflow_chain (outermost ancestor workflow down to active nested workflow) -> stage -> step -> parent_run_chain (root ancestor run down to immediate parent run) -> run`
- **Update-time widening rejection and dynamic parent propagation**:
  - When starting a run with a `PolicyLayer` or updating a run's `PolicyLayer` via `advance_live_run`, the server holds `with_project_lock`, composes the upper policy stack (`workspace -> workflow_chain -> stage -> step -> parent_run_chain` plus the run's existing `PolicyLayer` on update), and invokes Change 2's `check_narrowing_compatible`. Any widening attempt (widening allowlist, re-allowing an excluded model/glob, or relaxing a constraint) is rejected with `ModelPolicyWidening` and writes zero events.
  - Child runs never copy/freeze a parent run's `PolicyLayer`. Because every step evaluation dynamically loads `parent_run_chain` under `with_project_lock`, updating a parent run's narrowing layer immediately applies to all subsequent child step resolutions while earlier recorded audit events remain immutable.
- **Authoritative server-side evaluation on `record_run_step`**:
  - `RecordRunStepRequest` carries only step/candidate context (`stage`, `step`, `actor`, optional runtime available model list when caller-scoped, and step execution outcome/detail)—NEVER a client-supplied resolved model, provider, policy trace, or forged blocked item.
  - Inside `with_project_lock`, the server verifies that `stage` and `step` exist on the bound `EffectiveWorkflow`, gathers `prior_steps` from the run's projected audit history, composes the full policy stack (`workspace -> workflow_chain -> stage -> step -> parent_run_chain -> run`), and invokes Change 2's authoritative `evaluate_model_policy`:
    - If `evaluate_model_policy` returns `Selected(selection, audit)`: append `StepExecutionRecorded` embedding the server-computed `ModelAuditRecord` (resolved provider, model, `ModelDescriptor`, full ordered policy trace, actor, outcome, timestamp).
    - If `evaluate_model_policy` returns `Blocked(blocked_item, audit)`: append `StepBlocked` embedding the server-computed `BlockedActionItem` (with `action_item_id`, blocking source, reason, policy trace, suggested actions) and `ModelAuditRecord`, transitioning `LiveRunStatus` to `Blocked`.
  - Only `ResolveBlockedAction(action_item_id, resolution, resolved_at)` closes an open item; when open items reach zero, status returns to `Active`.

**Alternatives considered**:

- *Using an exact-string-only allow/exclude subset in Change 3*: rejected; causes semantic divergence from Change 2 globs, drops cross-step and Rego enforcement, and requires schema migration later.
- *Accepting client-supplied provider/model/trace in `record-step`*: rejected; allows forged audit records and bypasses server-side fail-closed policy enforcement.

### LRUN-4. Non-destructive enrichment of read-only Git+OpenSpec+PR run derivation

**Constraint**: `list_runs` must remain fast (especially on Windows), keep Git 100% read-only, never read commits of parked branches, and preserve backward compatibility when no live runs exist.

**Choice**: Add a pure `overlay_live_runs(report, live_runs_state)` function in `pkgs/server/runs/` and run the live-run store load concurrently inside `App::list_runs` alongside `derive_runs` (see [Enriched list_runs data flow](#enriched-list_runs-data-flow)):

1. `derive_runs` runs unchanged against `Machine` and `PullRequestCache`.
2. In parallel, `LiveRunService::list_project_summaries(project_id)` calls `store.list_project_runs(project_id)` and refreshes its in-memory projection cache by comparing `store.stream_version(project_id, run_id)` against the cached version and calling `store.read_stream_from(project_id, run_id, cached_version + 1L)` to fold only newly appended events.
3. `overlay_live_runs` matches active (non-cancelled, preferring `Blocked` then `Active`, newest updated first, then `LiveRunId` code-point order) live runs to derived `Run` entries by `branch` (`LineName`) first, otherwise by `change` (`ChangeName`).
4. Matched derived `Run` items receive `live = Some(LiveRunOverlay { run_id, parent_run_id, level, workflow, stage, step, status, open_blocked_count, audit_count, last_model_audit })`.
5. `RunsReport` carries `live_runs : LiveRunsState` (defaulting to `Known([])` and omitted in `Run::to_json` when `live is None`), so container runs like `lr-campaign-1` and `lr-wave-a` appear without weakening `Run`'s existing branch/change invariants.

#### Enriched list_runs data flow

```mermaid
flowchart LR
    Req["list_runs(project_id)"] --> Git["derive_runs (read-only Git + PR cache)"]
    Req --> Store["LiveRunStore.list_project_runs + stream_version + read_stream_from"]
    Git --> BaseReport["RunsReport (runs + parked)"]
    Store --> Proj["Incremental LiveRunProjection Cache"]
    BaseReport --> Merge["Pure overlay_live_runs"]
    Proj --> Merge
    Merge --> Reply["ProjectRuns::Available (enriched runs + live_runs)"]
```

**Failure and recovery**: If `LiveRunStore` fails real-path containment, fails to open, or encounters an unsupported future `schema_version`, `list_runs` still returns `ProjectRuns::Available` with all derived Git runs intact and `live_runs = Unavailable(reason)`.

### LRUN-5. Shared contract commands, wire DTOs, and CLI subcommands

**Constraint**: CLI, web UI, and desktop shell must use the exact same typed contract commands (decision 0004).

**Choice**: Add five server contract commands and one event in `pkgs/contracts/app/`:

| Command / Event | Request -> Reply | Purpose |
| --- | --- | --- |
| `start_live_run` | `StartLiveRunRequest -> LiveRunDetail` | Validate against `EffectiveWorkflow`, pin digest, check `PolicyLayer`, start run |
| `advance_live_run` | `AdvanceLiveRunRequest -> LiveRunDetail` | Validate transition/gate, update `PolicyLayer`, resolve block, complete, or cancel |
| `record_run_step` | `RecordRunStepRequest -> LiveRunDetail` | Evaluate `evaluate_model_policy` server-side and append audit or blocked event |
| `show_live_run` | `ShowLiveRunRequest -> LiveRunDetail` | Read projected run state, pinned digest, child subtree, `PolicyLayer`, blocked items |
| `list_run_audit` | `ListRunAuditRequest -> RunAuditReport` | Read ordered event-sourced audit trail of a live run |
| `live_run_changed` (event) | `LiveRunChanged` | Notify connected views when a live run changes |

Register all five commands in `server_commands` (`pkgs/contracts/app/commands.mbt`) and wire handlers in `pkgs/server/operations.mbt` through `LiveRunService`. Extend `RunCommand` in `pkgs/contracts/contract.mbt` with `Start`, `Advance`, `RecordStep`, `Show`, and `Audit`, and implement them in `apps/cli/request/`, `apps/cli/output/`, and `apps/cli/command/run.mbt`:

- `mission-control run list`: preserves the existing 9-column table when no live runs exist. When live runs exist, appends `WORKFLOW`, `STAGE`, and `LIVE` columns and prints live-only runs after parked runs. In `--format jsonl`, emits `delivery.run` (with optional `live`), `delivery.parked_run`, and unmatched `delivery.live_run`.
- `mission-control run start|advance|record-step|show`: emit `delivery.live_run` JSONL records under `--format jsonl`. `record-step` accepts step/candidate context (`--stage`, `--step`, `--actor`, optional `--available-model`, `--outcome`) and prints the server-computed `ModelAuditRecord` or `BlockedActionItem`. `advance` accepts `--gate-satisfied <gate-id>` for gated transitions and `--policy-yaml` / policy narrowing flags.
- `mission-control run audit`: emits `delivery.run_audit` JSONL records in sequence order under `--format jsonl`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Project-scoped locking serializes concurrent writes within one project | Lock scope is strictly per project (`project.lock`), reads use incremental `stream_version` + `read_stream_from`, and critical sections only read/append small JSONL records (microseconds to milliseconds). |
| Workspace workflow pack edits after `RunStarted` can drift from an active run | Pinning `workflow_digest` on `RunStarted` exposes drift deterministically on `show_live_run` and allows transition validation to detect incompatible workflow edits cleanly. |
| Future schema versions could be mistaken for corrupt trailing records by crash recovery | `RepairTornTail` repairs only syntactically incomplete trailing bytes; any valid JSON frame with `schema_version != 1` raises `UnsupportedEventSchemaVersion` without modifying the file. |
| `MISSION_CONTROL_HOME` overridden inside a Git repo or via symlink could leak live state into Git | Pre-open `RealPath` containment check walks ancestors for `.git` and compares against resolved workspace roots before creating any directory or file. |
| Changing `pkgs/contracts/app/runs.mbt` invalidates `pkgs/server/ui/bundle.mbt` | Keep `live~ : LiveRunOverlay? = None` and `live_runs~ : LiveRunsState = Known([])` backward-compatible with defaults and run `mise run web:bundle` and `mise run validate`. |

## Migration Plan

1. Additive contract rollout: optional fields on `Run` (`live`) and `RunsReport` (`live_runs`) default to `None` and `Known([])` and omit absent values in JSON, keeping older clients compatible.
2. Lazy store initialization: `<InstanceFolder>/runs/` is validated for real-path containment outside Git and created on the first live-run write; projects with no live runs create zero files and see unchanged `list_runs` latency.
3. Schema evolution: every persisted envelope carries `schema_version: 1` and constructor-wrapper union encoding; future versions fail closed without modifying files on disk.
4. Rollback: removing `<InstanceFolder>/runs/` resets live run state without affecting any Git repository, OpenSpec change, or pull request.
