# Performance Scoring Rubric and Report Formats

This file is the single source of truth for graded performance scoring used by both `performance-auditor` and `performance-reviewer`.

## Why graded scoring (degrees, not binary pass/fail)

Performance engineering and architectural balance exist on a spectrum. A binary `fast/slow` or `pass/fail` verdict hides critical distinctions:

- A minor allocation inefficiency on a warm path (`B`, `84`) is very different from an `O(N^2)` hot-path stall (`F`, `42`).
- An optimization that yields an `A` speedup (`95`) while degrading module design principles to a `D` (`62`) must be visible as a nuanced tradeoff rather than collapsed into one opaque boolean.

Both `performance-auditor` and `performance-reviewer` therefore score every applicable dimension on a **0–100 scale** with **letter grades (`A`–`F`)**, degree-scaled deductions, explicit coverage reporting, and a separate blocking disposition for unresolved `P0` defects.

---

## Scoring formula and grade bands

The arithmetic follows the canonical scoring model (`100` base, exact half-open grade bands, and half-away-from-zero rounding on means):

- **Dimension score:** `max(0, 100 - sum of finding deductions attributed to that dimension)`
- **Non-applicable dimensions:** If a dimension genuinely does not apply to the target (for example, `io-concurrency` on a pure math helper with zero I/O or concurrency), mark it `Not applicable (unscored)` and exclude it from the composite mean—never award an unearned `100`.
- **Zero applicable dimensions:** If `0` dimensions apply, report `Unscored (no applicable dimensions)` with no composite score or grade.
- **Composite score:** Arithmetic mean of all scored dimensions, rounded half-away-from-zero to two decimal places.
- **Lowest-dimension callout:** Always report the lowest-scoring dimension alongside the composite score so strong scores in other dimensions cannot mask a weak dimension.

### Exact half-open grade bands

| Grade | Score condition | Meaning |
| --- | --- | --- |
| **A** | `score >= 90` | Strong / Healthy — no material bottlenecks or design-principle regressions |
| **B** | `80 <= score < 90` | Solid — minor inefficiencies, polish items, or small evidence gaps |
| **C** | `70 <= score < 80` | Mixed / Conditional — noticeable hot-spot risk, weak measurement rigor, or nontrivial design friction |
| **D** | `60 <= score < 70` | Degraded / At Risk — significant bottleneck, unverified hot-path claims, or material erosion of module principles |
| **F** | `score < 60` | Critical — severe scaling/resource trap, major unmitigated regression, or severe principle breach |

### Graded dispositions (separate from numeric letter grade)

Keep the numeric composite score and letter grade completely honest even when a single `P0` blocker exists, and report the **Disposition** separately so a high average across other dimensions can never hide a blocker:

| Disposition | Condition | Action guidance |
| --- | --- | --- |
| **Strong / Ready** | Composite Grade `A` and zero unresolved `P0` blockers (and lowest dimension `>= 80`) | Ready to ship; record baseline metrics if helpful |
| **Solid / Ship with optional follow-ups** | Composite Grade `B` (or Grade `A` with lowest dimension `< 80`) and zero unresolved `P0` blockers | Acceptable to ship; track minor polish or follow-up measurements |
| **Conditional / Targeted follow-up needed** | Composite Grade `C` and zero unresolved `P0` blockers | Address targeted bottlenecks, gather missing measurements, or tighten encapsulation before scaling/landing high-traffic paths |
| **At Risk / Rework recommended** | Composite Grade `D` and zero unresolved `P0` blockers | Rework bottleneck or principle-eroding optimization before shipping |
| **Critical / Block until resolved** | Composite Grade `F` **OR** any unresolved `P0` blocker (regardless of numeric composite grade) | Block merge/release until every `P0` closure condition is verified |

---

## Five scored dimensions

| Dimension ID | Dimension | Core question |
| --- | --- | --- |
| `algorithmic-scaling` | **Algorithmic & Scaling Health** | Does work scale cleanly with input size `N` on hot and warm paths without hidden quadratic or redundant loops? |
| `memory-resources` | **Memory, Allocation & Resource Efficiency** | Are allocations, copies, caches, memory bounds, and wire/bundle footprints well controlled? |
| `io-concurrency` | **I/O, Boundary & Concurrency Efficiency** | Are I/O calls batched, serialization minimal, concurrency non-blocking/bounded, and secondary targets healthy? |
| `evidence-rigor` | **Measurement & Evidence Rigor** | Are baselines, deltas, and scaling claims backed by reproducible measurements, with unmeasured paths disclosed honestly? |
| `design-alignment` | **Design Principle Alignment & Proportionality** | Do performance choices preserve module/project design principles, encapsulate low-level tricks cleanly, and justify their complexity? |

---

## Weighted deduction catalog (degree-scaled)

Deductions are **degree-scaled**, not all-or-nothing. Choose a deduction between `1` and `Max Weight` according to degree:

- **Low degree (~25% of max):** Localized warm/cold path, small constant factor, or narrow blast radius.
- **Moderate degree (~50% of max):** Noticeable warm-path impact, partial evidence gap, or moderate encapsulation leak.
- **High degree (~75% of max):** Confirmed hot-path bottleneck, scaling sensitivity, or significant principle erosion.
- **Severe degree (100% of max):** Proven `P0` scaling failure, unbounded resource leak, or severe public-boundary principle breach.

| Rule ID | Dimension | Typical severity | Max weight | Trigger condition |
| --- | --- | --- | --- | --- |
| `perf-asymptotic-hotspot` | `algorithmic-scaling` | `P0`–`P1` | `30` | Superlinear (`O(N^2)`, `O(N*M)`, exponential) or unbounded repeated work on a hot or scaling path |
| `perf-redundant-computation` | `algorithmic-scaling` | `P1`–`P2` | `15` | Repeated parsing, sorting, pattern compilation, or full derived-state recomputation that can be hoisted, memoized, or made incremental |
| `perf-allocation-churn` | `memory-resources` | `P1`–`P2` | `20` | Heavy per-iteration allocations, unnecessary cloning, or quadratic string/buffer copies on a hot path |
| `perf-unbounded-resource` | `memory-resources` | `P0`–`P1` | `25` | Unbounded cache, queue, listener, or memory growth, or missing depth/size/count limits |
| `perf-bundle-payload-bloat` | `memory-resources` | `P1`–`P3` | `15` | Avoidable wire-payload, serialization, or client bundle bloat hurting startup, memory, or transfer |
| `perf-io-amplification` | `io-concurrency` | `P0`–`P1` | `25` | N+1 filesystem/DB/RPC/process calls, unbatched small writes, redundant full-file reads, or blocking I/O on an interactive path |
| `perf-contention-or-polling` | `io-concurrency` | `P0`–`P2` | `20` | Busy-wait polling, coarse lock contention across I/O, head-of-line blocking, or unbounded parallel fan-out |
| `perf-cross-target-regression` | `io-concurrency` | `P1`–`P2` | `15` | Pattern or optimization that materially degrades a required secondary runtime target |
| `perf-unmeasured-optimization` | `evidence-rigor` | `P1`–`P2` | `20` | Performance-motivated complexity introduced without reproducible before/after measurements or concrete hot-path complexity proof |
| `perf-incomplete-measurement` | `evidence-rigor` | `P2`–`P3` | `12` | Debug-only timings, unrealistic tiny inputs, missing tail latency/memory view, or static-only coverage on a runtime-sensitive hot path |
| `perf-principle-violation` | `design-alignment` | `P0`–`P1` | `30` | Optimization breaks core module/project design principles unnecessarily (e.g., leaking mutable aliases across immutable boundaries, bypassing domain invariants, pushing I/O into a pure core) when a principle-preserving alternative exists |
| `perf-disproportionate-complexity` | `design-alignment` | `P1`–`P3` | `18` | Complexity, coupling, or maintenance cost far outweighs the measured or realistic gain (including premature cold-path micro-optimization) |
| `perf-poor-encapsulation` | `design-alignment` | `P2`–`P3` | `12` | Justified low-level optimization (such as local mutability, caching, or a target-specific fast path) leaks across public APIs or callers instead of staying isolated behind a clean boundary |

---

## Incomplete coverage rule

Never award unearned confidence when runtime measurements are missing:

- Mark every dimension with its **Coverage tier**: `Measured`, `Static-Verified`, or `Unassessed`.
- Report overall **Coverage**: `Complete (measured)`, `Partial (static-only)`, or `Partial (missing targets/workloads — name gaps)`.
- When a runtime-sensitive hot path is evaluated without runtime benchmark or profile data, mark `Coverage: Partial (static-only)` and apply a proportionate `perf-incomplete-measurement` deduction (typically `6`–`12` points depending on hot-path criticality) rather than leaving `evidence-rigor` at `100`.

---

## Report formats

### A. Performance audit report (`performance-auditor`)

Use this concise structure for both audit-only and audit-and-tune runs:

1. **Scope & Workload:** Target product/service/component/library, mode (`Audit-only` or `Audit-and-tune`), revision/branch, runtime targets checked, and workload description.
2. **Scorecard Summary:**
   - Markdown table with columns `Dimension`, `Score`, `Grade`, `Coverage`, `Key Deductions` for all five dimensions (or `Not applicable (unscored)` where excluded).
   - Summary line: `Composite: <score> (<grade>) | Lowest: <dimension> (<score>, <grade>) | Unresolved P0s: <n> | Coverage: <status> | Disposition: <disposition>`.
3. **Measurements (Baseline / Before vs. After):** Exact command(s), environment/target/build mode, and numeric table (`Metric`, `Baseline`, `After` if tuned, `Delta`). If static-only, state why runtime measurement did not run.
4. **Prioritized Bottlenecks (`P0` / `P1` / `P2` / `P3`):** Ordered by severity. For each finding give:
   - `path:line`
   - Rule ID, dimension, and degree-scaled point deduction (`-X` of `max`)
   - Status (`confirmed-measured`, `confirmed-static`, or `hypothesis`)
   - Problem and scaling/hot-path impact in 1–2 sentences
   - Concrete principle-preserving fix and expected (or measured) gain
   - Closure condition and verification check
   *(If no bottlenecks are found, state `No performance bottlenecks found.` in one line.)*
5. **Tuning & Verification Summary (audit-and-tune mode only):** Changes applied, tests/laws/target checks passed (using `.agents/factory/profile.md` roles), and any non-trivial tradeoffs referred to `performance-reviewer`.

### B. Performance review report (`performance-reviewer`)

Use this concise, read-only structure for diff, branch, PR, or design reviews:

1. **Scope & Performance Context:** Target diff/PR/proposal, authoritative design principles consulted, hot/warm/cold path classification, and whether the change is a feature/refactor or an explicit performance optimization.
2. **Performance-vs-Design Scorecard:**
   - Five-dimension table (`Dimension`, `Score`, `Grade`, `Coverage`, `Key Deductions`) plus explicit **Performance Health** (mean of applicable performance/evidence dimensions) vs. **Design Alignment** (`design-alignment` score and grade) balance callout (see [../../performance-reviewer/references/tradeoff-evaluation.md](../../performance-reviewer/references/tradeoff-evaluation.md)).
   - Summary line: `Composite: <score> (<grade>) | Lowest: <dimension> (<score>, <grade>) | Unresolved P0s: <n> | Coverage: <status> | Disposition: <disposition>`.
3. **Evidence & Coverage Assessment:** What measurements were provided or replayed, what remains static-only or unassessed (including secondary runtime targets), and whether evidence matches the complexity introduced.
4. **Findings (`P0` / `P1` / `P2` / `P3`):** Ordered by severity. For each finding give:
   - `path:line`
   - Rule ID, dimension, and degree-scaled point deduction (`-X` of `max`)
   - Tag: **confirmed** (inspected code or ran read-only measurement) or **question** (needs author intent or missing measurement)
   - Problem and tradeoff analysis (performance need vs. design principle impact)
   - Concrete principle-preserving alternative (or explicit justification criteria if an escape hatch is warranted)
   - Closure condition and lowest-cost verification check
   *(If no findings exist, state `No performance or tradeoff findings.` in one line.)*
5. **Verdict & Graded Disposition:** State the graded disposition (`Strong / Ready`, `Solid / Ship with optional follow-ups`, `Conditional / Targeted follow-up needed`, `At Risk / Rework recommended`, `Critical / Block until resolved`, or `Unscored (no applicable dimensions)`), list any blocking closure conditions, and note whether a `performance-auditor` deep dive or `code-review` pass is recommended.
