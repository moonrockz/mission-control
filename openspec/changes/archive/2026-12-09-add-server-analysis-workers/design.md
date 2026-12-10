# Design

## Context

See [proposal.md](proposal.md) for the motivation and scope. This change builds on pull request #112 (merged as `82f8402d`) and pull request #123 (`add-extension-host`, merged as `61f7610d`). It covers how the server offloads workspace analysis to supervised child OS worker processes, enforces the hub/worker boundary, caches in-workspace rule plans and views in memory (with Wasm extension bypass), updates OKF bundles incrementally, and guards against regressions in CI and Release.

Observed facts from the pinned toolchain (`moonc v1.0.0-rc1+3c0520448`, resolved `moonbitlang/async@0.22.11`) and this repository:

- **No in-process MoonBit threads:** On `native`, reference counting uses non-atomic arithmetic (`header->rc += ...` in `moonbit_runtime.h`, `header->rc = rc - ...` in `runtime.c`) and cycle collection uses unsynchronized global root lists (`moonbit_cycle`, `moonbit_deferred`). On both `native` and `wasm`, `moonbitlang/async` is a single-threaded cooperative event loop whose internal thread pool is private and executes only fixed C I/O syscalls.
- **Child processes work on both targets:** `moonbitlang/async/process` exposes `@process.spawn`, `write_to_process`, `read_from_process`, `Process::wait`, and `Process::try_wait` on `native` and `wasm` across Linux, macOS, and Windows. `apps/cli/shell/starter.mbt` already constructs a self-spawning `@server.Starter` for `Native(program)`, `Wasm(Some(file))` via `moonrun`, and `Wasm(_)` via `moonx`. `apps/desktop-host/window.mbt` uses `@server.Starter` for self-spawning too.
- **Windows platform specifics:**
  - `@process.wait_pid` crashes on Windows wasm if the process already exited (`pkgs/server/start.mbt:254-257`); the driver must use owned `Process::wait` / `Process::try_wait`.
  - `moonbitlang/async` pipes are anonymous close-on-exec pipes on Linux/macOS (`fd_util/stub.c:135-144`) and per-process named pipes `\\.\pipe\moonbitlang_async.<pid>.<n>` on Windows (`fd_util/pipe.mbt:84-98`, `stub.c:93-121`).
  - On Windows, `kill_process` terminates one PID (`process/windows.c:150-157`) without a Job Object; task 1.2 verifies whether killing a `moonx`/mise shim PID also terminates a busy child wasm worker or whether Job Object assignment is needed.
- **Hub JSON pass-through cost:** `HubService` takes `Json` (`pkgs/server/hub.mbt:32`, `:389-396`), converts it to `HubValue`, and stringifies it to SignalR. Measured on `moonrun`, 9.36 MB of JSON takes ~33 ms to parse and ~42 ms to stringify (~75 ms total). Keeping the default max frame size at 16 MiB keeps worst-case hub frame handling (~130 ms) well below the 500 ms latency bound.
- **Seven workspace-scaling RPC entrypoints:** `list_workspace_intent` (`operations.mbt:799`), `list_workspace_dictionary` (`operations.mbt:900`), `evaluate_workspace_sdlc` / `save_workspace_workflow` (`operations.mbt:1113`), `read_scorecard` (`scorecards.mbt:1473`), `read_resource_view` (`resource_views.mbt:128`), `read_rule_plan` (`rule_plan.mbt:413`), and `list_workspace_knowledge` (`operations.mbt:911`, `core/knowledge.mbt:699`). `freeze_workspace_eval_snapshot` (`agents_authoring.mbt:562-570`) is not an RPC—it returns an in-memory `FrozenWorkspaceEvalSnapshot` containing `LoadedWorkspaceRulePlans` read by the hub after an agent turn—so it remains in-process in this change.
- **Hub-owned state required by analysis:** `resolve_workspace_root` reads hub-only `self.projects`, `self.backends`, and `self.machine` (`operations.mbt:730-762`); dictionary and knowledge read startup `self.host_env`, `source_adapters`, and `mount_providers` (`operations.mbt:774-793`, `:918-938`); extensions read startup `self.extensions.permit` (`ProjectExtensions`) from `pkgs/server/extensions.mbt`.
- **Per-document view purity:** `RulePlan::classifiers_for` (`pkgs/okf/packs/layers.mbt:2048`), `ClassifierRule::to_classifier` (`pkgs/okf/packs/classify.mbt:915`), and `derive_metadata` (`pkgs/okf/profile.mbt:135`) read only the target document and its enclosing bundle metadata. Neither `@view.ResourceView` nor `@packs.RulePlan` has disk codecs.
- **Filesystem metadata:** `moonbitlang/async/fs` exposes path calls (`kind`, `file_size`, `mtime`, `ctime`) and handle methods (`File::size`, `File::mtime`, `File::ctime`). Opening a file once and reading handle metadata avoids four path lookups and cross-path tearing.
- **`ServeOptions` is `pub(all)`:** `serve.mbt:18-22` is constructed by struct literals across `tests/launch-acceptance` and white-box tests; adding a field breaks existing callers.
- **`moon-lander-actors@0.20.0` idioms:** Plain OTP/engineering names (`Actor`, `Scope`, `RequestActor`, `Schedule`, `WaitPolicy`, `@moon-lander-core.TimeLimit`) with pure policy cores and async runtime shells.

## Goals / Non-Goals

**Goals:**

- Keep the server hub strictly I/O-bound where a worker starter is available so SignalR keep-alive frames and light RPCs (`app_info`, `list_workspace_sources`) never stall behind workspace analysis.
- Keep PR #112's cooperative per-document yielding intact for the in-process fallback and rollback path.
- Deduplicate rule-plan loading, bundle parsing, view building, and intent projection across the three concurrent Plan board RPCs without changing the wire contract or delaying progressive UI rendering.
- Preserve exact read-only freshness and `fnv1a64:` fingerprint guarantees on every read, including rapid edits within one coarse filesystem timestamp tick followed by an arbitrarily later read.
- Structure `WorkerSupervisor`, `WorkerSpec`, and `WorkerPool` with a pure four-target core in `pkgs/server/core` using domain types (no primitive obsession) so they can later be promoted to `moon-lander`.
- Gate both deterministic work-count/complexity invariants and real-OS hub responsiveness (including zero orphan workers) in CI and Release.

**Non-Goals:**

- In-process shared-memory threading inside MoonBit.
- Moving `freeze_workspace_eval_snapshot` across the worker pipe.
- Caching full `dict` or `knowledge` replies across requests (external mounts and user/system mount config are re-read per call in v1).
- Disk-backed or SQLite caching, OS file watchers, or combined board RPCs.

## Decisions

The worked example is a 573-document workspace `notes-large` with `mission-control.toml`, `openspec/ears.yaml`, one workspace rule pack `rules/team.yaml`, an `openspec/` tree, and two OKF bundles. A user opens the Plan board (`list_workspace_sources`, `list_workspace_intent`, `list_workspace_dictionary`, and `evaluate_workspace_sdlc` concurrently), pings `app_info` and opens a document (`read_resource_view`) during the load, and later edits one Markdown file `openspec/changes/fix-auth/proposal.md`.

### SUP-1. OTP-inspired `WorkerSupervisor`, `WorkerSpec`, and `WorkerPool`

The server manages child analysis processes through three abstractions aligned with `moon-lander-actors@0.20.0`:

- **`WorkerSpec`** (pure four-target value in `pkgs/server/core`): launch starter, environment allowlist, `RestartPolicy` (`Permanent`, `Transient`, `Temporary`), `RestartBudget` (typed `RestartCount`, sliding window `@moon-lander-core.TimeLimit`, immutable backoff `ReadOnlyArray[@moon-lander-core.TimeLimit]`), per-call timeout (default `60_000 ms`), idle timeout (default `300_000 ms`), stop grace limit (default `2_000 ms`), and `FrameByteLimit` (default 16 MiB).
- **`WorkerSupervisor`** (pure four-target state machine in `pkgs/server/core` + async `native+wasm` driver in `pkgs/server`): owns one child process slot with a total transition function over every `(SupervisorState, SupervisorEvent)` pair and deterministic timestamps.
- **`WorkerPool`** (async facade in `pkgs/server` over `1..N` supervised slots): exposes `call(routing_key, priority, request)` with an open `WorkerDriver` trait so unit and law tests run with deterministic fake workers (simulating crashes, hangs, malformed frames, and restart storms).

#### Worker supervision lifecycle

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Starting: CallArrived
    Idle --> Stopped: StopRequested
    Starting --> Ready: HandshakeOk
    Starting --> Backoff: SpawnOrHandshakeFailed (budget ok)
    Starting --> Escalated: SpawnOrHandshakeFailed (budget exhausted)
    Starting --> Stopping: StopRequested
    Ready --> Busy: DispatchNext
    Ready --> Idle: WorkerExitedUnexpectedly
    Ready --> Stopping: IdleExpired / StopRequested
    Busy --> Ready: CallFinished
    Busy --> Backoff: WorkerCrashedOrTimedOut (budget ok)
    Busy --> Escalated: WorkerCrashedOrTimedOut (budget exhausted)
    Busy --> Stopping: StopRequested
    Backoff --> Starting: CallArrived (backoff elapsed)
    Backoff --> Stopping: StopRequested
    Escalated --> Starting: CallArrived (sliding window elapsed)
    Escalated --> Stopped: StopRequested
    Stopping --> Idle: ChildExitedOrKilled (not server stop)
    Stopping --> Stopped: ChildExitedOrKilled (server stop)
```

[Worker supervision lifecycle](#worker-supervision-lifecycle) defines every valid state transition. Full transition rules for all remaining `(state, event)` pairs:

| State | Event | Next State | Action |
| --- | --- | --- | --- |
| `Idle` | `CallArrived` | `Starting` | Enqueue call, spawn child, run `Hello` handshake |
| `Idle` | `StopRequested` | `Stopped` | No child to kill |
| `Starting` | `CallArrived` | `Starting` | Enqueue call (priority-ordered) |
| `Starting` | `StopRequested` | `Stopping` | Close stdin / kill spawning child, fail queued calls |
| `Ready` | `WorkerExitedUnexpectedly` | `Idle` | Record exit in log; next `CallArrived` spawns fresh worker |
| `Ready` | `IdleExpired` | `Stopping` | Close stdin, wait grace, retire to `Idle` |
| `Ready` | `StopRequested` | `Stopping` | Close stdin, wait 2 s grace, kill if needed, then `Stopped` |
| `Busy` | `CallArrived` | `Busy` | Enqueue call (priority-ordered) |
| `Busy` | `StopRequested` | `Stopping` | Fail queued calls, close stdin, wait up to 2 s grace, kill if still busy, fail active call, then `Stopped` |
| `Busy` | `WorkerCrashedOrTimedOut` | `Backoff` or `Escalated` | Kill if timed out, fail active call, prune restart timestamps older than `window`, record failure; if count >= `max_restarts` → `Escalated`, else `Backoff` |
| `Backoff` | `CallArrived` | `Starting` or `Backoff` | If `now >= backoff_until` → `Starting`; else wait remaining backoff before spawning |
| `Backoff` | `StopRequested` | `Stopped` | Fail queued calls |
| `Escalated` | `CallArrived` | `Starting` or `Escalated` | Prune restart timestamps older than `window`; if count < `max_restarts` → `Starting` (automatic recovery so one poison workspace never permanently blocks other workspaces); else fail call with `RestartBudgetExhausted` |
| `Escalated` | `StopRequested` | `Stopped` | Fail any pending calls |
| `Stopping` | `CallArrived` | `Stopping` | If retiring on idle, queue for next `Starting` once `Idle`; if server stop, reject immediately |

**Stop ordering with `serve.mbt`:** `serve` stops accepting new RPCs, drains open hub calls within its 5-second drain limit (`serve.mbt:102`), and gives `WorkerPool::shutdown` a 2-second grace window (closing stdin, waiting on `Process::wait`, then killing if busy), staying comfortably within the 10-second client stop timeout (`running.mbt:62`).

**Proposed core interfaces (pure four-target in `pkgs/server/core`, domain types only):**

```mbt nocheck
pub(all) enum RestartPolicy {
  Permanent
  Transient
  Temporary
}

pub struct RestartBudget {
  max_restarts : RestartCount
  window : @lander_core.TimeLimit
  backoff : ReadOnlyArray[@lander_core.TimeLimit]
}

pub(all) enum CallPriority {
  Interactive
  Batch
}
```

Alternative: an ad-hoc `Ref[Process?]` helper inside `pkgs/server/scorecards.mbt`. That cannot be law-tested without real processes, mixes lifecycle with analysis, and cannot be promoted to `moon-lander`.

### SUP-2. Workspace-affinity routing, default pool size `1`, and interactive read priority

`WorkerPool` defaults to `PoolSize(1)` (configurable `1..N`) and routes requests by deterministic slot mapping from `WorkspaceId` (`slot = fnv1a(workspace_id) % pool_size`). Workers start lazily on the first analysis call and retire cleanly after the idle timeout (default 5 minutes).

To prevent single-document interactive reads from waiting behind a full cold board load (which took ~10 s on 573 docs in #112), each slot maintains a **two-tier priority queue**:

- `Interactive`: `read_resource_view` and `read_scorecard(Document)` dequeue ahead of queued `Batch` calls (FIFO within each tier).
- `Batch`: `list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`, `read_scorecard(Item | Workspace)`, `read_rule_plan`, and `list_workspace_knowledge`.

When a user opens a document while `dictionary` and `sdlc` are queued behind `intent`, `read_resource_view` runs immediately after `intent` finishes (reusing the just-loaded Layer 1 rule plan) instead of waiting for full validation.

Alternative: stateless round-robin pool of `N` workers. Three concurrent board calls would parse 573 documents 3 times (3x CPU and RAM) and share no cache. Alternative: hub-side `read_resource_view`. That re-introduces rule-plan loading onto the hub thread.

### IPC-1. Versioned length-prefixed UTF-8 JSON over parent-child pipes

The hub and each worker communicate over parent-child `stdin`/`stdout` pipes—anonymous close-on-exec pipes on Linux and macOS, and `moonbitlang/async` per-process named pipes (`\\.\pipe\moonbitlang_async.<pid>.<n>`) on Windows—with `stderr` forwarded to the server log with a `[worker]` prefix.

Each frame is a 4-byte big-endian unsigned byte length followed by a UTF-8 JSON payload, bounded by `FrameByteLimit` (default **16 MiB**, keeping worst-case hub `Json` → `HubValue` → SignalR stringify around ~130 ms, well within the 500 ms native hub latency bound). Every union uses the single-key constructor wrapper form required by `CODING_STANDARDS.md`:

- **Hub → Worker:**
  - `{"id": 0, "message": {"Hello": {"protocol_version": 1, "app_version": "0.12.0"}}}`
  - `{"id": N, "message": {"Call": {"op": "<op_name>", "workspace_id": "...", "real_root": "...", "host_env": {...}, "project_extensions": "Deny", "classifier_limits": {...}, "rule_plan_limits": {...}, "search_limits": {...}, "generation": G, "force_rehash": false, "payload": <Json>}}}`
- **Worker → Hub:**
  - `{"id": 0, "reply": {"HelloAck": {"protocol_version": 1, "app_version": "0.12.0"}}}`
  - `{"id": N, "reply": {"Ok": <raw wire Json>}}`
  - `{"id": N, "reply": {"Refusal": "<message>"}}`
  - `{"id": N, "reply": {"Error": "<message>"}}`

Key protocol rules:

1. **Versioned handshake:** A newly spawned worker must answer `Hello` with matching `protocol_version` and `app_version` before any `Call` is sent; mismatches fail fast (catching `moonx` published-package drift).
2. **Hub-resolved inputs:** The hub resolves `workspace_id`, canonical `real_root`, startup `HostEnv`, `project_extensions` (`Allow` or `Deny`), and limits and sends them in every `Call` envelope. The worker never reads `projects.toml` or user configuration for mounts or extension permits; it receives its `&@extension.ExtensionHost?` from its own entry binary (`apps/cli/native` passes `@extism_host.ExtismHost()`, `apps/cli` wasm passes `None`).
3. **Queue-only cancellation:** Because a worker runs one synchronous analysis call at a time on its own single thread, there is no in-flight `Cancel` pipe message; cancelling a queued call removes it from the slot queue before dispatch, and an active call that exceeds the per-call timeout is terminated by the supervisor.
4. **Oversized reply handling:** Before writing an `Ok` frame, the worker checks its serialized byte length against `FrameByteLimit`. If it exceeds the limit, the worker sends `{"id": N, "reply": {"Error": "Analysis reply exceeded frame limit ..."}}` and stays `Ready` without recycling.
5. **Owned handle teardown:** The driver uses `Process::wait` / `Process::try_wait` on the owned `@process.Process` handle (never `@process.wait_pid`, avoiding the Windows wasm defect in `moonbitlang/async`). Both framing and transport sit behind open `WorkerCodec` and `WorkerTransport` traits.

Alternative: gRPC over loopback TCP (`moonbitstack/moonrpc`) or binary Ion (`moonrockz/ion`). Loopback TCP requires port binding and auth tokens; traits leave binary framing a clean future swap if `bench:server` shows JSON framing matters.

### BND-1. Hub/worker boundary, `checks/` enforcement, and cooperative in-process fallback

Hub handlers in `pkgs/server/operations.mbt` dispatch the **7 workspace-scaling RPCs** (`list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`, `read_scorecard`, `read_resource_view`, `read_rule_plan`, `list_workspace_knowledge`) exclusively through an `AnalysisExecutor` trait, with two implementations:

1. **`PooledWorkerExecutor`** (default when `serve(...)` receives `worker_starter`): dispatches over `WorkerPool` pipes and forwards `Ok` JSON replies to SignalR.
2. **`InProcessAnalysisExecutor`** (unit tests, rollback, and wasm hosts without `moonrun`/`moonx` on `PATH`): executes the same analysis functions in-process with `in_process_yield = true`, **preserving PR #112's per-document `@async.pause()` and `view_build_lock`** (which are no-ops when `in_process_yield = false` inside a dedicated child worker process).

Why we keep analysis helpers in `pkgs/server` and enforce the boundary with an executable check under `checks/` (instead of moving analysis into a separate `pkgs/server/analysis` package): analysis helpers share package-private items (`Listings`, `CommentsPaths`, `read_document`, `Refusal`, `Machine`, `answer`) and 69 white-box tests in 4 files; moving them would either hide a large comments refactor or still require `pkgs/server` to import the analysis package for `InProcessAnalysisExecutor`. An executable check under `checks/` (run in `mise run validate`) fails immediately if any hub handler file calls `load_workspace_rule_plans`, `prebuild_request_views`, `evaluate_all_scorecards`, or `inspect_workspace_knowledge` directly outside the executor.

`freeze_workspace_eval_snapshot` (`agents_authoring.mbt:562-570`) stays in-process in this change because it returns an unserialized `LoadedWorkspaceRulePlans` handle held across an agent turn.

**Source-compatible server startup:** `serve(...)` accepts optional parameters `worker_starter? : Starter` and `worker_pool_size? : PoolSize` rather than adding fields to `pub(all) struct ServeOptions`, keeping all existing `ServeOptions` struct literals compiling with zero changes. `apps/cli/shell` adds the hidden `__analysis-worker` subcommand (passing `extension_host?` into the worker loop) and passes `starter_of(...)` into `serve(...)`; `apps/desktop` and `apps/desktop-host` add the matching hidden worker command variant.

Mutation commands (`add_dictionary_concept`, `save_workspace_workflow`, `apply_agent_proposal`, `reset_workspace`) execute on the hub under their existing locks, increment a per-workspace `WorkerGeneration`, and pass `force_rehash = true` on follow-up worker calls.

#### Board load sequence across hub and worker

```mermaid
sequenceDiagram
    participant UI as Browser (SignalR)
    participant Hub as Hub Process (I/O loop)
    participant Pool as WorkerPool (slot for notes-large)
    participant Worker as Child Worker Process

    UI->>Hub: list_workspace_sources
    UI->>Hub: list_workspace_intent
    UI->>Hub: list_workspace_dictionary
    UI->>Hub: evaluate_workspace_sdlc
    Hub-->>UI: sources reply (hub I/O, fast)
    Hub->>Pool: enqueue Batch(intent, dictionary, sdlc)
    Pool->>Worker: Hello handshake + call #1 intent (lazy spawn)
    UI->>Hub: app_info ping
    Hub-->>UI: app_info reply (immediate, hub unblocked)
    UI->>Hub: read_resource_view (Interactive)
    Hub->>Pool: enqueue Interactive(read_resource_view) ahead of dict/sdlc
    Worker-->>Pool: intent reply (caches loaded_base, OpenSpec views, intent)
    Pool-->>Hub: intent raw JSON
    Hub-->>UI: intent reply (Plan items render)
    Pool->>Worker: call #2 read_resource_view (Interactive priority, hits Layer 1)
    Worker-->>Pool: view reply
    Pool-->>Hub: view raw JSON
    Hub-->>UI: view reply
    Pool->>Worker: call #3 dictionary (reuses cached loaded_base + intent)
    Worker-->>Pool: dictionary reply
    Pool-->>Hub: dictionary raw JSON
    Hub-->>UI: dictionary reply
    Pool->>Worker: call #4 sdlc (reuses loaded_base, OpenSpec views, intent)
    Worker-->>Pool: sdlc reply (builds remaining views, validates, scores, caches)
    Pool-->>Hub: sdlc raw JSON
    Hub-->>UI: sdlc reply (grades and gates render)
```

[Board load sequence across hub and worker](#board-load-sequence-across-hub-and-worker) shows how light hub calls stay unblocked, interactive document reads jump ahead of queued batch calls, and board requests reuse cached intermediates inside the worker.

### CACHE-1. Two-layer in-memory worker cache with `hashed_at` racy-clean validation

Each worker holds a bounded in-memory `AnalysisCache` (default cap: LRU of 4 workspaces and 4,096 cached views; zero files written to disk). Every request revalidates its workspace snapshot with no TTL staleness:

- **Layer 1 (Policy & Bundle Manifest, per workspace):**
  - Keyed by `(workspace_id, real_root, classifier_limits, max_bundle_files)` plus a **policy content signature**.
  - On every request, the worker walks the workspace directories and **always reads and `fnv1a64`-hashes** the small set of policy files: committed project configuration files (`scorecards.mbt:482`), `openspec/ears.yaml`, discovered bundle roots and `index.md` files, and every referenced YAML pack and `.rego` file.
  - When the policy content signature matches, compiled `RulePlan`s and Rego/pack sources are reused with zero recompilation.
- **Layer 2 (Per-Document `ResourceView` and In-Workspace Derived Outputs):**
  - View cache key: `(workspace_id, rel_path, doc_fnv1a64, bundle_classifier_signature, lexicon_hash, classifier_limits, subject, live_intent_container)`.
  - **Open-once `FileStamp` and true Git racy-clean rule:** For each bundle `.md` file, the worker opens the file handle once and reads `FileStamp(size, mtime, ctime)` from the handle (avoiding four path lookups and cross-path tearing). Each cached entry stores `(stamp, fnv1a64, hashed_at)` where `hashed_at` is the clock timestamp when `fnv1a64` was computed:
    - If `stamp` differs **or** `force_rehash` is set **or** `hashed_at - mtime < 2 s` (racy entry—a second write could have landed in the same timestamp tick as the first write before `hashed_at` moved past it), the worker reads the bytes from the already-open handle, computes `fnv1a64`, and updates `hashed_at = now`.
    - Only once an entry was hashed at `hashed_at - mtime >= 2 s` and its current `stamp` matches does the worker skip reading file bytes.
  - **Scope of cached derived outputs:** Layer 2 caches `loaded_base`, per-document `ResourceView`s, `intent`, and `scorecards` (keyed by policy signature + ordered `(rel_path, doc_fnv1a64)` list + `.mission-control/workflow.toml` hash + `.mission-control/dictionary/*.ttl` hashes for committed dictionary profile). Full `list_workspace_dictionary` and `list_workspace_knowledge` replies (which read external mounted folders and user/system mount config) are **not** cached across requests in v1; `list_workspace_dictionary` still reuses cached `loaded_base` and `intent` inside the worker.

#### Two-layer cache invalidation flow

```mermaid
flowchart TD
    R[Incoming worker call] --> P[Read and fnv1a64-hash policy, config, lexicon, index.md, packs]
    P --> PC{Policy signature unchanged?}
    PC -- no --> RP[Recompile RulePlans and clear bundle classifier views]
    PC -- yes --> REUSE_P[Reuse compiled RulePlans]
    RP --> WALK[Walk bundles and open each .md once for handle FileStamp]
    REUSE_P --> WALK
    WALK --> RC{Stamp changed or hashed_at - mtime < 2s or force_rehash?}
    RC -- yes --> HASH[Read bytes from handle, compute fnv1a64, set hashed_at = now]
    RC -- no --> HIT_DOC[Keep cached text and Document]
    HASH --> CHG{Content hash changed?}
    CHG -- yes --> UPD[Parse changed Document and rebuild its ResourceView]
    CHG -- no --> HIT_DOC
    HIT_DOC --> SNAP{In-workspace snapshot digest unchanged?}
    UPD --> SNAP
    SNAP -- yes --> HIT_OUT[Reuse cached intent / scorecards]
    SNAP -- no --> RUN[Recompute changed stage and store in worker cache]
```

[Two-layer cache invalidation flow](#two-layer-cache-invalidation-flow) illustrates why even a rapid same-tick overwrite followed by a read 2.6 seconds later cannot serve stale content (because `hashed_at - mtime < 2 s` stays true until a post-window rehash confirms the bytes).

### CACHE-2. Single-document freshness and mutation hints

1. **Direct read on single-document commands:** `read_resource_view` and `read_scorecard(Document)` always read the target document's bytes directly and compute its `fnv1a64:` fingerprint, guaranteeing agreement with `read_document_text`.
2. **Explicit mutation hints:** All four workspace mutations (`add_dictionary_concept`, `save_workspace_workflow`, `apply_agent_proposal`, `reset_workspace`) increment the workspace's `WorkerGeneration` and pass `force_rehash = true` so immediate follow-up reads re-hash affected inputs.
3. **WebAssembly extension cache bypass:** Whenever a bundle's rule plan declares or uses any WebAssembly extension (added in PR #123, covering structure providers and future classifier extensions), Layer 2 bypasses cached `ResourceView`s and derived outputs for that bundle and re-reads extension bytes per request so each rule plan gets fresh call ports. Layer 1 also includes `project_extensions` (`Allow` or `Deny`) in its cache key.

### INC-1. Incremental `okf.Bundle` update and shared board intermediates

In `pkgs/okf`, add `Eq` and `Debug` implementations on `Bundle` and `Document` (`pkgs/okf/bundle.mbt`, `pkgs/okf/document.mbt`) and add `Bundle::update(self, set, profiles~)`:

- Indexes `self.documents()` by `store_path`.
- For each Markdown entry in `set`, if `self` has a document at the same `store_path` with identical raw text (`doc.text() == entry.content.text()`), reuses that immutable `Document` directly without re-parsing frontmatter or re-running profile derivation.
- Parses only added or modified documents, rebuilds `by_path`, `assets`, and `ignored_logs`, and returns a new immutable `Bundle` equal (`==`) to `load_bundle(set, root=self.root, label=self.label, options=self.options, profiles~)`.

The three board RPCs (`list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`) stay separate so `apps/web` needs zero changes and Plan items render before full validation finishes.

### VER-1. Three-part continuous verification

Verification plugs into existing CI and Release workflows without Docker or `moonrockz/testcontainers`:

1. **Deterministic unit & law checks (`mise run test`):**
   - QuickCheck property laws in `tests/server-laws/`: total `WorkerSupervisor` transition coverage across every `(state, event)` pair, `RestartBudget` sliding-window bounds and `Escalated` recovery, single-key wrapper frame codec round-trip and size-limit enforcement, and `hashed_at` racy-clean invariant proving zero stale trust across any clock granularity up to 2 s (verified to fail against a `now - mtime < 2 s` predicate).
   - QuickCheck property law in `tests/okf-laws/`: `Bundle::update(prior, next, profiles~) == load_bundle(next, ...)`.
   - Executor parity tests comparing `PooledWorkerExecutor` and `InProcessAnalysisExecutor` on a workspace with a user-configured mount, plus a cache-completeness test verifying every file read by a cached output affects its cache key.
   - Work-count tests on a synthetic 100-document workspace asserting: cold board load (`rule_plan_loads == 1`, `views_built == N`), warm repeat (`0` and `0`), single-file edit (`docs_reparsed == 1`, `views_built == 1`), plus a 1x-vs-4x scaling-ratio check (`< 10x`).
2. **Real-server responsiveness & teardown scenario (`mise run test:launch`):**
   - Runs in `.github/workflows/smoke-tests.yml` (gates CI on Linux and Windows; gates Release on macOS and Windows, on native and wasm).
   - Generates a temporary synthetic workspace (~300 docs + two 1 MB docs), launches a real `mission-control serve`, opens a SignalR connection, fires concurrent `intent`, `dictionary`, `sdlc`, and `knowledge` calls while polling `app_info` and `list_workspace_sources` every 100 ms.
   - Observes worker spawns and PIDs via structured server log lines (`worker_started pid=<N> slot=<S>`, `worker_exited pid=<N>`) with zero wire-contract changes; asserts zero SignalR disconnects, worst hub ping latency within bound (`<= 500 ms` native, `<= 1,000 ms` Unix wasm, `<= 2,000 ms` Windows wasm under parallel x64-emulated load), warm repeat reuses one worker (`worker_started` count == 1), and OS process inspection confirms zero surviving worker PIDs after `mission-control stop`.
3. **Phase-timing benchmark (`mise run bench:server`):**
   - Standalone `.mbtx` script (`scripts/bench-server.mbtx`) reporting `stat_walk_ms`, `rule_plan_ms`, `bundle_parse_ms`, `views_ms`, `validate_ms`, `score_ms`, `hub_max_reply_parse_ms`, `warm_board_ms`, `edit_1_doc_ms`, and `max_hub_ping_ms`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| On Windows, killing a `moonx`/mise shim PID does not stop a busy child `moonrun` process (`windows.c:150-157` kills one PID without a Job Object; confirmed in task 1.2 on Windows 11 ARM64 for mise `moonrun`/`moonx` shims and direct `moonx.exe`). | `ProcessWorkerDriver` spawns workers with `@agent_common.tree_cancel_handler(grace_ms=0)` (running `%SystemRoot%\System32\taskkill.exe /PID <pid> /T /F` before `TerminateProcess` on Windows, and killing descendants + `SIGKILL` on POSIX), and `apps/cli/shell/starter.mbt` prefers direct non-shim `moonrun`/`moonx` binaries on `PATH` to avoid extra shim wrapper hops. |
| `@process.wait_pid` crash on Windows wasm (`moonbitlang/async`). | Driver holds the owned `Process` handle from `@process.spawn` and uses `Process::wait` / `Process::try_wait` only. |
| Opening 573+ `.md` files once per warm request on Windows NTFS may add measurable latency. | `bench:server` measures `stat_walk_ms` on Windows before locking defaults; handle open+fstat is already 4x fewer path calls than separate `kind`/`size`/`mtime`/`ctime` lookups and eliminates cross-path tearing. |
| Hub JSON parse + `HubValue` conversion for huge replies still runs on the hub thread (~75 ms per 9.36 MB on `moonrun`). | Default `FrameByteLimit` is capped at 16 MiB (~130 ms worst case, well under the 500 ms native bound), and `bench:server` reports `hub_max_reply_parse_ms`. |
| `freeze_workspace_eval_snapshot` remains in-process on the hub during agent authoring. | Infrequent user-initiated action; keeps PR #112 cooperative yielding active during its view build; can move to the worker once post-turn verification also runs in the worker. |
| Uncached full `dict` and `knowledge` replies re-read external mounted folders on each call. | Still runs in the worker off the hub thread, and `list_workspace_dictionary` reuses cached `loaded_base` and `intent` inside the worker. |
| Memory growth in long-lived worker process across many workspaces. | Bounded LRU (4 workspaces / 4,096 views) plus idle worker retirement after 5 minutes. |

## Migration Plan

1. Prerequisites PR #112 (`82f8402d`) and PR #123 (`61f7610d`) are merged on `main`.
2. No wire-contract, configuration-schema, or on-disk file format changes occur; existing projects and open clients require no migration.
3. `serve(...)` adds optional `worker_starter?` and `worker_pool_size?` parameters (defaulting to `None` / in-process fallback with PR #112 cooperative yielding), keeping all `ServeOptions` struct literals source-compatible.
4. Rollback: omitting `worker_starter` on `serve(...)` reverts cleanly to `InProcessAnalysisExecutor` with PR #112 cooperative yielding, incremental bundle updates, and in-process caching intact.

## Measured Cross-Platform Baselines & Locked Defaults

- **Claim 33 / Task 1.2 (Windows 11 ARM64 `10.0.26300.0`):** Confirmed that raw `@process.Process::cancel()` leaves `mise.exe` and `moonrun.exe` alive when spawned through `mise\shims\moonrun.exe`, `mise\shims\moonx.exe`, or direct `moonx.exe`. Mitigated in `pkgs/server/worker_driver.mbt` via `@agent_common.tree_cancel_handler(grace_ms=0)` (`%SystemRoot%\System32\taskkill.exe /PID <pid> /T /F` before `TerminateProcess`) and direct non-shim `PATH` preference in `apps/cli/shell/starter.mbt`.
- **Locked defaults:**
  - Idle retirement timeout: **5 minutes** (`300 s`).
  - `test:launch` hub ping ceiling: **`<= 500 ms`** native (all OSes), **`<= 1,000 ms`** Unix wasm, **`<= 2,000 ms`** Windows wasm (isolated Windows ARM64 `bench:server -- wasm` measured `max_hub_ping_ms=0 ms`, while 4-way parallel x64-emulated `test:launch` spiked to `1,164 ms` before shim bypass).
- **macOS ARM64 `mise run bench:server` (`--release`, 300 docs + two 1 MB docs, real child worker):**
  - `native`: `stat_walk_ms=28`, `rule_plan_ms=28`, `bundle_parse_ms=10`, `views_ms=41`, `validate_ms=3`, `score_ms=24`, `hub_max_reply_parse_ms=21`, `warm_board_ms=54`, `edit_1_doc_ms=101`, `max_hub_ping_ms=0`.
  - `wasm`: `stat_walk_ms=55`, `rule_plan_ms=112`, `bundle_parse_ms=36`, `views_ms=150`, `validate_ms=10`, `score_ms=94`, `hub_max_reply_parse_ms=75`, `warm_board_ms=125`, `edit_1_doc_ms=223`, `max_hub_ping_ms=0`.
- **Windows 11 ARM64 `mise run bench:server` (`--release`, 300 docs + two 1 MB docs, real child worker):**
  - `native`: `stat_walk_ms=79`, `rule_plan_ms=152`, `bundle_parse_ms=56`, `views_ms=305`, `validate_ms=31`, `score_ms=189`, `hub_max_reply_parse_ms=168`, `warm_board_ms=406`, `edit_1_doc_ms=553`, `max_hub_ping_ms=0`.
  - `wasm` (x64 emulated): `stat_walk_ms=141`, `rule_plan_ms=419`, `bundle_parse_ms=76`, `views_ms=548`, `validate_ms=25`, `score_ms=321`, `hub_max_reply_parse_ms=171`, `warm_board_ms=671`, `edit_1_doc_ms=948`, `max_hub_ping_ms=0`.
