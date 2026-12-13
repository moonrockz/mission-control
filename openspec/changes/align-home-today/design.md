# Design

## Context

Wave 6 supplies real review tabs, a pending count and a shared perspective action. The archived Today example uses sample findings. The runs report instead supplies branch, health and pull request facts. Account already has a popover for local profiles.

## Goals / Non-Goals

Give the user a direct path from an assignment to its resources. Keep the strip, sidebar, review workflow and repository access rules. No new service, storage or permission changes are needed.

## Decisions

### UI-1. Choose a perspective in Account

An engineer opens the initials at the bottom of the strip. A labelled native Home perspective select in the popover sends the same action as the palette, even if profiles have not loaded. Keep the profile radios separate. A perspective changes the question and order. It gives no authority and does not select a profile. Show the current choice in the breadcrumb. Remove the five duplicate tabs. This costs one click and frees the header for work.

### UI-2. Filter Today before counting

The user selects payments from Scope on the right of the Today tab row. Entire suite means all listed projects. Filter by project ID before aggregating runs, work, notices and events. Keep refresh and membership independent. Forget a removed scope. During explicit repository discovery replace Scope with the project name and return control, then restore the tracked selection. Unlike the example, only Today filters by project and only an in-scope row can remain selected. My reviews stays cross-project so a filter cannot hide a decision or move a draft.

### UI-3. Select one action

Use the source kind and external ID for merged work. A newer report can change the representative project. Keep the project and workspace that supplied each resource path. Use project and number for pull requests and project and run key for runs. Resolve against the ordered list. Default to the first available item and retain selection through perspective changes, including the default row. Discard stale selection if it vanishes. For example, selecting NW-42 shows its reported status and summary. Use the supplied paths for product, capability, component and document navigation. Prefer catalog labels when loaded and readable path names otherwise. Show only supplied policy data. Use the host link as the primary action or the first useful workspace destination if there is no host. Do not invent a link for an item with no destination. Keep the existing Back action and restore keyboard focus. Pull requests open on their host and runs open in Delivery.

### UI-4. Give the work the most space

```text
Today   My reviews (3)                       [Entire suite]
Today > Engineer
What should I work on, and what can I reuse?
Runs in flight   Off plan   Open pull requests
----------------------------------------------------------
Action items (2)              | Status              NW-42
  source, ID, status          | Title and summary
  title and component         | Connected path and action
----------------------------------------------------------
Work in flight and Parked     | Recent
Refresh times and repository controls
```

Use the theme font, a balanced 22–33 px question, 15 px row titles and smaller metadata. Left align both columns at 1.13 to 1. Use the theme foreground, muted foreground, background, soft surface and brand pairs. Reserve the accent for the selected edge, icon tile, links and primary action. Stack on narrow canvases and contain scrolling within the table. Test all eight scheme and appearance pairs at 4.5 to 1 or higher.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A late reply changes the order | Match the selected key against current facts and test reordering. |
| A run name occurs twice | Use the project and run key, including the branch. |
| A source is unavailable | Keep the existing notices and unknown pull request count. |
| A long project title or path fills a phone | Limit the selector width and wrap detail text. |

## Migration Plan

Ship the CSS and web application in the same server bundle. Revert them together to roll back.

## Review record

### Adversarial review

An independent adversarial reviewer (Codex, gpt-6.2-sol) checked the proposal,
design, requirements and tasks against `0cff66e4` before implementation.
The verdict was holds with conditions. The review found two P1 issues.

| Finding | Closure condition | Evidence |
| --- | --- | --- |
| A fresher report can change the project of a merged assignment. | Keep a selected non-first row when the representative changes. | The two-workspace regression in `apps/web/state/home_work_wbtest.mbt` selects gh#42 and receives a newer report from a second project. It asserts the new representative and the unchanged work key. |
| A path from the older report can open in the wrong workspace. | Resolve the link in the workspace that supplied it and return to the same row. | The same regression opens a document supplied only by the older report, checks the project and workspace, then checks selection and focus on Back. |

Both behaviors passed on macOS with `moon test apps/web/home apps/web/chrome apps/web/state apps/web/theme tests/web-laws --target js` (626 tests).
The discovery regression in `apps/web/state/home_wbtest.mbt` covers project removal.
The Account test in `apps/web/chrome/strip_wbtest.mbt` covers the picker before profiles arrive.
The delivery manager recommended continuing after the requirements and after the design corrections.

### Code review

An independent Codex reviewer checked the working tree against `0cff66e4`,
including the new Home actions, tests and OpenSpec change. Two P2 findings
required corrections.

| Finding | Closure condition | Evidence |
| --- | --- | --- |
| A Jira assignment can borrow a GitHub URL. | Name the provider of the URL and offer that destination only once. | The merged assignment in `apps/web/home/today_wbtest.mbt` has no Jira URL. The test checks for one GitHub link labelled with its PR number and no Jira action. The PR, run and document controls include the visible label in their accessible name. |
| A vanished action can regain selection on a later refresh. | Keep the new selection when the old item reappears and preserve it across a failed read. | The authoritative refresh test in `apps/web/state/home_work_wbtest.mbt` selects B, retains B on failure, receives A alone and keeps A when B returns. |

On macOS, the affected JS tests first failed on the old labels and stale
selection (624 of 627 passed). After the fixes, all 627 passed with
`moon test apps/web/home apps/web/chrome apps/web/state apps/web/theme tests/web-laws --target js`.

### Documentation review

- **Scope** — The Home sections of `docs/guides/web-ui.md` cover the web UI changes.
- **Automated rubric** — `mise run checks -- draft user-docs-quality` gave the guide 92/100 (A), mean 96.35/100 (A) over 23 documents, zero errors.
- **UI and screenshot parity** — Aligned. The guide pairs the picker and shortcut with `home-perspective.png`, scope, summary, selection, linked resources and activity with `home-today.png`, and the shared header with `home-my-reviews.png` and `home-review-approval.png`. These are HiDPI captures of a sample project under `site/assets/screenshots/`.
- **Findings** — P3 confirmed. The existing guide exceeds the page length target at `docs/guides/web-ui.md:6`. A separate guide for each area would shorten navigation. The Home section uses headings and a perspective table to keep the steps together.
- **Verdict** — Ready to ship.

## Verification on macOS

- `mise run check` passed all eight steps. After the review fixes, lint,
  validation, the web JS tests (632 passed including the root package) and
  the affected browser checks passed with the regenerated bundle.
- `mise run test:browser` passed 192 application, 3 storage and 39 policy
  checks across Chromium, Firefox and WebKit. The Home scenarios exercise
  Account with Enter, Tab and Escape, scope and discovery, the palette,
  Product, Capability, Component and document links, Back and 390 px layout.
- A local capture run checked the Account picker and the Today layout at
  390 and 1440 px in four schemes with light and dark appearance. The theme
  tests and laws check the required contrast ratios.
- `mise run test:scripts` passed 36 scripts. The docs build, site validator
  and site tests passed, including the Chromium smoke test.
