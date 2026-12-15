---
title: Track a failed GitHub Actions run
summary: Save a failed attempt for offline review and decide whether to propose a product change.
order: 18
---

# Track a failed GitHub Actions run

A calendar test fails at midnight. A rerun passes on the same commit.
You want to keep the first failure while you investigate whether users
miss a reminder.

Start in a [registered checkout](project-commands.md). Sign in to GitHub
CLI with permission to read Actions in the repository. Use a run URL
from github.com without a job ID, query string or fragment.

## Inspect the failure

Replace the example with your run URL.

```shell
run=https://github.com/example/calendar/actions/runs/9001
mission-control work inspect "$run"
```

The run URL selects the latest attempt. Only a completed failure qualifies.
If the rerun has already started or passed, select the failed attempt by
number. For example, to inspect attempt 1, run

```shell
run=https://github.com/example/calendar/actions/runs/9001/attempts/1
mission-control work inspect "$run"
```

Check the repository, workflow, attempt, commit and observation time.
Inspection saves nothing. Copy the value after `--expect` into the next
command in place of `REFERENCE`. Use the URL you inspected.

## Save the attempt

```shell
mission-control work track "$run" --expect REFERENCE
mission-control work list
```

Tracking reads the run again. If the selection changed, inspect the
specific attempt and review its new reference. If you lost the reply,
repeating the same confirmation returns the original item and save time.
You can track a second failed attempt separately.

Both online commands read GitHub once and leave it unchanged. A reply
over 32 KiB on either output stream, a timeout or an incomplete response
stops the operation. Check access and the attempt URL before retrying.

**You can stop here.** The private work item keeps the failure metadata
and explicit attempt link. Logs and artifacts stay on GitHub. Tracking
creates no product request or assignment.

## Review offline

Replace `WORK_ID` with the work item ID from tracking. These commands
work even when GitHub is unavailable.

```shell
item=WORK_ID
mission-control work show "$item"
mission-control work list --format jsonl
```

A later success leaves the saved failure intact. In a mixed list, look
for `work.actions` and read these fields under `item.actions`.

| Field | What to check |
| --- | --- |
| `url` | The link ends in the selected attempt number. |
| `run_id`, `attempt`, `workflow_id`, `repository_id` | Keep the exact decimal strings. |
| `name`, `head_sha`, `conclusion` | Check the workflow, commit and failure. |
| `confirmation` | Only an inspection has a reference. |

## Propose a fix

If investigation uncovers a product need, choose a writable bundle
and give the request its own title and rationale. Preview it offline.

```shell
mission-control work promote "$item" --bundle kb/calendar \
  --slug midnight-reminders --producer pm:maya \
  --title "Deliver reminders at midnight" \
  --rationale "Send one reminder when the local date changes"
```

Review the attempt URL, commit, title, rationale and destination. To
approve, repeat the command with `--apply --plan-digest DIGEST` and use
the digest from the preview. If interrupted, repeat the approved command
to finish the same discovery and Draft. Review any reported file conflict
before editing the file.

A passing rerun cannot publish a Draft or verify delivery. Follow the
[review and handoff steps](track-github-discussions.md#hand-off-the-reviewed-revision)
with your discovery, document and slug. Then
[verify the merged change](track-github-issues.md#verify-the-merged-change)
using fresh checks at the merge commit.
