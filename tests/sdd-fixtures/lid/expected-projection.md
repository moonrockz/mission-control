# Expected projection: LID

The canonical intent projection that a future LID adapter must give for `workspace/`. No test reads this file. The adapter change turns these tables into scenarios.

Names: a requirements specification has a baseline. The baseline `current` is the requirements of the product now. LID edits its specs in place and has no changes, so it has no requirements specification with the baseline `proposed`.

A real LID project also has a `## LID` section in `CLAUDE.md` or `AGENTS.md`. The fixture leaves it out, because an agent in this repository would read it as an instruction.

## Work items

One work item for each spec with the marker `[ ]` (an active gap). A spec with `[x]` is done and gives no work item. A spec with `[D]` is deferred and gives no work item.

| Origin | Title | Stage | Status | Task progress |
| --- | --- | --- | --- | --- |
| `docs/intent/bookmarks/bookmarks-specs.md#BKMK-DEL-001` | BKMK-DEL-001 | implement | active | none |

- The `next` field of the node `bookmarks` in `docs/arrows/index.yaml` gives the next step of the work item.
- LID has no task list, so the work item has no task progress.

## Requirements specifications

| Document | Baseline | Requirements |
| --- | --- | --- |
| `docs/intent/bookmarks/bookmarks-specs.md` | current | `BKMK-SAVE-001` `[x]`, `BKMK-SAVE-002` `[x]`, `BKMK-LIST-001` `[x]`, `BKMK-DEL-001` `[ ]` |

- The text of a requirement is the sentence after `**<ID>**:`. The EARS classifier finds its pattern only in that range (see design SUITE-3 of `add-sdd-fixtures`).
- Each `// @spec` annotation in `src/` and `tests/` links the file to the requirement with that ID. `BKMK-DEL-001` has no annotation.

## Artifact kinds

| File | Kind |
| --- | --- |
| `docs/high-level-design.md` | design, root of the design tree |
| `docs/intent/bookmarks/bookmarks-design.md` | design of the node `bookmarks` |
| `docs/intent/bookmarks/bookmarks-specs.md` | requirements specification, baseline `current` |
| `docs/arrows/index.yaml` | status of the nodes of the design tree |
| `docs/arrows/bookmarks.md` | status of the node `bookmarks`: coverage and drift |
| `docs/decisions/bookmark-storage.md` | decision |
| `src/bookmarks.ts` | ignored, except for its `@spec` annotations |
| `tests/bookmarks.test.ts` | ignored, except for its `@spec` annotations |
