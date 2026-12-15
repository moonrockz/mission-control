---
title: Link GitHub Projects to a tracked issue
summary: Compare two boards, save the updates you want and check delivery from the same issue.
order: 17
---

# Link GitHub Projects to a tracked issue

The release board marks calendar issue 42 as Done. Support still says
In progress. You can keep both updates on the same work item and check
what actually shipped.

Start in the [registered checkout](project-commands.md) where you
[tracked the issue](track-github-issues.md). For online operations, sign
in to GitHub CLI with read access to the issue and its projects.

## Compare visible projects

Run `mission-control work list` and copy the **Work item** ID of the
issue. Replace `WORK_ID` below. Use the same workspace for all commands.

```shell
work=WORK_ID
mission-control work project inspect "$work"
```

Inspection saves nothing. Compare the project links and IDs, especially
if two boards have the same name. Each result includes a reference for
`--expect`. A missing or unusable single-select Status field appears as
**unavailable**.

An empty result means no active items are visible to this GitHub login.
If the response is incomplete, exceeds 32 KiB or has more than 20 active
items, inspection stops without offering a selection.

## Save the boards you need

**Only save details you want to keep locally.** The project title, URL,
IDs, Status and observation time remain in the Mission Control instance
even if you later lose GitHub access. The commands never update GitHub.

Replace each reference with the value from its preview. Skip the second
command if you only want the release board.

```shell
mission-control work project link "$work" --expect RELEASE_REFERENCE
mission-control work project link "$work" --expect SUPPORT_REFERENCE
```

Each command checks GitHub again. If a selection changed, inspect again
and review the new values. Repeat these steps to refresh a saved board.
A preview shows the old item ID if the new item would replace it.
If you lose a reply, retry with the same reference.

## Check the fix offline

```shell
mission-control work project list "$work"
mission-control work show "$work"
```

Compare the two outputs. For calendar issue 42, you should see one
open issue even though the boards disagree.

| Command | What to check | Example |
| --- | --- | --- |
| `work project list` | Last saved Status and time for each board | Release says Done and Support says In progress |
| `work show` | Issue state and delivery evidence | Open, with no verified merge |

A board marked Done cannot verify a merge.

For scripts, add `--format jsonl` to any of the three project commands.
Each `work.project` record includes `item.work_id` and `item.project`.
Only previews include `item.confirmation`. Empty lists produce no lines.

## Next steps

[Review the issue and follow delivery](track-github-issues.md) or
[track a GitHub Discussion](track-github-discussions.md).
