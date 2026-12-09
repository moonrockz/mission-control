# Signals and budgets

Read this file when you run the delivery manager method in
[../SKILL.md](../SKILL.md). Each signal has its source and the verdict that it
usually gives. A signal is a fact to weigh, not a rule that decides alone.

## Budgets of the check

| Budget | Default | Argument | Status |
| --- | --- | --- | --- |
| Requirement lines added after the last delivery commit | 2,000 | `--max-lines <n>` | Estimate |
| Commits after the last delivery commit | 5 | `--max-commits <n>` | Estimate |

The defaults come from one run: on 2026-12-09 a branch had 6 commits and 3,976
added requirement lines, and no delivery commit. Its first commit held the
requirements of all six changes of a campaign. A plan can record other budgets
for its work. Use them with the arguments, and name them in the verdict.

A requirement file is a file under `openspec/changes/`. Each other file,
including `openspec/specs/`, guidance and scripts, is a delivery file. See the
[check README](../../../../checks/drafts/delivery-convergence/README.md) for
the exact definitions.

## Signals

| Signal | Source | Usual verdict |
| --- | --- | --- |
| `line budget exceeded` or `commit budget exceeded` | Check | `cut` to a delivery task, or `ask` when none can start |
| Requirement work for a change of a later wave before the wave before it merged | Check (change names) and the wave plan | `cut`: move it to a scope note in the issue of the campaign |
| More than one adversarial review round of the same change | Commit subjects and the issue | `cut`: the review skill allows one round; close the findings that hold and move on |
| Commits that only record (ticks, notes, answers to reviews) after the last delivery commit | Commit subjects | `cut` to the next delivery task |
| Open tasks that write code for a change whose requirements are reviewed, and no delivery commit | `tasks.md` and the issue | `cut`: name that task |
| The branch changes a change, a file or a capability that the approved plan does not name | Check and the plan | `ask` |
| A turn that is about to end while CI, a review or a merge runs, and a task can start | The caller and the plan | `continue` with that task |
| No task can start without a merge or a decision of the owner | The plan | `ask`, or end the turn and name the blocker of each remaining task |
| In budget, and the next step is in the plan | Check and the plan | `continue` |

## Records for the trial

The check is a draft. At each checkpoint of a campaign, record in the issue of
the campaign the report lines, the verdict, and whether the agent followed it.
A failure of a budget that the verdict judged normal is the evidence that a
later change needs to set the budgets.
