# Design

## Context

See [proposal.md](proposal.md) for motivation. Mission Control's software factory already separates:

1. **Language-neutral shared core skills** under `.agents/skills/<skill>/` (with progressive-disclosure `references/` files), kept free of MoonBit commands and Mission Control-specific frontmatter so `mission-control-tools factory install` ships them cleanly to repositories in any language (MoonBit, Scala 3/Kyo, TypeScript, and custom profiles).
2. **Language profiles and local overrides** at `.agents/factory/profile.md` (which defines the 14 standard verification/build command roles) and `.agents/factory/local.md` (which supplies repository-specific benchmark harnesses such as Mission Control's `mise run bench:server` and hot paths).
3. **Cross-tool agent and skill routing** verified mechanically by `checks/baseline/agent-routing/check.mbtx` across nine supported tools (Claude Code, Codex, Cursor, GitHub Copilot, Antigravity, Gemini CLI, Grok Build, OpenCode, and Muse).
4. **Graded 0–100 scoring (`A`–`F`)** established by `openspec/specs/okf/scoring/spec.md`, `openspec/specs/tooling/dry-assessment/spec.md`, and `user-docs`, where scores express degrees, report the lowest component alongside the composite mean, and distinguish measured evidence from unassessed gaps rather than reducing nuanced engineering quality to binary pass/fail verdicts.

## Goals / Non-Goals

**Goals:**

- Deliver two distinct, complementary sibling roles with clear boundaries:
  - `performance-auditor`: finds, measures, grades, and eliminates bottlenecks, performance traps, and hot spots across products, services, components, libraries, and code (supporting both audit-only and audit-and-tune modes).
  - `performance-reviewer`: performs independent, read-only performance reviews that weigh performance needs and measured evidence against module, component, and project design principles.
- Keep both skills 100% language-neutral so they ship in the `mission-control-tools` factory bundle and work across every language profile without modification.
- Use one shared 0–100 (`A`–`F`) multi-dimensional scoring rubric with degree-scaled deductions and explicit coverage reporting so both roles speak the same graded vocabulary without duplicating rubric rules.

**Non-Goals:**

- Replacing `code-review` (standards/domain modeling) or `adversarial-review` (falsifying claims/designs); performance roles cross-reference those skills rather than repeating their checklists.
- Hardcoding language-specific profiling commands or Mission Control benchmark scripts into the canonical skills (those belong in `.agents/factory/local.md` or language profiles).
- Treating any single implementation trick (such as local mutability) as mandatory dogma; optimization patterns serve as concrete illustrations weighed against each module's documented principles.

## Decisions

### PERF-1. Two sibling skills with distinct authority and shared scoring

Separate auditing/tuning from independent review:

```mermaid
flowchart LR
  Code["Codebase, Service, or Diff"] --> Auditor["performance-auditor (audit & tune)"]
  Code --> Reviewer["performance-reviewer (read-only review)"]
  Auditor --> Rubric["Shared 0-100 Rubric (A-F, 5 dimensions)"]
  Reviewer --> Rubric
  Auditor --> Taxonomy["Bottleneck Taxonomy & Profiling Guide"]
  Reviewer --> Tradeoffs["Performance-vs-Design Tradeoff Evaluation"]
  Auditor -. "non-trivial design tradeoff" .-> Reviewer
  Reviewer -. "severe bottleneck needs tuning" .-> Auditor
```

- `.agents/skills/performance-auditor/SKILL.md` owns:
  - `references/bottleneck-taxonomy.md`
  - `references/profiling-and-tuning.md`
  - `references/scoring-rubric.md`
- `.agents/skills/performance-reviewer/SKILL.md` owns:
  - `references/tradeoff-evaluation.md`
  - Links directly to `../performance-auditor/references/scoring-rubric.md` and `../performance-auditor/references/bottleneck-taxonomy.md` so the rubric and trap catalog have a single source of truth.

Agent tool permissions reflect the authority split:

- `performance-auditor` wrappers grant read, search, edit/write, and command execution so the auditor can run benchmarks/profilers and apply targeted fixes when asked to tune (while supporting read-only audit runs when asked only to diagnose).
- `performance-reviewer` wrappers omit write/edit tools and allow read-only inspection and measurement replay (`readonly: true` in Cursor, `write: false` / `edit: false` / `bash: true` in OpenCode, `Read, Grep, Glob, Bash` in Claude Code, `["read", "search", "execute"]` in GitHub Copilot, aligning with `adversarial-reviewer`), paired with explicit instructions never to edit files, push, or mutate trackers.

Alternative considered: one combined `performance` skill with an audit mode and a review mode. Rejected because the user explicitly requested two sibling agents/skills with distinct focus, and separating tool permissions enforces independent read-only reviews (matching `code-reviewer` and `adversarial-reviewer`).

### PERF-2. Five-dimension 0–100 graded rubric (`A`–`F`) with degree-scaled deductions

To avoid binary pass/fail judgments, both skills grade performance work on five dimensions using Mission Control's canonical scoring formula (`openspec/specs/okf/scoring/spec.md`) and grade bands (`A` >= 90, `B` >= 80, `C` >= 70, `D` >= 60, `F` < 60):

| Dimension ID | Dimension | What it measures |
| --- | --- | --- |
| `algorithmic-scaling` | Algorithmic & Scaling Health | Asymptotic complexity on hot paths, scaling behavior with input size, redundant work |
| `memory-resources` | Memory, Allocation & Resource Efficiency | Allocation churn, copies, payload/bundle footprint, bounded caches and resource lifecycle |
| `io-concurrency` | I/O, Boundary & Concurrency Efficiency | Batching vs. N+1 amplification, serialization, blocking/polling, contention, cross-target impact |
| `evidence-rigor` | Measurement & Evidence Rigor | Reproducible baselines, before/after deltas, workload realism, explicit coverage of unmeasured paths |
| `design-alignment` | Design Principle Alignment & Proportionality | Faithfulness to module design principles, encapsulation of performance tricks, complexity proportional to measured gain |

Scoring rules:

- Each applicable dimension starts at `100` and subtracts degree-scaled deductions (`0` up to each rule's max weight depending on hot-path criticality, scale sensitivity, and blast radius), floored at `0`.
- Dimensions that genuinely do not apply to the target (for example, `io-concurrency` on a pure numeric helper with zero I/O or concurrency) are marked `Not applicable (unscored)` and excluded from the mean so unscored dimensions never inflate the score. When `0` dimensions apply, the target is `Unscored (no applicable dimensions)` with no composite mean.
- The **composite score** is the arithmetic mean of scored dimensions rounded half-away-from-zero to two decimal places, always reported alongside the **lowest-scoring dimension** so strong scores in other dimensions cannot mask a weak dimension.
- **Exact half-open grade bands** (matching `openspec/specs/okf/scoring/spec.md`):
  - `A`: `score >= 90`
  - `B`: `80 <= score < 90`
  - `C`: `70 <= score < 80`
  - `D`: `60 <= score < 70`
  - `F`: `score < 60`
- **Incomplete coverage rule:** Each finding and dimension records its evidence tier (`Measured`, `Static-Verified`, or `Unassessed`). When a runtime-sensitive hot path lacks runtime measurement, the report marks `Coverage: Partial (static-only)` and deducts under `evidence-rigor` instead of awarding full confidence.
- **Graded dispositions** (separate from the numeric letter grade so an unresolved `P0` blocker cannot be masked by a high average, while the numeric score and grade remain honest):
  - **Strong / Ready** (Composite Grade `A`, lowest dimension `>= 80`, and zero unresolved `P0` blockers)
  - **Solid / Ship with optional follow-ups** (Composite Grade `B`, or Grade `A` with lowest dimension `< 80`, and zero unresolved `P0` blockers)
  - **Conditional / Targeted follow-up needed** (Composite Grade `C` and zero unresolved `P0` blockers)
  - **At Risk / Rework recommended** (Composite Grade `D` and zero unresolved `P0` blockers)
  - **Critical / Block until resolved** (Composite Grade `F`, OR any unresolved `P0` blocker regardless of numeric grade)
  - **Unscored (no applicable dimensions)** (`0` applicable dimensions)

### PERF-3. Principled pragmatism for performance-vs-design tradeoffs

`performance-reviewer` reads the repository's own authoritative design rules (`CODING_STANDARDS.md`, `AGENTS.md`, `.agents/factory/profile.md`, `.agents/factory/local.md`, and local module guides) before judging any tradeoff. Its reference `references/tradeoff-evaluation.md`:

- Evaluates tension across four axes: hot-path criticality & measured magnitude, blast radius on design principles, availability of principle-preserving alternatives, and reversibility/verification (property laws and regression tests).
- Presents **illustrative patterns** — including encapsulated local mutability inside a pure functional API (keeping external immutability and invariants intact), algorithmic/data-structure improvements, parse-once boundary typing, imperative-shell batching/incremental caching, zero-copy views, and tightly isolated escape hatches — explicitly framed as concrete examples rather than untouchable touchstones.
- Provides a **Performance-vs-Design Balance Matrix** pairing Performance Health grades (`A`–`F`) against Design Alignment grades (`A`–`F`) so reviewers communicate exact degrees of tradeoff.

### PERF-4. Language-neutral factory bundle embedding and Mission Control local guidance

Both skills stay completely free of MoonBit commands (`moon`, `moonx`, `.mbtx`) and Mission Control-specific frontmatter descriptions so `scripts/tools-bundles.mbtx` embeds them directly from `.agents/skills/performance-auditor` and `.agents/skills/performance-reviewer` into `apps/tools/factory_bundle/content.generated.mbt`.

- Both skills map build and verification actions exclusively to the existing 14 standard command roles in `.agents/factory/profile.md` (`format`, `format-check`, `type-check`, `lint`, `validate`, `unit-tests`, `filtered-tests`, `property-laws`, `acceptance-tests`, `build`, `full-check`, `wave-gate`, `clean-build`, `contracts-and-proofs`) without inventing unmapped profile role names.
- Benchmark and profiling harnesses are discovered from `.agents/factory/local.md` or the repository's own build/task configuration (with explicit `Coverage: Partial (static-only)` fallback when no runtime harness exists).
- `apps/tools/factory_bundle/skill_text_wbtest.mbt` enforces zero MoonBit commands, neutral frontmatter, valid relative links/anchors across all bundled skills and `SOFTWARE_FACTORY.template.md`, and wrapper parity across all six wrapper agents (`claude`, `cursor`, `github-copilot`, `gemini`, `grok`, `opencode`).
- Mission Control's own performance harness (`mise run bench:server [-- native|wasm] [--json]`, 10 server analysis phase timings and 7 workspace-problems metrics) and hot paths live in `.agents/factory/local.md`, keeping the core skills portable while giving Mission Control agents concrete local commands.

## Adversarial Review Record

An independent adversarial review ran on this proposal, design, delta specs, and task list prior to implementation (subagent `70519388-a3d1-4730-818b-54b6d6b61fcd`, verdict: **holds with conditions**). All six findings were resolved before implementation:

- **P1 (`apps/tools` target):** Replaced unsupported `--target js` with `--target wasm` alongside `--target native` in `tasks.md` Task 4.2.
- **P1 (`dictionary audit`, `scripts/versions.mbtx`, and `mise run checks`):** Updated `tasks.md` Task 5.1 with explicit `dictionary audit` paths, `scripts/versions.mbtx` tests, and `mise run checks` / `lint` / `validate`.
- **P1 (Rubric grade bands, `P0` disposition, and 0-dimension rule):** Updated PERF-2 and `specs/tooling/performance-engineering/spec.md` to use exact half-open grade bands (`A: >= 90`, `B: [80, 90)`, `C: [70, 80)`, `D: [60, 70)`, `F: < 60`), separate `P0` blocking disposition from the numeric letter grade, and mark `0` applicable dimensions as `Unscored`.
- **P2 (Profile command roles vs local benchmark harnesses):** Clarified in PERF-4 and `specs/tooling/performance-engineering/spec.md` that skills use only the existing 14 `.agents/factory/profile.md` roles and discover benchmark harnesses from `.agents/factory/local.md` or repo build/task config.
- **P2 (`performance-reviewer` tool permissions):** Aligned GitHub Copilot `performance-reviewer.agent.md` to `["read", "search", "execute"]` (matching `adversarial-reviewer`) and documented read-only enforcement accurately in PERF-1.
- **P3 (`factory-language-profiles` `## Purpose`):** Added direct update of `openspec/specs/tooling/factory-language-profiles/spec.md` `## Purpose` to Task 4.1 so post-archive text matches the eight bundled skills.

## Code Review Record

An independent read-only code review ran on the completed implementation (subagent `8dcabf80-4430-4fc9-8b85-9c6981c40175`; zero P0/P1 findings, two P2 findings, two P3 items). All findings were resolved and re-verified:

- **P2 (Performance-vs-Design Balance Matrix completeness):** Added the missing `C × D–F` and `D–F × C` cells to `.agents/skills/performance-reviewer/references/tradeoff-evaluation.md` so all 9 grid combinations are covered.
- **P2 (`apps/tools/README.md` migration/upgrade steps):** Updated lines 803 and 810–811 to list all eight bundled factory skills including `performance-auditor` and `performance-reviewer`.
- **P3 (Disposition label/condition parity):** Aligned disposition names, `lowest dimension >= 80` rule, and `Unscored` handling verbatim across `design.md` and `.agents/skills/performance-auditor/references/scoring-rubric.md`.
- **P3 (Unintended diffs check):** Verified via `git status --short` that `apps/web/chrome/problems_wbtest.mbt`, `moon.work`, and `apps/desktop-host/moon.work` have zero uncommitted changes.

## Risks / Trade-offs

- [Bundle growth in `mission-control-tools` changes expected skill count from 6 to 8] → Update `scripts/tools-bundles.mbtx`, `scripts/versions.mbtx`, `apps/tools/factory_bundle/skill_text_wbtest.mbt`, `apps/tools/consumer_skill_scenarios_wbtest.mbt`, `apps/tools/factory_bundle/files/skills/mission-control/SKILL.md`, `apps/tools/README.md`, `tests/bundle-fixtures/factory/`, and the corresponding OpenSpec delta specs in the same change; verify with `mise run validate:tools-bundles`, `mise run factory:bundle:check`, `mise run test:scripts`, and `apps/tools` tests.
- [Subjective rubric weights could feel arbitrary if applied mechanically] → Anchor every deduction to explicit hot-path criticality, degree guidance, and required evidence (`path:line` or measured command output), and report dimension scores + lowest dimension + coverage status so reviewers and owners can inspect every deduction transparently.
- [Overlap with `code-review` or `adversarial-review` could create duplicate feedback] → State explicit boundaries in all three skills: `performance-auditor` hunts/measures/tunes bottlenecks, `performance-reviewer` reviews performance-vs-design tradeoffs, `code-review` enforces coding standards/domain types, and `adversarial-review` falsifies claims.

## Migration Plan

1. Author the OpenSpec change and run an independent adversarial review before implementation.
2. Add the canonical skills, references, cross-tool agent and skill wrappers, and progressive guidance in `AGENTS.md`, `SOFTWARE_FACTORY.md`, `.agents/skills/code-review/SKILL.md`, and `.agents/factory/local.md`.
3. Register both skills in `scripts/tools-bundles.mbtx`, `scripts/versions.mbtx`, `apps/tools/factory_bundle/`, `apps/tools/README.md`, and regenerate `apps/tools/factory_bundle/content.generated.mbt` and `tests/bundle-fixtures/factory/`.
4. Verify with `openspec validate --all --strict`, `tests/okf-openspec-acceptance`, `checks/baseline/agent-routing`, `mise run validate:tools-bundles`, `mise run factory:bundle:check`, `apps/tools` tests, `mise run test:scripts`, and `dictionary audit`.
5. Complete an independent code review before finishing.
