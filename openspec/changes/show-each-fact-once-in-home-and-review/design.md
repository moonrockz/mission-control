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
| `Live OpenSpec` | Document header | None. It names the program that read the file. |

The number in each packet row keeps the color of the document kind, and the document header has the kind in words. So color is not the only signal.

We also considered a setting for a compact view. A setting leaves the problem for each new user, and two layouts cost two sets of tests.

### CALM-2. Color means attention

The score floor had the warning color although nothing was wrong, and five green badges hid the one gate that can be open. Passed gates become text. An open gate keeps its badge.

### CALM-3. The grade stays in the top bar

`app/workspace-shell` and `app/scorecards-and-sdlc` require the grade in the top bar, also on a narrow screen. So the project header loses its copy, and the score moves to the top bar as `A · 98`.

On a narrow screen, the top bar did not obey this rule. At 320 px, the buttons left no space for the project, and the bar cut the complete grade off. The launch check did not see it, because Playwright calls an element visible when a parent cuts it off. The project switcher now goes to the second line, beside the `Delivery` switch. The check compares the box of the grade with the box of each parent that cuts.

### CALM-4. A title gets its line before its badges

The title of a requirement had to share its line with badges that cannot shrink. On a narrow screen it got the width of one letter. The title now has a minimum width, so the badges go to the next line.

### CALM-5. Names before icons in the tabs

Three tabs with icons need about 250 px, and the inspector has 223 px for them. So each name was cut to three or four letters. A wider inspector takes the space from the document. The icons go away first, because a name is clearer than an icon.

## Risks / Trade-offs

- A person who copied the folder name from the packet card now finds it in the path of the `Metadata` tab → The guide says where it is.
- Pull request 269 changes files of Home and the style sheet → This change keeps its edits there small. The second one to merge makes the script of the web UI again.
- Tests and guides name the old labels → They change in the same pull request.

## Migration Plan

None. The change has no stored data. A revert of the pull request brings the old views back.

## Open Questions

None.
