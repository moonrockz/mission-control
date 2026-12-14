# Measurement-First Profiling and Principle-Preserving Tuning

Performance engineering succeeds when every optimization rests on measured reality and preserves the long-term health of the codebase.

## 1. Measurement-first discipline

Never optimize on intuition alone. Before proposing or implementing a non-trivial performance change, establish what is actually slow and why.

### Evidence tiers

Label every performance claim with its evidence tier:

| Tier | Definition | When it is sufficient |
| --- | --- | --- |
| **Measured** | Reproducible runtime benchmark, phase timing, allocation profile, memory snapshot, or bundle-size output with command, workload, target, and build mode recorded | Required before landing non-trivial optimization complexity or claiming a numeric speedup |
| **Static-Verified** | Direct code inspection (`path:line`) proving an asymptotic bound (e.g., `O(N^2)` nested loop), an N+1 I/O loop, or an unbounded structure without runtime timing | Sufficient to flag an obvious scaling defect or prioritize what to benchmark; marks runtime coverage as `Partial (static-only)` |
| **Unassessed** | Target, workload, or secondary runtime platform not measured or inspected | Never treat as passing; list explicitly under coverage gaps |

### Reproducible baseline checklist

1. **Discover existing harnesses first:** Check `.agents/factory/local.md` and the repository's build/task config for committed benchmarks or phase-timing harnesses before inventing a new one.
2. **Use release/optimized builds:** Never draw latency or allocation conclusions from unoptimized debug builds unless specifically auditing debug/dev-loop speed.
3. **Control warm vs. cold measurements:** State clearly whether numbers represent cold start (first run, empty caches) or warm steady state (after warm-up iterations).
4. **Use realistic scaling workloads:** Test across at least two input sizes (for example `1x` and `10x`) whenever checking algorithmic scaling—tiny fixtures hide `O(N^2)` traps behind constant factors.
5. **Report distribution, not a lucky minimum:** Record median (p50) and tail (p90/p99 or max) across multiple runs, alongside exact memory/payload/bundle bytes where relevant.
6. **Record the environment:** Capture OS, CPU architecture, runtime/target (e.g., Native, Wasm, JS, JVM), build mode, commit SHA, and exact command so anyone can reproduce the baseline.
7. **Keep scratch experiments out of Git:** Put temporary benchmark drivers or flamegraphs in `.dev/out/` or a system temporary directory outside the repository.

---

## 2. Principle-preserving tuning hierarchy

When fixing a confirmed bottleneck, work from top to bottom. Higher tiers typically improve *both* performance and clarity; lower tiers require progressively stronger measured evidence and tighter encapsulation.

### Tier 1 — Eliminate unnecessary work (highest leverage, lowest design cost)

- Skip unchanged inputs using content digests, mtimes, or structural equality checks.
- Short-circuit early when a predicate or error condition is already decided.
- Hoist invariant parsing, sorting, regex compilation, or config lookup out of hot loops.
- Remove redundant serialization/deserialization across in-process boundaries.

### Tier 2 — Improve algorithms and data structures

- Replace `O(N^2)` linear scans inside loops with `Map`/`Set` indexes, sorted merges, or tries (`O(N log N)` or `O(N)`).
- Replace full-tree recomputation with incremental invalidation of dirty subtrees.
- Replace exponential backtracking with linear-time automata or bounded parsing.

### Tier 3 — Reduce I/O, payload, and boundary overhead

- Batch filesystem, database, or RPC operations in the imperative shell while keeping core transforms pure.
- Stream, slice, or paginate large data instead of materializing entire payloads at once.
- Trim redundant derived fields from wire payloads and lazy-load heavy optional UI chunks.

### Tier 4 — Encapsulate local mutability and allocation control

- Inside a pure function implementation, use local mutable accumulators, loops, string/byte builders, or pre-sized arrays to eliminate hot-loop allocation churn while keeping:
  - the function signature pure,
  - all domain invariants intact,
  - zero mutable aliases escaping to callers (freeze, return immutable/read-only collections, or copy at the boundary).
- Prefer zero-copy immutable views/slices over repeated substring or subarray cloning.
- Note: Local mutability is one valuable, principle-preserving technique—not a universal requirement. Always weigh it against clearer Tier 1–3 fixes first.

### Tier 5 — Isolated low-level or target-specific fast paths (highest evidence bar)

- Specialized memory layouts, target-conditional fast paths, or unsafe/FFI kernels are justified **only** when:
  1. Tiers 1–4 cannot meet the target budget on a measured hot path,
  2. the speedup is large and reproducibly measured on realistic workloads,
  3. the fast path is strictly encapsulated behind a clean, pure interface with documented invariants and safety/removal conditions,
  4. differential or property-based tests prove behavioral equivalence against the clear reference semantics, and
  5. `performance-reviewer` evaluates the tradeoff against the module's design principles.

---

## 3. Post-tuning verification protocol

Every tuning change must prove **both** behavioral equivalence and real performance improvement:

1. **Behavioral correctness first:** Run the applicable verification roles from `.agents/factory/profile.md` (`format-check`, `type-check`, `unit-tests`, `property-laws`, `acceptance-tests`, `lint`, `validate`). Never weaken a test, domain invariant, or error check to make code faster.
2. **Identical before/after comparison:** Run the exact baseline command and workload on both the base commit and the tuned revision. Present a side-by-side table showing `Before`, `After`, `Delta`, and `% Change`.
3. **Cross-target sanity check:** For multi-target libraries or apps, verify that an optimization tuned for one target (such as Native or JVM) does not materially regress another required target (such as Wasm or JS).
4. **Guard against regressions:** When a bottleneck came from a subtle algorithmic or caching bug, add a focused deterministic regression test (such as operation-count assertions, bounded-payload checks, or scaling invariant checks) that stays stable across noisy CI hardware.
5. **Hand off design tradeoffs:** If the optimization touches Tier 4 (non-trivial internal complexity) or Tier 5 (escape hatches, new caches, or cross-module structural changes), request an independent `performance-reviewer` pass before merge.
