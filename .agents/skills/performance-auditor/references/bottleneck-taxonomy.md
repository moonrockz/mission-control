# Performance Bottleneck Taxonomy and Hot-Path Triage

Use this catalog during performance audits and reviews to locate avoidable bottlenecks, scaling traps, and runtime health risks systematically across products, services, components, libraries, and code.

## Hot-path triage matrix

Not every slow line deserves optimization. Always classify the execution path before scoring severity or writing tuning code:

| Path tier | Characteristics | Audit & tuning stance |
| --- | --- | --- |
| **Hot path** | Runs per item, per token/line/node, per request, per keystroke/frame, or scales with input size `N` (`N >= 10^3` or user-controlled) | High priority. Asymptotic traps, allocation churn, and I/O amplification here warrant aggressive measurement and tuning. |
| **Warm path** | Runs per user action, per document/workspace refresh, per startup/navigation, or in interactive CLI/UI loops | Medium priority. Focus on user-perceived latency (startup, p90/p99 response time, incremental invalidation, payload size). |
| **Cold path** | Runs once per setup, rare admin flow, tiny fixed-size config (`N < 20`), or error reporting | Low priority. Prefer clarity, domain safety, and maintainability; avoid micro-optimizations unless a real startup/memory regression is measured. |

---

## Six bottleneck categories

### 1. Algorithmic and complexity traps (`algorithmic-scaling`)

| Trap | Common symptom | Diagnostic signal | Principle-preserving remedy |
| --- | --- | --- | --- |
| **Hidden quadratic/cubic loops (`O(N^2)`, `O(N*M)`)** | Linear scan (`contains`, `find`, `filter`) inside an outer loop over the same or sibling collection | Latency grows 4x+ when input doubles | Pre-index into a `Map`/`Set`, sort-and-merge, or maintain an incremental lookup structure |
| **Quadratic rebuilds** | Repeated immutable array/list append-copying or string concatenation inside a loop (`acc = acc + item`) | Memory allocations and time grow quadratically with output size | Build with a local builder/buffer inside a pure function and freeze/return an immutable value at the boundary |
| **Repeated work inside loops** | Re-sorting, re-parsing, recompiling regexes, or recomputing loop-invariant metadata per iteration | Profiler shows parser/sorter/compiler dominating inner loop | Hoist invariants outside the loop; precompile patterns or plans once at construction/boundary |
| **Full recomputation on small edits** | Re-validating, re-indexing, or re-rendering an entire workspace or tree when one item changes | Single-item edit latency scales with total workspace size `N` | Cache derived views by content digest/version and recompute incrementally for dirty nodes |
| **Catastrophic backtracking** | Pathological regexes or recursive-descent parsers without memoization/limits on untrusted input | Latency spikes exponentially on adversarial or malformed inputs | Use linear-time regex engines/automata, explicit depth/step budgets, or non-backtracking grammars |

### 2. Memory, allocation, and data-layout traps (`memory-resources`)

| Trap | Common symptom | Diagnostic signal | Principle-preserving remedy |
| --- | --- | --- | --- |
| **Hot-loop allocation churn** | Creating transient wrapper objects, intermediate arrays from chained `map`/`filter`/`collect`, or substrings per iteration | High GC pause time, allocator pressure, or Wasm linear-memory growth | Fuse passes into a single traversal, iterate lazily/via views/slices, or use a local scratch buffer inside a pure boundary |
| **Unnecessary defensive cloning** | Deep-copying immutable or already-owned structures across internal helper calls | Copy functions appear high in CPU/allocation profiles | Copy once at the public boundary (or return read-only views) and share immutable references internally |
| **Unbounded caches, queues, or retained graphs** | Memo tables, event histories, or listeners that grow without eviction or size bounds | Resident memory climbs monotonically over long sessions | Enforce explicit capacity/TTL bounds, LRU/bounded eviction, and deterministic cleanup on close/unsubscribe |
| **Poor data locality / excessive indirection** | Deep pointer-chasing trees, boxed primitives in dense numeric arrays, or sparse maps for small dense integer keys | Cache misses dominate compute-bound kernels | Use contiguous/flat arrays or compact structs behind the same clean domain interface |
| **Oversized payloads and client bundles** | Shipping heavy transitive dependencies, uncompressed assets, or redundant fields over RPC/HTTP/web bundles | Slow page load, large bundle diffs, high JSON parse time | Tree-shake/split optional features, paginate/cap RPC responses, strip redundant derived wire fields |

### 3. I/O, persistence, and boundary traps (`io-concurrency`)

| Trap | Common symptom | Diagnostic signal | Principle-preserving remedy |
| --- | --- | --- | --- |
| **N+1 I/O amplification** | Reading one file, database row, or RPC per item in a loop | Syscall/query/RPC count scales linearly with `N` instead of `O(1)` or batched `O(N/B)` | Batch reads/writes at the imperative shell, prefetch metadata in one pass, or push filtering to the store |
| **Unnecessary full-file reads** | Reading and parsing unchanged files on disk when `stat` (mtime/size) or content digest has not changed | Disk read bytes stay high during warm/no-op refreshes | Stat-walk and compare fingerprints/mtimes before reading and parsing unchanged files |
| **Unbatched small writes/flushes** | Flushing or rewriting an entire file/journal on every minor event | High disk write latency and lock contention | Buffer/coalesce writes at the boundary with clear durability checkpoints |
| **Synchronous blocking on interactive paths** | Heavy CPU parsing, subprocess execution, or blocking disk I/O running directly on a UI thread or main event loop | UI jank, dropped frames, or stalled health/ping responses | Offload heavy analysis to worker tasks/executors, stream incremental results, or yield cleanly |
| **Repeated subprocess spawning** | Forking/spawning external CLI tools per item in a loop | Process startup overhead dominates wall-clock time | Batch inputs into a single invocation, use persistent workers, or replace trivial shell-outs with native library calls |

### 4. Serialization, parsing, and wire-payload traps (`memory-resources` / `io-concurrency`)

| Trap | Common symptom | Diagnostic signal | Principle-preserving remedy |
| --- | --- | --- | --- |
| **Redundant parse-serialize round-trips** | Converting domain types to JSON/strings and immediately re-parsing them between in-process layers | Codec time shows up in internal calls | Pass typed domain values across in-process boundaries; serialize only at true I/O or IPC edges |
| **Repeated boundary validation inside core** | Re-validating strings, paths, or invariants inside inner loops | Guard checks and regexes repeat on already-trusted values | Parse once into domain types at the boundary (Domain Modeling Made Functional) and trust invariants in the core |
| **Unbounded wire responses** | Returning every record or uncapped error messages in a single RPC/HTTP response | Peak memory and parse time spike on large workspaces | Paginate, cap item/message sizes, and fetch details on demand |

### 5. UI, rendering, and bundle-health traps (`memory-resources` / `algorithmic-scaling`)

| Trap | Common symptom | Diagnostic signal | Principle-preserving remedy |
| --- | --- | --- | --- |
| **Redundant view-model derivation** | Re-filtering, re-sorting, or re-scoring full lists on every unrelated state tick or keystroke | Input lag during typing or scrolling | Memoize/derive view projections only when relevant inputs change; debounce high-frequency search |
| **Unvirtualized massive lists/DOM trees** | Rendering thousands of rows, SVG nodes, or diagnostics eagerly into the DOM | Slow initial mount, sluggish scroll, high layout cost | Paginate, window/virtualize visible rows, or collapse secondary panels lazily |
| **Layout thrashing** | Interleaving DOM writes and synchronous geometric reads inside a loop | Forced synchronous reflows in browser profiles | Batch reads before writes or rely on CSS layout instead of JS measurement loops |
| **Cold-start & bundle bloat** | Bundling rarely used parsers, diagrams, or large datasets into the initial entry chunk | High Time-to-Interactive and large initial JS/Wasm payload | Lazy-load heavy views/assets and keep the critical shell bundle lean |

### 6. Concurrency, scheduling, and contention traps (`io-concurrency`)

| Trap | Common symptom | Diagnostic signal | Principle-preserving remedy |
| --- | --- | --- | --- |
| **Busy-wait or fixed-interval polling** | Sleeping/polling in a loop waiting for I/O, tests, or worker completion | Wasted CPU, artificial latency floor, flaky timing | Use event-driven wakeups, promises/futures, channels, or awaitable completion signals |
| **Coarse lock or single-writer contention** | Holding a global lock across disk/network I/O or serializing independent reads | Throughput plateaus or degrades under concurrency | Narrow critical sections to in-memory state swaps; keep I/O outside locks |
| **Head-of-line blocking** | One large/slow task blocks small interactive pings or quick queries on a shared single queue | High p99/max ping latency during background work | Separate priority lanes or cancel/supersede stale background work when newer input arrives |
| **Unbounded parallel fan-out** | Launching thousands of concurrent file opens, HTTP requests, or subprocesses simultaneously | File-descriptor exhaustion, memory spikes, or thrashing | Bound concurrency with a worker pool or semaphore sized to the resource |
| **Cross-target runtime asymmetry** | Code that looks fast on Native/JVM hits severe GC, allocation, startup, or single-threaded bottlenecks on Wasm or JS | Large performance gap across required runtime targets | Measure on every target that runs the hot path (see `.agents/factory/profile.md` and `.agents/factory/local.md`) |
