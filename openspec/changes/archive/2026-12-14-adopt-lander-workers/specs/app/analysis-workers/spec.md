## ADDED Requirements

### Requirement: Analysis pool shutdown admission

WHEN the analysis pool starts shutdown, the pool SHALL reject later requests with a stopping result and SHALL release callers still waiting for dispatch.

#### Scenario: Request after shutdown
- **WHEN** a caller keeps an analysis pool and sends a new request after shutdown returns
- **THEN** the caller gets a stopping error and no process starts

### Requirement: Elastic analysis capacity

WHEN process-backed analysis starts without an explicit fixed size, the server SHALL use the Moon-Lander elastic pool supervisor with a minimum of one logical slot and a maximum within the host budget. WHEN no starter is available, the server SHALL preserve the in-process fallback.

#### Scenario: Lazy default
- **WHEN** the server starts with an analysis worker starter and receives only hub information requests
- **THEN** the pool has one logical slot and no analysis child process

#### Scenario: Independent workspaces under pressure
- **WHEN** a build for `luna` holds slot 0, an `atlas` read waits through the threshold and a second slot is permitted
- **THEN** after Hello succeeds on slot 1 the read can finish there while the build continues on slot 0

#### Scenario: A single busy workspace
- **WHEN** only one workspace has outstanding calls beyond the growth threshold
- **THEN** the pool does not add a process for this demand

#### Scenario: Idle contraction
- **WHEN** demand stops and the extra slot remains idle through the cooldown and removal interval
- **THEN** the pool returns to one logical slot and reaps the extra process

#### Scenario: Failed startup during growth
- **WHEN** a new worker fails Hello during growth
- **THEN** the original membership remains available and the failed process is reaped

#### Scenario: Stop during a handoff
- **WHEN** shutdown starts while a workspace moves between slots
- **THEN** callers still waiting get a stopping result and no starting, active or retiring child survives shutdown

### Requirement: Workspace handoff

WHEN a workspace changes owner, the pool SHALL settle active work on the old worker before the new worker dispatches work for that workspace. The pool SHALL preserve cancellation and priority order for waiting calls. The new owner SHALL revalidate cached results.

#### Scenario: Workspace moves after an edit
- **WHEN** an active call settles on the old owner and a pending request moves after a workspace edit
- **THEN** the new owner revalidates the workspace and returns the same fresh result as the in-process executor without replaying the active call

### Requirement: Availability respects workspace ownership

WHEN an analysis session completes Hello successfully, the pool SHALL allow one active call on that session. WHILE an owner is busy, the server SHALL keep its workspace calls on that owner until a supervised handoff completes.

#### Scenario: A different worker is idle
- **WHEN** a build runs on slot 0 for `luna`, another `luna` read arrives and slot 1 is free
- **THEN** the read waits for its owner and slot 1 remains available for `atlas`

#### Scenario: Healthy application refusal
- **WHEN** a worker returns a valid refusal for an analysis request
- **THEN** the same session can handle the next call without another Hello

### Requirement: Bounded analysis admission

WHEN either process pool reaches its pending limit, the server SHALL reject additional batch calls and allow only a bounded number of interactive callers to wait for a bounded time. WHEN admission fails, the server SHALL return a refusal without automatic retry or in-process execution.

#### Scenario: Saturation during a resize
- **WHEN** queued calls and calls in transfer together reach the limit and another batch request arrives
- **THEN** the hub refuses the request and the pending count stays at the limit

#### Scenario: Interactive capacity
- **WHEN** an interactive request waits for admission and a permit opens before its wait limit and request deadline
- **THEN** it joins the interactive tier once with its original deadline

#### Scenario: Too many producers
- **WHEN** the interactive waiter limit is full and another interactive request arrives
- **THEN** the server refuses it immediately and shutdown can still release all blocked producers

### Requirement: Analysis request deadline

WHEN the server starts pooled dispatch, the server SHALL enforce one deadline across preparation, admission, session startup, queueing, handoff and execution. WHEN a call expires, the server SHALL distinguish the phase in its measurements and return a refusal.

#### Scenario: Expiry while waiting
- **WHEN** the deadline expires before the worker receives the call
- **THEN** the request cannot execute later and the healthy session retains its restart budget

#### Scenario: Expiry while executing
- **WHEN** the remaining request budget expires during a worker call
- **THEN** the server reports an execution timeout, stops that session and does not replay the request

### Requirement: Refresh survives overload

WHEN a workspace mutation requires a forced rehash, the server SHALL preserve the refresh until a successful analysis acknowledges that generation. A completion for an older generation SHALL NOT clear a newer refresh.

#### Scenario: Cancelled refresh after a write
- **WHEN** the first analysis after a write is rejected, cancelled or expires before dispatch
- **THEN** the next analysis carries the forced refresh and returns the updated content

#### Scenario: Newer edit during analysis
- **WHEN** generation 8 completes after a write advances the workspace to generation 9
- **THEN** the next analysis still requests a refresh for generation 9

## MODIFIED Requirements

### Requirement: Workspace-affinity routing, default pool size, and interactive priority

WHILE membership is stable, the pool SHALL route each WorkspaceId to one slot using rendezvous hashing for elastic sizing and hash modulo size for explicit fixed sizing. WHEN an interactive read (`read_resource_view`, `list_products`, `preview_product_draft`, or `read_scorecard` for a document) queues behind pending board calls on a slot, the pool SHALL dispatch the read ahead of those calls.

#### Scenario: Same workspace routes to one worker
- **WHEN** a client invokes `list_workspace_intent`, `list_workspace_dictionary`, and `evaluate_workspace_sdlc` for one workspace against a pool of size two
- **THEN** all three calls execute on the same worker process

#### Scenario: Two workspaces use separate workers when pool size exceeds one
- **WHEN** a client invokes analysis for two workspaces whose routing slots differ against a pool of size two
- **THEN** the pool runs the two workspaces in two separate worker processes concurrently

#### Scenario: Single-document read preempts queued board calls
- **WHEN** a slot is busy with one call, two board calls wait in its queue, and a `read_resource_view` call arrives for that slot
- **THEN** the pool dispatches `read_resource_view` before the two queued board calls

#### Scenario: Explicit fixed sizing
- **WHEN** the server starts with a fixed size of one and independent workspaces contend
- **THEN** the pool stays at one slot even after the growth threshold
