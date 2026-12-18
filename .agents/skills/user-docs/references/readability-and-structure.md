# Readability, Anti-Wall-of-Text Craft, and Tone

Readers rarely read user documentation from line 1 to the end like a novel. They **scan**, **jump**, **copy**, **verify**, and **return later**. Every structural choice should reduce reading fatigue and help a busy person find the right answer in seconds.

## Concrete readability budgets

These budgets are enforced directly by `rules/user-docs.yaml` and `checks/drafts/user-docs-quality/check.mbtx`:

| Element | Target | Automated rule threshold | Why it matters |
| --- | --- | --- | --- |
| **Opening orientation** | Title + 1-sentence summary + 2–3 line intro | `user-docs-missing-orientation`: requires `title` + (`summary` or `description`) in frontmatter, or H1 + opening lead-in paragraph | Readers confirm they are on the right page within 3 seconds |
| **Heading hierarchy** | One `#` H1, sequential `##` -> `###` -> `####` | `user-docs-heading-hierarchy`: max 1 H1, no skipped levels | Keeps page outlines, TOCs, and screen readers coherent |
| **Sectioning** | Descriptive `##` headings every ~150–350 words | `user-docs-missing-sections`: pages `> 250` body words need `>= 2` H2 headings | Eliminates monolithic essays |
| **Paragraph length** | 2–4 sentences (~40–75 words) | `user-docs-long-paragraph`: max `100` words per prose paragraph | Prevents dense blocks that eyes bounce off |
| **Prose run length** | Alternate prose with visual anchors | `user-docs-prose-run-moderate` (`151`–`250` words, `-4`) and `user-docs-unbroken-prose-run` (`> 3` paragraphs or `> 250` words, `-10`) | Keeps vertical rhythm light and graduates density penalties instead of a binary cliff |
| **List item conciseness** | Short scannable bullets with bold lead-ins | `user-docs-long-list-item` (`> 60` words/item, `-4`) and `user-docs-dense-list-run` (`> 200` words averaging `> 30` words/item, `-6`) | Stops multi-sentence walls of text from hiding inside bullet lists |
| **Visual pacing across spans** | Drop an example, table, diagram, callout, or image every ~300–400 words | `user-docs-visual-pacing-moderate` (`401`–`650` unanchored words, `-5`) and `user-docs-visual-pacing-heavy` (`> 650` unanchored words, `-10`) | Prevents a single early snippet from covering 1,000+ words of plain prose and bullets |
| **Visual/structural variety** | Mix prose with tables, lists, callouts, code, diagrams, images | `user-docs-low-visual-variety`: pages `> 350` body words need `>= 2` distinct visual/structural element kinds | Breaks monotony and communicates structure at a glance |
| **Section length** | Focused subsections | `user-docs-long-section`: max `500` body words per section | Encourages clear `###` subheadings for long topics |
| **Page length** | Focused single-purpose pages | `user-docs-page-overload`: flags pages `> 3000` body words | Prevents cognitive overload; prompts splitting or progressive disclosure |
| **Code fences** | Always specify language/info string | `user-docs-unlabeled-code-fence`: non-empty fence tag required | Enables syntax highlighting and clarifies shell vs. config vs. output |
| **Images** | Always include descriptive alt text | `user-docs-image-missing-alt` (`error`): non-empty alt text required | Required for accessibility and clarity when images load slowly |
| **UI orientation screenshots** | Show the workspace layout and key screens | `user-docs-ui-needs-screenshots`: UI pages need `>= 1` screenshot (`>= 2` when `> 1200` body words) | Orients readers visually in the UI instead of describing layouts in text alone |

---

## Visual and structural breakers (the anti-wall-of-text toolkit)

When a draft feels heavy, transform dense prose into the matching structural element:

| When your paragraph contains... | Replace or supplement it with... |
| --- | --- |
| 3+ items listed with commas ("supports A, B, C, and D") | A **bulleted list** with **bold lead-ins** |
| Sequential user actions ("first do X, then Y, then Z") | A **numbered list** (`1.`, `2.`, `3.`) — one action per step |
| Options, flags, comparisons, or symptom-to-fix pairs | A **Markdown table** with crisp column headers |
| Relationships, pipelines, state machines, or layers | A **Mermaid diagram** (`flowchart`, `sequenceDiagram`, `stateDiagram-v2`) or a **`layers` stack** |
| UI layouts, visual results, or spatial navigation | A **cropped, annotated screenshot or SVG image** with descriptive alt text |
| A side-effect, prerequisite, shortcut, or security hazard | A **GitHub callout** (`> [!NOTE]`, `> [!TIP]`, `> [!IMPORTANT]`, `> [!WARNING]`, `> [!CAUTION]`) |
| A guiding principle, real user question, or exact error excerpt | A **blockquote** (`> ...`) |
| Commands, configs, or API calls | A **labeled code fence** (`shell`, `toml`, `yaml`, `json`) followed by **expected output** |

### Callout discipline

Use callouts selectively so they keep their visual weight:

- `> [!NOTE]` — Helpful context that a reader can safely skim past.
- `> [!TIP]` — A shortcut, time-saver, or best practice.
- `> [!IMPORTANT]` — Key requirement the user must know to succeed.
- `> [!WARNING]` — Potential mistake, breaking change, or surprising behavior.
- `> [!CAUTION]` — Irreversible action, data loss, or security risk.

> [!WARNING]
> **Do not stack callouts back-to-back** and never hide mandatory step instructions inside a callout. If everything is highlighted, nothing stands out.

## UI screenshots and visual orientation

Text alone rarely orients a reader in a graphical interface. Whenever a page documents a web app, desktop app, sidebar, panel, dialog, or interactive screen, **show the UI early and often**:

1. **Lead with an orientation screenshot:** Near the top of a UI guide, show the full workspace with neutral example data so the reader immediately maps names like *strip*, *sidebar*, *top bar*, and *main area* to what is on their screen.
2. **Pair major views and workflows with focused screenshots:** On UI guides over `1200` words, include at least two screenshots — one full-workspace overview plus cropped shots for key dialogs, tabs, or drawers so labels remain legible without squinting.
3. **Keep captures clean and reproducible:**
   - Use realistic example projects and neutral paths (never personal usernames or private local paths).
   - Capture at `2x` HiDPI (for example, `960x560` viewport rendered at `1920x1120` for full-app orientation shots).
   - Keep screenshots legible in both light and dark documentation themes (pair light/dark captures where the site supports theme switching, or use clean borders).
   - Script captures with Playwright or a headless browser against deterministic fixtures whenever possible so screenshots can be refreshed cleanly as the UI evolves.
4. **Write descriptive alt text:** Describe the visible view and key landmarks (for example, `![Mission Control workspace showing the left icon strip, project sidebar, and Knowledge Scoring tab](/assets/screenshots/knowledge-scoring.png)`), never generic names like `screenshot.png`.
5. **Opt out explicitly when needed:** For an architecture or reference page that discusses UI internals without guiding users through screens, set `has_ui: false` in frontmatter to suppress the UI screenshot heuristic.

### Before and after: breaking a wall of text

**Hard to scan (wall of text):**

> To configure validation, create `.config/mission-control/config.toml` in the workspace root and add a `[kb]` section with `use` pointing to your rule packs, and you can also set `overridable` if bundles are allowed to relax specific rules, and you can add `[kb.weight]` with quoted decimal weights like `"8"` or `"0.5"` so exact decimal precision is preserved rather than floating point, and remember that the server only reads committed project files and ignores local overrides like `mission-control.local.toml`.

**Approachable and scannable:**

Create `.config/mission-control/config.toml` in your workspace root:

```toml
[kb]
use = ["openspec", "./rules/user-docs.yaml"]
overridable = ["user-docs-page-overload"]

[kb.weight]
user-docs-missing-orientation = "10"
```

| Key | Purpose |
| --- | --- |
| `kb.use` | Built-in profiles and YAML rule packs to run |
| `kb.overridable` | Rules that child bundles may relax or disable |
| `kb.weight` | Exact scoring weights (quote decimals like `"0.5"` to avoid floating-point rounding) |

> [!NOTE]
> The server reads only committed project configuration files. Local files such as `mission-control.local.toml` apply to CLI runs only.

---

## Progressive disclosure for readers

Do not force a first-time reader to absorb advanced configuration before their first success:

1. **Layer 1 — Immediate win:** Default path, minimal example, zero optional flags.
2. **Layer 2 — Common customization:** Most-used 3–5 options in a compact table.
3. **Layer 3 — Deep dive / edge cases:** Linked reference page, troubleshooting guide, or architecture explanation.

When a page crosses ~1,500–2,000 words, ask: *"Are two different reader jobs sharing this page?"* Splitting a 4,000-word mega-guide into a 600-word quickstart, a 900-word task guide, and a structured reference table dramatically improves both reader satisfaction and search relevance.

---

## Approachable tone and using ASD-STE100 wisely

Great user documentation feels **calm, direct, human, and respectful** — never patronizing, robotic, overly cerebral, or bloated with AI filler.

### Core voice habits

- **Address the reader directly ("you")** and use **active voice** (*"Run `mission-control web .`"* instead of *"The web UI can be launched by executing..."*).
- **Ban dismissive words:** Never write *"simply"*, *"just"*, *"obviously"*, *"easily"*, or *"trivial"*. If a step fails for a reader, those words feel condescending.
- **Cut AI slop and marketing fluff:** Skip empty throat-clearing (*"In today's fast-paced world..."*, *"seamlessly leverages..."*, *"delve into..."*). Start with what the reader actually gets.
- **Lead with the user's goal, not internal architecture:** Say *"Check your docs before pushing"* before explaining the underlying engine.
- **Name concrete values and expected outcomes:** Show the exact command, file path, and output line.

### ASD-STE100 as an anti-slop guardrail, not a straitjacket

In Mission Control, **ASD-STE100 Simplified Technical English** exists to prevent bloated AI slop — **not** to force stilted, robotic, or overly cerebral phrasing in user documentation.

- **Keep the clarity habits STE encourages:** short sentences, active verbs, one clear meaning per technical term, and zero filler.
- **Relax strict STE vocabulary whenever it hurts the doc:** if natural, warm, idiomatic phrasing makes a tutorial, guide, hint, or troubleshooting page clearer and more enjoyable to read, choose the great user doc over rigid STE compliance.

| What to keep from STE | When to relax strict STE |
| --- | --- |
| Crisp procedural sentences (`<= 20` words) and clear imperatives (*"Run..."*, *"Open..."*) | Warm transitions, friendly analogies, and natural everyday phrasing that help beginners feel welcome |
| Concrete nouns and consistent product terms | Idiomatic headings, conversational FAQ answers, and engaging walkthrough copy |
| Zero vague buzzwords or filler paragraphs | Expressive words that convey nuance better than a mechanical synonym |
