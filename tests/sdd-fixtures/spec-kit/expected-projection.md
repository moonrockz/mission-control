# Expected projection: Spec Kit

The canonical intent projection that a future Spec Kit adapter must give for `workspace/`. No test reads this file. The adapter change turns these tables into scenarios.

Names: a requirements specification has a scope. The scope `current` is the requirements of the product now. The scope `change` is the requirements of one change, with the name of that change.

## Work items

One work item for each feature folder `specs/<NNN>-<name>/`.

| Origin | Title | Stage | Status | Task progress |
| --- | --- | --- | --- | --- |
| `specs/001-bookmarks/` | Bookmarks | verify | ready to verify | 7 of 7 |
| `specs/002-bookmark-removal/` | Bookmark Removal | implement | active | 2 of 4 |

- The title is the text after `Feature Specification:` in the first heading of `spec.md`.
- The task progress counts the task lines `- [ ] TNNN ...` and `- [X] TNNN ...` of `tasks.md`.
- The stage follows the files: `spec.md` only is propose, `plan.md` is design, `tasks.md` with open tasks is implement, and `tasks.md` with all tasks done is verify.

## Requirements specifications

| Document | Scope | Change | Requirements |
| --- | --- | --- | --- |
| `specs/001-bookmarks/spec.md` | change | `001-bookmarks` | `FR-001`, `FR-002`, `FR-003` |
| `specs/002-bookmark-removal/spec.md` | change | `002-bookmark-removal` | `FR-001` |

- Spec Kit has no deltas and no merged current specification. Each feature folder keeps its own `spec.md`, and a later feature is a new folder (the flow-forward convention). So each `spec.md` has the scope `change`, and the adapter makes no requirements specification with the scope `current`.
- A requirement ID is unique only in its feature: `FR-001` is in both features. The adapter qualifies each ID with the feature, such as `002-bookmark-removal/FR-001`.
- The text of a requirement is the sentence after `**FR-NNN**:`. The EARS classifier finds its pattern only in that range (see design SUITE-3 of `add-sdd-fixtures`).

## Artifact kinds

| File | Kind |
| --- | --- |
| `.specify/memory/constitution.md` | principles of the project |
| `specs/*/spec.md` | requirements specification, scope `change` |
| `specs/*/plan.md` | design |
| `specs/001-bookmarks/data-model.md` | design: data model |
| `specs/*/tasks.md` | tasks |
