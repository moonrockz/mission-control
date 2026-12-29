---
name: explain-diff-html
description: Generate a self-contained, script-free visual HTML diff explainer for a Delivery > Campaigns item (bug, vulnerability, commit, or patch), including Executive Summary, Risk & Blast Radius, file-by-file annotated hunks, and a Verification & Rollback checklist.
---

# Explain Diff HTML

Generate a concise, high-contrast, self-contained HTML visual diff report for a
`Delivery > Campaigns` item (`hunt-bundle.v1`).

## Input Contract (`mc-explain-diff-input.v1`)

When invoked via `MC_EXPLAIN_DIFF_CMD`, Mission Control supplies a JSON object on
stdin with:
- `campaign_id`, `item_id`, `title`, `kind`, `severity`, `tier`, `repo`
- `source_kind`, `source_label`, `diff_sha`, `diff_text`
- `symptom`, `impact`, `proposed_fix`, `findings`

Never run this skill against a `redacted: true` item (Mission Control refuses
redacted items fail-closed with HTTP `403` before invoking any skill).

## Output Contract

Emit either raw HTML or `{"html": "..."}` on stdout (max 512 KiB). Mission
Control passes agent HTML through a strict allowlist sanitizer and wraps it in a
locked canonical shell rendered inside `<iframe sandbox="" referrerpolicy="no-referrer">`:

1. **Zero JavaScript & zero external assets:** Do not emit `<script>`, `<style>`,
   `<iframe>`, `<form>`, inline `on*` handlers, `style=` attributes, or external
   `http(s):` URLs. Use native `<details open><summary>...</summary></details>`
   for collapsible sections and `#fragment` links only.
2. **Required sections (in order):**
   - **Executive Summary** — 2–4 crisp sentences: what changed, why it matters,
     and the human decision needed.
   - **Risk & Blast Radius** — security/auth, execution sinks, data/schema,
     contract/API, and test-coverage signals (plus inline `findings`).
   - **File-by-File Annotated Diff** — concise per-file commentary and key
     before/after lines.
   - **Verification & Rollback Checklist** — static `☐` verification steps and
     concrete rollback command (`git revert <sha>` when commit-backed).
3. **Redaction hygiene:** Cite related campaign items by ID only, never by title.
