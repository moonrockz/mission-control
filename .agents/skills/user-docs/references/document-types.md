# User Documentation Types and Blueprints

Readers arrive in different mental states: anxious beginners want a safe first win, busy builders want a fast recipe, stuck operators want a symptom-to-fix table, and curious engineers want to understand *why* a system works the way it does.

Building on the [Diataxis](https://diataxis.fr/) compass plus proven patterns from Stripe, Astro/Starlight, Tailwind CSS, FastAPI, Supabase, Cloudflare, Elixir, and *The Rust Book*, choose **one primary genre per page** and link across genres instead of mixing them into one overwhelming page.

## Quick selector: which document type do I need?

| Reader question | Document type | `doc_type` value | Primary goal |
| --- | --- | --- | --- |
| "Teach me from zero with a safe first win." | **Tutorial** | `tutorial` | Guided hands-on learning |
| "Walk me through a realistic end-to-end scenario." | **Walkthrough** | `walkthrough` | Multi-step realistic journey with checkpoints |
| "How do I accomplish task X right now?" | **How-to guide** | `how-to` | Goal-oriented practical steps |
| "Give me a copy-paste pattern for a common case." | **Recipe** | `recipe` | Compact, self-contained solution pattern |
| "What quick shortcut, gotcha, or pro tip helps here?" | **Hints & tips** | *(embedded callouts or tip sheet)* | High-leverage advice without a full guide |
| "It broke with error Y — how do I fix it?" | **Troubleshooting** | `troubleshooting` | Symptom -> cause -> verified fix |
| "What are the answers to common doubts?" | **FAQ** | `faq` | Fast question-and-answer lookup |
| "What are all the flags, fields, APIs, or limits?" | **Reference / Manual** | `reference` / `manual` | Accurate, structured lookup tables |
| "Why does this exist and how do the parts fit?" | **Explanation** | `explanation` | Mental models, architecture, trade-offs |
| "Which product in this suite do I need, and where do I start?" | **Overview / Suite index** | `overview` / `suite-index` | Orientation and cross-product navigation |

> [!TIP]
> **One page, one job.** If a tutorial starts listing every CLI flag, move the flag table to a **Reference** page and link to it. Keeping pages focused is the fastest way to stop cognitive overload.

---

## Learning-oriented genres

### 1. Tutorial (`doc_type: tutorial`)

A tutorial takes a newcomer by the hand to a working result in under 5–10 minutes ("time to first Hello World"). Inspired by FastAPI's progressive steps, Astro's "Build a Blog", and *The Rust Book*.

**Blueprint:**

1. **Title & one-sentence outcome:** State what the reader will build.
2. **Before you start (Prerequisites):** Short bulleted list with exact versions and verify commands.
3. **Numbered steps (`1.`, `2.`, `3.` or `## Step 1: ...`):** One clear action per step, copy-pasteable code block, and **Expected output** right after each command so the reader knows they succeeded.
4. **Checkpoint visual or diagram:** Show what the running state looks like — include a cropped UI screenshot for graphical flows (or ASCII/Mermaid flow / JSON output for CLI flows) so the reader knows they are looking at the right screen.
5. **What you learned & Next steps:** 2–3 links to the next tutorial, a how-to guide, or a reference page.

**Avoid:** Explaining every optional flag, offering three competing ways to install in step 1, or leaving the reader unsure whether a step worked.

### 2. Walkthrough (`doc_type: walkthrough`)

A walkthrough guides a reader who knows the basics through a complete, realistic workflow (for example, proposing, validating, reviewing, and shipping a change across tools).

**Blueprint:**

1. **Scenario & architecture diagram:** One short Mermaid flowchart showing the full journey before step 1.
2. **Sample workspace setup:** Exact starting state or fixture.
3. **Phased steps with verification gates:** Group steps into 3–5 logical stages; end each stage with a concrete check ("You should see...").
4. **Common pitfalls callouts (`> [!WARNING]` / `> [!TIP]`):** Place edge-case hints next to the step where they occur.
5. **Summary & related recipes:** Link to standalone recipes for variations.

### 3. Conceptual explanation (`doc_type: explanation`)

Explains *why* a system is designed the way it is, its mental model, trade-offs, and boundaries. High risk for walls of text — anchor every major idea with a visual.

**Blueprint:**

1. **Core idea in 3 lines:** Plain-language summary before technical terms.
2. **Visual mental model:** Mermaid diagram, `layers` stack, or annotated screenshot.
3. **How the parts interact:** Short `##` sections (`<= 400` words each) with comparison tables ("Option A vs. Option B") and concrete worked examples.
4. **Design trade-offs & limits:** Honest table of what the system guarantees and what it intentionally does not do.
5. **Further reading:** Link to the matching Reference and How-to pages.

---

## Task-oriented genres

### 4. How-to guide (`doc_type: how-to`)

Assumes basic familiarity and solves one real-world goal cleanly. Headings start with action verbs (*"Configure custom rules"*, *"Connect a desktop instance"*).

**Blueprint:**

1. **Goal & prerequisites:** 2–3 bullets; skip conceptual preamble.
2. **Ordered procedure:** Numbered steps with minimal, runnable code/config blocks — and for UI tasks, include a focused screenshot showing the target panel, tab, or dialog.
3. **Verify it works:** One command or UI check that proves success.
4. **Variations or troubleshooting hints:** Optional short callouts or links.

### 5. Recipe (`doc_type: recipe`)

A compact, self-contained pattern for a recurring real-world task (popularized by Astro's Recipes and Tailwind CSS component examples).

**Blueprint:**

1. **When to use this recipe:** 1–2 sentences naming the exact problem.
2. **Complete working snippet:** Copy-pasteable configuration, policy, or code block.
3. **How it works (short breakdown):** 3–5 concise bullets explaining the key lines.
4. **Customize it:** Small table of knobs/placeholders the reader can swap.

### 6. Hints, tips, and cheat sheets

Hints work best in two forms:

- **Inline callouts** inside guides (`> [!TIP]`, `> [!NOTE]`, `> [!WARNING]`, `> [!CAUTION]`) placed immediately beside the step they affect — never hiding mandatory steps inside a callout.
- **Quick-reference cheat sheets** (tables of keyboard shortcuts, CLI one-liners, or common patterns grouped by task).

---

## Problem-solving genres

### 7. Troubleshooting guide (`doc_type: troubleshooting`)

Readers arrive stressed, often pasting an exact error message into search. Optimize for instant symptom matching.

**Blueprint:**

1. **Quick diagnostic command:** Start with a one-line health check (such as `mission-control doctor`) when one exists.
2. **Symptom-by-symptom sections (`##` or `###`):** Use the **exact error text or observable symptom** as the heading so search lands straight on it.
3. **Consistent 3-part pattern per symptom:**
   - **Symptom:** What the user sees (exact message or behavior).
   - **Cause:** One or two sentences explaining why.
   - **Fix:** Concrete numbered steps or command to resolve and verify.
4. **Quick symptom table** at the top when there are 5+ issues.

### 8. Frequently Asked Questions (`doc_type: faq`)

Answers recurring questions cleanly without forcing readers through full manuals.

**Blueprint:**

1. **Group questions by theme** (`## Installation`, `## Licensing`, `## Performance`).
2. **Write each heading as the exact question** readers ask (`### Can I use this without Docker?`).
3. **Lead with a direct "Yes." / "No." / one-sentence answer** in the first line, followed by 1–3 sentences of context and a link to the authoritative guide or reference.

---

## Lookup & suite-level genres

### 9. Reference manual (`doc_type: reference` or `doc_type: manual`)

Structured, accurate, predictable lookup documentation (CLI commands, configuration keys, API types, file formats, exit codes, limits).

**Blueprint:**

1. **Purpose & syntax summary:** One-line description + synopsis block.
2. **Lookup tables:** Dedicated tables for **Options / Parameters**, **Types & defaults**, **Return values / Exit codes**, and **Limits**. Avoid burying parameter rules inside narrative paragraphs.
3. **Minimal examples:** One canonical example per major mode (request + response, input + output).
4. **Compatibility & version notes:** Clear table or callout for breaking changes or version boundaries.

### 10. Project overview and multi-product suite index (`doc_type: overview` / `doc_type: suite-index`)

Essential when documenting a **suite of products, apps, and composable libraries** (like Cloudflare's developer platform, Supabase's stack, or Mission Control's apps + libraries). Great suite docs prevent the #1 multi-product complaint: feeling like disconnected tools glued together.

**Blueprint:**

1. **Suite value proposition (3 lines):** What the suite solves as a whole.
2. **Suite map diagram:** Mermaid or `layers` diagram showing how products connect.
3. **"Choose your path" decision table:** Map user personas/goals to the exact product and quickstart link:

   | If you want to... | Start with | Time |
   | --- | --- | --- |
   | Manage projects visually | Desktop / Web App quickstart | 2 min |
   | Validate knowledge in CI | CLI `kb validate` guide | 3 min |
   | Embed the parser in MoonBit | `moonrockz/okf` library guide | 5 min |

4. **Shared concepts across the suite:** One short section linking to shared terminology, auth, config files, and version compatibility so users do not re-learn basics for every product.
5. **Product maturity / status badges:** Clearly label stable vs. preview/draft components so users never hit surprise gaps.
