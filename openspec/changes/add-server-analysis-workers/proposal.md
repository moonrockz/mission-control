# Proposal

## Why

The Mission Control server runs one cooperative event loop on one OS thread (`moonbitlang/async`), and the MoonBit native and wasm runtimes do not support in-process worker threads. In release 0.12.0, three concurrent workspace analysis requests blocked that single thread for more than 30 seconds on a 573-document workspace, which stopped SignalR keep-alive frames and dropped the browser connection.

Pull request #112 (`t3/fix-windows-workspace-loading`, merged as `82f8402d`) fixed the worst algorithmic defects and added per-document `@async.pause()` turns inside `prebuild_request_views`, but four structural problems remain:

1. `list_workspace_intent`, `list_workspace_dictionary`, and `evaluate_workspace_sdlc` each reload rule plans independently and share nothing between requests or board loads.
2. Rule-plan loading, OKF bundle parsing, validation, scoring, and `list_workspace_knowledge` still run synchronously on the hub thread; a synthetic workspace with four 1.8 MB documents still caused 25 to 28 second gaps near the 30 second SignalR disconnect limit.
3. Light requests (`app_info`, `list_workspace_sources`) wait 2 to 8 seconds behind heavy analysis turns on the shared scheduler.
4. Editing one document in a 573-document workspace rebuilds all 573 bundles and resource views from scratch.

Example: a user opens the Plan board of a 573-document workspace and pings `app_info` or opens a document while analysis runs. With this change, analysis runs in a supervised child worker process, the hub stays responsive (under 500 ms worst-case native ping), the three board requests share one rule-plan load and cached views inside the worker, interactive single-document reads jump ahead of queued board work, and a one-document edit reparses and rebuilds only that one document.

## What Changes

- Add an OTP-inspired child-process supervision layer (`WorkerSupervisor`, `WorkerSpec`, `WorkerPool`) with a pure four-target core in `pkgs/server/core` (complete supervision state machine, sliding-window restart budget with typed domain values, framed pipe protocol, and racy-clean `FileStamp` predicate) and an async `native+wasm` OS-process driver in `pkgs/server`, designed for later promotion to `moon-lander`.
- Route workspace-scaling analysis through `WorkerPool` with workspace-affinity routing (`WorkspaceId`), default pool size `1` (configurable `1..N`), priority queueing for single-document interactive reads ahead of queued board calls, lazy startup, idle retirement, bounded crash restart with sliding-window recovery out of `Escalated`, and clean stdin-EOF shutdown with zero orphan worker processes.
- Communicate between hub and worker over parent-child stdin/stdout pipes (anonymous pipes on Linux and macOS; `moonbitlang/async` per-process named pipes on Windows) using 4-byte length-prefixed UTF-8 JSON with single-key constructor union encoding (`CODING_STANDARDS.md`), a versioned `Hello` handshake, a 16 MiB default max frame limit, and open `WorkerTransport` and `WorkerCodec` traits. The hub resolves and sends workspace inputs (`workspace_id`, `real_root`, `host_env`, `project_extensions`, limits, generation, `force_rehash`) in the request envelope and forwards worker JSON replies to SignalR.
- Route the 7 workspace-scaling RPC entrypoints (`list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`, `read_scorecard`, `read_resource_view`, `read_rule_plan`, and `list_workspace_knowledge`) through an `AnalysisExecutor` trait, enforced by an executable check under `checks/` so hub handlers never call analysis helpers directly. Keep PR #112's `@async.pause()` and `view_build_lock` gated behind an `in_process_yield` flag (active in `InProcessAnalysisExecutor`, no-op in the child worker).
- Add a hidden analysis-worker subcommand to `apps/cli/shell` (inheriting `extension_host` from `apps/cli/native` on native and `None` on wasm), `apps/desktop`, and `apps/desktop-host`, and accept an optional worker `Starter` parameter on `serve(...)` without changing `pub(all) struct ServeOptions` literals.
- Keep a two-layer in-memory cache inside each worker (behind an `AnalysisCache` interface): Layer 1 always reads and `fnv1a64`-hashes committed policy, configuration, lexicon, bundle `index.md`, pack, and Rego files; Layer 2 caches per-document `ResourceView`s and in-workspace derived outputs (`loaded_base`, views, `intent`, `scorecards`) validated by opening each `.md` file once for `FileStamp` (`size`, `mtime`, `ctime`) and rehashing whenever the stamp changed, `force_rehash` is set, or `hashed_at - mtime < 2 s` (true Git racy-clean rule). Whenever a bundle's rule plan uses any WebAssembly extension (added in PR #123), Layer 2 bypasses view and derived-output caching for that bundle and reloads extension bytes per request. `list_workspace_dictionary` reuses cached `loaded_base` and `intent` inside the worker, while full `dict` and `knowledge` outputs (which read external mounts) are not cached across requests in v1.
- Add `Bundle::update` (and `Eq` / `Debug` on `Bundle` and `Document`) in `moonrockz/okf` that reuses unchanged `Document` values by `(store_path, text)` equality while returning an immutable `Bundle` equal to a full `load_bundle` call.
- Keep the three existing board RPCs (`list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`) unchanged so the UI continues to render progressively and no wire contract breaks.
- Add a three-part continuous verification suite: deterministic work-count and 1x-vs-4x scaling-ratio tests in `mise run test`, a live SignalR responsiveness and zero-orphan-worker scenario in `mise run test:launch` (gating CI on Linux and Windows and Release on macOS and Windows, on native and wasm), and a structured phase-timing `mise run bench:server` task.

Out of scope:

- Replatforming the server host off MoonBit (for example, to Scala, Kyo, GraalVM, or Endive).
- Moving `freeze_workspace_eval_snapshot` (agent authoring) across the worker pipe (deferred until post-turn verification also runs in the worker).
- Caching full `dict` or `knowledge` replies across requests (external mounted folders and user/system mount config are re-read per call in v1).
- A persistent disk or SQLite cache or instance-storage provider (deferred to a separate design; Git-committed `.mission-control/comments.jsonl` and `resources.jsonl` stay plain-text JSONL).
- OS file watchers for cache invalidation.
- Fine-grained incremental cross-document validation or scoring.
- A new combined board RPC or any wire-contract change in `moonrockz/mission-control-contracts` or `moonrockz/mission-control-web`.
- Binary IPC transports (`moonrockz/ion`, `moonbitstack/moonrpc`) and promotion of `WorkerSupervisor` into `moon-lander`.
- Docker or `moonrockz/testcontainers` harnesses in `test:launch`.

## Capabilities

### New Capabilities

- `app/analysis-workers`: Supervised child OS worker processes (`WorkerSupervisor`, `WorkerSpec`, `WorkerPool`), versioned length-prefixed JSON pipe IPC, workspace-affinity routing with interactive read priority, the 7-RPC hub/worker boundary, two-layer in-memory worker caching with `hashed_at` racy-clean `FileStamp` validation, intermediate result sharing across board RPCs, and continuous responsiveness, work-count, and scaling checks.

### Modified Capabilities

- `app/server`: Server stop terminates all supervised analysis workers without leaving orphan processes, and where a worker starter is available the server keeps light RPCs and SignalR keep-alive frames responsive while workspace analysis runs.
- `okf/documents`: Incremental bundle update reuses unchanged `Document` values by `(store_path, text)` equality while producing an immutable bundle equal to a full `load_bundle` call.

## Tracking

- Prerequisites merged on `main`: pull request #112 (`82f8402d`) and pull request #123 (`61f7610d`, `add-extension-host`).
- Adversarial review completed by Claude Fable 5.2 (`effort: high`) on revision `ae113be9` plus untracked change artifacts; all 18 findings (`P1-1`..`P1-3`, `P2-1`..`P2-8`, `P3-1`..`P3-7`), Claim 33, and the `RestartBudget` domain-types note are folded into this proposal, specs, design, and `tasks.md`.
- Beads issue IDs are added to `tasks.md` when implementation tracking starts.

## Impact

- Published module `moonrockz/okf`: adds `Bundle::update` plus `Eq` and `Debug` implementations on `Bundle` and `Document` (`pkgs/okf/bundle.mbt`, `pkgs/okf/document.mbt`) and property/unit tests.
- Published module `moonrockz/mission-control-server`: adds pure worker supervision, framing, and `FileStamp` core in `pkgs/server/core`; adds async OS-process driver, `WorkerPool`, `AnalysisExecutor`, `PooledWorkerExecutor`, `InProcessAnalysisExecutor` (keeping PR #112 cooperative yielding behind `in_process_yield`), two-layer in-memory worker cache, and worker stdio loop in `pkgs/server`; adds optional `worker_starter?` and `worker_pool_size?` parameters to `serve(...)` without breaking `ServeOptions` struct literals.
- Published module `moonrockz/mission-control-cli`: adds the hidden analysis-worker subcommand and passes the worker `Starter` into `serve(...)`.
- Published module `moonrockz/mission-control-desktop`: adds the hidden analysis-worker command variant so `apps/desktop-host` can also spawn itself as a worker.
- Published modules **not** affected: `moonrockz/mission-control-contracts`, `moonrockz/mission-control-web` (no wire contract or UI changes).
- Non-published modules and tooling: `apps/desktop-host` (handles the hidden worker command), `checks/` (executable check enforcing the hub/worker boundary), `tests/server-laws/` (supervision state machine, restart budget, framing, and `hashed_at` racy-clean property laws), `tests/launch-acceptance/` (live responsiveness, warm-cache, and zero-orphan-worker scenarios), `tests/okf-laws/` (incremental bundle equivalence law), `scripts/bench-server.mbtx`, and `.config/mise/config.toml` (`bench:server`).
