# Tasks

## 1. Adopt supervised sessions

Bead: moonbase-h0j.1

- [x] 1.1 Adapt analysis calls and Hello to the shared pool and remove the local scheduling and supervision implementation.
- [x] 1.2 Preserve worker laws and process tests. Verify late admission, priority and workspace affinity.

## 2. Scale process-backed workspace analysis

Bead: moonbase-h0j.2

- [x] 2.1 Consume Moon-Lander group 2 of `add-supervised-worker-pools`. Pass the workspace key and hash, typed policy and host budget through server startup. Preserve explicit fixed sizing and the in-process fallback.
- [x] 2.2 Add routing and cache laws to `tests/server-laws/`. Check stable placement, no overlapping owners and freshness after an edit and a handoff.
- [x] 2.3 Test independent progress, a hot workspace, a constrained host, failed Hello, retirement and shutdown during growth in the server tests and `tests/launch-acceptance/` on native and Wasm.
- [x] 2.4 Record queue wait and resize events. Compare fixed and elastic performance and memory with the same mixed workloads. Verify hub responsiveness before enabling the elastic default.
- [x] 2.5 Verify the fixed rollback path against the elastic candidate and run the server and launch checks.

## 3. Bound process-backed analysis

Bead: moonbase-h0j.3

- [x] 3.1 Consume Moon-Lander group 3. Use one credit per healthy session and keep all analysis calls keyed. Test owner isolation, Hello failure and application refusal.
- [x] 3.2 Apply typed limits, batch rejection, bounded interactive waits and one request deadline to fixed and elastic pools. Map failures to existing refusals without retries or fallback.
- [x] 3.3 Preserve pending rehash through refusal, cancellation, expiry and handoff. Add generation and freshness laws in `tests/server-laws/` and compare results with the in-process executor.
- [x] 3.4 Add native and Wasm saturation, timeout and shutdown scenarios in `tests/launch-acceptance/`. Measure wait, overload, expiry, memory and hub responsiveness separately.
- [x] 3.5 Tune limits from the manual trials. Pin the published actors dependency with elastic and bounded dispatch support, verify fixed rollback and run the full gate from a clean registry.

Pinned `moonrockz/moon-lander-actors@0.22.0` from the public mooncakes.io
registry and verified clean-registry `lint`, `validate`, `test` across all
four targets, native and Wasm `test:launch`, fixed rollback, and live
process-backed benchmarks (`fixed1` 44.0 req/s vs `elastic` 75.4 req/s,
+71.4% throughput, 2 ms max hub ping, exact 64 pending / 8 waiter saturation
bounds). See the workload measurements in [the design](design.md).
