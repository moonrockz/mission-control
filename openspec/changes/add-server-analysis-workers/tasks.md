# Tasks

Tracking: one cohesive change settled in the server performance design conversation. Prerequisites merged on `main`: pull request #112 (`82f8402d`) and pull request #123 (`61f7610d`). Add Beads issue IDs per group when implementation tracking starts.

## 1. Adversarial review and platform prerequisite checks

- [x] 1.1 Get an adversarial review of `proposal.md`, `design.md`, `specs/`, and `tasks.md` from an agent with a new context and a different model (Claude Fable 5.2, `effort: high`, checked revision `ae113be9` plus untracked change folder), fold all 18 findings (`P1-1`..`P1-3`, `P2-1`..`P2-8`, `P3-1`..`P3-7`), Claim 33, and the `RestartBudget` domain-types note into the artifacts, and verify `mise run validate:openspec` passes.
- [x] 1.2 Blocking check for Claim 33 before task 4.1: on a Windows runner, start a busy wasm worker through `moonx` / mise shim, cancel it via `@process.Process::cancel`, and list surviving processes; record the command and output in the change PR/issue; if the child `moonrun` survives, add Windows Job Object teardown or direct `moonrun` resolution to task 4.1.

## 2. Incremental bundle update (`pkgs/okf`)

- [x] 2.1 Add `Eq` and `Debug` implementations on `Bundle` and `Document` (`pkgs/okf/bundle.mbt`, `pkgs/okf/document.mbt` — P3-1) and add `Bundle::update` (INC-1) reusing unchanged `Document` values by `(store_path, text)` equality when updating from a new `DocumentSet` with the same root, label, options, and profiles, with unit tests covering modified, added, and removed documents; verify `moon test pkgs/okf --deny-warn` passes on all four targets and `moon info` shows the new `Eq`/`Debug` APIs.
- [x] 2.2 Add a QuickCheck property law in `tests/okf-laws/` proving `Bundle::update(prior, next, profiles~) == load_bundle(next, ...)` across arbitrary edits, additions, and removals; verify `moon test tests/okf-laws --deny-warn` passes on all four targets.

## 3. Pure worker supervision core and framing (`pkgs/server/core`)

- [x] 3.1 Add the pure four-target supervision types in `pkgs/server/core` (`WorkerSpec`, `RestartPolicy`, `RestartBudget` using typed `RestartCount`, `@lander_core.TimeLimit`, and `ReadOnlyArray[@lander_core.TimeLimit]` with zero bare numeric primitives or mutable arrays, `PoolSize`, `CallPriority`, `WorkerGeneration`, `SupervisorState`, `SupervisorEvent`, `SupervisorAction`, and total `WorkerSupervisor::step` — SUP-1, P2-3, P3-2), with unit tests covering every `(state, event)` pair including `Ready` unexpected exit, `Stop` in every active state, sliding-window recovery out of `Escalated`, backoff, and idle retirement; verify `moon test pkgs/server/core --deny-warn` passes on all four targets.
- [x] 3.2 Add the pure four-target length-prefixed UTF-8 JSON framing codec (`WorkerCodec`, 4-byte big-endian length header, default `FrameByteLimit` of 16 MiB, single-key constructor wrapper unions `{"Hello": ...}`, `{"Call": ...}`, `{"HelloAck": ...}`, `{"Ok": ...}`, `{"Refusal": ...}`, `{"Error": ...}` — IPC-1, P3-3, P3-5) and deterministic workspace-affinity slot selection + two-tier `Interactive`/`Batch` priority queue (SUP-2, P2-4), with unit tests for valid frames, partial reads, oversized frames, malformed JSON, and protocol/app version mismatch; verify `moon test pkgs/server/core --deny-warn` passes on all four targets.
- [x] 3.3 Add the pure four-target `FileStamp` (`size`, `mtime`, `ctime`), `hashed_at` racy-clean invalidation predicate (`hashed_at - mtime < 2 s` — CACHE-1, P1-2), and policy-signature / view-cache key types in `pkgs/server/core`, with unit tests covering unchanged stamps, rapid same-tick writes followed by a read >2 s later, `force_rehash`, and policy-hash changes; verify `moon test pkgs/server/core --deny-warn` passes on all four targets.
- [x] 3.4 Add QuickCheck property laws in `tests/server-laws/` covering every `(state, event)` pair of `WorkerSupervisor::step` with no undefined transition (P2-3), `RestartBudget` sliding-window bounds and recovery, single-key wrapper frame round-trip and size-limit enforcement (P3-3), and the `hashed_at` racy-clean law proving zero stale trust across any clock granularity up to 2 s and verified to fail under `now - mtime < 2 s` (P1-2); verify `moon test tests/server-laws --deny-warn` passes on all four targets.

## 4. Async worker driver and `WorkerPool` (`pkgs/server`)

- [x] 4.1 Implement the `native+wasm` `WorkerDriver` and `WorkerTransport` over `moonbitlang/async/process` parent-child stdin/stdout pipes (`stderr` forwarded to server logs with `[worker]` prefix), using owned `Process::wait` / `Process::try_wait` (never `@process.wait_pid`), the versioned `Hello` handshake, structured log lines (`worker_started pid=<N> slot=<S>`, `worker_exited pid=<N>`), and any Windows kill-tree mitigation found in task 1.2 (IPC-1, P3-3, P3-4, P3-7); verify `moon test` covers pipe round-trip, handshake version mismatch, stdin-EOF child exit, and 2-second grace cancellation on `native` and `wasm`.
- [x] 4.2 Implement `WorkerPool` (SUP-1, SUP-2) with default `PoolSize(1)`, workspace-affinity routing, `Interactive`/`Batch` priority queue, lazy worker start, idle retirement, 60-second per-call timeout, crash restart with sliding-window `Escalated` recovery, queue-only cancel, and 2-second stop teardown; add fake-driver tests covering crash recovery, poison-workspace isolation and recovery after the window (P2-3), single-document `Interactive` preemption ahead of queued board calls (P2-4), oversized reply returning `Error` without recycling (P2-3), deterministic two-workspace slot concurrency (P3-7), and clean shutdown; verify `moon test pkgs/server --deny-warn` passes on `native` and `wasm`.

## 5. Hub/worker analysis boundary and two-layer worker cache (`pkgs/server`, `checks/`)

- [x] 5.1 Introduce the `AnalysisExecutor` trait in `pkgs/server` routing the 7 workspace-scaling RPCs (`list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`, `read_scorecard`, `read_resource_view`, `read_rule_plan`, `list_workspace_knowledge` — keeping `freeze_workspace_eval_snapshot` in-process, P1-1, BND-1), keep PR #112's `@async.pause()` and `view_build_lock` gated behind `in_process_yield : Bool` (P2-2), and add an executable check under `checks/` (wired into `mise run validate`) that fails if any hub handler calls analysis helpers directly outside the executor (P2-1); verify `mise run validate` fails when a test violation is introduced and passes cleanly without it.
- [x] 5.2 Implement the two-layer in-memory `AnalysisCache` inside `pkgs/server` (CACHE-1, CACHE-2, INC-1): always-hashed policy/config/lexicon/bundle-index/pack/Rego Layer 1 (keyed with `project_extensions`), bounded LRU Layer 2 for `loaded_base`, per-doc `ResourceView`s, `intent`, and `scorecards` (without caching full `dict` or `knowledge` replies across requests in v1 — P2-5, and bypassing Layer 2 for any bundle whose rule plan uses a WebAssembly extension), open-once handle `FileStamp` (`File::size`, `File::mtime`, `File::ctime` — P2-8) with `hashed_at` racy-clean rehashing (P1-2), incremental `Bundle::update` on single-file edits, direct target-file read for `read_resource_view` and `read_scorecard(Document)`, and `WorkerGeneration` + `force_rehash` on all 4 workspace mutations (`add_dictionary_concept`, `save_workspace_workflow`, `apply_agent_proposal`, `reset_workspace` — P3-2); add unit tests including a cache-completeness test verifying every file read by a cached output invalidates its key (P2-5), a write-between-reads stamp test (P2-8), and a Wasm-extension Layer 2 bypass test.
- [x] 5.3 Implement `PooledWorkerExecutor` (hub resolves and sends `workspace_id`, `real_root`, `host_env`, `project_extensions`, `classifier_limits`, `rule_plan_limits`, `search_limits`, `generation`, and `force_rehash` in every `Call` envelope — P1-3; worker checks reply byte length against `FrameByteLimit` before writing — P2-3), `InProcessAnalysisExecutor` (`in_process_yield = true`, preserving white-box test hooks — P2-2), and the worker stdin/stdout loop (accepting `extension_host? : &@extension.ExtensionHost`); add optional `worker_starter?` and `worker_pool_size?` parameters to `serve(...)` without modifying `ServeOptions` struct literals (P2-6), and wire `WorkerPool::shutdown` into `serve` stop; add tests proving (a) `PooledWorkerExecutor` and `InProcessAnalysisExecutor` return identical replies for a workspace with a user-configured mount (P1-3), (b) `app_info` answers during an in-process view build (P2-2), and (c) existing `ServeOptions` literals compile unchanged (P2-6).
- [x] 5.4 Add deterministic work-count tests (cold board load: `rule_plan_loads == 1`, `views_built == N`; warm repeat of `intent` + `sdlc`: `0` and `0`; single-file edit: `docs_reparsed == 1`, `views_built == 1`) and a 1x-vs-4x synthetic scaling-ratio guard (`< 10x`) in `pkgs/server` / `tests/server-laws/` (VER-1); verify `mise run test` passes.

## 6. CLI and desktop worker entrypoints (`apps/cli`, `apps/desktop`, `apps/desktop-host`)

- [x] 6.1 Add the hidden `__analysis-worker` subcommand to `apps/cli/shell` (inheriting `extension_host?` from `apps/cli/native` on native and `None` on wasm) and pass the self-spawning worker `Starter` (via `starter_of` in `apps/cli/shell/starter.mbt`) into `serve(...)`; verify `moon test apps/cli --deny-warn` passes on `native` and `wasm`.
- [x] 6.2 Add the matching hidden analysis-worker command variant to `apps/desktop` and handle it in `apps/desktop-host/main.mbt` while passing the desktop worker `Starter` into `serve(...)`; verify `moon test apps/desktop --deny-warn` passes on all four targets and `PROTON_CEF_SETUP_BOOTSTRAP=1 moon check apps/desktop-host --deny-warn` passes.
- [x] 6.3 Update `docs/guides/product-layout.md` and `pkgs/server/README.md` to document `WorkerSupervisor` / `WorkerPool`, the 7-RPC hub/worker boundary, and the `checks/` boundary check; verify `mise run validate` passes.

## 7. Live responsiveness verification, benchmark script, and Strict gate

- [x] 7.1 Add the live large-workspace responsiveness, warm-cache reuse, and zero-orphan-worker scenario to `tests/launch-acceptance/` (VER-1, P3-7: generated temporary ~300-doc workspace plus two 1 MB docs, concurrent board calls, 100 ms `app_info` and `list_workspace_sources` pings, SignalR stay-alive check, warm reload verified via one `worker_started` log line, and OS process inspection confirming zero surviving worker PIDs after `stop`); verify `mise run test:launch` passes for both `native` and `wasm`.
- [x] 7.2 Add `scripts/bench-server.mbtx` and the `bench:server` task in `.config/mise/config.toml` outputting structured phase timings (`stat_walk_ms`, `rule_plan_ms`, `bundle_parse_ms`, `views_ms`, `validate_ms`, `score_ms`, `hub_max_reply_parse_ms`, `warm_board_ms`, `edit_1_doc_ms`, `max_hub_ping_ms` — VER-1, P2-8, P3-5); verify `mise run bench:server` runs cleanly and record the Windows `stat_walk_ms`, idle-timeout, and Windows wasm ping numbers in `design.md`.
- [ ] 7.3 Run the full Strict gate (`mise run check` and code review via `.agents/skills/code-review/SKILL.md`), confirm CI smoke tests pass on Linux and Windows (and inspect macOS smoke test results before merge), and verify zero warnings or regressions.

## Adversarial review closure map

Reviewer: Claude Fable 5.2 (`effort: high`), checked revision `ae113be9` plus untracked change artifacts. Proposal-level wording/structure items are closed in this revision; behavioral/implementation items remain open until their blocking task check passes:

- `P1-1` (`freeze_workspace_eval_snapshot`): closed in proposal/spec/design/task 5.1 (kept in-process; 7 RPC entrypoints).
- `P1-2` (HFS+ racy-clean stale cache): design/spec updated to `hashed_at - mtime < 2 s`; behavioral closure in tasks 3.3, 3.4, 5.2.
- `P1-3` (hub state in worker envelope): design/spec updated with explicit envelope fields; behavioral closure in task 5.3 mount-parity test.
- `P2-1` (compile-time boundary & white-box test churn): replaced package move with `checks/` executable boundary check in task 5.1.
- `P2-2` (fallback/rollback responsiveness): kept PR #112 yielding behind `in_process_yield` and conditioned spec; behavioral closure in task 5.3.
- `P2-3` (lifecycle gaps, `Escalated` recovery, cancel, stop timing, oversized reply): full transition table, queue-only cancel, 60 s call / 2 s stop grace, error envelope without recycle; behavioral closure in tasks 3.1, 3.4, 4.2, 5.3.
- `P2-4` (interactive read starvation): two-tier `Interactive`/`Batch` priority queue; behavioral closure in tasks 3.2, 4.2.
- `P2-5` (snapshot digest missing external mounts): `dict`/`knowledge` not cached across requests in v1; behavioral closure in task 5.2 cache-completeness test.
- `P2-6` (`ServeOptions` struct-literal breakage): optional parameters on `serve(...)`; closure check in task 5.3.
- `P2-7` (untestable extension bypass): moved out of scope to `add-extension-host`; verified by inspection and `mise run validate:openspec`.
- `P2-8` (`FileStamp` 4 path calls & tearing): open-once handle `FileStamp` + Windows `stat_walk_ms` measurement; behavioral closure in tasks 5.2, 7.2.
- `P3-1` (`okf.Bundle`/`Document` `Eq`/`Debug`): added to proposal impact, design, and task 2.1.
- `P3-2` (artifact inconsistencies): aligned text reuse key, 4 mutations, `pkgs/server/core`, and CI/Release macOS rule across all artifacts.
- `P3-3` (union encoding & protocol version): single-key constructor wrappers + `Hello`/`HelloAck` handshake; behavioral closure in tasks 3.2, 3.4, 4.1.
- `P3-4` (Windows named-pipe wording): updated in proposal, spec, and design.
- `P3-5` (hub JSON parse cost at frame limit): default `FrameByteLimit` lowered to 16 MiB + `hub_max_reply_parse_ms` in task 7.2.
- `P3-6` (`moonbitlang/async@0.22.11` & PR #112 prerequisite): updated in proposal, design, and tasks header.
- `P3-7` (`test:launch` observability & deterministic 2-workspace routing): server log lines + OS PID check in tasks 4.1, 7.1; deterministic slot test in task 4.2.
- Claim 33 (Windows `moonx`/shim kill-tree): blocking verification task 1.2 before task 4.1.
- Standards note (`RestartBudget` domain types): typed values in design `SUP-1` and task 3.1.

## Workflow follow-up

- Run `delivery-manager` at the requirements-written checkpoint, after review corrections, and before opening a pull request.
- Archive the change with `openspec-archive-change` after implementation and review pass.
