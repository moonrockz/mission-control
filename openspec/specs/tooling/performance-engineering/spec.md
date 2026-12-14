# tooling/performance-engineering Specification

## Purpose

Provide two complementary, language-neutral software factory roles—`performance-auditor` and `performance-reviewer`—with progressive-disclosure guidance, cross-tool agent routing, a shared 0–100 (`A`–`F`) graded scoring rubric, and principled performance-vs-design tradeoff evaluation.

## Requirements

### Requirement: Canonical progressive-disclosure performance auditor skill
The repository SHALL provide one canonical, language-neutral `performance-auditor` skill at `.agents/skills/performance-auditor/SKILL.md` that routes agents on demand to focused references for bottleneck taxonomy, profiling and tuning, and the shared 0–100 scoring rubric, using existing `.agents/factory/profile.md` verification roles and local or repository-discovered benchmark harnesses.

#### Scenario: Agent loads performance auditor guidance on demand
- **WHEN** an agent opens `.agents/skills/performance-auditor/SKILL.md` to audit or tune performance
- **THEN** the skill provides a progressive-disclosure map pointing to `references/bottleneck-taxonomy.md`, `references/profiling-and-tuning.md`, `references/scoring-rubric.md`, `../performance-reviewer/SKILL.md`, `.agents/factory/profile.md`, and `.agents/factory/local.md` without inventing unmapped profile command roles

#### Scenario: Auditor supports both audit-only and audit-and-tune workflows
- **WHEN** a user requests a read-only performance audit or a tuning pass
- **THEN** the skill distinguishes audit-only diagnostics from audit-and-tune changes, requires a reproducible baseline or explicit coverage-gap label before tuning, and verifies before/after measurements and tests after tuning

### Requirement: Canonical progressive-disclosure performance reviewer skill
The repository SHALL provide one canonical, language-neutral, read-only `performance-reviewer` skill at `.agents/skills/performance-reviewer/SKILL.md` that evaluates performance needs and risks against module, component, and project design principles without editing files.

#### Scenario: Reviewer weighs performance needs against design principles
- **WHEN** an agent opens `.agents/skills/performance-reviewer/SKILL.md` and `references/tradeoff-evaluation.md`
- **THEN** the guidance directs the reviewer to read the repository's authoritative design principles, evaluate performance-vs-design balance across criticality, encapsulation, alternatives, and reversibility, and cite illustrative patterns (such as encapsulated local mutability preserving boundary immutability) as examples rather than rigid dogma

#### Scenario: Reviewer stays strictly read-only
- **WHEN** an agent runs as `performance-reviewer` on a diff, branch, or optimization proposal
- **THEN** the skill and its per-tool agent wrappers instruct the reviewer not to edit files, push, or mutate trackers, and to report findings with `path:line`, concrete principle-preserving alternatives, and closure checks

### Requirement: Shared graded 0–100 performance scoring rubric
The shared reference `.agents/skills/performance-auditor/references/scoring-rubric.md` SHALL define a 0–100 graded scoring model using exact half-open Mission Control grade bands (`A` >= 90, `B` in [80, 90), `C` in [70, 80), `D` in [60, 70), `F` < 60) across five scored dimensions, separating `P0` blocking disposition from the numeric grade and marking zero applicable dimensions as unscored.

#### Scenario: Degrees replace binary pass/fail verdicts
- **WHEN** either `performance-auditor` or `performance-reviewer` scores a target
- **THEN** the report records per-dimension 0–100 scores and letter grades (`A`–`F`), excludes non-applicable dimensions from the mean (marking `0` applicable dimensions as `Unscored`), reports the composite mean and lowest dimension, and separates an unresolved `P0` blocking disposition from the numeric letter grade

#### Scenario: Unmeasured hot paths cannot receive full measurement credit
- **WHEN** a runtime-sensitive hot path is evaluated without runtime benchmark or profile measurements
- **THEN** the rubric marks coverage as `Partial (static-only)` and applies an `evidence-rigor` deduction rather than claiming full measured confidence

### Requirement: Cross-tool registration and progressive factory guidance
The repository SHALL register `performance-auditor` and `performance-reviewer` agent wrappers and per-tool skill wrappers across all nine supported agent tools as thin pointers to their canonical skills, with routing tables in `AGENTS.md`, entries in `SOFTWARE_FACTORY.md`, cross-references in `.agents/skills/code-review/SKILL.md`, and local benchmark mappings in `.agents/factory/local.md`.

#### Scenario: Every supported agent tool routes to both canonical skills
- **WHEN** `mise run checks` executes the baseline `agent-routing` check
- **THEN** Claude Code, Codex, Cursor, GitHub Copilot, Antigravity, Gemini CLI, Grok Build, OpenCode, and Muse all resolve cleanly to `.agents/skills/performance-auditor/SKILL.md` and `.agents/skills/performance-reviewer/SKILL.md` with zero routing failures

#### Scenario: Factory entry guidance and local overrides stay separated
- **WHEN** an agent reads `AGENTS.md`, `SOFTWARE_FACTORY.md`, and `.agents/factory/local.md`
- **THEN** `AGENTS.md` and `SOFTWARE_FACTORY.md` point to both canonical skills without duplicating rubric rules, and `.agents/factory/local.md` supplies Mission Control's local benchmark harness (`mise run bench:server`) and hot paths
