---
title: Trigger sources
summary: Find out what a run can observe and what the server can recover after a restart.
order: 21
---
# Trigger sources

A trigger can request an action when something changes for a live run.
The server observes the run while the browser is closed. If you stop the
server, it checks for missed work when it starts again.

> [!NOTE]
> The host must supply the rules pinned to the run and grant access to
> each watched folder. The default server has no subscriptions. Observation
> alone cannot start an action.

## Which changes can you recover?

| Source | What the server can recover |
| --- | --- |
| Run history | Each committed start, stage advance, recorded step, block, completion or cancellation since the binding |
| Branch and pull request | A difference from the last known health, budget or check result |
| Files | A difference between complete scans, after the quiet period |
| Elapsed time | The original deadline if the history proves that the condition held throughout the gap |
| Schedule | The latest missed time and a count of earlier missed times |

For example, a report that arrives overnight is still there in the morning.
The next complete scan can find it. If a program creates and deletes the
report while the server is off, the scans cannot show either change.

## Check the right branch

Only a branch bound to a live run can produce an observation. A branch
listed in Delivery does not establish this binding. The first sample
sets the baseline.

The server normally polls Git and pull request checks once a minute.
It discards a reply if the head revision changed during the request.
Each query pass has a 15-second limit per subscription. On failure the
server keeps the last result and retries after 10 seconds. The wait doubles
up to 320 seconds. A repeated result produces no event.

A sixth commit after delivery can move a run to **Off plan**. If the run
is already Off plan because of requirement lines, only the commit budget
crossing is new. A return below the limit allows another crossing.

## Watch a report folder

Use paths relative to the worktree or an external folder that the owner
permits. For example, `reports/**/*.txt` includes `reports/today.txt` and
`reports/team/today.txt`. Exclude `reports/tmp/**` to ignore drafts.

- `*` matches within one path segment. A separate `**` matches any number
  of segments. An exclusion always wins.
- Absolute paths and `..` are invalid. The server excludes Git metadata
  and private state. It refuses a redirected folder or a lost permit.
- Each scan can visit up to 4,096 entries and 64 levels, read 16 MiB,
  and take five seconds. A failed or incomplete scan keeps the old baseline.

The first complete scan is silent. A file must keep the same fingerprint
through the debounce period. A rename needs one removed path and one
added path with the same fingerprint. Ambiguous moves appear as deletions
and creations. The observation carries relative paths and the root
reference. It keeps the SHA-256 fingerprint from the scan, or the marker
`deleted` for a removal. It contains no file contents.

## Choose a time

For an elapsed timer, specify a positive duration and the condition that
must stay true. A review that ends after 23 hours cancels its 24-hour
deadline. A new review gets its own deadline. After a gap with no proof
of continuity, the timer starts at the next confirmed sample.

For a recurring schedule, give a local time in `HH:MM`, a list of weekdays
and a zone. Choose `UTC` or a supported IANA name such as `America/Chicago`,
`Europe/London` or `Asia/Kathmandu`. Use the exact spelling. The server uses
the bundled zone rules. Changing the computer's local clock zone leaves
your schedule unchanged.
An unsupported name prevents binding. The server skips a missing local time
and uses the earlier instant when a clock repeats an hour.

The following event selects 09:00 UTC on three weekdays.

```yaml
on:
  event: time.schedule
  time: "09:00"
  weekdays: [monday, tuesday, wednesday]
  zone: UTC
```

If the server misses Monday, Tuesday and Wednesday at 09:00, it reports
Wednesday at 09:00 and two skipped times. Local sources normally run every
two seconds. A committed run change can wake the reader sooner.

## Recover an interrupted delivery

The server keeps progress in the private instance folder outside Git.
It saves the observation and all recipient rule revisions with the cursor.
An interruption before acknowledgement can present the same occurrence
again. Execution uses the occurrence ID to recognize that retry.

If an existing checkpoint is missing or incompatible, reconcile the
binding before you resume. A new baseline could hide missed changes.

## Next steps

- [Read about workflow packs](workflow-packs.md).
- [Start or stop the server](web-ui.md).
