# User Documentation Quality Rubric and Benchmarks

Our rubric distills the observable traits that drive positive reader sentiment in the most respected developer and user documentation ecosystems, and translates them into Mission Control's 100-point scoring model (`A` through `F`).

## What readers love in benchmark documentation

| Ecosystem | What earns high user sentiment | Concrete rule or practice we adopt |
| --- | --- | --- |
| **Stripe** | Docs treated as a first-class product; instant orientation; copy-pasteable code with exact request/response outputs; calm visual hierarchy | Require orientation (`title` + `summary`/`description`), labeled code fences, and expected outputs beside commands |
| **Astro & Starlight** | Warm, approachable tone; bite-sized **Recipes**; clear callouts; crisp sidebar taxonomy; zero jargon walls | Enforce short paragraphs (`<= 100` words), rhythmic visual breakers, and dedicated recipe/callout patterns |
| **Diataxis** | Strict separation of **Tutorials**, **How-to guides**, **Reference**, and **Explanation** so pages never mix conflicting reader goals | Support optional `doc_type` rules (`tutorial`, `how-to`, `reference`, `troubleshooting`, etc.) and one-job-per-page outlines |
| **Tailwind CSS & Vite** | Instant scannability; lookup tables for every option; minimal config preamble; fast time to first win | Require lookup tables/lists in reference docs and clear `##` sectioning on every page over `250` words |
| **FastAPI** | Progressive disclosure: starts with a tiny working example and layers advanced concepts step by step | Flag overloaded single pages (`> 3000` body words) and long unbroken sections (`> 500` words) |
| **Rust Book & Elixir (ExDoc)** | Tested, trustworthy examples (`doctests`); clear mental models paired with hands-on exercises; consistent package docs | Verify code examples during review and mark uncompiled snippets explicitly (e.g. `moonbit notest` on Telescope) |
| **Supabase & Cloudflare** | Multi-product suite maps, "Choose your path" tables, and interactive/copy-paste quickstarts — while highlighting the pain caused when suite docs drift or omit limits | Provide `suite-index` blueprints with decision tables, shared concepts, explicit maturity labels, and honest limit callouts |

---

## Scoring model and grade bands

Both `rules/user-docs.yaml` (through Mission Control's `pkgs/knowledge/scoring` engine) and `checks/drafts/user-docs-quality/check.mbtx` use the exact same scoring formula from `openspec/specs/okf/scoring/spec.md`:

- **Document score:** `max(0, 100 - sum of weights of findings on the document)`
- **Container (directory or bundle) score:** arithmetic mean of scored documents, rounded half-away-from-zero to two decimal places
- **Error gate:** any finding with severity `error` (such as missing image alt text) fails the gate regardless of numeric score

| Grade | Score range | Meaning for user docs |
| --- | --- | --- |
| **A** | `90.00` – `100.00` | Friendly, scannable, well-paced, ready to ship |
| **B** | `80.00` – `89.99` | Solid baseline; polish minor density or formatting warnings |
| **C** | `70.00` – `79.99` | Noticeable walls of text or missing structure; refactor before shipping |
| **D** | `60.00` – `69.99` | Overwhelming or poorly structured; split or reorganize sections |
| **F** | `< 60.00` | Unapproachable wall of text or severe structural defects; rewrite required |

> [!IMPORTANT]
> Target **Grade `A` (`>= 90`)** with **zero `error` findings** for every new or substantially revised user document.

---

## Automated scoring rules (single canonical table)

Every rule below appears with the **exact same ID, severity, threshold, and default weight** in both `rules/user-docs.yaml` and `checks/drafts/user-docs-quality/check.mbtx`.

### Shared core rules (all user docs)

| Rule ID | Severity | Weight | Trigger condition (outside fenced code blocks unless noted) |
| --- | --- | --- | --- |
| `user-docs-missing-orientation` | `warn` | `10` | At most one finding per document: when frontmatter is present, requires non-empty `title` AND non-empty (`summary` OR `description`); when frontmatter is absent, requires an H1 (`#`) AND an opening prose paragraph before the first `##` |
| `user-docs-heading-hierarchy` | `warn` | `8` | More than one H1 (`#`) or a skipped heading level (for example `##` directly to `####`) |
| `user-docs-missing-sections` | `warn` | `12` | Page has `> 250` body words and fewer than `2` H2 (`##`) headings |
| `user-docs-long-paragraph` | `warn` | `6` | Any prose paragraph exceeds `100` words (one finding per offending paragraph) |
| `user-docs-prose-run-moderate` | `warn` | `4` | Consecutive prose paragraphs without a structural breaker have `151`–`250` combined prose words (`<= 3` paragraphs) — graduated early tier below `user-docs-unbroken-prose-run` |
| `user-docs-unbroken-prose-run` | `warn` | `10` | Consecutive prose paragraphs without a structural breaker exceed `3` paragraphs or `250` combined prose words (one finding per offending run) |
| `user-docs-long-list-item` | `warn` | `4` | Any single list item (including indented continuation lines) exceeds `60` words (one finding per offending item) |
| `user-docs-dense-list-run` | `warn` | `6` | A contiguous list block exceeds `200` words AND averages more than `30` words per item (catches multi-sentence prose walls disguised as bullets without penalizing crisp long checklists) |
| `user-docs-visual-pacing-moderate` | `warn` | `5` | Consecutive prose and plain-list span between rich visual anchors (code block, table, diagram, callout/quote, or image) is `401`–`650` words |
| `user-docs-visual-pacing-heavy` | `warn` | `10` | Consecutive prose and plain-list span between rich visual anchors exceeds `650` words (mutually exclusive with `user-docs-visual-pacing-moderate`) |
| `user-docs-low-visual-variety` | `warn` | `10` | Page has `> 350` body words and uses fewer than `2` distinct visual/structural kinds (`table`, `list`, `callout-or-quote`, `code-block`, `diagram`, `image`) |
| `user-docs-unlabeled-code-fence` | `warn` | `5` | A fenced code block opens without a non-empty language/info string (one finding per offending fence) |
| `user-docs-image-missing-alt` | `error` | `10` | A Markdown image `![](...)` has empty or whitespace-only alt text (one finding per offending image) |
| `user-docs-long-section` | `warn` | `5` | Any single section between headings has `> 500` body words (one finding per offending section) |
| `user-docs-page-overload` | `warn` | `8` | Page exceeds `3000` body words, signaling a page that should split or progressively disclose |
| `user-docs-ui-needs-screenshots` | `warn` | `10` | UI documentation (frontmatter `has_ui: true` or `tags` contains `ui`, or `>= 4` distinct UI orientation terms when `has_ui` is not `false`) has fewer than `1` screenshot (`< 2` when `> 1200` body words) |

### Opt-in `doc_type` rules (`rules/user-docs.yaml`)

When a document in an OKF knowledge bundle declares `doc_type` in frontmatter, these additional weighted rules apply:

| Rule ID | Severity | Weight | Activation | Trigger condition |
| --- | --- | --- | --- | --- |
| `user-docs-invalid-doc-type` | `warn` | `5` | `doc_type` present | Value is not one of `tutorial`, `walkthrough`, `how-to`, `recipe`, `reference`, `manual`, `explanation`, `troubleshooting`, `faq`, `overview`, `suite-index` (case-insensitive) |
| `user-docs-tutorial-needs-steps` | `warn` | `8` | `doc_type` in `{tutorial, walkthrough}` | Fewer than `2` ordered list items AND fewer than `2` `Step` headings, OR zero fenced code blocks |
| `user-docs-troubleshooting-needs-symptoms` | `warn` | `8` | `doc_type` in `{troubleshooting, faq}` | Fewer than `2` H2/H3 headings AND fewer than `2` table data rows |
| `user-docs-reference-needs-tables-or-lists` | `warn` | `8` | `doc_type` in `{reference, manual}` | Zero Markdown tables AND fewer than `3` list items |

---

## Qualitative review checklist (what automation cannot measure)

A document can score 100 mechanically and still fail a real human if the content is wrong or confusing. Before calling a user doc complete, check these six qualitative dimensions:

| Dimension | Pass criteria |
| --- | --- |
| **1. Technical accuracy** | Every command, flag, file path, and output was verified against the current code or tool — never guessed. |
| **2. Time to first win** | A newcomer reaches a concrete working result quickly without wading through architecture backstory first. |
| **3. Genre purity** | The page serves one clear reader goal (learning, task, lookup, troubleshooting, explanation, or suite routing) and links out for the rest. |
| **4. Reader empathy & tone** | Active voice, direct "you", zero condescending filler (*"simply"*, *"just"*, *"obviously"*), and honest notes on prerequisites and limits. |
| **5. Visual clarity & UI orientation** | Every UI guide includes current orientation screenshots matching the live app (with neutral paths and descriptive alt text), and every diagram, table, and callout earns its space. |
| **6. Suite cohesion & next steps** | Shared terms match the rest of the product suite, cross-links work, and the page ends with clear **Next steps**. |

---

## Doc review report format

When running `.agents/skills/user-docs/SKILL.md` in read-only **doc review mode**, return a concise report with these five sections:

1. **Scope:** Branch, PR, or files reviewed, plus whether user-facing UI/CLI code changed.
2. **Automated rubric results:** Command run, per-file scores and grade letters (`A`–`F`), container mean score, and any `error` findings.
3. **UI & screenshot parity:** `Aligned`, `Missing doc/screenshot upgrade`, or `Not applicable (internal change only — explain why)`. List every visible UI/CLI change and the matching doc/screenshot path.
4. **Findings (`P0` / `P1` / `P2` / `P3`):** Ordered by severity. For each finding give `path:line`, the rule or qualitative dimension violated, the reader impact in one sentence, and the concrete fix (for example, which screenshot to recapture or which wall of text to break up). Mark each finding as **confirmed** or **question**. If there are no findings, say `No findings.` in one line.
5. **Verdict:** `Ready to ship` or `Needs doc update` with the specific closure checks required.
