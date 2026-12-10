---
name: user-docs
description: Plan, write, refactor, review, and score approachable user documentation for a project, product, or suite of products, including pairing documentation and screenshot updates with UI changes. Routes on demand to document-type blueprints (tutorials, walkthroughs, guides, recipes, hints, troubleshooting, manuals, FAQs, suite indexes), anti-wall-of-text readability craft, a research-backed 100-point rubric, doc review reporting, and Mission Control OKF scoring rules.
---

# User Documentation (`user-docs`)

This skill is the single source of truth for writing and reviewing friendly, approachable user documentation across Mission Control and projects built with its software factory — whether you are documenting a single library, a standalone app, or a multi-product suite.

Every `docs-writer` agent wrapper in `.claude/agents/`, `.codex/agents/`, `.cursor/agents/`, `.github/agents/`, and `.opencode/agents/`, and every per-tool `user-docs` skill wrapper in `.claude/skills/`, `.cursor/skills/`, `.gemini/skills/`, `.github/skills/`, `.grok/skills/`, and `.opencode/skills/`, points here. Change documentation rules only under `.agents/skills/user-docs/`.

## Progressive disclosure map

Keep context focused by reading only the reference files your task needs:

| When your task involves | Read |
| --- | --- |
| Choosing a genre or following a page blueprint (tutorial, walkthrough, how-to guide, recipe, hint, troubleshooting, manual, FAQ, explanation, or product-suite landing page) | [references/document-types.md](references/document-types.md) |
| Breaking up walls of text with visuals, UI orientation screenshots, tables, callouts, quotes, lists, headings, and approachable plain language (using ASD-STE100 as an anti-slop guardrail without sounding robotic) | [references/readability-and-structure.md](references/readability-and-structure.md) |
| Benchmark traits from top-rated docs projects, the 100-point scoring rubric (`A`–`F`), exact automated rule weights, and manual review checks | [references/rubric-and-benchmarks.md](references/rubric-and-benchmarks.md) |
| Scoring docs with Mission Control's OKF rule pack (`rules/user-docs.yaml`), `mission-control.toml` policy root, or the draft factory check (`checks/drafts/user-docs-quality/`) | [references/mission-control-integration.md](references/mission-control-integration.md) |
| Publishing pages to Mission Control's own Telescope docs site (`docs/`, frontmatter keys, `nav`, `api:` links, Mermaid, `layers`, `build:site`) | `docs/WRITING_FOR_THE_SITE.md` |

## Authoring workflow

```mermaid
flowchart LR
  Audience["1. Pick reader goal and genre"] --> Outline["2. Build scannable outline"]
  Outline --> Draft["3. Draft with visual variety"]
  Draft --> Score["4. Run automated rules and rubric"]
  Score --> Manual["5. Verify examples and empathy"]
```

1. **Pick one primary reader goal and document type.** Before writing, decide whether the reader is *learning* (tutorial, walkthrough, explanation) or *doing* (how-to guide, recipe, troubleshooting, FAQ, reference manual), or *orienting across a suite* (suite index / product switcher). Never bury a full reference manual inside a beginner tutorial. See [references/document-types.md](references/document-types.md).
2. **Design a scannable outline first.** Open with a clear title, a one-sentence summary, and a 2–3 sentence orientation ("what you will build or learn" / "who this is for"). Break the page into descriptive `##` sections so a reader can answer "is my answer on this page?" in under five seconds.
3. **Break up walls of text intentionally.** Follow the budgets and formatting patterns in [references/readability-and-structure.md](references/readability-and-structure.md):
   - Keep prose paragraphs short (2–4 sentences, `<= 100` words).
   - Never run more than `3` consecutive prose paragraphs (or `> 250` unbroken prose words) without a heading, list, table, callout, blockquote, labeled code block, diagram, or image.
   - Mix at least two distinct visual/structural elements on every page over `350` words.
   - Include orientation screenshots in every UI guide (at least 1 screenshot on shorter UI pages, and at least 2 on UI guides over `1200` words so readers can see the main layout and key views).
   - Label every fenced code block with a language/info string and give every image descriptive alt text.
   - End guides and tutorials with clear **Next steps** links so the reader knows where to go next.
4. **Score the page against our rules and rubric.** Run the automated checks in [references/mission-control-integration.md](references/mission-control-integration.md):
   - For OKF knowledge bundles: configure `rules/user-docs.yaml` in `mission-control.toml` (`kb.use`) and check scores in Mission Control's `Scoring` view or validate with `mission-control kb validate`.
   - For plain Markdown trees (such as Mission Control's `docs/`): run `mise exec -- moonx checks/drafts/user-docs-quality/check.mbtx --path <dir>`.
   - Target Grade `A` (`>= 90`) on every new or revised page, with zero `error` findings.
5. **Run the qualitative check.** Automation catches structure and density, not truth. Before finishing, verify every command/code snippet runs as written, confirm prerequisites and expected outputs are explicit, check that error/edge-case hints are visible, and review against the manual checklist in [references/rubric-and-benchmarks.md](references/rubric-and-benchmarks.md).

## UI-change documentation trigger

Whenever a change adds or alters visible user-facing surfaces — screens, navigation, labels, controls, dialogs, drawers, keyboard shortcuts, theme defaults, desktop shell flows, or CLI commands (`apps/web/`, `apps/desktop*`, `apps/cli/`, or the equivalent UI/CLI paths of another project) — pair the code change with documentation upgrades in the same change:

1. **Identify affected guides.** Check `docs/guides/web-ui.md`, `docs/guides/desktop.md`, `docs/guides/getting-started.md`, or the project's user-facing guides and recipes for every changed label, shortcut, navigation path, or behavior.
2. **Refresh stale screenshots.** Recapture any orientation screenshot (`site/assets/screenshots/` in Mission Control, or the project's screenshot folder) whose visible layout, controls, or labels changed, and capture new screenshots for newly added screens or major views. Use neutral sample workspaces, HiDPI capture, and descriptive alt text (see [references/readability-and-structure.md](references/readability-and-structure.md)).
3. **Run the rubric and site checks.** Verify scores with `mise run checks -- draft user-docs-quality` (or `mission-control kb validate` for OKF bundles) and confirm broken-link/image checks pass (`mise run build:site -- --main && mise run check:site` in Mission Control).
4. **If no user-facing surface changed** (for example, an internal state refactor with identical visible behavior), state that explicitly in the PR or review summary so reviewers know documentation parity was checked.

## Doc review mode (read-only)

Use this skill in **doc review mode** when asked to review documentation or when reviewing a branch/PR that touches user-facing UI, CLI commands, or user guides. In doc review mode, **do not edit files** — report actionable findings instead:

1. **Inspect the scope.** Read the changed docs and, if the diff touches UI or CLI code (`apps/web/`, `apps/desktop*`, `apps/cli/`), inspect the visible behavioral changes against the corresponding user guides and screenshots.
2. **Run automated scoring.** Run `mise run checks -- draft user-docs-quality` (for plain Markdown trees like `docs/`) or `mission-control kb validate` / OKF scoring (for OKF bundles) and record exact per-file scores, grade letters, and any `error` findings.
3. **Check UI-to-docs and screenshot parity.** Verify that visible UI or CLI changes are reflected in the matching guides, that screenshots match the updated UI (and are present on UI guides), and that no stale labels, shortcuts, or old screenshots remain.
4. **Apply the qualitative checklist.** Check all six qualitative dimensions (technical accuracy, time to first win, genre purity, reader empathy & tone without robotic STE or AI slop, visual clarity & UI orientation, suite cohesion & next steps) and emit the structured report defined in [references/rubric-and-benchmarks.md](references/rubric-and-benchmarks.md).

## Site build verification (Mission Control `docs/`)

When editing pages under Mission Control's `docs/` directory, also follow `docs/WRITING_FOR_THE_SITE.md` (Telescope frontmatter keys, `notest` on `moonbit` fences, and `site/site.json` `nav`) and run:

```shell
mise run build:site -- --main
mise run check:site
mise exec -- moonx checks/drafts/user-docs-quality/check.mbtx
```
