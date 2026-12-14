# Tasks

## 1. Proposal validation and independent adversarial review

- [x] 1.1 Validate `openspec/changes/add-performance-auditor-and-reviewer/` with `openspec validate add-performance-auditor-and-reviewer --strict` and `mise exec -- moon test tests/okf-openspec-acceptance --deny-warn --target js`; complete an independent adversarial review in a separate agent context per `.agents/skills/adversarial-review/SKILL.md` and resolve all findings before implementation.

## 2. Canonical progressive-disclosure skills and shared rubric

- [x] 2.1 Author `.agents/skills/performance-auditor/SKILL.md` and its on-demand references (`references/bottleneck-taxonomy.md`, `references/profiling-and-tuning.md`, `references/scoring-rubric.md`) with language-neutral frontmatter and bodies, zero MoonBit commands, five 0–100 (`A`–`F`) scored dimensions, degree-scaled deductions, and incomplete-coverage rules; verify all relative links resolve.
- [x] 2.2 Author `.agents/skills/performance-reviewer/SKILL.md` and `references/tradeoff-evaluation.md` as a read-only sibling skill weighing performance needs against module/project design principles using illustrative patterns (not rigid dogma), linking directly to the shared rubric and bottleneck taxonomy; verify all relative links resolve.

## 3. Cross-tool agent and skill wrappers and progressive factory guidance

- [x] 3.1 Create thin `performance-auditor` and `performance-reviewer` agent wrappers across `.claude/agents/`, `.codex/agents/`, `.cursor/agents/`, `.github/agents/`, and `.opencode/agents/` (preserving read-only tool permissions on `performance-reviewer`), plus per-tool skill wrappers across `.claude/skills/`, `.cursor/skills/`, `.gemini/skills/`, `.github/skills/`, `.grok/skills/`, and `.opencode/skills/`.
- [x] 3.2 Update `AGENTS.md` (`Read on demand` and both nine-tool routing tables), `SOFTWARE_FACTORY.md` (`Parts` and `Stages of a change`), `.agents/skills/code-review/SKILL.md`, and `.agents/factory/local.md` (adding Mission Control's `mise run bench:server` harness and hot paths); verify `moonx checks/baseline/agent-routing/check.mbtx` passes with zero failures.

## 4. Factory bundle integration, tests, and fixtures

- [x] 4.1 Mount `.agents/skills/performance-auditor` and `.agents/skills/performance-reviewer` in `scripts/tools-bundles.mbtx`, update `scripts/versions.mbtx`, `apps/tools/factory_bundle/files/skills/mission-control/SKILL.md`, `apps/tools/factory_bundle/files/templates/SOFTWARE_FACTORY.template.md`, `apps/tools/README.md`, `apps/tools/factory_bundle/skill_text_wbtest.mbt`, `apps/tools/consumer_skill_scenarios_wbtest.mbt`, and `openspec/specs/tooling/factory-language-profiles/spec.md` (`## Purpose`).
- [x] 4.2 Regenerate `apps/tools/factory_bundle/content.generated.mbt` via `mise run tools:bundles` and refresh `tests/bundle-fixtures/factory/` via `mise run factory:bundle:install`; verify `mise run validate:tools-bundles`, `mise run factory:bundle:check`, `mise exec -- moon test apps/tools apps/tools/factory_bundle --deny-warn --target wasm`, and `--target native` pass.

## 5. Verification and independent code review

- [x] 5.1 Run `mise run lint`, `mise run validate` (including `openspec validate --all --strict`, `tests/okf-openspec-acceptance`, and `mise run checks`), `mise exec -- moon test scripts/tools-bundles.mbtx --deny-warn --target wasm`, `mise exec -- moon test scripts/versions.mbtx --deny-warn --target wasm`, `mise exec -- moon test scripts/test-scripts.mbtx --deny-warn --target wasm`, and `mise exec -- moon run -q apps/cli -- dictionary audit AGENTS.md SOFTWARE_FACTORY.md .agents/skills/performance-auditor .agents/skills/performance-reviewer openspec/changes/add-performance-auditor-and-reviewer`.
- [x] 5.2 Complete an independent code review of the finished diff in a separate agent context per `.agents/skills/code-review/SKILL.md`, resolve any findings, and tick completed tasks after checks pass.

## Workflow follow-up

- Archive `add-performance-auditor-and-reviewer` with `openspec-archive-change` after PR review and `ci-ok`.
