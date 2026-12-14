# Design

## Context

Requests for a workspace share a worker while its placement is stable. An independent workspace may need capacity while that worker is busy. An analysis worker here is a child process, distinct from a software factory worker.

## Goals / Non-Goals

Share scheduling and failure handling. Start at one logical slot and allow independent workspaces to run in parallel. Preserve explicit fixed sizing and the in-process fallback. A resize does not copy caches or divide one workspace across processes.

## Decisions

### SUP-1. Keep the process adapter (Call)

A resource read supplies the same UTF-8 workspace hash and interactive priority. The Moon-Lander pool selects the slot. The server opens the pipes, verifies Hello, encodes the call and checks the reply ID. The pool owns timeouts, cancellation, retirement and shutdown. Calls after shutdown get Stopping. One Moon-Lander actor owns each slot. A failed analysis process leaves the other slots and their caches available.

The server keeps its WorkerPool facade. For direct users of the pure supervisor, pass WorkerSpec.policy() and use WorkerTime for event timestamps. Pool sizes, restart limits and call IDs now raise the shared worker configuration error. The server still owns protocol, frame, search and environment settings.

### SUP-2. Use the Moon-Lander pool supervisor for process-backed analysis (Owner)

The server supplies a stable WorkspaceId, its UTF-8 FNV-1a hash and the existing operation priority. Moon-Lander owns rendezvous selection, membership and handoff. The process adapter keeps the Hello version check, frame limits and process-tree cleanup. Do not introduce another scaling loop in the server.

Suppose a build for `luna` runs on slot 0. A read for `atlas` waits. When the delay reaches the threshold and the budget permits growth, slot 1 starts and completes Hello. With the proposed hash, `atlas` moves to 1 and `luna` stays on 0. The read can now run during the build. Another read for `luna` alone cannot trigger growth.

If `atlas` already has an active call when placement changes, that call settles on its original worker. Waiting calls can then move. The new worker checks the workspace generation and file fingerprints before using cached data, even if it handled this workspace in the past. The server sends no cache across the pipe. Use the current pool placement for diagnostics. The fixed modulo helper cannot predict elastic placement.

### SUP-3. Set the process budget at startup (Call)

Use a single typed sizing choice at the server boundary. Preserve the existing explicit `worker_pool_size` option as fixed sizing. When no size is supplied and a starter exists, select elastic sizing. Without a starter keep the cooperative in-process executor. Verify that the normal server startup path preserves the difference between an omitted option and an explicit one.

The following defaults apply to process-backed analysis in Mission Control.

| Setting | Initial value | Reason |
| --- | --- | --- |
| Minimum | 1 logical slot | Keep startup lazy. An idle server can have zero processes. |
| Maximum | 2 slots by default | Limit the extra memory cost to one more process and its caches. |
| Waiting threshold | 100 ms | Ignore short bursts that finish before a new process can help. |
| Cooldown | 5 s | Allow time to observe the effect of a resize. |
| Idle interval for removal | 60 s | Keep a warm slot for the next request and shrink after sustained quiet. |

The host can supply a lower ceiling from its CPU and memory budget. Use the smallest applicable limit, with one slot on a constrained host. An explicit elastic policy may raise the ceiling within the host budget and the framework limit of 64. Keep resource discovery outside Moon-Lander. The existing five-minute session idle timeout still applies to the minimum slot.

### SUP-4. Admit analysis only within the pool budget (Owner)

Use the bounded Moon-Lander policy for both fixed and elastic process pools. Keep all ten workspace analysis operations keyed. A valid HelloAck gives a session capacity for one call. An application refusal completes a call on a healthy session. A transport failure, timeout or retirement removes availability. A free slot cannot bypass workspace ownership. A new owner can run a transferred read only after the old owner releases that key.

For example, while slot 0 builds `luna`, slot 1 can accept a read for its own workspace `atlas`. It cannot take another `luna` request. An unrelated owner being idle is insufficient evidence that an operation is safe to run there. Reserve Moon-Lander FirstAvailable for a separate pool of interchangeable jobs if a future operation has no workspace affinity. The server needs no second scheduler or explicit heartbeat.

### SUP-5. Bound the time a caller can wait (Call)

The typed server policy supplies these defaults. The host can tune them. These limits apply to the entire analysis pool and stay unchanged across a resize.

| Limit | Behavior |
| --- | --- |
| Pending callers | Admit at most 64 waiting callers, including reservations and handoffs. Active calls are separate. |
| Batch when full | Reject immediately with a typed overload result. |
| Interactive when full | Wait up to 250 ms for admission, subject to the request deadline. Allow at most eight blocked producers. Reject further attempts. |
| Request budget | Use the shorter of the remaining caller budget, when available, and the configured call timeout (60 seconds by default). Start the monotonic clock at entry to pooled dispatch. |

Pass the same deadline through workspace resolution, admission, Hello, queueing, backoff, transfer and execution. The 100 ms growth threshold measures queue pressure. It never extends the request deadline. A request that expires before invocation must not kill the worker. A timeout during execution follows the slot failure policy. Never automatically retry or switch rejected work to the in-process executor.

Map overload, admission timeout, queued expiry and execution timeout to distinct internal outcomes and use the existing Refusal envelope for the client. Keep the details free of workspace paths. Record pending and blocked counts, available sessions, rejection count, expiries by phase, queue wait by priority and active duration. A full queue cannot obstruct cancellation, exit observation or shutdown.

### CACHE-1. Preserve refresh across rejected requests (Call)

The previous executor consumed the generation and cleared the forced rehash flag before pool submission. If the request expires in the queue, no worker sees the flag. Read the generation without consuming refresh intent and check it again at dispatch. Clear the flag only after a successful refresh for that generation. A later mutation must survive completion of an older call. A new owner validates its own cached state even if another worker already acknowledged the generation.

Leave coalescing disabled for analysis. Workspace ID alone cannot prove equivalence. Any later opt-in must account for operation, payload, generation, forced refresh, resolved root, effective permissions and analysis settings. Each caller must be able to cancel independently.

### NEXT-1. Coordinate independent workspaces later (Call)

For a future report across workspaces, use a scoped scatter-gather coordinator above the keyed pool. Limit fan-out, correlate by workspace, share a deadline and show missing results explicitly for a best-effort report. Require all results for a complete report. FirstSuccessful and Quorum would require interchangeable answers. Neither can substitute one workspace for another. Keep a single workspace's board operations together to reuse cached views. Consider MapReduce only after measurements show that independent document work justifies snapshot and merge costs. This change introduces no new report, broker, wire messages or remote workers.

## Risks / Trade-offs

A second process can increase memory use and make a moved workspace cold. A single hot workspace or keys with the same winning slot can still queue. Compare queue wait, analysis time and cache reuse independently. Record membership size, live process count, growth and retirement reasons, handoff count and failures without workspace names. A failed candidate must leave the old worker available. Shutdown must include starting and retiring children.

## Migration Plan

The dependency 0.22.0-dev.5 identifies the local candidate with fixed and elastic pools, rendezvous routing and bounded dispatch. The candidate is unpublished. To test from a clean checkout before release, set LANDER to the absolute path of the matching Moon-Lander checkout. Add the local actors module to both workspaces for the test only.

```sh
mise exec -- moon work use "$LANDER/pkgs/actors"
mise exec -- moon -C apps/desktop-host work use "$LANDER/pkgs/actors"
mise exec -- moon test pkgs/server/worker_pool_wbtest.mbt --target native
mise run test:launch
```

Remove the temporary workspace entries after the test. Pin the published actors module that contains elastic supervision and bounded admission before landing and run the full gate with registry dependencies. Roll back to an explicit fixed size of one at startup if the elastic policy causes a regression. Keep bounded admission and request deadlines when rolling back to fixed sizing.

Before enabling the default, compare fixed one, fixed two and elastic one-to-two using the same requests for one hot workspace, two separable workspaces and a skewed mix. Measure completed requests per second, p95 interactive queue delay, hub latency from scheduled ping time, peak memory, cache rebuilds and process churn. Include a saturated burst, a hung process and shutdown under load. Count refused and expired requests separately from completed work. Verify the pending and waiter limits, concurrent progress for independent keys and the existing hub responsiveness bound. Keep the fixed default if independent work shows no benefit or resource use exceeds the host budget.

## Fixed pool baseline

The native server benchmark uses one worker, a synthetic workspace of about 300 documents and two large documents. After other builds finished, seven runs of each release binary on the same Mac gave these medians. The baseline was commit `6fb37897`.

| Operation | Previous pool | Shared pool |
| --- | ---: | ---: |
| Warm board | 82 ms | 82 ms |
| Reload after one edit | 109 ms | 111 ms |
| Warm problems list | 53 ms | 53 ms |

The edit times overlapped (108 to 111 ms and 109 to 114 ms). These results show no clear improvement in one-workspace latency. The hub info call stayed below the millisecond resolution of the timer in both sets of runs. This test does not measure scheduling delay before a ping starts. For throughput, measure requests per second and p95 queue wait with several workspace keys and compare one, two and four slots before changing the default.

## Elastic pool measurements

On an Apple silicon Mac, the native release benchmark submitted 48 concurrent
calls per trial. Each workspace contained 150 documents. The workload mixed
SDLC evaluation, intent, dictionary and interactive document reads. Paths
were selected to split evenly across the available slots for both placement
methods. Each trial includes cold startup and cache warming. The entries
below are medians of five trials per setup. Policies rotated between trials.
The memory column sums the test server and its direct children, sampled at
5 ms intervals. Shared pages may count more than once.

| Workspaces | Policy | Calls/s | Interactive p95 queue (ms) | Batch p95 queue (ms) | Peak RSS (MiB) | Docs reparsed |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| One | Fixed 1 | 45.7 | 164 | 1008 | 37.3 | 150 |
| One | Fixed 2 | 45.6 | 165 | 1024 | 37.4 | 150 |
| One | Elastic 1–2 | 45.8 | 164 | 1003 | 37.3 | 150 |
| Two | Fixed 1 | 43.9 | 179 | 1059 | 46.5 | 300 |
| Two | Fixed 2 | 79.9 | 95 | 570 | 62.0 | 300 |
| Two | Elastic 1–2 | 73.2 | 159 | 612 | 68.9 | 450 |
| Four | Fixed 1 | 40.4 | 209 | 1149 | 64.8 | 600 |
| Four | Fixed 2 | 74.7 | 111 | 611 | 79.9 | 600 |
| Four | Fixed 4 | 120.3 | 61 | 360 | 110.4 | 600 |
| Four | Elastic 1–2 | 68.5 | 180 | 652 | 93.5 | 900 |

With independent workspaces, the extra process improved throughput and
reduced the wait for interactive reads relative to fixed one. With one
workspace, every setup ran only one process. Do not expect a single hot
workspace to scale. Fixed two avoids the 100 ms wait to grow and the
revalidation cost of a moved workspace. Elastic sizing caps the default
at two processes and can release an idle spare. The host can lower that
ceiling to one. Keep the 100 ms threshold, 5 s cooldown and 60 s retirement
interval as starting values. Short trials establish no optimal idle interval.

The 112-call saturation burst reached 64 pending callers and eight blocked
producers on every run. Each run completed 72 requests, rejected 40 and
expired none. Median interactive queue wait was 247 ms at p95. The
250 ms limit applies to waiting for a permit. An admitted request can then
wait longer for its owner. Retain these limits to cap bursts. Raising them
would increase queued work without adding service capacity. The slowest
scheduled app-info probe across all trials took 2 ms including scheduler
delay. This probe calls the server directly. The separate native and Wasm
launch scenarios check SignalR responsiveness and worker exit.

Failure trials paused real children before Hello. With a one-process host
budget, 64 queued calls blocked a new batch submission, the interactive
admission expired at the configured 30 ms test budget and shutdown settled
all queued calls. In a separate trial both hot-workspace requests reached
the 500 ms queue deadline with zero dispatches. During shutdown with two
starts blocked, one 3 ms sampling run saw about 5 MiB combined child RSS
for native and 319 MiB for Wasm including moonrun. These are transient
startup samples. Neither estimates warm Wasm memory. All recorded worker
PIDs exited. Consider a one-worker ceiling on memory-constrained hosts.

### Repeat the native workload

Build the native CLI in release mode. Set the two workload variables for
each trial. Use `hot`, `pair` or `four` for the keys and `fixed1`, `fixed2`,
`fixed4`, `elastic` or `saturation` for the pool. The benchmark prints a
`BENCH_WORKERS_JSON` record. Sample resident memory separately on the host.

```sh
mise exec -- moon build apps/cli/native --target native --release
export MISSION_CONTROL_BENCH_CLI="$PWD/_build/native/release/build/moonrockz/mission-control-cli/native/native.exe"
export MISSION_CONTROL_BENCH_JOURNEYS=1
export MISSION_CONTROL_BENCH_KEYS=pair
export MISSION_CONTROL_BENCH_WORKERS=elastic
mise exec -- moon test pkgs/server/worker_bench_wbtest.mbt --target native --release
```
