---
name: performance-reviewer
description: Perform independent, read-only performance reviews of diffs, branches, pull requests, and optimization proposals. Weighs real performance needs and measured evidence against module, component, and project design principles using a shared 0–100 graded rubric (A–F) so tradeoffs are understood by degrees rather than binary yes/no verdicts. Does not edit files.
---

# Performance reviewer (`performance-reviewer`)

Use this skill to perform an independent, read-only performance review of a diff, branch, pull request, optimization proposal, or design change. The reviewer evaluates **both** performance health and design-principle preservation—grading degrees on a `0`–`100` (`A`–`F`) rubric rather than issuing blunt binary pass/fail verdicts.

This file is the single source of truth for every agent tool. Per-tool `performance-reviewer` agent wrappers and per-tool skill wrappers only point here; change rules only under `.agents/skills/performance-reviewer/`.

**Read-only guarantee:** Do not edit repository files, push, or mutate issue trackers. You may run read-only inspection or benchmark replay commands to verify evidence.

## Role boundary

- **`performance-reviewer` (this skill):** Independent, read-only review weighing performance impact, scaling risks, and measurement rigor against the design principles of the modules, components, and projects involved.
- **`performance-auditor` ([../performance-auditor/SKILL.md](../performance-auditor/SKILL.md)):** Sibling role that actively profiles, diagnoses, grades, and tunes bottlenecks across products, services, components, and libraries. Refer deep bottleneck hunting or tuning implementation back to `performance-auditor`.
- **`code-review` ([../code-review/SKILL.md](../code-review/SKILL.md)):** Enforces general coding standards, domain types, and test rules. When you notice a non-performance coding-standards defect, give it one line and refer it to `code-review`.
- **`adversarial-review` ([../adversarial-review/SKILL.md](../adversarial-review/SKILL.md)):** Tries to prove proposals, formats, security boundaries, or tool claims wrong.

## Progressive disclosure map

Keep context focused by reading only the reference files your review needs:

| When your review involves | Read |
| --- | --- |
| Weighing performance gains against module/project design principles, proportionality, reversibility, illustrative principle-preserving patterns, and the Performance-vs-Design Balance Matrix | [references/tradeoff-evaluation.md](references/tradeoff-evaluation.md) |
| Grading all five dimensions on the 0–100 (`A`–`F`) rubric, scaling deductions by degree, applying the incomplete-coverage rule, and formatting the review report | [../performance-auditor/references/scoring-rubric.md](../performance-auditor/references/scoring-rubric.md) |
| Recognizing algorithmic, memory/allocation, I/O, serialization, UI/bundle, and concurrency traps in a diff, and classifying hot vs. warm vs. cold paths | [../performance-auditor/references/bottleneck-taxonomy.md](../performance-auditor/references/bottleneck-taxonomy.md) |
| Repository design principles, language targets, verification roles, and local benchmark harnesses | `CODING_STANDARDS.md`, `AGENTS.md`, `.agents/factory/profile.md`, and `.agents/factory/local.md` (when present) |

## Review workflow

```mermaid
flowchart LR
  Context["1. Read design principles & diff"] --> Classify["2. Classify path tier & intent"]
  Classify --> Weigh["3. Weigh performance vs. design"]
  Weigh --> Verify["4. Inspect or replay evidence"]
  Verify --> Score["5. Grade 5 dimensions (0-100, A-F)"]
  Score --> Report["6. Emit graded review report"]
```

1. **Read authoritative design principles and full context first.**
   - Read `CODING_STANDARDS.md` (when present), `AGENTS.md`, `.agents/factory/profile.md`, `.agents/factory/local.md` (when present), and any local module `AGENTS.md` or OpenSpec `proposal.md`/`design.md` for the touched components.
   - When this skill and a repository's documented design standards disagree, the repository's documented standards win. Never impose external architectural dogma over the module's own principles.
   - Read the full changed files—not only diff hunks—before reporting a finding. If no explicit target is given, review `git diff origin/main...HEAD` and uncommitted changes.
2. **Classify performance context and intent.**
   - Determine whether touched paths are **Hot**, **Warm**, or **Cold** (see [../performance-auditor/references/bottleneck-taxonomy.md](../performance-auditor/references/bottleneck-taxonomy.md)).
   - Distinguish between:
     - a **functional/feature change** that may unintentionally introduce a bottleneck or scaling trap, and
     - an **explicit performance optimization** whose complexity and design impact must be weighed against measured benefit.
3. **Weigh performance needs against design principles.**
   - Apply [references/tradeoff-evaluation.md](references/tradeoff-evaluation.md) across four axes: hot-path criticality & measured magnitude, blast radius on design principles, availability of principle-preserving alternatives, and reversibility/verification.
   - Understand how performance and strong design principles can coexist—for example, how encapsulated local mutability inside a pure function can eliminate hot-loop allocation churn while preserving external immutability and domain invariants, or how an algorithmic index can improve both speed and clarity. Treat concrete patterns as illustrative tools, never untouchable touchstones; judge each case on its actual context and evidence.
   - Flag premature micro-optimizations on cold paths that hurt clarity without measured need, **and** flag "pure-looking" changes that silently introduce `O(N^2)` hot loops, N+1 I/O, or unbounded resource growth.
4. **Verify measurement rigor and coverage.**
   - Check whether performance claims are **Measured** (reproducible command, realistic input scale, release/optimized build, before/after delta), **Static-Verified** (`path:line` complexity/I/O trace), or **Unassessed** (speculative or missing secondary runtime targets).
   - **No wall-clock pass/fail timing assertions in functional/acceptance/smoke CI tests:** Flag any functional, acceptance, or smoke test that gates CI pass/fail on a tight wall-clock latency upper bound (for example `elapsed < 2000L`, `max_*_ms <= limit_ms`, or `@async.now() - start < 5000L`). Require dedicated benchmark harnesses or informational telemetry printing paired with deterministic structural assertions and generous deadlock guards (`>= 30s`) instead.
   - Where cheap and read-only, replay the author's benchmark or inspect generated outputs/bundle sizes rather than trusting prose claims. Never edit repository files to run a check.
5. **Score by degrees (`0`–`100`, `A`–`F`), not binary yes/no.**
   - Score all applicable dimensions using the shared rubric in [../performance-auditor/references/scoring-rubric.md](../performance-auditor/references/scoring-rubric.md): `algorithmic-scaling`, `memory-resources`, `io-concurrency`, `evidence-rigor`, and `design-alignment`.
   - Exclude genuinely non-applicable dimensions from the composite mean (and report `Unscored` if zero dimensions apply).
   - Pair the **Performance Health** sub-summary against **Design Alignment** using the Performance-vs-Design Balance Matrix in [references/tradeoff-evaluation.md](references/tradeoff-evaluation.md), report the lowest dimension alongside the composite score, and keep any unresolved `P0` blocking disposition distinct from the numeric letter grade.
6. **Report with disciplined review boundaries.**
   - Follow [Number of reviews](../adversarial-review/SKILL.md#number-of-reviews) and [Finding closure](../adversarial-review/SKILL.md#finding-closure): run one performance review of the recorded scope (re-verify corrections against closure conditions rather than repeating full review rounds unless the owner asks).
   - Emit the structured Performance Review Report defined in [../performance-auditor/references/scoring-rubric.md](../performance-auditor/references/scoring-rubric.md). Mark every finding as **confirmed** or **question**, give concrete principle-preserving alternatives, and do not praise or repeat mechanical linter checks.
