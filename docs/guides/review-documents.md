---
title: Read and review documents
summary: Read a change, try an HTML design and leave comments that follow a document.
order: 2
---
# Read and review documents

For a change, select **Delivery**, choose the run and open **Review**.
For a workspace document, select **Knowledge** and open **Knowledge Base**.
Both readers let you switch between cards, a preview and the source.

## Read documents

In Review or the Knowledge Base, choose **Reading** to
[read a Markdown document or listen to it](web-ui.md#read-a-document-or-listen-to-it).
When you exit Reading, you return to the document view you chose.

Use the controls above the document to switch views.

| View | What it shows |
| --- | --- |
| **Structured** (the default) | a card for each `##` section, with its diagrams and code. In Review, a specification also has a card for each requirement. |
| **Preview** | the formatted text, as one page |
| **Source** | the lines of the file, with line numbers |

The cards of the Knowledge Base do not show the frontmatter of the document.
**Source** shows it.

![Mission Control Review reading packet in Structured mode showing a requirement card of a proposed requirements specification with highlighted EARS clauses and the Scorecard and Rego Gates panel](/assets/screenshots/review-packet.png)

Above a document in Review, you see its kind and its title. A Markdown document also
has its reading time there.

The **Metadata** tab of the inspector has the path of the file. For a document of a
change, it also has the score of the change and its gates. Only a gate that needs
attention has a colored mark. For an HTML design, the reading time is in **Metadata**.

### Read an HTML design

Open a change in **Review** and select **Design**. If the design is an HTML
page, you can follow its table of contents and expand sections in the preview.
Choose **Source** to see the original HTML with line numbers.

A proposal or design can also link to an example. Select the link to open
the example inside the same review. Check the file name and revision above
the page. **Back to document** returns you to the link you followed.

The preview starts with scripts off. If a page needs a script to draw its
contents, check the screen captures supplied with the document. You can
still open **Source**. When a file is missing, the reader keeps its
description and explains why it could not load. Choose **Refresh files**
after restoring the file.

#### Try an example

Choose **Expand preview** for more room when a page is visible. If you
see only screen captures, open **Source** to inspect the page.

In a browser, choose **Start interactive preview** to try a supported
example. A sample approval changes only the example. **Reset** starts it
again. **Close** stops it and shows the static page. The preview can use
local images and styles. It cannot use the network, the project or the
desktop folder picker. Examples that need a full browser environment may
only work in part. The desktop app keeps scripts off.

The illustration below shows an interactive design inside the document reader.
The perspective selector in the example belongs to the design. In the live
app, open [Account](home.md#switch-today-personas) to change persona.

![A linked review queue example with Back to document, Source, Reset and Close above the preview](/assets/screenshots/html-review.png)

### Resource views, cards and tags

In **Structured** mode, the server builds a resource view for a document in the
workspace tree: an outline of its parts and the facts that classifiers attach to
each part or text range. The page loads the document text and the view together
and pairs them only when their fingerprints match.

- **Cards from parts:** Each level-2 section part with body text below its
  heading becomes a section card. Consecutive blocks that sit outside any
  section part (such as an introduction before the first heading) form an
  **Overview** card. Frontmatter and the document title heading do not make
  cards.
- **Tags:** A section card shows one tag for each `type` fact attached to its
  part (for example, `Purpose` or `Delta Section`).
- **Requirements in Review:** Review names each specification file a
  **Requirements specification** and shows its baseline: **Current** for an
  accepted specification, and **Proposed** for a specification that a change
  proposes. Each trusted `Requirement` part with a `name` renders as a
  requirement card with its EARS pattern badge, highlighted EARS role spans,
  marks for sentences that do not parse as EARS, and scenario cards with one row
  per clause. Any prose before the first requirement of a section stays in a
  section card above those requirement cards. The Knowledge Base reader renders
  the same file as section cards with tags only.
- **Change badges:** A requirement card of a proposed requirements
  specification shows the badge **Added**, **Modified** or **Removed**, from
  the built-in `requirement-change` fact about its part. A requirement of a
  current requirements specification, and a requirement outside each delta
  section, has no change badge.

#### One OpenSpec reader across Plan, Build, Review, and `kb validate`

The server OpenSpec adapter builds its requirements, scenario clauses, task
items, and diagnostics from the same `ResourceView` projections (including
the built-in Rego classifiers `openspec-renames` and `openspec-tasks`) that
Review cards and `kb validate` read. A heading without a name (`### Requirement:`)
or a section tagged `type: Requirement` only by a workspace pack produces no
requirement card and is not counted. If a Rego classifier fails or exceeds a
host limit, the view records a `classifier-problem` fact and the intent
projection records a `ParseProblem` diagnostic for that document.

| Text | Before | After |
| --- | --- | --- |
| `## added requirements` in lower case | Not read | Read |
| `### Requirement:` before the first delta section or under another level-2 heading | Not read | Read, with no change badge |
| `### Requirement:` with no name | Card titled `Requirement` | No card and not counted |
| A requirement heading or task line in a fenced code block | Read | Not read |
| `- WHEN ...` without `**` marks | Read | Not read |
| `- **when** ...` in lower case or `- **GIVEN** ...` | Not read | Read as a WHEN clause |
| Two `- **WHEN**` clauses in one scenario | Joined with a space | Joined with ` AND ` |
| `* [x] 2.1 ...` and `- [~] 2.2 ...` | Not a task | Read as tasks (the second is not done) |
| `- [ ] 1. Write the docs` | Code `1.` | Empty code; label keeps `1.` |
| A proposed requirements specification with only renames | `EmptySpec` diagnostic | No `EmptySpec` diagnostic |

For the full table of intended differences from the removed line parsers, see
[OKF and OpenSpec](okf-and-openspec.md#one-reader-for-openspec-files).
- **Documents without a view:** While the first view is loading, **Structured**
  mode shows untagged section cards from the document lines. Documents from a
  mounted folder outside the workspace tree also use those untagged section
  cards and show no notice. If the server cannot build a view or an outline, or
  the page cannot decode the reply, a notice explains why above the fallback
  cards. If the view is built with a partial input problem (such as an invalid
  `openspec/ears.yaml` lexicon or a symlinked `.mission-control/resources.jsonl`),
  the cards, tags and highlights of the view still appear below a notice that
  names each skipped input.

## Comments on documents

A comment is a remark on a document of a project, or on a range of its text. A
reply makes a thread, and a thread is open or resolved.

- The **Comments** tab of the inspector shows the threads of the open document,
  next to the **Links** tab of the Knowledge Base and the **Metadata** tab of
  Review. The number on the tab is the number of open threads. Add a comment or a
  reply there, and resolve or reopen a thread.
- To add a comment on a range, open the document in **Source** mode, select the
  text and select **Add comment**. A form opens below the last selected line, so
  you can write the comment where you read. **Cancel** closes the form. A mark
  shows the range of each thread. When the text of a range is no longer in the
  document, the thread says so and keeps the quote. Select a mark to show its
  thread in the **Comments** tab.
- **Structured** and **Preview** show the marks too. When the quote of a thread
  occurs once in its paragraph, list item, table cell or heading, that text is
  highlighted. Else a pin in the margin of the block, or of the card title,
  counts its threads. Select a highlight or a pin to show the thread in the
  **Comments** tab. When the file changed after the document was loaded, these
  modes show no marks until the next load.
- In **Structured** mode, each card has a **Comment** button. It opens a form at
  the end of the card for a comment on the whole document. Only one form is open
  at a time; a form that moves to another card keeps its text.
- **Comments** in Review shows the comments of the whole project, with the counts of
  the threads, of the open threads and of the detached documents. It does not
  need an open document.

### Comment on a preview

Open **Comments** to comment on the HTML page. Describe
the screen and the steps you took, or select text in **Source**. The thread
records the page, the document you opened it from and the revision of its
local files. Even a change to a style sheet can make a draft out of date.
If the save fails, copy your draft before refreshing. Compare the new
preview before you submit it again. Earlier threads stay in the history
without highlighting text on the new preview.

### Find comments after a move

A comment stays with its document when you move or rename the file, for example
when OpenSpec archives a change. When Mission Control cannot find the file, the
document is detached: **Comments** shows its threads and the files that it can be,
and you select the file to attach it to.

Mission Control writes the comments into the project, so they go into Git with the
files:

| File | Content |
| --- | --- |
| `.mission-control/comments.jsonl` | the comments and the states of the threads, one event on each line |
| `.mission-control/resources.jsonl` | where each document with comments is, one event on each line |
| `.mission-control/.gitattributes` | `*.jsonl text eol=lf merge=union`, so that Git merges the comments of two branches with no conflict. Mission Control keeps your other lines in it. |

Mission Control only adds lines to the two logs. A comment is a
[W3C Web Annotation](https://www.w3.org/TR/annotation-model/). The author of a
comment is the `user.email` of `git config`, or `human:local` when the project has
none. A comment can be on a file of at most 2 MiB, and its text has at most 16384
bytes.

Mission Control 0.9 kept the comments in `.mission-control/notes.jsonl`. When a
project has this file, Mission Control does not show its comments and does not
save a new comment. Select **Convert** in the **Comments** tab, or in **Comments**
in Review. Mission Control adds the comments of the old file to
`.mission-control/comments.jsonl` with their identifiers, and then removes the
old file. Commit the two files together.

## Delivery checks

**Delivery checks** answers one question: can this change be delivered, and does it
repeat existing code? Earlier versions called this screen **Decision & DRY**.

1. Open a change in **Delivery -> Review**.
2. Select **Delivery checks** above the document. The screen opens with the results of
   that change.

You can also open it from the first page of Review. In **Today**, the actions
**Find reusable code**, **Compare source** and **Explain the score** of a work item open
the tab that fits. If no change has the name of the work item, the screen shows the last
change that you selected, or the first one. With several changes, you can select a
different one below the title.

To go back to the document, select its name above the title.

| Tab | What you learn |
| --- | --- |
| **Results** | **Allow** or **Hold**. Required checks that did not pass come first, each with its reason. Then come the other required checks, the advice, and the digests for a replay. |
| **Repeated code** | Which new code repeats existing code, where both are, and how sure the analyzer is. |
| **Compare source** | The two pieces of code side by side, from the snapshot that was checked. |

On a narrow screen, the tabs wrap to keep all three names visible.
With a tab in focus, press Left or Right to switch tabs, even across rows.

![Delivery checks on a phone with Results, Repeated code and the selected Compare source tab](/assets/screenshots/review-check-tabs-narrow.png)

![Delivery checks with the tab Results: the change Billing fee alignment is on hold because a review approval is missing, five required checks passed, and the advice about repeated code has a score of 90 out of 100](/assets/screenshots/review-scoring-rules.png)

Advice never changes **Allow** or **Hold**. A change with a high score can still be on
hold, for example when an approval is missing.

The score has the name **DRY**, which means "do not repeat yourself". A part that the
analyzer does not assess shows **Not assessed**, and no points. If a check that the
score needs is missing, the score shows **Incomplete**.

![The tab Repeated code: the new function compute_bill_fee matches the existing function compute_fee, with a match confidence of 80 and a reuse confidence of 92](/assets/screenshots/review-dry-finding.png)

![The tab Compare source: the new function and the existing shared function side by side with line numbers](/assets/screenshots/review-dry-compare.png)

- **With the keyboard:** the Left, Right, Home and End keys move between the tabs.
- **Without `[dry]` in `mission-control.toml`:** the required checks still work, and
  **Repeated code** tells you what to add. See
  [Assess source reuse](source-reuse.md#inspect-dry-in-delivery-review).
- **From the command line:** `mission-control decision evaluate --workspace <name>`
  gives the same result. `mission-control decision replay` checks a result that you
  saved. See
  [Evaluate and replay delivery decisions](capabilities-and-policy.md#evaluate-and-replay-delivery-decisions).

## Next steps

- [Check a document score](workflows-and-scoring.md#scorecards-gates-and-the-scoring-tab) to find the parts that need work.
- [Respond to a revision request](home.md#my-reviews-and-approval) from **My reviews**.
