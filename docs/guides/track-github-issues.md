---
title: Track a GitHub issue through delivery
summary: Save an issue locally, choose what enters a product bundle, and follow the selected Ready revision to its merge and verification evidence.
order: 15
---

# Track a GitHub issue through delivery

A maintainer reports a missing calendar reminder. Nobody owns the issue yet.
You can save it in Mission Control, then decide whether it warrants a product
change. GitHub stays read-only throughout this walkthrough.

Start in a [registered checkout](project-commands.md) with one workspace.
For the first two commands, sign in to GitHub CLI with read access to the
repository. Replace the example URL with an issue you can read.

## Inspect and save the report

```shell
url=https://github.com/example/calendar/issues/42
mission-control work inspect "$url"
```

Check the title, state and link. Copy the **GitHub ID** from the response
into the next command in place of `ISSUE_ID`. This opaque ID differs from
the issue number. Mission Control checks it again before saving.

```shell
mission-control work track "$url" --expect ISSUE_ID
mission-control work list
```

**You can stop here.** The work item lives in your instance outside the
checkout. Tracking leaves Today, assignments, the workflow ledger and
live runs unchanged. If you lose the reply, repeat the same command or use
`work list` offline. If the identity changed, inspect again.

Copy the **work item** ID in place of `WORK_ID`.

```shell
item=WORK_ID
mission-control work show "$item" --format jsonl
```

The `work.item` record includes the last observation time in Unix
milliseconds. List and show use the saved issue snapshot. Track again to
refresh it. Use `--workspace PROJECT/WORKSPACE` to select another workspace
and `--instance NAME` to select a separate installation.

## Review what goes into the product bundle

Choose an existing writable local bundle. This example uses
`kb/calendar`. Preview the document and destination before writing.

```shell
mission-control work promote "$item" --bundle kb/calendar \
  --slug fix-reminders --producer pm:maya \
  --rationale "Recover missed reminders"
```

The Draft contains the reviewed title, rationale and source URL. Issue
bodies and comments stay out. If the title exceeds 160 characters, supply
`--title "Missing calendar reminders"` and preview again. Keep the same
arguments when applying that preview.

```shell
mission-control work promote "$item" --bundle kb/calendar \
  --slug fix-reminders --producer pm:maya \
  --rationale "Recover missed reminders" --apply --plan-digest DIGEST
```

Replace `DIGEST` with the returned digest. Copy the **discovery** ID
from the result. If the command stops halfway, retry with the same arguments.
Use `ledger show DISCOVERY_ID` to check progress. Inspect any conflicting
file before deciding what to keep. A retry preserves edits to a completed Draft.

## Hand off the reviewed revision

Use the [workflow ledger](workflow-ledger.md) to record each refinement.
Keep the document path, product identity and intent ID unchanged.

```shell
discovery=DISCOVERY_ID
doc=kb/calendar/fix-reminders.md
mission-control ledger revise "$discovery" --source "$doc" \
  --producer pm:maya --rationale "Initial reminder Draft"
```

Add the reminder scope to the document and save it. Record revision 2.

```shell
mission-control ledger revise "$discovery" --source "$doc" \
  --producer pm:maya --rationale "Specify which events get reminders"
```

After review, satisfy the workspace gate and set `status: Ready` in the
document. Record revision 3. Replace `review:calendar` with the reference
to your actual review. A reference cannot bypass an active gate.

```shell
mission-control ledger revise "$discovery" --source "$doc" \
  --producer pm:maya --rationale "Ready for delivery"
mission-control ledger handoff "$discovery" --revision 3 \
  --producer pm:maya --rationale "Ready for delivery" --evidence review:calendar
mission-control work materialize "$item" --revision 3 --slug fix-reminders \
  --capability calendar/reminders --require-check test
```

Check `openspec/changes/fix-reminders/` and copy the reported **stream** ID.
Repeat `--require-check` for each additional check. A lost acknowledgement
can be recovered by repeating the same materialization command. If the files
changed, inspect the conflict before proceeding. A later revision 4 leaves
the original delivery bound to revision 3.

## Verify the merged change

Open the reserved [factory stream](factory-ledger.md) in this checkout.
Use the same change slug and required checks. Replace `STREAM_ID` with the
stream ID and `main` with your base branch.

```shell
stream=STREAM_ID
mission-control-tools factory open "$stream" --storage local --base-branch main \
  --openspec-change fix-reminders --require-check test
```

Deliver the change through your normal review and merge process. In the
same workspace, check out the actual merged commit with a clean tree.
Run the required checks and record their real outcomes **before closing**
the stream. This example records a passing test only if the command succeeds.

```shell
merge=$(git rev-parse HEAD)
mise run test &&
  mission-control-tools factory record-evidence "$stream" --storage local \
    --evidence-id ev-test --check test --kind behavioral --revision "$merge" \
    --outcome passed --command "mise run test"
```

After recording every result, close the stream and return to the issue.

```shell
mission-control-tools factory close "$stream" --storage local --merged "$merge"
mission-control work show "$item"
```

| Result | What to check |
| --- | --- |
| Merged and verified | Each required check has fresh passing evidence for the exact merge. The GitHub issue can still be open. |
| Merged and failed | Inspect the named check, evidence ID and tested revision. |
| Merged and unknown | Check the checkout, full commit ID and evidence. A closed stream cannot accept missing evidence. |
| Published and unknown | Check the reserved ID, opening slug and checks in this workspace’s local `.dev/factory` store. |

A different checkout or a dirty tree can leave verification unknown while
the recorded merge remains visible. GitHub closure alone never proves delivery.
