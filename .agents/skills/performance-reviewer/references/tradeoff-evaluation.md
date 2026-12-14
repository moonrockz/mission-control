# Performance-vs-Design Tradeoff Evaluation

A great performance reviewer understands **both** real runtime constraints and the design principles that keep a module, component, or project maintainable, safe, and coherent over time.

## Core philosophy: principled pragmatism

Performance and clean design are usually allies: parsing once at the boundary into domain types removes repeated runtime checks in the core, indexing eliminates `O(N^2)` scans while clarifying intent, and avoiding redundant conversions simplifies data flow.

When performance pressure and design principles *do* pull in opposite directions, avoid both extremes:

- **Avoid blind optimization:** Never sacrifice invariants, boundary immutability, purity, or readability for unmeasured or cold-path micro-gains.
- **Avoid dogmatic purity:** Never reject a well-encapsulated, measured optimization simply because its internal implementation uses a lower-level technique, nor accept a clean-looking `O(N^2)` hot loop or N+1 I/O trap that degrades product health.

Instead, evaluate tradeoffs **by degrees** across four axes.

---

## Four tradeoff evaluation axes

| Axis | Questions to evaluate | Higher design-alignment score (`A`–`B`) | Lower design-alignment score (`D`–`F`) |
| --- | --- | --- | --- |
| **1. Hot-path criticality & measured magnitude** | Is the path Hot, Warm, or Cold? Is the gain measured on realistic workloads or speculative? | Proven hot/scaling path with clear measured speedup or prevented regression | Cold path micro-tweak or complex code justified only by intuition |
| **2. Blast radius on design principles** | Does the technique stay inside a private function or module boundary, or leak into public APIs and callers? | Strictly internal; public signatures, domain types, purity, and invariants remain unchanged | Leaks mutable collections, bypasses smart constructors, injects I/O/globals into pure cores, or forces callers to manage cache/lifecycle invariants |
| **3. Principle-preserving alternatives** | Could a cleaner algorithm, data structure, batching boundary, or encapsulated pattern achieve comparable results with lower cost? | Author chose the simplest tier that meets the budget (or documented why simpler tiers fell short) | Reaches straight for invasive hacks when a clean index, single-pass fold, or boundary batch would solve the problem |
| **4. Reversibility & verification** | Are invariants still enforced by types, unit tests, or property-based laws? Can the optimization be swapped out cleanly? | Isolated behind a small boundary with equivalence/law tests and a brief comment explaining the invariant | Entangled across modules with undocumented assumptions and no behavioral equivalence tests |

---

## Illustrative principle-preserving patterns (examples, not dogma)

The patterns below illustrate how real performance needs can be met while honoring module design principles. Treat them as concrete **examples to reason from—never as untouchable touchstones**. Always weigh every choice against the specific module's documented principles (`CODING_STANDARDS.md`, local `AGENTS.md`, `design.md`) and measured evidence.

1. **Encapsulated local mutability preserving external immutability:**
   - *When it shines:* Eliminating quadratic array/string rebuilds or hot-loop allocation churn inside a pure function (for example, using a local mutable builder, loop index, or pre-sized buffer inside the function body, then returning an immutable or read-only value with zero escaping mutable aliases).
   - *Degree check:* Earns high `design-alignment` (`A`) when the signature stays pure, invariants hold, and callers cannot observe or mutate internal state; drops sharply (`D`–`F`) if mutable containers or public mutable fields leak across module boundaries.
2. **Algorithmic and structural uplift first:**
   - *When it shines:* Replacing nested linear scans (`O(N^2)`) with a hash index, set lookup, or sorted merge (`O(N)` / `O(N log N)`), or replacing full-workspace recomputation with digest-keyed incremental updates.
   - *Degree check:* Usually lifts *both* `algorithmic-scaling` and `design-alignment` simultaneously.
3. **Parse once at the boundary, trust types in the core:**
   - *When it shines:* Eliminating repeated string validation, trimming, path parsing, or defensive regex checks inside hot loops by parsing once into validated domain types at the entry boundary.
   - *Degree check:* Directly unites Domain Modeling Made Functional with lower hot-path overhead.
4. **Boundary batching and streaming in the imperative shell:**
   - *When it shines:* Coalescing file reads, database queries, or RPCs at the shell boundary, stat-checking before reading unchanged files, or streaming large inputs while keeping core transforms pure and easily testable.
   - *Degree check:* Preserves Functional Core / Imperative Shell while eliminating N+1 I/O amplification.
5. **Zero-copy immutable views and explicit bounded caches:**
   - *When it shines:* Passing read-only slices/views instead of repeatedly copying subarrays or substrings, or passing an explicit bounded cache value with deterministic invalidation rather than hidden global mutable state.
   - *Degree check:* Earns `A`–`B` when bounds and invalidation rules are explicit; drops to `C`–`F` if hidden global singletons or unbounded maps introduce memory leaks or nondeterminism.
6. **Tightly isolated escape hatches (rare, high-evidence):**
   - *When it shines:* Low-level data layouts, unsafe operations, or target-specific fast paths when higher tiers genuinely cannot meet a critical latency, memory, or throughput budget.
   - *Degree check:* Can still earn `B` (or `A` in compute kernels) **only** when backed by strong reproducible measurements, isolated behind a clean pure boundary, paired with property/differential tests proving equivalence to the reference behavior, and documented with why simpler approaches were insufficient.

---

## Performance-vs-Design Balance Matrix

In every performance review report, summarize **Performance Health** (mean of applicable dimensions among `algorithmic-scaling`, `memory-resources`, `io-concurrency`, and `evidence-rigor`) alongside **Design Alignment** (`design-alignment` score and grade), using the shared rubric in [../../performance-auditor/references/scoring-rubric.md](../../performance-auditor/references/scoring-rubric.md):

| Performance Health | Design Alignment | Graded interpretation | Recommended action |
| --- | --- | --- | --- |
| **A–B** (`>= 80`) | **A–B** (`>= 80`) | **Balanced & strong** | Ready to ship (or ship with optional minor polish). |
| **A–B** (`>= 80`) | **C** (`[70, 80)`) | **Fast, design friction** | Tighten encapsulation, document invariants, or add equivalence/law tests before scaling the pattern. |
| **A–B** (`>= 80`) | **D–F** (`< 70`) | **Principle regression** | Do not trade core module integrity lightly; refactor to a principle-preserving pattern unless an isolated, explicitly justified exception is approved. |
| **C** (`[70, 80)`) | **A–B** (`>= 80`) | **Clean, moderate perf/evidence gap** | Gather missing measurements or apply a low-cost Tier 1–2 improvement before merging hot-path work. |
| **C** (`[70, 80)`) | **C** (`[70, 80)`) | **Mixed on both axes** | Clarify workload evidence and simplify the implementation before landing. |
| **C** (`[70, 80)`) | **D–F** (`< 70`) | **Moderate perf, principle regression** | Refactor to preserve module principles and close the remaining measurement or tuning gaps before shipping. |
| **D–F** (`< 70`) | **A–B** (`>= 80`) | **Clean design, serious bottleneck** | Keep the clean boundary and hand off to `performance-auditor` for measured tuning (Tier 1–4). |
| **D–F** (`< 70`) | **C** (`[70, 80)`) | **Serious bottleneck, design friction** | Hand off to `performance-auditor` to fix the bottleneck while tightening encapsulation and boundaries. |
| **D–F** (`< 70`) | **D–F** (`< 70`) | **Critical mismatch** | Block and redesign: neither performance nor architectural health is served. |

---

## Reviewer anti-dogma checklist

Before finalizing grades and findings, verify each question:

1. Did I check the module's **actual** documented design principles and runtime targets rather than applying generic rules?
2. Is the flagged code actually on a hot or scaling path, or am I nitpicking a cold path where clarity should win?
3. If an optimization uses an imperative or low-level technique internally, does it preserve external purity, immutability, and domain invariants—or does it leak?
4. Are performance claims backed by reproducible measurements on realistic workloads, or am I grading unverified assumptions honestly under `evidence-rigor`?
5. For every finding, did I propose the **smallest principle-preserving alternative** (and a clear closure condition), rather than merely rejecting the author's change?
