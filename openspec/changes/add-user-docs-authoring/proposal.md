# Proposal

## Why

Mission Control and projects built with its software factory need approachable user documentation that readers can scan without cognitive overload. Today, `docs/WRITING_FOR_THE_SITE.md` covers Telescope site mechanics and gives only a two-sentence style reminder ("Use short sections, and mix prose with tables, code and diagrams. Do not write long walls of text."). Several existing pages have grown dense or long (for example, `docs/guides/web-ui.md` has 543 lines and 4,749 words), and the factory has no canonical user-documentation skill, no dedicated documentation agent, no quality rubric, and no executable rules to score user docs.

Adding a progressive-disclosure `user-docs` skill, a cross-tool `docs-writer` agent, a reusable OKF YAML rule pack, and a draft executable factory check lets both humans and agents write and score friendly user documentation for a single project, a product, or a suite of products.

## What Changes

- Add a canonical progressive-disclosure skill at `.agents/skills/user-docs/SKILL.md` with focused on-demand references under `.agents/skills/user-docs/references/`:
  - `document-types.md`: blueprints for tutorials, walkthroughs, how-to guides, recipes, hints, troubleshooting guides, reference manuals, FAQs, conceptual explanations, and multi-product suite indexes.
  - `readability-and-structure.md`: anti-wall-of-text budgets, visual and structural breakers (images, diagrams, tables, callouts, quotes, lists, labeled code examples), and approachable language rules (treating ASD-STE100 as an anti-slop guardrail without forcing robotic phrasing in user docs).
  - `rubric-and-benchmarks.md`: benchmark traits from well-received documentation ecosystems (Stripe, Rust, Astro, Tailwind CSS, FastAPI, Supabase, Cloudflare, Elixir, Vite, and Diataxis), the 100-point scoring rubric with Mission Control grade bands (`A` through `F`), and manual review checks.
  - `mission-control-integration.md`: how to run the OKF rule pack (`mission-control kb validate`, `kb rules test`, and workspace scoring) and the draft factory check.
- Register the `docs-writer` agent and `user-docs` skill wrappers across all nine supported agent tools (`.claude/`, `.codex/`, `.cursor/`, `.github/`, `.gemini/`, `.grok/`, `.opencode/`, Antigravity, and Muse) as thin pointers to `.agents/skills/user-docs/SKILL.md`, with routing tables in `AGENTS.md` and entries in `SOFTWARE_FACTORY.md` and `docs/WRITING_FOR_THE_SITE.md`.
- Add a reusable OKF YAML rule pack at `rules/user-docs.yaml` with self-test fixtures under `rules/fixtures/user-docs/` that defines weighted scoring rules and optional `doc_type` vocabulary so any OKF knowledge bundle can validate and score user documentation with `mission-control kb validate` and Mission Control's `Scoring` view.
- Add a draft executable factory check at `checks/drafts/user-docs-quality/` (`check.mbtx`, `README.md`, and `fixtures/user_docs.feature`) that evaluates non-OKF Markdown documentation directories (such as Mission Control's own Telescope `docs/` tree) with the same rule IDs, thresholds, weights, and grade bands as `rules/user-docs.yaml`.
- Add read-only **doc review mode** and **UI-change documentation triggers** across `.agents/skills/user-docs/`, `.agents/skills/ui-design/SKILL.md`, `apps/web/AGENTS.md`, `.agents/skills/code-review/SKILL.md`, `AGENTS.md`, and `SOFTWARE_FACTORY.md` so visible UI and CLI updates pair matching guide edits and refreshed screenshots.
- Capture live HiDPI UI orientation screenshots under `site/assets/screenshots/` and embed them in `docs/guides/web-ui.md` and `docs/guides/desktop.md` to orient readers across Home, Command Palette, Intent, Review, Scoring, and Knowledge Rules.

Out of scope:

- Rewriting all existing guides under `docs/` in this change. This change records baseline scores of `docs/` and leaves content rewrites to follow-up changes.
- Promoting `checks/drafts/user-docs-quality/` into `checks/baseline/`. Following the factory check lifecycle in `SOFTWARE_FACTORY.md`, the check starts as a draft until a trial validates its thresholds and weights.
- Changing `moonrockz/okf`, `apps/site`, or any published MoonBit library API.
- Adding a hard CI gate that blocks pull requests on documentation scores.

## Capabilities

### New Capabilities

- `tooling/user-docs-authoring`: Canonical progressive-disclosure user-documentation skill, cross-tool `docs-writer` agent routing, research-backed scoring rubric, reusable OKF YAML rule pack, and draft executable factory check for friendly user documentation.

### Modified Capabilities

None.

## Tracking

Work branch: `t3/friendly-user-docs`.

## Impact

- Published modules affected: none. No file under `pkgs/` or published `apps/` changes.
- Files added or updated: `AGENTS.md`, `apps/web/AGENTS.md`, `CODING_STANDARDS.md`, `SOFTWARE_FACTORY.md`, `docs/WRITING_FOR_THE_SITE.md`, `docs/guides/web-ui.md`, `docs/guides/desktop.md`, `site/assets/screenshots/*.png`, `.agents/skills/code-review/SKILL.md`, `.agents/skills/ui-design/SKILL.md`, `.agents/skills/user-docs/`, per-tool agent and skill wrappers across `.claude/`, `.codex/`, `.cursor/`, `.github/`, `.gemini/`, `.grok/`, and `.opencode/`, `rules/user-docs.yaml` with `rules/fixtures/user-docs/`, `tests/okf-acceptance/user_docs_pack_wbtest.mbt`, and `checks/drafts/user-docs-quality/`.
- Because the change modifies factory guidance and adds checks outside `openspec/`, a pull request runs full CI.
