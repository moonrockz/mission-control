# app/runs Specification

## Purpose

Derive the runs of a project from the data that a Git repository already has: its branches, its OpenSpec changes and its pull requests. A run is a piece of work in flight: an OpenSpec change, a campaign, a spike or a branch in no flow. The server gives each run its place, its size against the budget, its idle time and its health, and changes nothing in the repository.

Example: the branch `feat/structure-provider-extensions` has 27 commits after the base `origin/main`. Its commits change the folder `openspec/changes/add-structure-provider-extensions/`. The server gives one run of the kind `Change`, with 1 of 15 tasks ticked, the open pull request of the branch, and the health `Off plan`, because 6 commits came after its last delivery commit.

## Requirements

### Requirement: Read-only derivation
WHEN the server derives the runs of a project, the server SHALL only read the repository and SHALL NOT change a reference, the index, a working tree or the configuration of the repository.

#### Scenario: No fetch
- **WHEN** a client asks for the runs of a project whose remote has new commits
- **THEN** the reply uses the references that the repository has, and the repository has no new reference after the call

### Requirement: Base reference
WHEN the client requests repository-wide runs or tracked activity with eligible branches, the server SHALL use as the base the reference that `refs/remotes/origin/HEAD` points to, or `origin/main` when that reference is missing, or `main` when both are missing, and SHALL give the name of the base and the time of its last update in the reply.

#### Scenario: Remote default branch
- **WHEN** `refs/remotes/origin/HEAD` points to `origin/trunk`
- **THEN** the reply names `origin/trunk` as the base

#### Scenario: No remote
- **WHEN** the repository has no remote and has a branch `main`
- **THEN** the reply names `main` as the base

#### Scenario: No base
- **WHEN** the client requests repository-wide runs and the repository has no `origin/HEAD`, no `origin/main` and no `main`
- **THEN** the reply is unavailable with the reason that the base reference is missing

#### Scenario: New repository without a commit
- **WHEN** the sole registered checkout is unborn and there is no base
- **THEN** tracked activity is empty while repository discovery reports the missing base

### Requirement: Branch runs
WHEN the client requests repository-wide runs and a branch (local or on `origin`) has at least one commit that is not in the base, and has a merge base with the base, the server SHALL give one run or one parked run for that branch name. WHERE a local branch and a branch of `origin` have the same name, the server SHALL give one run or one parked run and SHALL use the tip with the later commit.

#### Scenario: Local and remote branch
- **WHEN** the local branch `feat/a` and `origin/feat/a` both have commits that are not in the base
- **THEN** the reply has one run for `feat/a`

#### Scenario: Branch without a merge base
- **WHEN** the orphan branch `evidence/screens` has no merge base with the base
- **THEN** the reply has no run for `evidence/screens`

#### Scenario: Branch with no new commit
- **WHEN** the branch `fix/old` has only commits that are in the base
- **THEN** the reply has no run for `fix/old`

### Requirement: Branch with only merge commits
WHERE all the commits after the base of a branch that is not parked are merge commits, the server SHALL give no run for that branch.

#### Scenario: Merge commits only
- **WHEN** the branch `sync/main` has a commit of today after the base, and that commit is a merge commit
- **THEN** the reply has no run for `sync/main`

### Requirement: Change runs
WHEN the client requests repository-wide runs and a folder in `openspec/changes/` of the base, other than `archive`, is not changed by the commits of a branch run, the server SHALL give one run for that change with no branch.

#### Scenario: Change on the base with no branch
- **WHEN** the base has `openspec/changes/add-docx-format-adapter/` and no branch run changes that folder
- **THEN** the reply has a run `add-docx-format-adapter` of the kind `Change` with no branch

### Requirement: Kind of a run
The server SHALL give each run the first kind that applies, in this order: `Spike` WHEN its branch name starts with `spike/`; `Campaign` WHEN its branch name starts with `campaign/` or its commits change two or more change folders; `Change` WHEN its commits change one change folder or the run has no branch; and `Branch` otherwise.

#### Scenario: Campaign by its changes
- **WHEN** the commits of the branch `feat/extensions` change the folders of three changes
- **THEN** the run of `feat/extensions` has the kind `Campaign` and names the three changes

#### Scenario: Spike before Campaign
- **WHEN** the commits of the branch `spike/shell` change the folders of two changes
- **THEN** the run of `spike/shell` has the kind `Spike`

#### Scenario: Branch in no flow
- **WHEN** the commits of the branch `ci/windows-unzip` change no change folder
- **THEN** the run of `ci/windows-unzip` has the kind `Branch`

### Requirement: Size of a run
The server SHALL give for each branch run the number of commits, the requirement lines, the delivery lines, the commits after the last delivery commit and the requirement lines after the last delivery commit. A requirement line SHALL be a line that a commit adds to a file under `openspec/changes/` and not under `openspec/changes/archive/`. Each other added line SHALL be a delivery line. The server SHALL NOT count merge commits or removed lines.

#### Scenario: Requirements after the last delivery
- **WHEN** a branch has one commit that adds 40 lines of code and then two commits that add 300 lines under `openspec/changes/`
- **THEN** the run has 3 commits, 300 requirement lines, 40 delivery lines, 2 commits after the last delivery commit and 300 requirement lines after the last delivery commit

#### Scenario: Archive of a change
- **WHEN** a commit moves the 2,500 lines of `openspec/changes/add-x/` to `openspec/changes/archive/2026-12-09-add-x/`
- **THEN** the 2,500 lines count as delivery lines, and the folder under `archive/` is not a change folder of the run

#### Scenario: Moved file
- **WHEN** a commit moves a file of code to a different folder
- **THEN** the lines of the file count as delivery lines

### Requirement: Tasks of a run
The server SHALL give for each run the number of ticked tasks and the number of all tasks of each change that the run names, from `tasks.md` at the tip of its branch, or at the base for a run with no branch. A ticked task SHALL be a line that starts with `- [x]` or `- [X]`, and an open task SHALL be a line that starts with `- [ ]`. WHERE `tasks.md` is missing, the change SHALL have 0 of 0 tasks.

#### Scenario: No tasks file
- **WHEN** a change at the tip of the branch has no `tasks.md`
- **THEN** the run gives 0 of 0 tasks for that change and the reply is available

#### Scenario: Tasks at the tip
- **WHEN** `tasks.md` of the change at the tip of the branch has 2 lines with `- [x]` and 35 lines with `- [ ]`
- **THEN** the run gives 2 of 37 tasks ticked

### Requirement: Idle time of a run
The server SHALL give for each run the time of its last commit: the committer time of the tip for a branch run, or the committer time of the last commit of the base that changed the change folder for a run with no branch.

#### Scenario: Idle branch
- **WHEN** the last commit of a branch is from 2026-12-08 10:00 UTC
- **THEN** the run gives 2026-12-08 10:00 UTC as the time of its last commit

### Requirement: Pull requests of a run
WHERE a GitHub source is available, which in this version is the `gh` command with a login, the server SHALL give for each branch run the number, the title, the draft state and the URL of the open pull request whose head is that branch in the same repository. WHERE no GitHub source is available or the source fails, the server SHALL give the runs from Git with the pull request state `Unknown` and SHALL give the reason in the reply.

#### Scenario: Open pull request
- **WHEN** the open pull request #121 has the head `release/v0.13.0`
- **THEN** the run of `release/v0.13.0` names #121 and its title

#### Scenario: Pull request from a fork
- **WHEN** an open pull request from a fork has the head branch name `fix/typo`, and the repository has a branch run `fix/typo`
- **THEN** the run of `fix/typo` names no pull request

#### Scenario: No gh
- **WHEN** `gh` is not installed and a client asks for the runs
- **THEN** the reply has the runs from Git, each with the pull request state `Unknown`, and a note that `gh` is missing

### Requirement: Open pull requests of a project
WHERE the client requests repository-wide runs and the pull request state is `Known`, the server SHALL give each open pull request of the project, with its number, title, draft state, URL and head branch name, also WHEN no run has its branch.

#### Scenario: Branch not fetched
- **WHEN** the open pull request #130 has a head branch that the repository does not have
- **THEN** the reply lists #130 in the open pull requests of the project, and no run names it

### Requirement: Cache of pull requests
WHEN a client asks for the runs of a project within 60 seconds after the server read the pull requests of that project, the server SHALL use the earlier result and SHALL NOT read the GitHub source again. The server SHALL read Git again for each request.

#### Scenario: Two requests in 60 seconds
- **WHEN** a client asks for the runs of a project two times in 10 seconds
- **THEN** the server reads the GitHub source one time and reads Git two times

### Requirement: Recent merges
WHERE the client requests repository-wide runs and a GitHub source is available, the server SHALL give the pull requests of the project that merged in the 24 hours before the request, with the number, the title, the URL and the time of the merge.

#### Scenario: Merged 30 hours ago
- **WHEN** #105 merged 30 hours before the request
- **THEN** the reply does not list #105

#### Scenario: Merged today
- **WHEN** #112 merged 3 hours before the request
- **THEN** the reply lists #112 with its title and the time of its merge

### Requirement: Merged pull requests of a project
WHERE a GitHub source is available, the server SHALL read the merged pull requests of a project in one read of at most the 100 newest, each with its number, title, URL, time of the merge, head branch name and whether its head is in a different repository, and SHALL use that one read for the parked runs and for the recent merges.

#### Scenario: One read for two uses
- **WHEN** a client asks for the runs of a project and the server has no result of the last 60 seconds for that project
- **THEN** the server reads the open pull requests one time and the merged pull requests one time

### Requirement: Parked runs
The server SHALL give each parked run in the list of parked runs of the reply, with its branch or its change, the time of its last commit and its reason, and SHALL NOT give it in the list of runs.

#### Scenario: Squash-merged branch
- **WHEN** the merged pull request #96 has the head `feat/old`, and the branch `feat/old` has commits that are not in the base and no open pull request
- **THEN** the parked runs have `feat/old` with the reason `Merged` and #96, and the runs have no run for `feat/old`

### Requirement: Parked by a merge
WHEN the pull request state is `Known`, a branch has no open pull request in the same repository, and its name is the head branch of a merged pull request of the same repository, the server SHALL give the branch as a parked run with the reason `Merged` and the number of the newest such pull request.

#### Scenario: Branch with a new pull request
- **WHEN** the branch `feat/again` is the head of the merged pull request #90 and of the open pull request #130
- **THEN** the runs have a run for `feat/again`, and the parked runs do not have it

#### Scenario: Merge from a fork
- **WHEN** the merged pull request #88 from a fork has the head branch name `fix/typo`, the repository has a branch `fix/typo` with no open pull request, and its last commit is 1 day old
- **THEN** the runs have a run for `fix/typo`, and the parked runs do not have it

#### Scenario: Merged before idle
- **WHEN** the branch `feat/old` is the head of the merged pull request #96 and its last commit is 10 days old
- **THEN** the parked run of `feat/old` has the reason `Merged` and #96

### Requirement: Parked by idle time
WHEN a branch is not parked by a merge and its last commit is older than 3 days, the server SHALL give it as a parked run with the reason `Idle`. WHEN a run with no branch has the health `Idle`, the server SHALL give it as a parked run with the reason `Idle`.

#### Scenario: Old branch
- **WHEN** a branch is the head of no merged pull request, and its last commit is 5 days old
- **THEN** the parked runs have the branch with the reason `Idle`, also when its commits after its last delivery commit are above the budget of `Off plan`

#### Scenario: Unknown pull requests and a new branch
- **WHEN** the pull request state is `Unknown` and the last commit of a branch is 1 day old
- **THEN** the runs have a run for the branch, and the parked runs do not have it

#### Scenario: Idle change on the base
- **WHEN** a change on the base with no branch has 0 of 15 tasks ticked and no other health applies
- **THEN** the parked runs have the change with the reason `Idle`, and the runs do not have it

### Requirement: No reads of a parked branch
WHEN the server derives the runs of a project, the server SHALL decide whether a branch is parked from the merged pull requests and the committer time of the tip that `git for-each-ref` gives, before it reads the commits of the branch. WHEN a branch is parked, the server SHALL NOT run `git log`, `git ls-tree` or `git show` for that branch.

#### Scenario: Count of the reads
- **WHEN** a project has one branch with a commit of today and one branch that is the head of a merged pull request, and neither names a change
- **THEN** the server runs `git merge-base` for both branches, and runs `git log` only for the branch with the commit of today

### Requirement: Health of a run
The server SHALL give each run exactly one health, the first that applies in this order: `Off plan`, `Stuck`, `Drifting`, `Idle`, `On plan`.

#### Scenario: Off plan before Drifting
- **WHEN** a run has no open pull request and 7 commits after its last delivery commit
- **THEN** the run has the health `Off plan` and not `Drifting`

### Requirement: Off plan health
WHEN a run has more than 5 commits, or more than 2,000 requirement lines, after its last delivery commit, the server SHALL give it the health `Off plan`.

#### Scenario: Over the line budget
- **WHEN** a run has 2,400 requirement lines after its last delivery commit
- **THEN** the run has the health `Off plan`

### Requirement: Stuck health
WHEN the changes of a run have at least one task, each task is ticked, and a folder of those changes is still in `openspec/changes/` of the base, the server SHALL give the run the health `Stuck`.

#### Scenario: No tasks is not stuck
- **WHEN** a run with no branch has 0 of 0 tasks
- **THEN** the run does not have the health `Stuck`

#### Scenario: Done and not archived
- **WHEN** a run with no branch has 13 of 13 tasks ticked and its folder is in `openspec/changes/` of the base
- **THEN** the run has the health `Stuck`

### Requirement: Drifting health
WHEN the pull request state is `Known`, a run has no open pull request, and it has 3 or more commits, or 1,000 or more requirement lines, after its last delivery commit, the server SHALL give it the health `Drifting`.

#### Scenario: Requirements grow with no pull request
- **WHEN** a run has no open pull request and 4 commits after its last delivery commit, with 500 requirement lines
- **THEN** the run has the health `Drifting`

#### Scenario: Unknown pull requests
- **WHEN** the pull request state is `Unknown` and a run has 4 commits after its last delivery commit
- **THEN** the run does not have the health `Drifting`

### Requirement: Idle health
WHEN a run has no commit after the base and no ticked task, or its last commit is older than 3 days, the server SHALL give it the health `Idle`.

#### Scenario: Not started
- **WHEN** a run with no branch has 0 of 15 tasks ticked
- **THEN** the run has the health `Idle`

#### Scenario: Old change on the base
- **WHEN** the last commit of the base that changed the folder of a run with no branch is 5 days old, and no other health applies
- **THEN** the run has the health `Idle`

### Requirement: Order of the runs
The server SHALL give the runs in the order of runs of the contracts, and the parked runs in the order of parked runs of the contracts.

#### Scenario: Off plan first
- **WHEN** a project has one `On plan` run and one `Off plan` run
- **THEN** the reply gives the `Off plan` run first

### Requirement: Unavailable repository
IF the project folder is not a Git repository, or `git` fails, THEN the server SHALL give an unavailable reply with the reason, and SHALL NOT give a partial list of runs.

#### Scenario: Folder is not a repository
- **WHEN** a client asks for the runs of a project whose folder has no Git repository
- **THEN** the reply is unavailable with the reason that the folder is not a Git repository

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
WHERE the client requests repository-wide runs and the live run store is readable, the server SHALL include every live run summary of the project in the runs reply, including container runs with no Git branch. IF the live run store cannot be read or contains an unsupported schema version, THEN the server SHALL still return the derived Git runs and SHALL report that live run state is unavailable with the reason.

#### Scenario: Container campaign run without a Git branch
- **WHEN** a project has an active `Campaign` live run bound to a work item with no Git branch
- **THEN** the runs reply lists that campaign run in the project live runs alongside the derived Git runs

#### Scenario: Unreadable live run store degrades gracefully
- **WHEN** the live run store fails real-path containment or encounters an unsupported future schema version during a runs request for a valid Git project
- **THEN** the runs reply still returns the derived Git runs and reports the live-run store failure reason

### Requirement: Tracked branch activity
WHEN a client requests tracked activity, the server SHALL consider only distinct local branch names and tips checked out in present registered workspaces of the project, apply the usual merge-base, commit, parking, health and ordering rules to those tips, and avoid enumerating worktrees, unrelated branch refs or changes on the base.

#### Scenario: A remote tip has moved ahead
- **WHEN** the registered checkout has two commits after the base and the same branch on origin has three
- **THEN** tracked activity measures the two local commits and discovery retains the repository-wide rule

#### Scenario: Detached and unborn checkouts
- **WHEN** registered checkouts are detached, missing or unborn and the store is available
- **THEN** the tracked result is empty without history or pull request reads

### Requirement: Tracked supplemental data
WHEN the server returns tracked activity, the server SHALL include only open pull requests and recent merges with a same-repository head on an eligible branch and only live summaries explicitly bound to an eligible branch. IF the live store is unreadable, THEN the server SHALL return derived activity with the live failure reason.

#### Scenario: Same name on a fork
- **WHEN** a fork has a pull request named like a registered branch and an unrelated project campaign has no branch
- **THEN** neither appears in tracked activity and both remain available in the repository-wide response

#### Scenario: Switch branches externally
- **WHEN** a registered checkout switches from billing to invoices and the next tracked refresh succeeds
- **THEN** only invoices contributes activity from that checkout and the workspace identifier stays the same

### Requirement: Retain the verified workflow for a live run

WHEN a run starts or adopts a workflow revision, the server SHALL retain the verified resolved definition for its pin so later source changes and restarts preserve its ability to advance under current permissions.

#### Scenario: Existing parent across an upgrade

- **WHEN** a parent started before Improve declared a child and the server restarts with the new pack
- **THEN** the parent can advance under its original verified definition and cannot implicitly start the new child

#### Scenario: Missing legacy definition

- **WHEN** a legacy run has no saved definition and no available definition matches its digest
- **THEN** the server refuses advancement with a reason and recovery guidance and preserves the original pin
