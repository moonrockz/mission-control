# Design

## Context

The views are pure functions in `apps/web`. `apps/web/review/live.mbt` draws the reader, the packet list and the `Metadata` tab. `apps/web/chrome/shell.mbt` draws the top bar and the project header. `apps/web/home` draws Today. The [proposal](proposal.md) gives the reason for the change.

## Goals / Non-Goals

**Goals:** A person who opens Home sees the next work first. A person who opens Review sees the document first. Each fact stays within reach.

**Non-Goals:** This change adds no setting and no new view. It does not change the Knowledge Base reader, or the rules for scores and gates. Plan and Build only change where they share the top bar, the project header and the tabs of the inspector. In the detail card of Home, only `Check repository access` changes: it had no style. Pull request 269 changes the rest of that card.

## Decisions

### CALM-1. A label stays when it supports a decision

For each label we asked which decision or action it supports. A label that repeats another one goes away. The facts move as follows:

| Fact | Before | After |
| --- | --- | --- |
| Grade of the workspace | Top bar, project header | Top bar, with the score. A narrow top bar shows the letter only. |
| Score of the change | Packet card, gates card | Gates card. The picker still shows it for each change, to compare them. |
| Kind and baseline | Document header, packet row, `Metadata` | Document header as text |
| Path | Document header, `Metadata` (folder) | `Metadata` (file) |
| Folder name of the change | Packet card, `Metadata`, header | In the path, and in the tooltip of the picker |
| Reading time | Document header, `Metadata` | Document header. A design in HTML has no reading controls there, so it keeps the row in `Metadata`. |
| Number of tasks | Packet card, packet row (two times), `Metadata` | Packet card and packet row |
| Number of current specifications | `Metadata`, landing page | Landing page |
| Stage of the change | Packet card, `Metadata` | Packet card |
| Status of the change | `Metadata` | `Metadata` |
| Number of lines of a current specification | `Metadata` | `Source` mode, which numbers the lines |
| What a persona looks at first | A sentence above the action items of Home | None. The question above it asks the same. `Assigned to you` stays. |
| Branch of a run | Below the name of each run | Below the name when it differs from it |
| Number of requirements for each EARS pattern | A card beside the document | The same card for two or more requirements. One requirement has its pattern on its own card. |
| Reading mode | Project header, on each page of Review | Project header, while a document is open. Elsewhere it left the page without a word. |
| `Live OpenSpec` | Document header | None. It names the program that read the file. |

The number in each packet row keeps the color of the document kind, and the document header has the kind in words. So color is not the only signal.

We also considered a setting for a compact view. A setting leaves the problem for each new user, and two layouts cost two sets of tests.

### CALM-2. Color means attention

The score floor had the warning color although nothing was wrong, and five green badges hid the one gate that can be open. Passed gates become text in a neutral color. An open gate keeps its badge.

### CALM-3. The grade stays in the top bar

`app/workspace-shell` and `app/scorecards-and-sdlc` require the grade in the top bar, also on a narrow screen. So the project header loses its copy, and the score moves to the top bar as `A · 98`.

On a narrow screen, the top bar did not obey this rule. At 320 px, the buttons left no space for the project, and the bar cut the complete grade off. The launch check did not see it, because Playwright calls an element visible when a parent cuts it off. The project switcher now goes to the second line, beside the `Delivery` switch. Below 432 px the bar hides the branch, which the list of runs has too. At 320 px the buttons of the bar need a line of their own. The check compares the box of the grade with the box of each parent that cuts.

### CALM-4. A title gets its line before its badges

The title of a requirement had to share its line with badges that cannot shrink. On a narrow screen it got the width of one letter. The title now has a minimum width, so the badges go to the next line.

### CALM-5. Names before icons in the tabs

Three tabs with icons need about 250 px, and the inspector has 223 px for them. So each name was cut to three or four letters. A wider inspector takes the space from the document. The icons go away first, because a name is clearer than an icon.

### CALM-6. The screen has the name of the question that it answers

`Decision & DRY` joined the names of two parts of the program: the decision replay and the DRY assessment. A reader had to know both before the name had a meaning. The screen answers one question: can this change be delivered, and does it repeat existing code? So its name is `Delivery checks`, and this question is the line below it.

| Name | Why not |
| --- | --- |
| `Checks` | The checks of a pull request, the checks of an extension and the rules of a bundle have this name too. |
| `Readiness` | It promises a judgment of the work. The screen shows results of rules. |
| `Gates` | A gate is a check on a transition in the dictionary. The advice about repeated code is not a gate. |
| `Verdict` | The dictionary has `Verdict` for the recommendation of the delivery manager, and `Review verdict` for the result of a reviewer. |
| `Delivery decision` | It sounds like a decision of a person, and the approval is in another place. |

The guide of the software factory uses the words "delivery check" for a run of the delivery manager. That guide is for contributors of this repository, and the screen is for users of the app, so one text does not use both.

The tabs follow the question. `Results` (before: `Scoring rules`) is first, because `Allow` or `Hold` is what a reader needs, and it has the required checks before the advice and the digests last. A check that did not pass comes first and has its reason in its own row, so the list of reasons above the checks goes away. A reason without a check still shows there. The factors of the analyzer move to `Repeated code`, beside the confidence that they explain. `Repeated code` (before: `Finding`) says what the finding is about. `Compare source` keeps its name.

`DRY assessment`, `Change score` and `Decision replay` stay the terms of the dictionary. `Delivery checks` is the name of a screen and not a new concept, so the dictionary does not change. The commands `mission-control dry` and `mission-control decision`, the `[dry]` section and `read_workspace_decision` keep their names, because scripts use them.

### CALM-7. The screen opens for the change that the reader has open

The screen kept the last tab and the last change. From a document of one change, a reader could get the `Allow` of a different change. The name of the screen now asks about this change, so the document selects its change. Each entry in Review starts at `Results`, and each action in Today at its own tab.

A document can be newer than the last report. So the screen reads the results again when it opens from a document, and a change without a result says so. Before, it showed the first change of the report. The name of the document above the title is the way back.

The landing page does not know which change the reader means. With several changes, its entry counts the changes on hold, because one `Hold` for the whole workspace can contradict the screen behind it.

## Risks / Trade-offs

- A person who copied the folder name from the packet card now finds it in the path of the `Metadata` tab → The guide says where it is.
- Pull request 269 changes files of Home and the style sheet → This change keeps its edits there small. The second one to merge makes the script of the web UI again.
- A person who knows `Decision & DRY` must find the new name → The entry is on the same page with the same icon, below the changes. The actions in Today keep their names, and the guides say the old name one time.
- Tests and guides name the old labels → They change in the same pull request.

## Migration Plan

None. The change has no stored data. A revert of the pull request brings the old views back.

## Open Questions

None.
