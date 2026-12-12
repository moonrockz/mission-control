# Spec Delta

## ADDED Requirements

### Requirement: Live run storage outside Git
The server SHALL verify by physical real-path containment that the live run store folder resolves outside every Git repository and registered workspace root before creating any directory or file, SHALL refuse with `StoreInsideGitRepository` when the resolved store falls inside a Git repository directly or through a symlink, and SHALL store live workflow run events in an append-only event store with private file permissions, lock-protected writes, and crash recovery for torn trailing records.

#### Scenario: No repository write on live run mutation
- **WHEN** a client starts a live run or records a step event for a project
- **THEN** the server persists the event in the instance local state folder and changes no file, reference, or index in the Git repository

#### Scenario: Refuse store path inside a Git repository
- **WHEN** `MISSION_CONTROL_HOME` resolves inside a Git repository or a linked worktree
- **THEN** the server refuses with `StoreInsideGitRepository` and creates no directory or file

#### Scenario: Refuse store path reaching a Git repository through a symlink
- **WHEN** `MISSION_CONTROL_HOME` points through a symbolic link whose physical target lies inside a Git repository
- **THEN** the server refuses with `StoreInsideGitRepository` and creates no directory or file

#### Scenario: Torn trailing record recovery
- **WHEN** the server opens a live run event stream whose last line was truncated during a crash
- **THEN** the server recovers the valid event prefix and rebuilds the live run state from the intact events

### Requirement: Collision-free project stream isolation
The server SHALL isolate live run streams per project using an injective, case-safe stream naming scheme that cannot collide across hyphens, maximum identifier lengths, or case-insensitive filesystems, and SHALL provide crash-consistent `list_project_runs` enumeration that ignores temporary files and uncommitted streams.

#### Scenario: Hyphen-ambiguous project and run identifiers stay isolated
- **WHEN** project `urn:mc:proj:a` creates run `b-c` and project `urn:mc:proj:a-b` creates run `c`
- **THEN** the two streams do not collide and `list_project_runs` for each project returns only its own run

#### Scenario: Case-variant run identifiers stay distinct
- **WHEN** a project creates runs `RunA` and `runa` on a case-insensitive filesystem
- **THEN** the encoded stream keys remain distinct and both runs persist and replay without overwriting each other

#### Scenario: Crash-consistent enumeration skips temporary files
- **WHEN** a project store directory contains a lock file and an orphaned recovery temporary file beside committed run streams
- **THEN** `list_project_runs` returns only the committed run identifiers in deterministic order

### Requirement: Incremental stream reads for projection caching
The live run store SHALL expose `stream_version` and `read_stream_from` operations that observe only complete committed records under concurrent appends so the server updates cached run projections by replaying only newly appended events.

#### Scenario: Incremental replay reads only newly appended events
- **WHEN** a live run has a cached projection at version 3 and two new events append to version 5
- **THEN** calling `read_stream_from` from version 4 returns only events 4 and 5 in ascending sequence order

### Requirement: Versioned event persistence and union encoding
The server SHALL persist every live run event in a JSONL envelope containing `schema_version: 1` and constructor-wrapper JSON union encoding (`{"ConstructorName": { ... }}` for payload variants and `"ConstructorName"` for payloadless variants, with no `"kind"` or `"type"` field), SHALL apply defaults for optional fields absent from older version-1 envelopes, and SHALL fail closed on any unknown future schema version while leaving the raw file untouched on disk.

#### Scenario: Older version-1 envelope omits optional fields
- **WHEN** the server reads a version-1 event envelope that omits optional fields
- **THEN** the server decodes the event with explicit defaults and projects the run cleanly

#### Scenario: Unknown future schema version fails closed without data loss
- **WHEN** a live run stream contains a complete JSON envelope with `schema_version: 2`
- **THEN** the server refuses decode with `UnsupportedEventSchemaVersion` and preserves the raw JSONL file untouched on disk

### Requirement: Project-scoped cross-stream serialization
The server SHALL execute cross-stream parent/child mutations (parent completion, parent cancellation, child creation, parent policy narrowing, and child step evaluation reading the parent policy chain) inside an exclusive project-scoped serialization boundary so conflicting cross-stream operations cannot both succeed.

#### Scenario: Concurrent parent completion and child creation cannot both succeed
- **WHEN** a client tries to complete a parent run at the same time as another client tries to start a child run under that parent
- **THEN** at most one operation succeeds, the other fails with a typed rejection, and no active child exists under a completed parent

### Requirement: Live run workflow binding
WHEN a client starts a live run, the server SHALL validate the workflow name, initial stage, and optional initial step against the project's resolved `EffectiveWorkflow`, SHALL pin the deterministic workflow digest on `RunStarted`, and SHALL reject unknown workflows, stages, or steps.

#### Scenario: Start a branch-bound change run
- **WHEN** a client starts a `Change` live run for project `payments` bound to resolved workflow `standard-flow`, initial stage `propose`, branch `feat/live-runs`, and change `add-live-workflow-runs`
- **THEN** the server pins the `EffectiveWorkflow` digest on `RunStarted`, creates an `Active` live run, and returns its projected state

#### Scenario: Refuse undeclared sub-workflow child
- **WHEN** a client starts a `SubWorkflow` run whose workflow name is not declared in `nested_workflows` of `parent_stage_id` on the parent's `EffectiveWorkflow`
- **THEN** the server refuses the command with `UndeclaredSubWorkflow` and writes no event

### Requirement: Live run level binding rules
The server SHALL require at least one explicit target (branch, change, work item, or product) and no parent for a `Campaign` run, SHALL allow a `Wave` or `Change` run with a parent run identifier to omit explicit targets, and SHALL require both a parent run identifier and a declared `parent_stage_id` for a `SubWorkflow` run.

#### Scenario: Refuse an unbound campaign run
- **WHEN** a client starts a `Campaign` live run with no branch, no change, no work item, and no product
- **THEN** the server refuses the command and writes no event

#### Scenario: Allow parent-only binding for child wave or change run
- **WHEN** a client starts a `Wave` or `Change` run with a valid `parent_run_id` and no explicit target binding
- **THEN** the server inherits the project context from the parent run and creates the child run

### Requirement: Live run hierarchy
WHEN a client starts a live run with a parent run identifier, the server SHALL verify that the parent run exists in the same project, is neither `Completed` nor `Cancelled`, and creates no cycle, and SHALL enforce valid parent-child nesting (`Campaign -> Wave -> Change`, `Campaign -> Change`, or a declared `SubWorkflow` nested in `parent_stage_id`).

#### Scenario: Campaign, wave, and change hierarchy
- **WHEN** a client starts a `Campaign` run, a child `Wave` run under that campaign, and a child `Change` run under that wave
- **THEN** the server links each child to its parent and returns the nested subtree when inspecting the campaign run

#### Scenario: Nested sub-workflow inside a parent stage
- **WHEN** a client starts a `SubWorkflow` run with a parent run identifier, parent stage `deliver`, and declared child workflow `standard-flow`
- **THEN** the server binds the child run to that parent run and parent stage

#### Scenario: Refuse invalid parent or cycle
- **WHEN** a client starts a live run with a parent run identifier from a different project or from a `Completed` or `Cancelled` parent run
- **THEN** the server refuses the command and writes no event

#### Scenario: Block parent completion with open children
- **WHEN** a client tries to complete a parent run that still has an `Active` or `Blocked` child run
- **THEN** the server refuses the completion with `OpenChildrenRemain` until every child run is `Completed` or `Cancelled`

### Requirement: Live run lifecycle transitions
WHEN a client advances the stage or step, completes, or cancels a live run, the server SHALL validate the target stage, target step, declared `StageTransition`, and any exit gate (including `gate: ready`) against the bound `EffectiveWorkflow`, SHALL append the lifecycle event in stream order, and SHALL refuse transitions on a `Completed` or `Cancelled` run or on a stale stream version.

#### Scenario: Advance across a declared gated transition
- **WHEN** a client advances an `Active` live run across a `refine -> deliver` transition that declares `gate: ready` with `gate_satisfied: ready`
- **THEN** the server appends the transition event and updates the projected current stage to `deliver`

#### Scenario: Refuse undeclared stage transition or unsatisfied gate
- **WHEN** a client tries to jump to a stage with no declared `StageTransition` from the current stage, or tries to cross a `gate: ready` transition without gate satisfaction
- **THEN** the server refuses the command (`InvalidStageTransition` or `GateNotSatisfied`) and writes no event

#### Scenario: Refuse transition after completion
- **WHEN** a client tries to advance a `Completed` live run
- **THEN** the server refuses the command and preserves the completed state

#### Scenario: Reject concurrent stale version write
- **WHEN** a client submits a live run mutation with an expected stream version that does not match the current stream version
- **THEN** the server refuses the write with a concurrency conflict and appends no event

### Requirement: Run-level model-policy narrowing
WHEN a live run attaches or updates a structured `PolicyLayer`, the server SHALL validate it with `check_narrowing_compatible` against `workspace -> workflow_chain -> stage -> step -> parent_run_chain` and any prior run layer, SHALL refuse widening with `ModelPolicyWidening`, and SHALL apply parent narrowing dynamically to subsequent child steps.

#### Scenario: Glob exclusion and monotonic narrowing on a child run
- **WHEN** a workspace excludes `*-preview*` and a child run narrows its `PolicyLayer` to allow `provider: claude`
- **THEN** the server accepts the child `PolicyLayer` and keeps `*-preview*` excluded

#### Scenario: Refuse widening beyond higher or parent policy
- **WHEN** a parent run excludes `gpt-4o*` or restricts to `claude/*`, and a client tries to attach a `PolicyLayer` that re-allows `gpt-4o` or widens outside `claude/*`
- **THEN** `check_narrowing_compatible` rejects the update with `ModelPolicyWidening` and the server writes no event

#### Scenario: Parent narrowing propagates dynamically to child steps
- **WHEN** a parent run updates its `PolicyLayer` to exclude `claude-haiku-*` after a child run already started
- **THEN** subsequent step evaluations on the child run compose the updated `parent_run_chain` and exclude `claude-haiku-*`

### Requirement: Authoritative server-side step evaluation and audit trail
WHEN a client calls `record_run_step` with step and candidate context, the server SHALL reject or ignore any client-supplied model resolution or trace, SHALL invoke `evaluate_model_policy` server-side over the composed policy stack and recorded `prior_steps`, and SHALL append an authoritative `StepExecutionRecorded` or fail-closed `StepBlocked` event.

#### Scenario: Server selects model and records authoritative audit trail
- **WHEN** a client calls `record_run_step` for stage `propose` and step `design` with available models and outcome `Succeeded`
- **THEN** the server runs `evaluate_model_policy`, appends `StepExecutionRecorded` carrying the server-computed `ModelAuditRecord`, and returns it in the run audit trail

#### Scenario: Prior-step rule or Rego policy denies candidate fail-closed
- **WHEN** stage `review` declares `different-family-from: implement` or a Rego `deny` rule that removes every available candidate
- **THEN** `evaluate_model_policy` returns a fail-closed `BlockedActionItem`, the server appends `StepBlocked`, and the live run transitions to `Blocked`

#### Scenario: Unavailable effective default blocks fail-closed without fallback
- **WHEN** the effective `default` model is allowed by policy but absent from runtime available models while another allowed model is available
- **THEN** `evaluate_model_policy` fails closed with `DefaultUnavailable`, the server appends `StepBlocked` without selecting another model, and the run transitions to `Blocked`

### Requirement: Fail-closed blocked action item resolution
WHEN a live run has one or more open blocked action items, the server SHALL keep the run status `Blocked` until every open blocked action item is closed by an explicit resolution event.

#### Scenario: Resolve the only open blocked action item
- **WHEN** a client resolves the only open blocked action item on a `Blocked` live run with a resolution note
- **THEN** the server appends the resolution event and returns the live run status to `Active`

#### Scenario: Stay blocked while another action item remains open
- **WHEN** a `Blocked` live run has two open blocked action items and a client resolves one of them
- **THEN** the live run stays `Blocked` with one open blocked action item remaining

### Requirement: Live run inspection and audit query
WHEN a client requests a live run or its audit trail through the shared contract commands, the server SHALL return the projected run state, pinned workflow digest, parent and child hierarchy, active `PolicyLayer`, blocked action items, and ordered audit events without mutating any state.

#### Scenario: Inspect a live run with children and audit summary
- **WHEN** a client requests the details of a live run that has two child runs and three recorded step events
- **THEN** the server returns the run binding, pinned workflow digest, current stage and step, both child summaries, active `PolicyLayer`, open blocked items, and the audit summary

#### Scenario: List audit events in stream order
- **WHEN** a client requests the audit trail of a live run
- **THEN** the server returns every lifecycle, narrowing, step-execution, and blocked-action event in exact sequence order

### Requirement: Live run overlay on derived runs
WHEN the server derives the runs of a project and matching live runs exist in the local store, the server SHALL keep the Git derivation read-only and SHALL overlay the matching live run identifier, parent run identifier, level, workflow, stage, step, status, open blocked count, and latest model-audit summary onto each matched run.

#### Scenario: Overlay a live run onto a derived branch run
- **WHEN** branch `feat/live-runs` has commits after the base and an active live run is bound to branch `feat/live-runs`
- **THEN** the runs reply gives the derived Git metrics, tasks, pull request, and health of `feat/live-runs` enriched with the live workflow binding, stage, status, and audit summary

#### Scenario: Overlay a live run onto a base change run
- **WHEN** an unclaimed OpenSpec change on the base has an active live run bound to that change name
- **THEN** the runs reply gives the derived change run enriched with the live workflow binding and stage

#### Scenario: Preserve derivation when no live runs exist
- **WHEN** a project has no live run records in the local store
- **THEN** the runs reply gives the derived Git and pull request runs with no live overlay and no extra Git calls

### Requirement: Live runs availability in runs reply
WHERE the live run store is readable, the server SHALL include every live run summary of the project in the runs reply, including container runs with no Git branch. IF the live run store cannot be read or contains an unsupported schema version, THEN the server SHALL still return the derived Git runs and SHALL report that live run state is unavailable with the reason.

#### Scenario: Container campaign run without a Git branch
- **WHEN** a project has an active `Campaign` live run bound to a work item with no Git branch
- **THEN** the runs reply lists that campaign run in the project live runs alongside the derived Git runs

#### Scenario: Unreadable live run store degrades gracefully
- **WHEN** the live run store fails real-path containment or encounters an unsupported future schema version during a runs request for a valid Git project
- **THEN** the runs reply still returns the derived Git runs and reports the live-run store failure reason
