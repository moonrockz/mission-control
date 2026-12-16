---
name: performance-auditor
description: Audit, measure, grade, and tune performance bottlenecks, algorithmic traps, allocation churn, I/O amplification, UI/bundle bloat, and concurrency hot spots across products, services, components, libraries, and code. Uses a 0–100 graded rubric (A–F) rather than binary pass/fail verdicts and preserves module design principles while tuning.
---

# Performance auditor (`performance-auditor`)

Use this skill to find, measure, grade, and eliminate performance bottlenecks, avoidable hot spots, and scaling traps across products, services, components, libraries, and code.

This file is the single source of truth for every agent tool. Per-tool `performance-auditor` agent wrappers and per-tool skill wrappers only point here; change rules only under `.agents/skills/performance-auditor/`.

## Role boundary

- **`performance-auditor` (this skill):** Diagnoses, measures, grades, and tunes bottlenecks and systemic performance health. Supports both **audit-only mode** (read-only measurement, diagnosis, and scorecard) and **audit-and-tune mode** (diagnose, implement principle-preserving optimizations, and verify before/after deltas).
- **`performance-reviewer` ([../performance-reviewer/SKILL.md](../performance-reviewer/SKILL.md)):** Read-only sibling reviewer that evaluates performance changes and tradeoffs against module, component, and project design principles. Hand off non-trivial design tradeoffs or tuning PRs to `performance-reviewer`.
- **`code-review` ([../code-review/SKILL.md](../code-review/SKILL.md)):** Enforces coding standards, domain types, purity, and test rules. Do not duplicate the code review checklist here.
- **`adversarial-review` ([../adversarial-review/SKILL.md](../adversarial-review/SKILL.md)):** Tries to prove a proposal, design, format, or claim wrong with evidence.

## Progressive disclosure map

Keep context focused by reading only the reference files your task needs:

| When your task involves | Read |
| --- | --- |
| Identifying performance traps across algorithms, memory/allocations, I/O/boundaries, serialization, UI/bundles, or concurrency, and triaging hot vs. cold paths | [references/bottleneck-taxonomy.md](references/bottleneck-taxonomy.md) |
| Establishing reproducible baselines, choosing measurement methodology, applying the principle-preserving tuning hierarchy, and verifying before/after gains | [references/profiling-and-tuning.md](references/profiling-and-tuning.md) |
| Grading performance health on the 0–100 (`A`–`F`) five-dimension rubric, scaling finding deductions by degree, handling incomplete coverage, and formatting the audit report | [references/scoring-rubric.md](references/scoring-rubric.md) |
| Weighing a tuning change against module/project design principles or requesting an independent read-only review | [../performance-reviewer/SKILL.md](../performance-reviewer/SKILL.md) |
| Resolving language build/test/law verification command roles and supported runtime targets | `.agents/factory/profile.md` (and `.agents/factory/local.md` when present) |
| Finding repository-specific benchmark harnesses, target budgets, and known hot paths | `.agents/factory/local.md` (when present) and the repository's build/task config |

## Operating modes

Select the mode that matches the caller's request:

1. **Audit-only mode (read-only):** Measure, inspect code, score all applicable dimensions on the 0–100 rubric, and report prioritized bottlenecks (`P0`–`P3`) with concrete principle-preserving tuning recommendations. Do not edit tracked files.
2. **Audit-and-tune mode:** Complete the baseline audit first, apply the highest-leverage principle-preserving fixes, verify correctness and cross-target behavior through the standard verification roles in `.agents/factory/profile.md` (`unit-tests`, `property-laws`, `acceptance-tests`, `type-check`, `lint`), re-measure under identical conditions, and report both before and after scores and metrics.

## Audit and tuning workflow

```mermaid
flowchart LR
  Scope["1. Scope, workload & budgets"] --> Baseline["2. Measure baseline (or mark coverage gap)"]
  Baseline --> Hunt["3. Hunt traps & hot spots"]
  Hunt --> Grade["4. Grade on 0-100 rubric (A-F)"]
  Grade --> Tune["5. Apply principle-preserving fixes"]
  Tune --> Verify["6. Re-measure, verify tests & targets"]
```

1. **Define scope, workload, and budgets.**
   - Read `AGENTS.md`, `CODING_STANDARDS.md` (when present), `.agents/factory/profile.md`, and `.agents/factory/local.md` (when present) to learn the repository's design principles, required runtime targets, and local benchmark harnesses.
   - Identify the target product, service, component, library, or code path, its realistic workload sizes (`N`, concurrency, payload size, cold vs. warm state), and whether each path is **Hot**, **Warm**, or **Cold** (see [references/bottleneck-taxonomy.md](references/bottleneck-taxonomy.md)).
2. **Establish a reproducible baseline before tuning.**
   - Discover and run existing benchmark or profiling commands from `.agents/factory/local.md` or the repository's build/task configuration (using release/optimized builds, never debug-only timings for production conclusions).
   - If no harness exists, create a minimal isolated reproduction in `.dev/out/` or a temporary directory outside tracked files (never commit scratch harnesses).
   - If runtime measurement is impossible in the current environment, proceed with verified static analysis (`path:line` complexity, allocation, and I/O traces), explicitly mark `Coverage: Partial (static-only)`, and record the gap under `evidence-rigor` rather than guessing numbers.
3. **Hunt bottlenecks systematically.**
   - Inspect full relevant modules—not isolated snippets—against all six trap categories in [references/bottleneck-taxonomy.md](references/bottleneck-taxonomy.md): algorithmic complexity, memory/allocations, I/O/boundaries, serialization/payloads, UI/rendering/bundles, and concurrency/contention.
   - Separate **confirmed bottlenecks** (measured or directly verified at `path:line` on a hot/scaling path) from **hypotheses** (unverified suspicions that need measurement).
4. **Grade performance health by degrees (`0`–`100`, `A`–`F`).**
   - Score every applicable dimension in [references/scoring-rubric.md](references/scoring-rubric.md) (`algorithmic-scaling`, `memory-resources`, `io-concurrency`, `evidence-rigor`, `design-alignment`), excluding genuinely non-applicable dimensions from the composite mean.
   - Apply degree-scaled deductions based on hot-path criticality, scale sensitivity, and blast radius—never a blunt binary pass/fail.
   - Report the composite score, letter grade, lowest-scoring dimension, coverage tier, and graded disposition (keeping any unresolved `P0` blocking disposition distinct from the numeric grade).
5. **Tune with design discipline (audit-and-tune mode only).**
   - Follow the principle-preserving tuning hierarchy in [references/profiling-and-tuning.md](references/profiling-and-tuning.md):
     1. Eliminate unnecessary work (caching by digest/mtime, hoisting invariants, early exit).
     2. Improve algorithms and data structures (`O(N^2)` to `O(N log N)` or `O(N)`).
     3. Reduce I/O, serialization, and boundary round-trips.
     4. Encapsulate local mutability or pre-allocation inside pure implementations while preserving boundary immutability and domain invariants.
     5. Consider low-level or target-specific fast paths only with strong measured justification and tight isolation.
   - Never sacrifice domain invariants, boundary purity, or correctness for an unmeasured micro-optimization. When a fix introduces non-trivial architectural tension, flag it explicitly for `performance-reviewer`.
6. **Re-measure and verify.**
   - Re-run the exact baseline workload on the tuned code and report exact before/after deltas (`ms`, `%`, `bytes`, allocations, bundle size).
   - Verify correctness and cross-target health using the standard command roles in `.agents/factory/profile.md` (`format-check`, `type-check`, `unit-tests`, `property-laws`, `acceptance-tests`, `lint`, `validate`) and check secondary runtime targets so a speedup on one target does not regress another.
   - **No wall-clock pass/fail timing assertions in functional/acceptance/smoke CI tests:** Never embed tight wall-clock latency upper bounds (such as `elapsed < 2000L` or `max_*_ms <= 500L`) as pass/fail assertions in functional, acceptance, or smoke tests that run on shared CI runners. Keep latency measurements in dedicated benchmark harnesses or print them as informational telemetry only; assert deterministic structural invariants (interleaving, bounded pools, typed timeouts) and generous deadlock guards (`>= 30s`) in CI tests.
   - Emit the structured audit report defined in [references/scoring-rubric.md](references/scoring-rubric.md).
