# Expected projection: BMAD v6

The canonical intent projection that a future BMAD adapter must give for `workspace/`. No test reads this file. The adapter change turns these tables into scenarios.

Names: a requirements specification has a baseline. The baseline `current` is the requirements of the product now. The baseline `proposed` is the requirements that one change proposes, with the name of that change.

## Work items

One work item for each story key of `sprint-status.yaml`. The epic keys and the retrospective keys give no work item.

| Origin | Title | Stage | Status | Task progress |
| --- | --- | --- | --- | --- |
| `_bmad-output/implementation-artifacts/1-1-save-a-bookmark.md` | Save a bookmark | verify | done | 4 of 4 |
| `_bmad-output/implementation-artifacts/1-2-list-bookmarks.md` | List bookmarks | verify | done | 3 of 3 |
| `_bmad-output/implementation-artifacts/1-3-remove-a-bookmark.md` | Remove a bookmark | implement | in progress | 2 of 4 |

- The status comes from `development_status` of `sprint-status.yaml`. When the `Status:` line of a story file is different, the adapter records a diagnostic.
- The task progress counts the checkboxes of the section `Tasks / Subtasks`, with the subtasks.
- The title is the text after `Story <epic>.<story>:` in the first heading.

## Requirements specifications

| Document | Baseline | Requirements |
| --- | --- | --- |
| `_bmad-output/planning-artifacts/prd.md` | current | `FR1`, `FR2`, `FR3`, `FR4`, `NFR1` |

- BMAD edits the PRD in place. It has no requirements specification with the baseline `proposed`.
- `FR4` is in the baseline `current` although its story is in progress. The open work is the work item, not the requirement.
- The text of a requirement is the text after `FRn:`. The EARS classifier finds its pattern only in that range (see design SUITE-3 of `add-sdd-fixtures`).

## Artifact kinds

| File | Kind |
| --- | --- |
| `_bmad-output/planning-artifacts/prd.md` | requirements specification, baseline `current` |
| `_bmad-output/planning-artifacts/architecture.md` | design |
| `_bmad-output/planning-artifacts/epics.md` | plan: epics and stories, with the coverage of each requirement |
| `_bmad-output/implementation-artifacts/sprint-status.yaml` | status of the work items |
| `_bmad-output/implementation-artifacts/1-*.md` | work item: story, with its acceptance criteria and tasks |
| `_bmad/_config/manifest.yaml` | ignored: tool configuration |
| `_bmad/bmm/config.yaml` | ignored, except that it gives the folders of the planning and implementation artifacts |
