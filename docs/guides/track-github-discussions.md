---
title: Track a GitHub Discussion through delivery
summary: Save an answered question for review, turn it into a Draft and verify the change that addresses it.
order: 16
---

# Track a GitHub Discussion through delivery

A calendar user asks how to stop reminders at night. The accepted answer
suggests muting the device. That would silence other apps too. You want
to explore quiet hours for calendar reminders and keep alarms audible.

Start in a [registered checkout](project-commands.md). For inspection and
tracking, sign in to GitHub CLI with read access to the repository. Use
the repository Discussion URL without a comment fragment or query string.
Organization Discussion links are outside this workflow.

## Save the question

Replace the example URL with a Discussion you can read.

```shell
url=https://github.com/example/calendar/discussions/73
mission-control work inspect "$url"
```

Check the title, link and answer status. Inspection saves nothing. Copy
the **GitHub ID** into the next command in place of `DISCUSSION_NODE_ID`.

```shell
mission-control work track "$url" --expect DISCUSSION_NODE_ID
mission-control work list
```

Tracking checks the ID again. Mission Control keeps the title, URL, ID,
answer status and observation time. The post, replies and answer text
stay on GitHub. You can stop here without creating an issue or a Draft.

Copy the **work item** ID in place of `WORK_ID`. You can now work offline.

```shell
item=WORK_ID
mission-control work show "$item"
mission-control work list --format jsonl
```

| JSONL record | Where to find the source |
| --- | --- |
| `work.discussion` | `item.discussion` includes the Boolean `answered` |
| `work.item` | `item.issue` includes the issue state |
| `work.actions` | `item.actions` identifies the [failed attempt](track-github-actions.md) |

A list can contain all three records. Check the record key before
reading the source. Older clients see the sources they support. Upgrade
and restart the server if it lacks the new commands.

To refresh, repeat `work track`. A lost reply is safe to retry. If the
repository moved, inspect the new URL first. Confirming the same GitHub
ID preserves the work item. A different ID requires a new decision.

## Review the request

Choose a writable product bundle. This example uses `kb/calendar`.
Preview the Draft with a title that describes the feature.

```shell
mission-control work promote "$item" --bundle kb/calendar \
  --slug quiet-hours --producer pm:maya --title "Quiet hours for reminders" \
  --rationale "Silence calendar reminders at night and keep alarms audible"
```

Check the destination and source link. Repeat the same command with
`--apply --plan-digest DIGEST` and replace `DIGEST` with the value from
the preview. If the plan changed, inspect a new preview. If a write was
interrupted, retry the approved command. Check any reported file conflict
before editing the file.

## Hand off the reviewed revision

Copy the **discovery** ID into `DISCOVERY_ID`. Record the first Draft.

```shell
discovery=DISCOVERY_ID
doc=kb/calendar/quiet-hours.md
mission-control ledger revise "$discovery" --source "$doc" \
  --producer pm:maya --rationale "Propose quiet hours"
```

An accepted answer cannot authorize publication. Edit the Draft to say
which reminders to silence and how to handle alarms. Record revision 2.

```shell
mission-control ledger revise "$discovery" --source "$doc" \
  --producer pm:maya --rationale "Keep alarms audible"
```

After review, satisfy the [workspace gate](workflow-ledger.md), set
`status: Ready` and record revision 3. Use your own review reference
in place of `review:calendar`.

```shell
mission-control ledger revise "$discovery" --source "$doc" \
  --producer pm:maya --rationale "Approve the scope"
mission-control ledger handoff "$discovery" --revision 3 \
  --producer pm:maya --rationale "Ready for delivery" --evidence review:calendar
mission-control work materialize "$item" --revision 3 --slug quiet-hours \
  --capability calendar/reminders --require-check test
```

## Verify quiet hours

Inspect `openspec/changes/quiet-hours/`. Copy the reported stream ID.
Follow [the merge verification steps](track-github-issues.md#verify-the-merged-change)
with that ID and `--openspec-change quiet-hours`. Record the required
checks at the full merge commit **before closing the stream**.

Run `mission-control work show "$item"` in a clean checkout at that commit.
Look for revision 3, the merge ID and a verified result. An open stream
or local edits can leave verification unknown. Removing the accepted
answer on GitHub leaves the delivery evidence intact.
