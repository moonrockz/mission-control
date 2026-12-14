# Proposal

## Why

The software factory has dedicated skills and agents for code review, adversarial review, testing, UI design, delivery convergence, and user documentation, but it has no dedicated method for performance engineering. Without a performance auditor, avoidable bottlenecks, scaling traps, allocation churn, and I/O hot spots accumulate across products, services, components, and libraries. Without an independent sibling performance reviewer, tuning changes risk either going unmeasured or eroding core module design principles (such as functional core purity and boundary immutability) through binary pass/fail judgments instead of graded tradeoffs.

Adding a language-neutral `performance-auditor` skill and agent alongside a sibling read-only `performance-reviewer` skill and agent—both grounded in a shared 0–100 graded rubric (`A`–`F`)—equips Mission Control and consumer repositories with progressive-disclosure performance auditing, principled tuning, and nuanced performance reviews.

## What Changes

- Add a canonical, language-neutral progressive-disclosure `performance-auditor` skill at `.agents/skills/performance-auditor/SKILL.md` with on-demand references under `.agents/skills/performance-auditor/references/`:
  - `bottleneck-taxonomy.md`: catalog of algorithmic, memory/allocation, I/O/boundary, serialization/payload, UI/rendering/bundle, and concurrency/scheduling traps plus hot-path triage.
  - `profiling-and-tuning.md`: measurement-first baseline workflow, principle-preserving tuning hierarchy, cross-target validation, and before/after verification discipline.
  - `scoring-rubric.md`: shared 0–100 graded rubric (`A` through `F`) across five scored dimensions, degree-scaled weighted deductions, incomplete-coverage rules, and structured audit and review report formats.
- Add a canonical, language-neutral, read-only sibling `performance-reviewer` skill at `.agents/skills/performance-reviewer/SKILL.md` with on-demand reference `.agents/skills/performance-reviewer/references/tradeoff-evaluation.md` covering principled pragmatism, performance-vs-design balance, illustrative principle-preserving patterns (such as encapsulated local mutability preserving external immutability, algorithmic uplift, boundary batching, and zero-copy views as examples rather than rigid dogma), and a graded Performance-vs-Design Balance Matrix.
- Register thin `performance-auditor` and `performance-reviewer` agent wrappers and per-tool skill wrappers across all nine supported agent tools (`.claude/`, `.codex/`, `.cursor/`, `.github/`, `.gemini/`, `.grok/`, `.opencode/`, Antigravity, and Muse), pointing only to the canonical skills.
- Update progressive guidance across `AGENTS.md` (`Read on demand` and both nine-tool routing tables), `SOFTWARE_FACTORY.md` (`Parts` and `Stages of a change`), `.agents/skills/code-review/SKILL.md`, and `.agents/factory/local.md` (documenting Mission Control's `mise run bench:server` harness and hot paths).
- Embed both language-neutral core skills in the `mission-control-tools` factory bundle (`scripts/tools-bundles.mbtx`, `scripts/versions.mbtx`, `apps/tools/factory_bundle/`, `apps/tools/consumer_skill_scenarios_wbtest.mbt`, `apps/tools/factory_bundle/files/skills/mission-control/SKILL.md`, `apps/tools/factory_bundle/files/templates/SOFTWARE_FACTORY.template.md`, `apps/tools/README.md`, and `tests/bundle-fixtures/factory/`).

Out of scope:

- Adding a new standalone executable benchmark binary or changing CI merge gates to block on performance scores.
- Modifying runtime behavior of `pkgs/` libraries, `apps/cli`, `apps/web`, or `apps/server`.
- Bumping or releasing a new `mission-control-tools` version (the bundle updates land in source; release preparation follows the standard release process).

## Capabilities

### New Capabilities

- `tooling/performance-engineering`: Canonical progressive-disclosure `performance-auditor` and `performance-reviewer` skills, cross-tool agent and skill routing, shared 0–100 (`A`–`F`) graded scoring rubric, incomplete-coverage reporting, and performance-vs-design principle evaluation.

### Modified Capabilities

- `tooling/factory-language-profiles`: Include `performance-auditor` and `performance-reviewer` among the language-neutral shared core skills embedded from `.agents/skills/` into the factory bundle.
- `tools/consumer-skill`: Reflect the eight bundled factory skills (adding `performance-auditor` and `performance-reviewer`) in the consumer skill and bundle requirements.
- `tools/factory-bundle`: Reflect that `mission-control-tools factory install` writes all eight bundled factory skills.

## Tracking

Work branch: `t3/performance-auditor-reviewer`.

## Impact

- Published modules affected: `apps/tools` (`moonrockz/mission-control-tools`, embedded factory bundle and tests). No other published module under `pkgs/` or `apps/` changes.
- Files added or updated: `.agents/skills/performance-auditor/`, `.agents/skills/performance-reviewer/`, `.agents/skills/code-review/SKILL.md`, `.agents/factory/local.md`, `AGENTS.md`, `SOFTWARE_FACTORY.md`, per-tool agent and skill wrappers across `.claude/`, `.codex/`, `.cursor/`, `.github/`, `.gemini/`, `.grok/`, and `.opencode/`, `scripts/tools-bundles.mbtx`, `scripts/versions.mbtx`, `apps/tools/factory_bundle/`, `apps/tools/consumer_skill_scenarios_wbtest.mbt`, `apps/tools/README.md`, and `tests/bundle-fixtures/factory/`.
