# Scoring User Docs with Mission Control

Mission Control supports two ways to run the user documentation rubric, using the **exact same core rule IDs, thresholds, weights, and `A`–`F` grade bands**:

| Target repository | Tool to use | When to pick it |
| --- | --- | --- |
| **OKF knowledge bundle** (has `index.md` with `okf_version: "0.3"` and frontmatter concepts) | `rules/user-docs.yaml` via `mission-control.toml` + `mission-control kb validate` / Scoring view | Any project using Mission Control's Knowledge Base and Scoring UI |
| **Plain Markdown docs directory** (such as Mission Control's Telescope `docs/` site, which cannot contain an OKF `index.md`) | `checks/drafts/user-docs-quality/check.mbtx` | Static doc sites (Telescope, Starlight, VitePress, Docusaurus) and plain `docs/` folders |

---

## Option 1: Score an OKF knowledge bundle with `rules/user-docs.yaml`

### Enable in workspace configuration (for Scoring & Rules view)

Add `rules/user-docs.yaml` to the policy root in `.config/mission-control/config.toml` (or `mission-control.toml`):

```toml
[kb]
use = ["./rules/user-docs.yaml"]
# Optional: allow specific bundles to relax page length on comprehensive manuals
overridable = ["user-docs-page-overload"]

# Optional: override any rule's default weight (quote decimals for exact precision)
[kb.weight]
user-docs-missing-sections = "12"
user-docs-unbroken-prose-run = "10"
```

> [!IMPORTANT]
> **Scoring weights require the policy root.** Passing `--use rules/user-docs.yaml` on the CLI runs all checks and reports findings, but Mission Control's trust model refuses command-line weights (`rule-override-refused`) so a CLI flag cannot alter house rubrics. To compute official scores and see the rubric in Mission Control's **Scoring** and **Rules** views, declare `rules/user-docs.yaml` under `[kb] use` in your committed `mission-control.toml` or `.config/mission-control/config.toml`.

### Validate and test the rule pack from the terminal

```shell
# Verify the rule pack parses cleanly
mission-control kb rules check rules/user-docs.yaml

# Run the pack's built-in fixture test suite
mission-control kb rules test rules/user-docs.yaml

# Validate an OKF docs bundle (with policy root config in workspace)
mission-control kb validate docs-kb

# Stream findings as JSONL for CI or scripts
mission-control kb validate docs-kb --format jsonl
```

### Frontmatter tips for OKF user docs

- Standard OKF v0.3 concepts use `title` + `description`.
- Docs migrated from Telescope or static site generators often use `title` + `summary`.
- `rules/user-docs.yaml` accepts **either** `summary` or `description` for `user-docs-missing-orientation` and registers `summary`, `has_ui`, and `doc_type` in `vocabulary:` so none of them trigger `frontmatter-unknown-key`.
- Add optional `doc_type:` (`tutorial`, `walkthrough`, `how-to`, `recipe`, `reference`, `manual`, `explanation`, `troubleshooting`, `faq`, `overview`, `suite-index`) to opt into genre-specific checks.
- Set `has_ui: true` to explicitly require UI orientation screenshots on a page, or `has_ui: false` to opt a non-UI architectural discussion out of the UI screenshot heuristic.

> [!NOTE]
> The pack needs a reader that supports `rego-libraries` and `rego.markdown: true`.
> The prose, list and visual pacing checks import shared helpers from the pack.
> Keep thresholds and weights in the individual checks. Rego checks share
> `input.document.markdown` for prose, breaks between prose segments and fence
> labels. Fence numbers follow the opening lines in source order. Keep heading
> or snippet context in findings because the prose omits frontmatter and code blocks.

---

## Option 2: Score plain Markdown docs with `checks/drafts/user-docs-quality`

For Mission Control's own `docs/` directory (or any non-OKF Markdown tree), run the draft executable factory check:

```shell
# Run fixture tests and score Mission Control's docs/ (default floor: mean >= 80, 0 errors)
mise run checks -- draft user-docs-quality

# Score any directory or single file directly with custom thresholds
mise exec -- moonx checks/drafts/user-docs-quality/check.mbtx --path docs/guides/getting-started.md --min-score 90

# Enforce both a directory mean floor and a per-document minimum score
mise exec -- moonx checks/drafts/user-docs-quality/check.mbtx --path docs --min-score 85 --min-doc-score 75

# Emit machine-readable JSON (draft format 1)
mise exec -- moonx checks/drafts/user-docs-quality/check.mbtx --path docs --json
```

### Exit codes

| Exit code | Meaning |
| --- | --- |
| `0` | Zero `error` findings and score meets `--min-score` (and `--min-doc-score` if given) |
| `1` | One or more `error` findings, score below floor, zero `.md` files found, or symlink / I/O error |
| `2` | Unknown flag or invalid score floor (usage error printed to standard error) |

### Fixing common findings

| Finding | Fast fix |
| --- | --- |
| `user-docs-missing-orientation` | Add `title:` and `summary:` (or `description:`) in frontmatter, or open with `# Title` + a 2-sentence lead-in |
| `user-docs-heading-hierarchy` | Keep one `#` title at the top and step down sequentially (`##` -> `###` -> `####`) |
| `user-docs-missing-sections` | Break pages over 250 words into 2+ descriptive `##` sections |
| `user-docs-long-paragraph` | Split paragraphs over 100 words into 2–3 sentences or convert enumerated items into a bulleted list |
| `user-docs-prose-run-moderate` | Break prose stretches over 150 words with a subheading, example, table, list, or callout |
| `user-docs-unbroken-prose-run` | Insert a table, list, callout, diagram, screenshot, or code block after 2–3 short paragraphs |
| `user-docs-long-list-item` | Trim bullets over 60 words, add bold lead-ins, or convert dense specifications into a lookup table |
| `user-docs-dense-list-run` | Break up walls of multi-sentence bullets (`> 200` words, avg `> 30` words/item) into a table or subsections with examples |
| `user-docs-visual-pacing-moderate` | Insert a worked example, table, diagram, callout, or screenshot before reaching 400 unanchored words |
| `user-docs-visual-pacing-heavy` | Break stretches over 650 words of prose and bullets with concrete examples, tables, diagrams, or callouts |
| `user-docs-low-visual-variety` | Add a second visual/structural element (table, list, callout, code example, Mermaid diagram, or image) |
| `user-docs-unlabeled-code-fence` | Add a language tag (`shell`, `yaml`, `toml`, `json`, `text`, `mermaid`, `layers`) to every opening fence |
| `user-docs-image-missing-alt` | Describe what the image shows inside `![Description here](path.png)` |
| `user-docs-long-section` | Add `###` subheadings inside sections longer than 500 words |
| `user-docs-page-overload` | Split guides over 3,000 words into focused pages (quickstart + task guide + reference) linked together |
| `user-docs-ui-needs-screenshots` | Add an orientation screenshot near the top (and a second focused view shot if `> 1200` words), or set `has_ui: false` for non-UI pages |
