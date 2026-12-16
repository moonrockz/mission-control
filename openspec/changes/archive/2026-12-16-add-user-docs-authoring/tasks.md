# Tasks

## 1. Canonical skill and progressive-disclosure references

- [x] 1.1 Write `.agents/skills/user-docs/SKILL.md` with progressive-disclosure routing to its four reference files, workflow steps for single projects, products, and suites, and pointers to `docs/WRITING_FOR_THE_SITE.md`; verify every linked relative path exists.
- [x] 1.2 Write `.agents/skills/user-docs/references/document-types.md` covering tutorials, walkthroughs, how-to guides, recipes, hints, troubleshooting guides, reference manuals, FAQs, conceptual explanations, and multi-product suite indexes; verify each genre has a concrete blueprint and anti-pattern notes.
- [x] 1.3 Write `.agents/skills/user-docs/references/readability-and-structure.md` defining paragraph, prose-run, section, and page budgets, visual breakers (images, diagrams, tables, callouts, quotes, lists, labeled code blocks), and approachable tone using ASD-STE100 as an anti-slop guardrail rather than a rigid constraint; verify all thresholds match `design.md` (DOCS-2).
- [x] 1.4 Write `.agents/skills/user-docs/references/rubric-and-benchmarks.md` and `.agents/skills/user-docs/references/mission-control-integration.md` documenting benchmark traits from top-rated docs ecosystems, the 100-point rubric (`A` through `F`), every automated rule ID and weight, manual checks, and Mission Control CLI/PolicyRoot scoring usage (`mission-control.toml` `kb.use`, not CLI `--use`); verify rule names and weights agree with `design.md` (DOCS-2).

## 2. Cross-tool agent registration and factory guidance

- [x] 2.1 Create thin `docs-writer` agent wrappers (`.claude/agents/docs-writer.md`, `.codex/agents/docs-writer.toml`, `.cursor/agents/docs-writer.md`, `.github/agents/docs-writer.agent.md`, `.opencode/agents/docs-writer.md`) and per-tool `user-docs` skill wrappers (`.claude/skills/user-docs/SKILL.md`, `.cursor/skills/user-docs/SKILL.md`, `.gemini/skills/user-docs/SKILL.md`, `.github/skills/user-docs/SKILL.md`, `.grok/skills/user-docs/SKILL.md`, `.opencode/skills/user-docs/SKILL.md`) pointing only to `.agents/skills/user-docs/SKILL.md`.
- [x] 2.2 Update `AGENTS.md` (`Read on demand` and `User documentation agent` routing table), `SOFTWARE_FACTORY.md` (`Parts` and `Stages of a change`), and `docs/WRITING_FOR_THE_SITE.md` (citing `.agents/skills/user-docs/SKILL.md` as inline code text, not a relative link); verify `mise run checks` passes `agent-routing` and `mise run build:site -- --main && mise run check:site` passes.

## 3. Reusable OKF rule pack, fixtures, and PolicyRoot scoring tests

- [x] 3.1 Create `rules/user-docs.yaml` with `summary`, `has_ui`, and `doc_type` vocabulary, the eleven core weighted scoring rules (including `user-docs-ui-needs-screenshots`) using Pike-VM `regex.replace` fence normalization (omitting shifted body line numbers), the four opt-in `doc_type` rules, and `tests:` entries, plus positive and defect fixture bundles under `rules/fixtures/user-docs/`.
- [x] 3.2 Verify `rules/user-docs.yaml` with `mise run lint:yaml`, `mise exec -- moon run -q apps/cli -- kb rules check rules/user-docs.yaml`, `mise exec -- moon run -q apps/cli -- kb rules test rules/user-docs.yaml`, and `kb validate` on a 500+ line concept fixture with zero `BudgetExceeded` or Rego evaluation errors (closes adversarial P0-1, P1-1, P1-2).
- [x] 3.3 Add `tests/okf-acceptance/user_docs_pack_wbtest.mbt` verifying `rules/user-docs.yaml` loaded as a `PolicyRoot` via `@packs.RulePlan::merge` and scored via `@scoring.score_resource` / `@scoring.score_container` on clean (`title` + `description` and `title` + `summary`), wall-of-text, `doc_type`, and 543-line `docs/guides/web-ui.md` fixtures (closes adversarial P0-1, P1-1, P1-3, P2-1); verify `mise exec -- moon test tests/okf-acceptance --deny-warn --target js` and `--target native` pass.

## 4. Draft executable factory check

- [x] 4.1 Create `checks/drafts/user-docs-quality/README.md`, `checks/drafts/user-docs-quality/fixtures/user_docs.feature`, and `checks/drafts/user-docs-quality/check.mbtx` implementing the pure Markdown analyzer (CommonMark fence-length matching), typed domain values, exact scoring and grade bands, standard `ExitCode` copy, empty-dir and `follow_symlink=false` safety checks, parity test reading `../../../rules/user-docs.yaml`, and CLI flags (`--path`, `--min-score`, `--min-doc-score`, `--json`) (closes adversarial P2-1, P2-2).
- [x] 4.2 Format `checks/drafts/user-docs-quality/check.mbtx` with `mise exec -- moon fmt checks/drafts/user-docs-quality/check.mbtx` and verify `mise run checks -- draft user-docs-quality` passes its wasm fixture/regression tests and reports scores for `docs/`.

## 5. Integration, reviews, and strict verification

- [x] 5.1 Complete adversarial review of `openspec/changes/add-user-docs-authoring/` before implementation (and close every finding), code review of the finished diff against `.agents/skills/code-review/SKILL.md`, and delivery-manager checkpoints.
- [x] 5.2 Run `mise run lint`, `mise run validate`, `mise run test:scripts`, `mise run checks`, `mise run checks -- draft user-docs-quality`, `mise run build:site -- --main`, `mise run check:site`, and `mise run test` and verify all pass before ticking tasks.

## 6. UI orientation screenshots, doc review mode, and UI-change triggers

- [x] 6.1 Capture live HiDPI Mission Control UI orientation screenshots into `site/assets/screenshots/` and embed them in `docs/guides/web-ui.md` and `docs/guides/desktop.md`; verify `user-docs-ui-needs-screenshots` clears on both guides and `mise run build:site -- --main && mise run check:site` passes.
- [x] 6.2 Add read-only doc review mode and UI-change documentation/screenshot parity triggers across `.agents/skills/user-docs/`, `apps/web/AGENTS.md`, `.agents/skills/ui-design/SKILL.md`, `.agents/skills/code-review/SKILL.md`, `AGENTS.md`, `SOFTWARE_FACTORY.md`, and per-tool `docs-writer`/`user-docs` wrappers; verify `mise run lint`, `mise run validate`, `mise run checks`, and `mise run checks -- draft user-docs-quality`.

## Workflow follow-up

- Review baseline `docs/` scores from `mise run checks -- draft user-docs-quality` to plan follow-up improvements to dense guides (such as `docs/guides/web-ui.md`).
- Archive `add-user-docs-authoring` with `openspec-archive-change` after PR review and `ci-ok`.
