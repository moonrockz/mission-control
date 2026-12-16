# Design

## Context

See [proposal.md](proposal.md) for motivation. Mission Control already provides three mechanisms that this change builds on without modifying any published library:

1. **Progressive-disclosure skills and cross-tool routing:** `.agents/skills/<id>/SKILL.md` with focused `references/` files and thin wrappers for nine agent tools, verified by `checks/baseline/agent-routing/check.mbtx`.
2. **OKF YAML rule packs and exact scoring:** `moonrockz/okf/packs` parses YAML rule packs with `vocabulary:`, `weight:`, and embedded `rego:` checks, and `moonrockz/okf/scoring` computes exact 0–100 scores and letter grades (`A` ≥ 90, `B` ≥ 80, `C` ≥ 70, `D` ≥ 60, `F` < 60) with a rubric digest.
3. **Executable factory checks:** `checks/drafts/<id>/` holds candidate standalone `.mbtx` checks with `README.md` and `fixtures/`, tested on `wasm` via `mise run checks -- draft <id>`.

One repository constraint shapes the design: Mission Control's own `docs/` directory is rendered by `apps/site` (`moonrockz/telescope@0.6.0`). Telescope treats every Markdown file under `docs/` (outside `docs/assets/`) as a site page, requires every top-level file to appear in `nav` of `site/site.json`, and rejects unknown frontmatter keys such as `okf_version`. Therefore `docs/` cannot contain an OKF `index.md` today. Also, because `site/site.json` excludes `.agents/`, `docs/WRITING_FOR_THE_SITE.md` cites `.agents/skills/user-docs/SKILL.md` as inline code text rather than a relative Markdown link.

## Goals / Non-Goals

**Goals:**

- Give humans and agents one progressive-disclosure source of truth for writing friendly, scannable user documentation across single projects, products, and multi-product suites.
- Ground the quality rubric in documented traits of well-received documentation ecosystems (Stripe, Rust, Astro/Starlight, Tailwind CSS, FastAPI, Supabase, Cloudflare, Elixir/ExDoc, Vite, and Diataxis).
- Provide executable scoring both for OKF knowledge bundles (`rules/user-docs.yaml`) and for non-OKF Markdown documentation trees such as `docs/` (`checks/drafts/user-docs-quality/`), using identical rule IDs, thresholds, weights, and grade bands.

**Non-Goals:**

- Turning `docs/` into an OKF bundle or modifying `apps/site` / Telescope frontmatter policy.
- Rewriting existing pages under `docs/` in this change.
- Promoting `checks/drafts/user-docs-quality/` to `checks/baseline/` before a trial gathers real feedback.

## Decisions

### DOCS-1. Canonical skill `user-docs` with `docs-writer` agent wrappers

The canonical skill lives at `.agents/skills/user-docs/SKILL.md` with four focused reference documents under `.agents/skills/user-docs/references/`:

- `document-types.md`
- `readability-and-structure.md`
- `rubric-and-benchmarks.md`
- `mission-control-integration.md`

The agent role is `docs-writer`, mirroring `code-review` -> `code-reviewer` and `ui-design` -> `ui-designer`. Every per-tool wrapper (`.claude/`, `.codex/`, `.cursor/`, `.github/`, `.gemini/`, `.grok/`, `.opencode/`) contains only thin routing text pointing to `` `.agents/skills/user-docs/SKILL.md` `` so `checks/baseline/agent-routing` verifies all nine tools.

Alternative considered: adding the rubric directly to `docs/WRITING_FOR_THE_SITE.md`. Rejected because `WRITING_FOR_THE_SITE.md` is specific to Mission Control's Telescope site build, whereas `user-docs` serves any project, product, or product suite in the software factory and must support progressive disclosure without bloating every agent context.

### DOCS-2. One shared rule set across OKF rule pack and draft factory check

Because `docs/` cannot host an OKF `index.md` without changing Telescope's build contract, we provide two complementary consumers of the same canonical rule specification:

```mermaid
flowchart LR
  Rubric["Canonical rubric in references/rubric-and-benchmarks.md"]
  Rubric --> Pack["rules/user-docs.yaml (OKF bundles + Scoring tab)"]
  Rubric --> Check["checks/drafts/user-docs-quality/check.mbtx (docs/ and plain Markdown trees)"]
  Pack --> Score1["mission-control kb validate & OKF Scoring (0-100, A-F)"]
  Check --> Score2["mise run checks -- draft user-docs-quality (0-100, A-F)"]
```

#### Shared definitions

Both engines use the same definitions so scores agree on identical Markdown inputs:

- **Fenced code block:** A block opened by 3 or more backticks (`` ` ``) or 3 or more tildes (`~`) at up to 3 leading spaces and closed by a line with at least as many of the same character (CommonMark fence-length matching, so 4-backtick outer fences wrap 3-backtick inner examples such as `docs/WRITING_FOR_THE_SITE.md:172-176`).
- **Word:** A maximal contiguous run of non-whitespace characters (`\S+`).
- **Body words:** All words in the Markdown body outside fenced code blocks (including headings, lists, tables, blockquotes, and prose paragraphs).
- **Prose paragraph:** A contiguous run of non-blank lines outside fenced code blocks whose lines are not ATX headings (`#`), setext underlines, list items (`- `, `* `, `+ `, `1. `), table rows (`|`), blockquotes/callouts (`>`), horizontal rules (`---`, `***`, `___`), standalone Markdown images (`![...](...)`), or HTML comment lines.
- **Structural breaker:** Any heading, fenced code block, table, list, blockquote/callout, standalone image, or thematic break (`---` / `***` / `___`) that breaks consecutive prose paragraphs.
- **Visual/structural element kinds (6 distinct kinds):** (1) `table`, (2) `list` (bulleted or numbered), (3) `callout-or-quote` (blockquote or GitHub alert `> [!NOTE]`/`TIP`/`IMPORTANT`/`WARNING`/`CAUTION`), (4) `code-block` (fenced block whose info string is not `mermaid` or `layers`), (5) `diagram` (`mermaid` or `layers` fenced block), and (6) `image` (Markdown image `![...](...)` or HTML `<img>`).

#### Shared core rules

The eleven core rules apply to every user documentation page (both OKF concepts and plain Markdown pages):

| Rule ID | Severity | Weight | Trigger condition (outside fenced code blocks unless noted) |
| --- | --- | --- | --- |
| `user-docs-missing-orientation` | `warn` | `10` | At most one finding per document: when frontmatter is present, requires non-empty `title` AND non-empty (`summary` OR `description`); when frontmatter is absent, requires an H1 (`#`) AND at least one opening prose paragraph before the first `##` heading |
| `user-docs-heading-hierarchy` | `warn` | `8` | More than one H1 (`#`) or a skipped heading level (for example `##` directly to `####`) |
| `user-docs-missing-sections` | `warn` | `12` | Page has more than `250` body words and fewer than `2` H2 (`##`) sections |
| `user-docs-long-paragraph` | `warn` | `6` | Any prose paragraph exceeds `100` words (one finding per offending paragraph) |
| `user-docs-unbroken-prose-run` | `warn` | `10` | Any consecutive run of prose paragraphs without a structural breaker exceeds `3` paragraphs or `250` combined prose words (one finding per offending run) |
| `user-docs-low-visual-variety` | `warn` | `10` | Page has more than `350` body words and uses fewer than `2` distinct visual/structural element kinds |
| `user-docs-unlabeled-code-fence` | `warn` | `5` | A fenced code block opens without a non-empty language/info string (one finding per offending fence) |
| `user-docs-image-missing-alt` | `error` | `10` | A Markdown image `![](...)` has empty or whitespace-only alt text (one finding per offending image) |
| `user-docs-long-section` | `warn` | `5` | Any single section between headings has more than `500` body words (one finding per offending section) |
| `user-docs-page-overload` | `warn` | `8` | Page exceeds `3000` body words, signaling a page that should split or progressively disclose |
| `user-docs-ui-needs-screenshots` | `warn` | `10` | UI documentation (`has_ui: true` or `tags` includes `ui`, or `>= 4` distinct UI orientation terms when `has_ui` is not `false`) has fewer than `1` screenshot (`< 2` when `> 1200` body words) |

Scoring follows `openspec/specs/okf/scoring/spec.md`: each document starts at `100`, subtracts the weight of each finding on that document (clamped at `0`), and containers (directories) take the arithmetic mean rounded half-away-from-zero to two decimal places. Grade bands are `A` ≥ 90, `B` ≥ 80, `C` ≥ 70, `D` ≥ 60, and `F` < 60.

#### Opt-in `doc_type` vocabulary and rules (`rules/user-docs.yaml`)

`rules/user-docs.yaml` declares three vocabulary keys:

- `summary`: one-sentence page summary (so Telescope-style OKF concepts with `summary:` do not trigger `frontmatter-unknown-key`, while standard OKF concepts with `description:` remain equally valid).
- `has_ui`: optional boolean (`true` / `false`) to explicitly opt a page into or out of `user-docs-ui-needs-screenshots`.
- `doc_type`: optional documentation genre (`tutorial`, `walkthrough`, `how-to`, `recipe`, `reference`, `manual`, `explanation`, `troubleshooting`, `faq`, `overview`, `suite-index`).

Four opt-in rules activate only when a document sets `doc_type` (using native `field`/`one-of`, single-value `select:`, or an explicit Rego guard on `input.document.fields.doc_type`, because `moonrockz/okf/packs` `select:` accepts scalar strings only):

| Rule ID | Severity | Weight | Activation | Trigger condition |
| --- | --- | --- | --- | --- |
| `user-docs-invalid-doc-type` | `warn` | `5` | `doc_type` present | `doc_type` value is not one of the 11 allowed genres (case-insensitive) |
| `user-docs-tutorial-needs-steps` | `warn` | `8` | `doc_type` in `{tutorial, walkthrough}` | Body outside code fences has fewer than `2` ordered list items (`1.` / `2.`) AND fewer than `2` `Step` headings, OR has zero fenced code blocks |
| `user-docs-troubleshooting-needs-symptoms` | `warn` | `8` | `doc_type` in `{troubleshooting, faq}` | Body outside code fences has fewer than `2` H2/H3 headings AND fewer than `2` table data rows (no distinct problem/question entries) |
| `user-docs-reference-needs-tables-or-lists` | `warn` | `8` | `doc_type` in `{reference, manual}` | Body outside code fences contains zero Markdown tables AND fewer than `3` list items (narrative prose without lookup structure) |

Alternative considered: writing a single binary that only checks OKF bundles and adding a dummy `docs/index.md` excluded from Telescope. Rejected because `site/site.json` exclusions are owned by `apps/site` and a hidden `docs/index.md` would couple docs authoring to site-build hacks.

### DOCS-3. Pure Markdown analyzer in `checks/drafts/user-docs-quality/check.mbtx`

Standalone `.mbtx` checks cannot import workspace packages (`CODING_STANDARDS.md`, section 4 and `scripts/test-scripts.mbtx`). The draft check therefore implements a pure, deterministic Markdown block analyzer inside `check.mbtx` with typed domain values (`TargetPath`, `ScoreFloor`, `RuleId`, `Severity`, `Grade`, `Finding`, `DocScore`, `Report`) and smart constructors (`fn T::T(...) raise CheckError`), keeping file discovery and CLI execution in the thin async shell.

Boundary and safety rules:

- **Default invocation (no args, run by `mise run checks -- draft user-docs-quality`):** scans `docs/` (excluding `docs/assets/`), requires zero `error` findings and overall mean score ≥ `80` (Grade `B`).
- **Optional flags:** `--path <dir-or-file>`, `--min-score <0..100>` (default `80`), `--min-doc-score <0..100>` (optional per-document floor), `--json` (draft v1 JSON report with `format: 1`, `min_score`, `mean_score`, `grade`, `error_findings`, `documents`, using `CODING_STANDARDS.md` discriminated-union encoding for enums).
- **Empty target directory:** if zero `.md` files are found under `--path`, print a clear error on standard error and exit `1` (never divide by zero or report a false pass).
- **Symlink safety:** directory traversal uses `follow_symlink=false`; any symlink encountered under the target path raises a typed `CheckError` and exits `1`, preventing target escape and symlink cycles (matching `scripts/checks.mbtx` and `checks/baseline/agent-routing/check.mbtx`).
- **CommonMark fenced blocks:** tracks opening fence character (`` ` `` or `~`) and fence run length (`>= 3`) and closes only on a line with at least that many of the same character.
- **Line numbers:** reports 1-based file line numbers for every finding.
- **Consistency test:** under `moon test --deny-warn --target wasm` (whose working directory is `checks/drafts/user-docs-quality/`), a test reads `../../../rules/user-docs.yaml` and verifies every core rule name and default weight matches `check.mbtx`.
- **Exit codes:** `0` pass, `1` score below floor / error finding / I/O or symlink error / zero files, `2` usage error (through the standard shared `ExitCode` block).

### DOCS-4. Rego execution strategy and PolicyRoot verification for `rules/user-docs.yaml`

Rego v1 in `moonrockz/rego` has no mutable state, no `fold`/`reduce`, and rejects recursion. A per-line O(N²) fence scan over `split(body, "\n")` exceeds a `250000` step budget on 500+ line documents (such as a 543-line copy of `docs/guides/web-ui.md`), and `kb rules test` (`PackTest::compare`) ignores `PackSubject` runtime errors.

To guarantee linear-time evaluation well inside step budgets on large guides:

1. **Regex-based fence normalization in `moonrockz/rego`'s Pike VM:** `regex.replace` and `regex.find_n` execute in MoonBit's compiled Pike VM (supporting `(?m)` and `(?s)`) in O(1) Rego VM steps per call. Each body-scanning Rego rule normalizes CRLF to LF and replaces 4+ backtick/tilde fenced blocks first, then 3-backtick/tilde fenced blocks, with a single-line breaker sentinel (`\n<<<FENCE>>>\n`). Downstream checks (`regex.split`, `split`, `regex.find_n`) operate on normalized non-fence blocks/sections with zero O(N²) inner loops.
2. **No misleading frontmatter-shifted line numbers:** `pkgs/okf/packs/rego_input.mbt` passes `doc.body()` (frontmatter stripped) and omits `body_line`. Embedded Rego checks in `rules/user-docs.yaml` therefore omit `line` on findings and put crisp heading/snippet context into `message` and `hint`, while `checks/drafts/user-docs-quality/check.mbtx` reports true 1-based file line numbers.
3. **Single-finding orientation rule:** `user-docs-missing-orientation` uses an embedded Rego check (not native `require: { fields: [...] }`) so it accepts `title` + (`summary` OR `description`) and emits at most one finding (`-10` points), matching `check.mbtx`.
4. **Real PolicyRoot + `pkgs/okf/scoring` acceptance test:** Because `kb rules test` validates `pack.profile()` directly without `RulePlan::merge` or `pkgs/okf/scoring` (and CLI `--use` cannot activate weights), an automated test in `tests/okf-acceptance/user_docs_pack_wbtest.mbt` loads `rules/user-docs.yaml` into a `PolicyRoot` via `@packs.RulePlan::merge`, validates both the fixtures in `rules/fixtures/user-docs/` and a 543-line concept copy of `docs/guides/web-ui.md`, asserts zero `EvalError`/`BudgetExceeded`/rule problems, and verifies exact scores and grades (`A` on clean guide, reduced score + all four findings on wall-of-text draft) via `@scoring.score_resource` and `@scoring.score_container`.

### DOCS-5. Read-only doc review mode and UI-change documentation triggers

To keep user docs and UI screenshots synchronized as the interface evolves, `.agents/skills/user-docs/SKILL.md` defines both a **UI-change documentation trigger** and a read-only **doc review mode** (with a five-part report format in `references/rubric-and-benchmarks.md`). Three factory entrypoints route directly to that single source of truth without duplicating rules:

- `apps/web/AGENTS.md` and `.agents/skills/ui-design/SKILL.md` require visible UI changes to pair matching guide edits and refreshed screenshots (`site/assets/screenshots/` in Mission Control), or explicitly record why no visible surface changed.
- `.agents/skills/code-review/SKILL.md` (§7) checks diffs touching `apps/web/`, `apps/desktop*`, or `apps/cli/` for paired doc/screenshot updates and notes when a `user-docs` doc review is needed.
- `AGENTS.md` and `SOFTWARE_FACTORY.md` surface `user-docs` (doc review mode) alongside `code-review` for user-facing changes.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Rule drift between `rules/user-docs.yaml` and `checks/drafts/user-docs-quality/check.mbtx` | Both share exact rule IDs, definitions, weights, and thresholds in `references/rubric-and-benchmarks.md`; `check.mbtx` asserts every core rule ID and weight against `../../../rules/user-docs.yaml`, and parity fixtures verify identical core findings and scores |
| Initial thresholds could be too strict or too lenient on real docs | `user-docs-quality` starts in `checks/drafts/` per `SOFTWARE_FACTORY.md`; baseline scores across all 12 `docs/` pages are measured during this change before any promotion |
| Embedded Rego step budget exceeded on large documents | Fence stripping uses single-call Pike VM `regex.replace` (`(?ms)`) with `budget: 250000`, and `tests/okf-acceptance/user_docs_pack_wbtest.mbt` plus `kb validate` verify zero `BudgetExceeded` errors on a 543-line copy of `docs/guides/web-ui.md` |
| YAML lint strictness on embedded Rego blocks in `rules/user-docs.yaml` | `scripts/lint-yaml.mbtx` runs `yamllint --strict .` with 120-char line limit; keep every line ≤ 120 characters and run `mise run lint:yaml` |
| ASD-STE100 vs. friendly tone tension | `CODING_STANDARDS.md`, `docs/WRITING_FOR_THE_SITE.md`, `code-review/SKILL.md`, and `references/readability-and-structure.md` treat ASD-STE100 as an anti-slop guardrail for user docs and explicitly relax strict STE whenever it would sound robotic or restrict great documentation |
