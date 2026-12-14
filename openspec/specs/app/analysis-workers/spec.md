# app/analysis-workers Specification

## Purpose

The analysis workers capability isolates CPU-bound workspace analysis from the single-threaded HTTP and SignalR hub of the Mission Control server. A supervised pool of child OS worker processes executes the seven workspace-scaling analysis RPCs over parent-child standard input and standard output pipes, keeping warm in-workspace state in memory while preserving exact content-fingerprint freshness and zero orphan processes on shutdown.

## Requirements

### Requirement: Supervised child worker lifecycle
The server SHALL supervise analysis child processes with an OTP-style restart policy, a bounded sliding-window restart budget, per-call timeouts, and a graceful shutdown sequence. IF a worker crashes within its restart budget, THEN the supervisor SHALL fail only the interrupted call and start a replacement worker. WHEN the sliding restart window expires after an `Escalated` state, the supervisor SHALL permit recovery on the next call.

#### Scenario: Crash recovery within restart budget
- **WHEN** a supervised analysis worker exits unexpectedly during a call and the restart count in the current window is below the budget limit
- **THEN** the supervisor reports a failure for the interrupted call, starts a replacement worker on the next request, and answers the next request normally

#### Scenario: Restart budget exhausted and recovered after window
- **WHEN** a worker crashes repeatedly and exceeds its restart budget within the window, and then calls wait until the sliding window elapses
- **THEN** the supervisor refuses calls during the exhausted window with a restart-budget error, and accepts and runs a new worker call after the window elapses

### Requirement: Lazy start and idle retirement
WHEN no analysis request has arrived for a workspace, the pool SHALL start no worker process. WHILE a worker process stays idle past its configured idle timeout with no active call, the supervisor SHALL close its input pipe and retire the worker process cleanly.

#### Scenario: No worker before first analysis call
- **WHEN** the server starts and a client invokes only `app_info` and `list_projects`
- **THEN** the server spawns zero analysis worker processes

#### Scenario: Idle worker retirement
- **WHEN** an analysis worker finishes its last call and receives no new call for longer than its idle timeout
- **THEN** the supervisor closes the worker input pipe, waits for the worker to exit, and starts a fresh worker on the next analysis request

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

### Requirement: Pipe transport, versioned handshake, and bounded JSON framing
The hub and each worker SHALL communicate over parent-child stdin/stdout pipes (anonymous pipes on Linux and macOS; `moonbitlang/async` per-process named pipes on Windows) using 4-byte length-prefixed UTF-8 JSON with single-key constructor unions, behind open transport and codec traits. Each worker SHALL complete a versioned `Hello` handshake before calls, SHALL return an error envelope without recycling when a reply exceeds the frame limit, and SHALL exit on stdin end-of-file.

#### Scenario: Parent crash stops worker via stdin EOF
- **WHEN** the hub process terminates unexpectedly and the operating system closes the child worker's standard input pipe
- **THEN** the child worker detects end-of-file and exits cleanly without remaining as an orphan process

#### Scenario: Version mismatch fails handshake
- **WHEN** a worker replies to `Hello` with a different protocol version or application version than the hub
- **THEN** the supervisor closes the worker and reports a clear version-mismatch error

#### Scenario: Oversized reply returns an error without recycling the worker
- **WHEN** a workspace analysis reply exceeds the configured maximum frame byte limit
- **THEN** the worker sends an error envelope naming the frame limit and remains ready for subsequent calls without triggering a worker restart

### Requirement: Explicit hub-resolved inputs in worker envelopes
WHEN the hub dispatches an analysis call to a worker, the hub SHALL resolve and include the workspace identifier, canonical real root, startup `HostEnv` snapshot, `project_extensions` permit, classifier and rule-plan limits, search limits, mutation generation, and `force_rehash` flag in the request envelope. The worker SHALL NOT read `projects.toml` or user config for workspace mounts or extension permits.

#### Scenario: Worker and in-process executor agree on mounted workspace
- **WHEN** a workspace has a mount configured in the hub's user configuration and a client invokes `list_workspace_dictionary` and `list_workspace_knowledge`
- **THEN** the pooled worker executor and the in-process executor return identical wire replies

### Requirement: In-process fallback with cooperative yielding
WHERE the server starts without a spawnable worker starter, the server SHALL run the same analysis operations through an in-process executor behind the same boundary trait, and SHALL keep cooperative per-document yielding and build serialization enabled so the hub event loop stays responsive.

#### Scenario: In-process executor yields during view builds
- **WHEN** a server test constructs `App` with no worker starter and builds views for a workspace while another task pings `app_info`
- **THEN** all analysis commands return the same wire replies and `app_info` answers between document view builds

### Requirement: Hub and worker analysis boundary
The server SHALL dispatch all ten workspace-scaling analysis RPCs (`list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`, `read_scorecard`, `read_resource_view`, `read_rule_plan`, `list_workspace_knowledge`, `list_products`, `preview_product_draft`, and `list_workspace_problems`) through `AnalysisExecutor` instead of hub handlers. An executable check under `checks/` SHALL fail if a hub handler calls analysis helpers directly.

#### Scenario: Heavy board load does not stall light hub commands
- **WHEN** a client sends concurrent `list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`, `list_workspace_knowledge`, and `list_products` calls for a large workspace while another task sends `app_info` and `list_workspace_sources` every 100 milliseconds
- **THEN** the SignalR connection stays open with zero disconnects and every `app_info` and `list_workspace_sources` call completes within the hub responsiveness bound

#### Scenario: Worker and in-process executor agree on list_products
- **WHEN** a workspace has local and mounted product bundles and a client invokes `list_products`
- **THEN** the pooled worker executor (at `Interactive` priority) and the in-process executor return identical `WorkspaceProducts` replies

#### Scenario: Worker and in-process executor agree on list_workspace_problems
- **WHEN** a workspace has a rule finding, a rule plan problem and a Prose Term Audit finding, and a client invokes `list_workspace_problems`
- **THEN** the pooled worker executor and the in-process executor return identical replies

#### Scenario: Worker and in-process executor agree on preview_product_draft
- **WHEN** a workspace has local product bundles and a client invokes `preview_product_draft` for an edit draft
- **THEN** the pooled worker executor (at `Interactive` priority) and the in-process executor return identical `ProductDraftPreview` replies without modifying disk

### Requirement: Hub write then worker refresh
WHEN a hub mutation modifies workspace files (`add_dictionary_concept`, `save_workspace_workflow`, `apply_agent_proposal`, `reset_workspace`, `save_product_resource`, `archive_product_resource`, `restore_product_resource`, `bin_product_resource`, or `purge_product_trash`), the hub SHALL write or mutate under its lock, SHALL increment the workspace mutation generation, and SHALL pass the updated generation and `force_rehash` flag to the worker on follow-up analysis calls.

#### Scenario: Workflow save refreshes through the worker
- **WHEN** a client invokes `save_workspace_workflow` with updated gate settings
- **THEN** the hub writes `.mission-control/workflow.toml` under its lock, bumps the workspace generation, and returns the refreshed `WorkspaceSdlc` evaluated by the worker with the new settings

#### Scenario: Product save refreshes through the worker
- **WHEN** a client invokes `save_product_resource` to update a product version
- **THEN** the hub writes the file under its lock, bumps the workspace generation, and returns the refreshed `ProductsReport` evaluated by the worker with the new version and fingerprint

### Requirement: Two-layer in-memory worker cache
Each worker SHALL keep a bounded in-memory cache without writing files to disk: Layer 1 SHALL hold compiled rule plans and bundles, and Layer 2 SHALL hold per-document views and in-workspace outputs (`loaded_base`, views, `intent`, `scorecards`). WHEN `list_workspace_dictionary` runs, the worker SHALL reuse cached `loaded_base` and `intent`, and SHALL NOT cache full `dict` or `knowledge` replies in v1.

#### Scenario: Board RPCs share one rule-plan load and cached views
- **WHEN** a client invokes `list_workspace_intent`, `list_workspace_dictionary`, and `evaluate_workspace_sdlc` for an unchanged workspace
- **THEN** the worker compiles rule plans one time, builds each document view at most one time, and reuses cached `loaded_base` and `intent` across the three replies

#### Scenario: Warm repeat board load reuses cached artifacts
- **WHEN** a client repeats `list_workspace_intent` and `evaluate_workspace_sdlc` for an unchanged workspace after the first load completes
- **THEN** the worker performs zero rule-plan recompilations and zero resource-view rebuilds

### Requirement: Content-exact policy invalidation
WHEN a request arrives, the worker SHALL revalidate policy inputs without a time-to-live delay by reading and computing `fnv1a64` hashes of committed project configuration files, `openspec/ears.yaml`, bundle `index.md` files, and referenced rule packs and Rego policies.

#### Scenario: Policy pack change invalidates rule plans and views
- **WHEN** a user modifies a workspace YAML rule pack or `openspec/ears.yaml` and reloads a scorecard or resource view
- **THEN** the worker detects the changed policy content hash, recompiles the affected rule plan, and rebuilds affected views

### Requirement: Racy-clean document stamp validation
WHEN a request arrives, the worker SHALL open each bundle Markdown file once to read its `FileStamp` (`size`, `mtime`, `ctime`) and SHALL store the `hashed_at` timestamp when a file hash is recorded. IF the stamp differs, `force_rehash` is set, or `hashed_at - mtime < 2 s`, THEN the worker SHALL re-read and compare the file's `fnv1a64` hash until a hash is recorded with `hashed_at - mtime >= 2 s`.

#### Scenario: Rapid edit within one clock tick with a later read invalidates the cache
- **WHEN** a file system has 1-second timestamp granularity, a file is written and hashed at `t = 0.06 s`, overwritten with same-length content at `t = 0.37 s`, and next read at `t = 2.60 s`
- **THEN** because the cached entry has `hashed_at - mtime < 2 s`, the worker rehashes the file and returns the updated content and new `fnv1a64:` fingerprint

### Requirement: Exact single-document freshness
WHEN a client invokes `read_resource_view` or `read_scorecard` for a single document, the worker SHALL read that target document directly so its returned `fnv1a64:` fingerprint always matches `read_document_text` for the same disk state.

#### Scenario: Single-document resource view matches document text fingerprint
- **WHEN** a client edits a workspace document and invokes `read_document_text` and `read_resource_view`
- **THEN** both replies return the same `fnv1a64:` fingerprint for that file content

### Requirement: WebAssembly extension cache bypass
WHEN a bundle rule plan uses any WebAssembly extension, the worker SHALL bypass Layer 2 view and derived-output caching for that bundle and SHALL reload extension module bytes per request with fresh call ports.

#### Scenario: Bundle with Wasm extension bypasses Layer 2 view cache
- **WHEN** a workspace enables a WebAssembly extension and a client repeats `read_resource_view` or `evaluate_workspace_sdlc`
- **THEN** the worker does not serve cached Layer 2 views for that bundle and invokes the extension with fresh call ports on each request

### Requirement: Single-document incremental rebuild
WHEN one Markdown document in a cached workspace changes and no policy file changed, the worker SHALL reparse only the changed document into the bundle and SHALL rebuild only the `ResourceView` of that document while reusing unchanged documents and views. The worker SHALL re-run bundle validation and scoring against the updated bundle.

#### Scenario: Editing one document in a large workspace
- **WHEN** a workspace has 100 cached Markdown documents and a user edits one document
- **THEN** the next analysis call reparses 1 document, rebuilds 1 resource view, and returns updated validation findings and scorecards

### Requirement: Continuous regression verification
The repository SHALL verify worker caching and scaling deterministically in `mise run test` (exact work counts for cold, warm, and single-file-edit runs, plus a 1x-vs-4x size scaling ratio guard), SHALL verify live hub responsiveness, single-worker reuse (via server log lines), and zero orphan worker PIDs in `mise run test:launch` across native and wasm, and SHALL expose structured phase timings via `mise run bench:server`.

#### Scenario: Deterministic work-count check catches duplicate loads
- **WHEN** `mise run test` runs the worker cache verification suite on a synthetic 100-document workspace
- **THEN** it asserts 1 rule-plan load and N view builds on cold load, 0 loads and 0 view builds on warm repeat, and 1 reparse and 1 view build after a single-file edit

#### Scenario: Live launch check verifies hub responsiveness and clean teardown
- **WHEN** `mise run test:launch` runs the large-workspace responsiveness scenario against a real server on native and wasm
- **THEN** SignalR stays connected with zero disconnects, `app_info` and `list_workspace_sources` stay within the hub latency bound during concurrent heavy analysis, the server log records one worker spawn, and `mission-control stop` leaves zero surviving worker PIDs

### Requirement: Share equivalent pending reads
WHEN concurrent callers request the same read of the same verified workspace snapshot, arguments and permissions, the server SHALL share one analysis and deliver the appropriate reply to each caller. IF an input changes, THEN a later caller SHALL NOT receive an earlier result. WHEN a read fails or all callers leave, the server SHALL permit a fresh retry.

#### Scenario: Two views of one workspace
- **WHEN** two views request the same intent during one pending analysis and one disconnects
- **THEN** one computation serves the remaining view and the disconnected view cannot block completion

#### Scenario: A write during a read
- **WHEN** an analysis is pending and a file changes before the next request
- **THEN** the next caller gets the updated content after validation even if the old analysis finishes last

### Requirement: Workspace journey performance evidence
WHEN maintainers measure launch, Home refresh, switching, document open and return, the benchmark SHALL report cold and warm time to usable content, request counts, Git calls, checkout probes, queue wait, analysis work, cache reuse and rendering time on repeatable fixtures without capturing file content or credentials.

#### Scenario: Unrelated worktrees
- **WHEN** maintainers repeat a switch with the same two registrations and increase unrelated worktrees from zero to 22
- **THEN** each run has zero worktree listings, zero unrelated checkout probes and no increase in workspace requests

#### Scenario: Edited input
- **WHEN** the benchmark changes one document after a warm run
- **THEN** the next read shows the edit and reports its rebuild cost separately from the unchanged journey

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
